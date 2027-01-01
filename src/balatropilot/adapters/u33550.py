"""U33550 from balatro-ai. Import only after selecting the private Jackdaw runtime."""

from copy import copy
import json
import math

import numpy as np
import torch
from balatro_v4_model import BalatroV4PointerNet
from jackdaw.core import Game
from jackdaw.env.action_space import ActionType as A
from jackdaw.env.action_space import (
    FactoredAction,
    engine_action_to_factored,
    factored_to_engine_action,
)
from inference_example import BalatroV4Agent
from jackdaw import _core


GROUPS = ("hand_card", "joker", "consumable", "shop_item", "pack_card")
# Only callbacks implemented by BalatroPilot can be issued. Slot offsets
# refer to the padded hand, joker, consumable, shop and pack regions.
UNSUPPORTED = {
    A.SwapHandLeft,
    A.SwapHandRight,
    A.SortHandRank,
    A.SortHandSuit,
    A.RerollBoss,
    A.BuyAndUse,
}
SWAPS = {A.SwapJokersLeft, A.SwapJokersRight}


class _Agent(BalatroV4Agent):
    """Keep upstream inference but allow a checkpoint with any filename."""

    def __init__(self, weights, config):
        self.bundle_dir = weights.parent
        self.device = torch.device("cpu")
        keys = ("d_model", "n_layers", "n_heads", "d_ff", "rope_base", "num_value_bins",
                "vmin", "vmax", "use_stake_features")
        self.model = BalatroV4PointerNet(**{k: config[k] for k in keys if k in config})
        state = torch.load(weights, map_location=self.device, weights_only=True)
        self.model.load_state_dict(state, strict=True)
        self.model.eval()
        self.prev_ctx = torch.zeros((1, self.model.d_model), dtype=torch.float32)


class U33550:
    def __init__(self, weights):
        for method in ("red_deck_observation", "red_deck_masks", "red_deck_pointer"):
            if not callable(getattr(_core.Game, method, None)):
                raise RuntimeError(f"U33550 需要专用 Jackdaw，缺少 {method}")
        folder = weights.parent
        ids = json.loads((folder / "id_mappings.json").read_bytes()).get("action_types")
        config = json.loads((folder / "model_config.json").read_bytes())
        expected = {k.name: int(k) for k in A}
        if ids != expected or config.get("num_action_types") != len(expected):
            raise ValueError("U33550 动作映射与 Jackdaw 不匹配")
        self.dims = config["obs_dims"]
        # Use the original balatro-ai loader when its fixed filename is available.
        if weights.name == "model_ema.pt":
            self.agent = BalatroV4Agent(folder)
        else:
            self.agent = _Agent(weights, config)

    def new_session(self):
        # Upstream updates prev_ctx in place. Only the eval network and config are shared.
        agent = copy(self.agent)
        agent.prev_ctx = torch.zeros_like(self.agent.prev_ctx)
        return Session(self.dims, agent)


class Session:
    def __init__(self, dims, agent):
        self.dims, self.agent = dims, agent
        self.episode = None
        self.reset()

    def advise_snapshot(self, board, rejected, *, episode):
        return advise(board, self, episode=episode, rejected=rejected)

    def reset(self):
        self.agent.reset_episode()
        self.last = self.last_game = None
        self.swaps = 0
        self.probability = None

    def choose(self, view, episode):
        if self.episode != episode:
            self.reset()
            self.episode = episode
        if self.last is not None and self.last == view:
            return self.action
        game = Game.from_player_view(view)
        if not hasattr(game._g, "red_deck_observation"):
            raise RuntimeError("请重新安装 U33550 运行时")
        try:
            action, probability = self._infer(game, view)
        except Exception:
            self.reset()
            raise
        self.swaps = self.swaps + 1 if action.action_type in SWAPS else 0
        self.last_game = game
        self.last, self.action, self.probability = view, action, probability
        return action

    def _infer(self, game, view):
        native = game._g
        flat, counts, extra = native.red_deck_observation()
        flat = np.asarray(flat, dtype=np.float32)
        widths = [max(1, n) for n in counts]
        pos = self.dims["global"]
        obs = {
            "global": flat[:pos],
            "extra_global": np.asarray(extra, dtype=np.float32),
            "entity_counts": np.asarray(counts),
        }
        for key, rows in zip(GROUPS, widths, strict=True):
            end = pos + rows * self.dims[key]
            obs[key] = flat[pos:end].reshape(rows, self.dims[key])
            pos = end
        if pos != flat.size or len(extra) != self.dims["extra_global"]:
            raise ValueError("V4 observation size mismatch")
        h, j, c, s, _ = widths
        shop = h + j + c
        vouchers = shop + len(game.shop_jokers)
        offsets = {
            A.BuyCard: shop,
            A.SellJoker: h,
            A.SellConsumable: h + j,
            A.UseConsumable: h + j,
            A.RedeemVoucher: vouchers,
            A.OpenBooster: vouchers + len(game.shop_vouchers),
            A.PickPackCard: shop + s,
            A.SwapJokersLeft: h,
            A.SwapJokersRight: h,
        }
        types = np.zeros(len(A), dtype=bool)
        entities = np.zeros((len(A), sum(widths)), dtype=bool)
        allowed = set()
        for raw in game.legal_actions():
            act = engine_action_to_factored(raw)
            k = A(act.action_type)
            if k in UNSUPPORTED or (k in SWAPS and self.swaps >= 4):
                continue
            if k in SWAPS:
                i = act.entity_target
                other = i + (-1 if k == A.SwapJokersLeft else 1)
                if any(
                    not view["jokers"][idx].get("stickers")
                    or view["jokers"][idx]["stickers"]["pinned"]
                    for idx in (i, other)
                ):
                    continue
                # Live snapshots renumber IDs by slot. An indistinguishable pair
                # would leave the cache key unchanged and replay the swap forever.
                left, right = (view["jokers"][idx] for idx in (i, other))
                if {**left, "id": None} == {**right, "id": None}:
                    continue
            types[k] = True
            allowed.add((k, act.entity_target))
            if act.entity_target is not None:
                entities[k, offsets[k] + act.entity_target] = True
        tm, em, econ = native.red_deck_masks(widths)
        types &= np.frombuffer(bytes(tm), dtype=np.bool_)
        entities &= np.frombuffer(bytes(em), dtype=np.bool_).reshape(entities.shape)
        for k in offsets:
            types[k] &= entities[k].any()
        if not types.any():
            raise ValueError("V4 found no executable moves")

        def pointer(kind, slot, selected):
            cards, stop, preview = native.red_deck_pointer(kind, slot, widths, selected)
            return (
                np.frombuffer(bytes(cards), dtype=np.bool_).copy(),
                stop,
                np.asarray(preview, dtype=np.float32).reshape(h + 1, 12),
            )

        result = self.agent.decide(
            obs,
            types,
            entities,
            np.asarray(econ, dtype=np.float32).reshape(-1, 4),
            stake=view["run"]["stake"],
            card_step_fn=pointer,
        )
        kind = A(result["action_type"])
        index = result["entity_slot"] - offsets[kind] if result["has_entity"] else None
        ids = tuple(sorted(result["selected_cards"])) or None
        move = FactoredAction(kind, ids, index)
        prob = float(result["win_probability"])
        if not math.isfinite(prob) or not 0 <= prob <= 1:
            raise ValueError("Invalid V4 probability")
        if not types[kind] or (kind, index) not in allowed:
            raise ValueError(f"Invalid V4 move: {move}")
        # legal_actions() uses one placeholder for all hand subsets. Recheck the
        # actual pointer sequence and its stop decision before sending it to Lua.
        if kind in (A.PlayHand, A.Discard, A.UseConsumable, A.PickPackCard) and counts[0]:
            selected = []
            for i in result["selected_cards"]:
                mask, _, _ = pointer(kind, result["entity_slot"], selected)
                if not 0 <= i < counts[0] or not mask[i] or i in selected:
                    raise ValueError("V4 selected an unavailable card")
                selected.append(i)
            mask, stop, _ = pointer(kind, result["entity_slot"], selected)
            if not stop and (mask.any() or kind in (A.PlayHand, A.Discard)) and len(selected) < 5:
                raise ValueError("V4 stopped before completing the selection")
        # Resolve engine-default consumable targets before the Lua callback.
        resolved = engine_action_to_factored(factored_to_engine_action(move, game))
        return resolved, prob


_FIXED_EXTRA = {
    "j_wrathful_joker": {"suit": "Spades"},
    "j_lusty_joker": {"suit": "Hearts"},
    "j_greedy_joker": {"suit": "Diamonds"},
    "j_gluttenous_joker": {"suit": "Clubs"},
    "j_seance": {"poker_hand": "Straight Flush"},
    # Static config label; the actual countdown is tracked separately by Balatro.
    "j_loyalty_card": {"remaining": "5 remaining"},
}
_SEAL_EXTRA = {
    "c_talisman": "Gold",
    "c_deja_vu": "Red",
    "c_trance": "Blue",
    "c_medium": "Purple",
}
HAND_NAMES = {
    "High Card": "高牌",
    "Pair": "对子",
    "Two Pair": "两对",
    "Three of a Kind": "三条",
    "Straight": "顺子",
    "Flush": "同花",
    "Full House": "葫芦",
    "Four of a Kind": "四条",
    "Straight Flush": "同花顺",
    "Five of a Kind": "五条",
    "Flush House": "同花葫芦",
    "Flush Five": "同花五条",
}


STANDARD_BACKS = frozenset(
    (
        "b_red b_blue b_yellow b_green b_black b_magic b_nebula b_ghost "
        "b_abandoned b_checkered b_zodiac b_painted b_anaglyph b_plasma b_erratic"
    ).split()
)


def player_view(snapshot: dict, *, v4=False) -> dict:
    """Complete the sparse JSON sent by Lua. No new run, seed or replay required."""
    v = snapshot.copy()
    # A newly started service may read the previous advisor's last request.
    # Jackdaw validates nested fields strictly. Strip only JimboMind extensions.
    jm = v.pop("jm", None) is not None
    if v4:
        run = v["run"]
        if (
            run["back"] not in STANDARD_BACKS
            or run["stake"] not in range(1, 9)
            or run.get("challenge")
        ):
            raise ValueError("V4 requires standard run")
    elif v["run"].get("challenge"):
        raise ValueError("advisor requires regular run")
    v.update(format="jackdaw.player_view/1", play=[], last_play=None, last_score=None)
    for k in ("blind", "shop", "pack"):
        v.setdefault(k, None)
    v["run"] = dict(v["run"], challenge=None)
    v["game"] = {"last_hand_played": None, "last_tarot_planet": None, **v["game"]}
    v["consumable_usage"] = v.get("consumable_usage") or {}
    v["blinds"] = {k: {"tag": None, "orbital_hand": None, **b} for k, b in v["blinds"].items()}
    if v["blind"]:
        v["blind"] = {"mouth_hand": None, **v["blind"]}
        if jm:
            for field in ("hands_sub", "discards_sub", "triggered", "prepped"):
                v["blind"].pop(field, None)
    v["deck"] = [
        {"seal": None, "edition": None, "rank": None, "front": None, **d} for d in v["deck"]
    ]
    if len(v["deck"]) != v["deck_size"] + v["discard_size"] + len(v["hand"]):
        raise ValueError("cards in transit")
    # Some public views remember the face of a previously seen card after
    # it turns over. area() masks it, so return that identity to the unknown
    # multiset as well. Never expose the position to the model.
    for c in v["hand"]:
        if not c["face_down"] or not c.get("key") or not c.get("ability"):
            continue
        for d in v["deck"]:
            if (
                not d.get("remaining")
                and all(d.get(k) == c.get(k) for k in ("front", "key", "edition", "seal"))
                and d.get("perma_bonus", 0) == c["ability"].get("perma_bonus", 0)
            ):
                d["remaining"] = True
                break
    serial = 0

    def area(cards):
        nonlocal serial
        result = []
        for c in cards:
            serial += 1
            face = dict.fromkeys(
                (
                    "front",
                    "rank",
                    "suit",
                    "key",
                    "edition",
                    "seal",
                    "shape",
                    "cost",
                    "sell_cost",
                    "debuff",
                    "ability",
                    "stickers",
                )
            )
            if not c["face_down"]:
                face.update(c)
                face["stickers"] = {"perish_tally": None, **c["stickers"]}
                face["ability"] = {"extra": None, "forced_selection": None, **c["ability"]}
                if jm:
                    face.pop("times_played", None)
                    for field in ("invis_rounds", "yorick_discards", "caino_xmult", "loyalty_remaining",
                                  "steel_tally", "stone_tally", "driver_tally", "nine_tally",
                                  "couponed", "played_this_ante", "to_do_poker_hand"):
                        face["ability"].pop(field, None)
                key, extra = c["key"], face["ability"]["extra"]
                if key in _SEAL_EXTRA and extra is None:
                    face["ability"]["extra"] = _SEAL_EXTRA[key]
                elif key in _FIXED_EXTRA and (extra is None or isinstance(extra, dict)):
                    face["ability"]["extra"] = {**_FIXED_EXTRA[key], **(extra or {})}
                elif (
                    key == "j_todo_list" and isinstance(extra, dict) and not extra.get("poker_hand")
                ):
                    # Legacy clients sent only dollars. Jackdaw accepts an absent effect,
                    # but rejects a partial one. Never invent the randomly chosen target.
                    face["ability"]["extra"] = None
            result.append(
                dict(
                    face,
                    id=serial,
                    face_down=c["face_down"],
                    forced=c["forced"],
                    sellable=c["sellable"],
                    shaking=c["shaking"],
                )
            )
        return result

    for field in ("hand", "jokers", "consumables"):
        v[field] = area(v[field])
    if v["shop"] is not None:
        v["shop"] = {k: area(v["shop"][k]) for k in ("jokers", "vouchers", "boosters")}
    if v["pack"] is not None:
        v["pack"] = dict(v["pack"], cards=area(v["pack"]["cards"]))
    return v


def advise(snapshot: dict, policy, *, episode=None, rejected=()) -> str:
    """Wire reply: action, 1-based entity, 1-based hand positions, label, estimate."""
    v = player_view(snapshot)
    a = policy.choose(v, episode)
    suffix = f"|V4|{round(policy.probability * 1000)}"
    action = A(a.action_type).name
    ids = tuple(int(i) for i in (a.card_target or ()))
    label = estimate = "-"
    if action == "PlayHand" and not any(c["face_down"] for c in v["hand"] + v["jokers"]):
        game = policy.last_game
        found = game.scoring_cards(ids)
        if found:
            label = HAND_NAMES.get(found[0], found[0])
            estimate = str(int(game.preview_play(ids, rolls="low").total))
    entity = 0 if a.entity_target is None else int(a.entity_target) + 1
    targets = ",".join(str(i + 1) for i in ids) or "-"
    wire = f"{action}|{entity}|{targets}|{label}|{estimate}"
    return wire + suffix

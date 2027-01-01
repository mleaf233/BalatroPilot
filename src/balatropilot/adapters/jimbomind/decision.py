"""Translate the public BalatroPilot snapshot to a fresh AnteZero decision dump."""

import json
import logging
from itertools import count

import torch
from jimbomind.own import value
from jimbomind.own.net import Batch, Net, Shape, load

from jimbomind_native import Table

RANK = {s: i for i, s in enumerate("2 3 4 5 6 7 8 9 10 Jack Queen King Ace".split(), 2)}
SUIT = dict(Diamonds=0.001, Clubs=0.002, Hearts=0.003, Spades=0.004)
PACK = dict(Arcana="TAROT", Celestial="PLANET", Standard="STANDARD", Buffoon="BUFFOON", Spectral="SPECTRAL")


def identity(c):
    return (
        c["key"],
        c.get("suit"),
        c.get("rank"),
        c.get("edition"),
        c.get("seal"),
        c.get("perma_bonus", c.get("ability", {}).get("perma_bonus", 0)),
    )


def piles(board):
    # The deck viewer includes the hand and discards. Remove one copy per visible card.
    unseen, spent = [], []
    for c in board["deck"]:
        (unseen if c["remaining"] else spent).append(c)
    hand = []
    for c in board["hand"]:
        if c["face_down"]:
            hand.append(None)
        else:
            key = identity(c)
            match = next((x for x in spent if identity(x) == key), None)
            if match is None:
                raise ValueError("hand/deck mismatch")
            spent.remove(match)
            hand.append(c)
    if len(unseen) < board["deck_size"] + hand.count(None):
        raise ValueError("incomplete unseen cards")
    for i, c in enumerate(hand):
        if c is None:
            hand[i] = unseen.pop() | board["hand"][i]
    while len(unseen) > board["deck_size"]:
        spent.append(unseen.pop() | {"face_down": True})
    if len(unseen) != board["deck_size"] or len(spent) != board["discard_size"]:
        raise ValueError("incomplete deck")
    return hand, unseen, spent


def convert(board):
    run, g, cr = board["run"], board["game"], board["current_round"]
    if run.get("challenge") or run["won"] or g["ante"] > 8:
        raise ValueError("仅支持普通局前八底注")
    s = json.loads(Table.template(run["back"], run["stake"]))
    phase = board["phase"]
    shop, pack = board.get("shop", {}), board.get("pack", {})
    s.update({k: v for k, v in g.items() if k in s})
    for k in ("hands_left", "discards_left", "discards_used", "free_rerolls", "reroll_cost"):
        s[k] = cr[k]
    s.update(
        state=phase.upper(),
        hands_played_round=cr["hands_played"],
        round_dollars=cr["cash_out"],
        most_played=g["most_played_hand"],
        probabilities=g["probabilities_normal"],
        used_vouchers=board["vouchers"],
        consumeable_usage_total=board["consumable_usage"] or None,
        shop_open=bool(shop),
        facing_blind=phase == "selecting_hand",
        tag_info=[dict(key=k, triggered=False, orbital=None) for k in board["tags"]],
    )
    for name in ("idol_card", "mail_card"):
        if name in cr:
            s[name] = cr[name] | {"id": RANK[cr[name]["rank"]]}
    for name in ("ancient", "castle"):
        if name + "_card" in cr:
            s[name] = cr[name + "_card"]["suit"]
    for name, value in board["hands"].items():
        if name in s["hands"]:
            s["hands"][name].update(value)
    for area, field in (("hand", "hand_size"), ("joker", "joker_slots"), ("consumable", "consumable_slots")):
        s[area + "_limit"] = s[area + "_real_limit"] = g[field]
    for field, name in (("choices", "key"), ("states", "state"), ("tags", "tag")):
        s["blind_" + field] = {k: v[name] for k, v in board["blinds"].items() if name in v}
    s["orbital_choices"] = [dict(ante=g["ante"], **{k: v.get("orbital_hand") for k, v in board["blinds"].items()})]
    if "blind" in board:
        b = board["blind"]
        s["blind"].update(b, hands=b["eye_hands"], only_hand=b.get("mouth_hand"))
        s["blind_selected"] = b["name"]

    ids = count(1)

    def card(c, own=False):
        key = c.get("key", "j_joker" if c.get("face_down") else None)
        a = dict(hands_played_at_create=0, extra_value=0, mult=0, x_mult=1, perma_bonus=0)
        a.update(c.get("ability", {}))
        a.update(c.get("stickers", {}))
        cost = c.get("cost", 0)
        row = dict(
            key=key,
            sort_id=next(ids),
            edition=c.get("edition"),
            debuff=c.get("debuff", False),
            facing="back" if c.get("face_down") else "front",
            base_cost=cost,
            extra_cost=0,
            cost=cost,
            sell_cost=c.get("sell_cost", 0),
            added_to_deck=own,
            ability=a,
        )
        if "suit" in c or key == "m_stone":
            suit = c.get("suit", "Clubs")
            a.update(
                set="Default" if key == "c_base" else "Enhanced",
                forced_selection=c.get("forced", False),
                perma_bonus=identity(c)[-1],
                wheel_flipped=bool(c.get("face_down")),
            )
            row.update(
                suit=suit,
                rank=RANK[c.get("rank", "2")],
                suit_nominal_original=SUIT[suit],
                card=c.get("front", "C_2"),
                seal=c.get("seal"),
                highlighted=1 if c.get("forced") else False,
                perma_bonus=a["perma_bonus"],
                times_played=c.get("times_played", 0),
            )
        return row

    for area, cards in zip(("hand", "deck", "discard"), piles(board)):
        s[area] = [card(c, True) for c in cards]
    for area in ("jokers", "consumables"):
        s[area] = [card(c, True) for c in board[area]]
    s["used_jokers"] = [c["key"] for c in s["jokers"] + s["consumables"]]
    for name in ("jokers", "vouchers", "boosters"):
        s["shop_" + ("booster" if name == "boosters" else name)] = [card(c) for c in shop.get(name, [])]
    s["used_packs"] = []
    for i, c in enumerate(s["shop_booster"], 1):
        c["ability"]["booster_pos"] = i
        s["used_packs"].append(c["key"])
    s["voucher"] = s["shop_vouchers"][0]["key"] if s["shop_vouchers"] else None
    if pack:
        s.update(
            state=PACK[pack["kind"]] + "_PACK",
            pack_size=len(pack["cards"]),
            pack_interrupt="SHOP" if shop else "BLIND_SELECT",
            pack_choices=pack["choices_remaining"],
            pack_cards=[card(c) for c in pack["cards"]],
        )
    s["sort_id"] = next(ids)
    s.update({k: v for k, v in board.get("jm", {}).items() if k in s})
    for place, c in enumerate((c for c in s["hand"] if c["ability"]["forced_selection"]), 1):
        c["highlighted"] = place
    return s


KINDS = dict(
    select="SelectBlind",
    skip="SkipBlind",
    reroll_boss="RerollBoss",
    play="PlayHand",
    discard="Discard",
    cash_out="CashOut",
    use="UseConsumable",
    sell_joker="SellJoker",
    sell_consumable="SellConsumable",
    buy="BuyCard",
    buy_use="BuyAndUse",
    redeem="RedeemVoucher",
    open="OpenBooster",
    reroll="Reroll",
    end_shop="NextRound",
    pick="PickPackCard",
    skip_pack="SkipPack",
)


def layout(cards, ids):
    positions = {c["sort_id"]: i for i, c in enumerate(cards, 1)}
    if len(ids) != len(cards) or set(ids) != positions.keys():
        raise ValueError("invalid layout")
    return ",".join(str(positions[i]) for i in ids) or "-"


def encode(state, action):
    code, hand, jokers, score = action
    verb, *args = code.split()
    nums = list(map(int, args))
    mask = nums.pop() if verb in ("play", "discard", "use", "buy_use", "pick") else 0
    index = nums[0] + 1 if nums else 0
    if mask < 0 or mask >> len(hand) or mask.bit_count() > 5:
        raise ValueError("invalid hand selection")
    if mask or verb in ("play", "discard"):
        selected = {card for i, card in enumerate(hand) if mask & (1 << i)}
        forced = {c["sort_id"] for c in state["hand"] if c["ability"].get("forced_selection")}
        if not selected or not forced.issubset(selected):
            raise ValueError("mandatory card missing after reorder")
    ids = ",".join(str(i + 1) for i in range(len(hand)) if mask & (1 << i)) or "-"
    if any(c["facing"] == "back" for c in state["hand"] + state["jokers"]):
        score = None
    estimate = int(score) if score is not None else "-"
    order = layout(state["hand"], hand) + "/" + layout(state["jokers"], jokers)
    return f"{KINDS[verb]}|{index}|{ids}|-|{estimate}|L|{order}"


class Advisor:
    def __init__(self, path, threads=1):
        torch.set_num_threads(threads)
        kept = load(path, torch.device("cpu"))
        self.net = Net(Shape(**kept["shape"])).eval()
        self.net.load_state_dict(kept["net_average"])
        self.estimate = kept["estimate"].numpy()

    def new_session(self):
        return Session(self.net, Table(1, self.estimate, 0, ["b_blue"]))


class Session:
    def __init__(self, net, table):
        self.net, self.table = net, table

    @torch.inference_mode()
    def advise_snapshot(self, board, rejected, *, episode):
        if board["phase"] == "round_eval":
            return "CashOut|0|-|-|-"
        state = convert(board)
        state_json = json.dumps(state, allow_nan=False)
        view = self.table.live_view(state_json)
        batch = Batch.of(view)
        scores, passing = self.net(batch)
        reached = value.reach(passing.float().sigmoid(), batch.place)[0]
        win, blind = reached[-1].item(), reached[batch.place[0]].item()
        forecast = ""
        if 0 <= win <= blind <= 1:
            forecast = f"|JM|{round(win * 1000)}|{round(blind * 1000)}"
        # live_action can rearrange the simulated cards. Restore the same position
        # before decoding another candidate, never reuse a mutated action layout.
        for attempt, index in enumerate(scores[0].argsort(descending=True).tolist()):
            if attempt >= 8 or not torch.isfinite(scores[0, index]) or not view["offered"][0, index]:
                break
            if attempt:
                self.table.live_view(state_json)
            try:
                reply = encode(state, self.table.live_action(index))
            except ValueError as exc:
                logging.warning("Skipping invalid candidate %s: %s", index, exc)
                continue
            if reply not in rejected:
                return reply + forecast
        raise ValueError("没有可用操作")

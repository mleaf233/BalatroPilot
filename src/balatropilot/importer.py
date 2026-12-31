"""Verify a Jackdaw trace, then install a data-only replay for the Lovely advisor."""

import json
from pathlib import Path

from jackdaw.env import DirectAdapter, FactoredAction
from jackdaw.env.action_space import ActionType
from jackdaw.env.balatro_env import BalatroEnvironment
from jackdaw.env.gymnasium_wrapper import _offers

from .routes import game_seed as game_seed
from .routes import signature as signature

ACTIONS = set(range(17)) | {21, 22}


def route_name(seed):
    # Prefix letter seeds to avoid Windows device names such as AUX and COM1.
    return ("" if seed.isdigit() else "seed-") + seed + ".tsv"


def read_trace(data):
    """Read a compact trace or the solver's [action name, entity, cards, view] rows."""
    steps = data.get("steps")
    if "trace" in data:
        trace = data["trace"]
        if not isinstance(trace, list) or data.get("steps", len(trace)) != len(trace):
            raise ValueError("Invalid trace length")
        return trace, {}

    if not isinstance(steps, list) or not 1 <= len(steps) <= 2000:
        raise ValueError("Expected trace or 1-2000 solver steps")
    trace = []
    for i, row in enumerate(steps, 1):
        if not isinstance(row, list) or len(row) != 4 or not isinstance(row[3], dict):
            raise ValueError(f"Invalid solver row at step {i}")
        name, index, ids, _ = row
        try:
            kind = ActionType[name].value
        except (KeyError, TypeError):
            raise ValueError(f"Unknown action at step {i}: {name!r}") from None
        trace.append((kind, index, ids))
    run = steps[0][3].get("run", {})
    if not isinstance(run, dict):
        raise ValueError("Invalid run metadata at step 1")
    return trace, run


def compile_route(data, back=None, stake=None, visit=None):
    seed = game_seed(data["seed"])
    trace, run = read_trace(data)
    if back is None:
        back = data.get("back", run.get("back", "b_blue"))
    if stake is None:
        stake = int(data.get("stake", run.get("stake", 8)))
    if not 1 <= stake <= 8:
        raise ValueError("Expected stake 1-8")
    if not 1 <= len(trace) <= 2000:
        raise ValueError("Invalid trace length")
    env = BalatroEnvironment(
        adapter_factory=DirectAdapter,
        back_keys=[back],
        stakes=[stake],
        max_steps=2001,
        on_refusal="raise",
    )
    lines = [f"BNR1\t{seed}\t{back}\t{stake}\t{len(trace)}"]
    _, mask, info = env.reset(seed=seed)
    for step, (k, index, ids) in enumerate(trace, 1):
        v = info["game"].player_view(1)
        move = FactoredAction(ActionType(k), tuple(ids) if ids else None, index)
        if k not in ACTIONS or not _offers(mask, info, move):
            raise ValueError(f"Unsupported or illegal action at {step}")
        key, hand = signature(v)
        selected = ",".join(hand[i] for i in ids) if ids else "-"
        if visit:
            visit(v, move)
        line = f"{key}\t{move.action_type.name}\t{0 if index is None else index + 1}\t{selected}"
        if line.count("\t") != 3 or "\r" in line or "\n" in line:
            raise ValueError("Invalid route characters")
        lines.append(line)
        _, done, cut, mask, info = env.step(move)
        if cut or done != (step == len(trace)):
            raise ValueError(f"Expected a complete run, mismatch at step {step}")
    if env.episode_won != data.get("won", env.episode_won):
        raise ValueError("Replay result mismatch")
    return "\n".join(lines) + "\n"


def import_route(path: Path, folder: Path, back=None, stake=None):
    data = json.loads(path.read_text(encoding="utf-8-sig"))
    replay = compile_route(data, back, stake)
    dest = folder / "routes" / route_name(game_seed(data["seed"]))
    dest.parent.mkdir(parents=True, exist_ok=True)
    if dest.exists() and dest.read_text(encoding="utf8") == replay:
        return dest
    with dest.open("x", encoding="utf8", newline="\n") as output:
        output.write(replay)
    return dest

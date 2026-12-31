import json
import shutil
import subprocess
from pathlib import Path

import pytest

pytest.importorskip("jackdaw")

from balatropilot.importer import compile_route, game_seed, route_name


def lua(x):
    if isinstance(x, dict):
        return "{" + ",".join(f"[{lua(k)}]={lua(v)}" for k, v in x.items()) + "}"
    if isinstance(x, list):
        return "{" + ",".join(map(lua, x)) + "}"
    return "nil" if x is None else json.dumps(x)


def example():
    return json.loads(Path("tests/fixtures/12345678.json").read_bytes())


def test_invalid_trace():
    data = example()
    data["trace"][0] = [0, None, [0]]
    with pytest.raises(ValueError):
        compile_route(data, "b_blue", 8)


def test_solver_replay_matches_compact_route():
    data = example()
    steps = []

    def record(view, move):
        steps.append([move.action_type.name, move.entity_target, move.card_target, view])

    expected = compile_route(data, "b_blue", 8, record)
    solver = dict(seed=data["seed"], won=True, steps=steps)
    assert compile_route(solver) == expected
    solver["won"] = False
    with pytest.raises(ValueError, match="Replay result mismatch"):
        compile_route(solver)


def test_solver_infers_deck_and_stake():
    view = {"run": {"back": "b_red", "stake": 7}}
    steps = [["SelectBlind", None, None, view]] + [["PlayHand", None, [0], {}]] * 4
    data = dict(seed="HUYTREE", steps=steps, won=False)
    assert compile_route(data).startswith("BNR1\tHUYTREE\tb_red\t7\t5\n")


@pytest.mark.parametrize("row", [["UnknownMove", None, None, {}], ["PlayHand", None, [0]]])
def test_invalid_solver_step(row):
    with pytest.raises(ValueError, match="step 2"):
        compile_route(dict(seed="HUYTREE", steps=[["SelectBlind", None, None, {}], row]))


def test_seed_input():
    assert game_seed("00abC") == "OOABC"
    assert route_name("AUX") == "seed-AUX.tsv"
    assert route_name("12345678") == "12345678.tsv"
    for invalid in ("", "ABCDEFGHI", "../A", "AB C", "Ａ", None):
        with pytest.raises(ValueError):
            game_seed(invalid)


@pytest.mark.parametrize("seed", [12345678, "abcdefgh", "A1b2C3d4", "0Ab"])
@pytest.mark.skipif(not shutil.which("lua"), reason="needs Lua")
def test_route(tmp_path, seed):
    rows = []

    def visit(v, move):
        for k in ("deck", "hands", "last_score", "play", "discard"):
            v.pop(k, None)
        ids = sorted(i + 1 for i in move.card_target or [])
        if len(rows) == 2:
            v["hand"].reverse()
            ids = sorted(len(v["hand"]) + 1 - i for i in ids)
        idx = move.entity_target
        rows.append(
            dict(v=v, kind=move.action_type.name, index=0 if idx is None else idx + 1, ids=ids)
        )

    route = tmp_path / "route.tsv"
    data = (
        example()
        if seed == 12345678
        else dict(seed=seed, trace=[[2, None, None]] + [[0, None, [0]]] * 5, won=False)
    )
    route.write_text(compile_route(data, "b_blue", 8, visit), encoding="utf8")
    fixture = tmp_path / "boards.lua"
    fixture.write_text("return " + lua(rows), encoding="utf8")
    subprocess.run(["lua", "tests/lua/advisor_route.lua", fixture, route], check=True)

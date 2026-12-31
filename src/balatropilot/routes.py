"""Public card and position identifiers shared by the advisor and route tools."""

import re


def face(c):
    if c.get("face_down"):
        return "?"
    rank = "" if c["key"] == "m_stone" else (c.get("rank") or "")
    parts = [c["key"], c.get("suit") if rank else "", rank, c.get("seal"), c.get("edition")]
    return ":".join(str(v or "") for v in parts) + ("!" if c.get("forced") else "")


def signature(v):
    g, phase = v["game"], v["phase"]
    slot = g["blind_on_deck"]
    target = (
        slot
        if phase == "blind_select"
        else (v["blind"]["key"] if phase == "selecting_hand" else "-")
    )
    shop = v["shop"] if phase == "shop" else {}
    pack = v["pack"] or {}
    hand = [face(c) for c in v["hand"]]
    fields = [
        phase,
        g["ante"],
        target,
        g["dollars"] if phase != "round_eval" else "-",
        g["chips"] if phase == "selecting_hand" else "-",
        ",".join(sorted(hand)),
        ",".join(map(face, v["jokers"])),
        ",".join(map(face, v["consumables"])),
        *[",".join(map(face, shop.get(k, []))) for k in ("jokers", "boosters", "vouchers")],
        ",".join(map(face, pack.get("cards", []))),
    ]
    return "|".join(map(str, fields)), hand


def game_seed(value):
    if type(value) not in (int, str) or not re.fullmatch("[a-zA-Z0-9]{1,8}", str(value)):
        raise ValueError("Expected 1-8 ASCII letters or digits")
    # The in-game text input applies the same conversion to typing and paste.
    return str(value).upper().replace("0", "O")

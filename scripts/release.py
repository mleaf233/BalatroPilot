"""Stamp a disposable CI checkout or stage only the two public archives."""

import argparse
from hashlib import file_digest
from pathlib import Path
import re
import shutil
import tomllib

ROOT = Path(__file__).resolve().parents[1]
FIELDS = {
    "pyproject.toml": r'(?m)^version = "([\d.]+)"',
    "uv.lock": r'(?m)^name = "balatropilot"\nversion = "([\d.]+)"',
    "src/balatropilot/__init__.py": r'(?m)^VERSION = "([\d.]+)"',
    "mod/BalatroPilot/smods.json": r'"version":\s*"([\d.]+)"',
    "launcher/BalatroPilot.csproj": r'<Version>([\d.]+)</Version>',
}


def stamp(root, tag):
    if not re.fullmatch(r"v(?:0|[1-9][0-9]{0,4})(?:\.(?:0|[1-9][0-9]{0,4})){2}", tag):
        raise ValueError("Expected a stable tag like v1.2.3")
    version = tag[1:]
    if max(map(int, version.split("."))) > 65534:
        raise ValueError("Version exceeds the .NET assembly limit")
    changes = {}
    for name, pattern in FIELDS.items():
        path = root / name
        text = path.read_text(encoding="utf-8")
        matches = list(re.finditer(pattern, text))
        if len(matches) != 1:
            raise ValueError(f"Expected one version field in {name}")
        start, end = matches[0].span(1)
        changes[path] = text[:start] + version + text[end:]
    for path, text in changes.items():
        path.write_text(text, encoding="utf-8", newline="\n")


def stage(root, *, preview=False):
    version = tomllib.loads((root / "pyproject.toml").read_text("utf-8"))["project"]["version"]
    dist = root / "dist"
    output = dist / "release"
    output.mkdir()
    with (output / "SHA256SUMS.txt").open("w", encoding="ascii", newline="\n") as sums:
        player = "BalatroPilot-Windows-x64.zip"
        mod = f"BalatroPilot-Mod-{version}.zip"
        for source, name in ((player, player), (mod, "BalatroPilot-Mod-preview.zip" if preview else mod)):
            path = shutil.copyfile(dist / source, output / name)
            with path.open("rb") as archive:
                sums.write(f"{file_digest(archive, 'sha256').hexdigest()}  {name}\n")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("stamp").add_argument("tag")
    commands.add_parser("stage").add_argument("--preview", action="store_true")
    args = parser.parse_args()
    if args.command == "stamp":
        stamp(ROOT, args.tag)
    else:
        stage(ROOT, preview=args.preview)

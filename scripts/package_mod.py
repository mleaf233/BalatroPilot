"""Build a local Mod-only archive with no inference code, models or user data."""

from pathlib import Path
import json
from zipfile import ZIP_DEFLATED, ZipFile

root = Path(__file__).resolve().parents[1]
source = root / "mod/BalatroPilot"
version = json.loads((source / "smods.json").read_bytes())["version"]
dest = root / "dist" / f"BalatroPilot-Mod-{version}.zip"
dest.parent.mkdir(exist_ok=True)
with ZipFile(dest, "w", compression=ZIP_DEFLATED) as archive:
    for file in sorted(source.iterdir()):
        if file.suffix in (".lua", ".toml") or file.name == "smods.json":
            archive.write(file, f"BalatroPilot/{file.name}")
    archive.writestr("BalatroPilot/.balatropilot", version)
with ZipFile(dest) as archive:
    assert not archive.testzip()
    assert "BalatroPilot/lovely.toml" in archive.namelist()
print(dest)

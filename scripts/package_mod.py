"""Build a standalone Mod archive without inference code, models or user data."""

import json
import sys
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "src"))

from balatropilot import MOD, ROOT
from balatropilot.installer import MARK, mod_files


def package(root: Path = ROOT) -> Path:
    source = root / "mod" / MOD
    version = json.loads((source / "smods.json").read_bytes())["version"]
    dest = root / "dist" / f"{MOD}-Mod-{version}.zip"
    dest.parent.mkdir(exist_ok=True)
    with ZipFile(dest, "w", compression=ZIP_DEFLATED) as archive:
        for path in mod_files(source):
            archive.write(path, f"{MOD}/{path.name}")
        archive.writestr(f"{MOD}/{MARK}", version)
    with ZipFile(dest) as archive:
        if archive.testzip() or f"{MOD}/lovely.toml" not in archive.namelist():
            raise ValueError("Mod ZIP verification failed")
    return dest


if __name__ == "__main__":
    print(package())

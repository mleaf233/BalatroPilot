"""Publish a minimal, self-contained Windows player launcher with its resources."""

import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "src"))

from balatropilot import MOD, ROOT
from balatropilot.installer import mod_files

DIST = ROOT / "dist"

# Ship only the player bootstrap and registered profiles. Local overrides stay in the checkout.
PLAYER_FILES = (
    "Pilot.cmd",
    "Setup.cmd",
    "launchers/Start.cmd",
    "launchers/Python.cmd",
    "pyproject.toml",
    "uv.lock",
    "LICENSE",
    "runtime/runtime-v1.json",
    "scripts/bootstrap.ps1",
    "scripts/setup_models.py",
    "scripts/mirrors.json",
    "scripts/vcredist.ps1",
    "profiles/jimbomind-v2.toml",
    "profiles/u33550.toml",
)


def resources(root: Path) -> list[Path]:
    files = [root / name for name in PLAYER_FILES]
    files.extend((root / "src/balatropilot").rglob("*.py"))
    files.extend(mod_files(root / "mod" / MOD))
    return sorted(files)


def write_archive(archive: Path, exe: Path, root: Path):
    with ZipFile(archive, "w", compression=ZIP_DEFLATED, compresslevel=4) as z:
        z.write(exe, f"{MOD}/BalatroPilot.exe")
        z.write(root / "launcher/Readme.txt", f"{MOD}/Readme.txt")
        z.write(root / "docs/remote.md", f"{MOD}/Remote.md")
        for name in ("Start-JimboMind.cmd", "Start-U33550.cmd"):
            z.write(root / name, f"{MOD}/{name}")
        for path in resources(root):
            z.write(path, f"{MOD}/resources/{path.relative_to(root).as_posix()}")


def verify_archive(archive: Path, folder: Path):
    with ZipFile(archive) as z:
        if z.testzip():
            raise ValueError("ZIP verification failed")
        z.extractall(folder / "check")
    subprocess.run(
        [folder / "check/BalatroPilot/BalatroPilot.exe", "--self-test"],
        cwd=folder,
        check=True,
        timeout=45,
    )
    for lang in ("zh", "en"):
        preview = folder / f"preview-{lang}.png"
        if preview.stat().st_size < 8000:
            raise ValueError("Launcher rendering failed")
        shutil.copyfile(preview, DIST / f"launcher-{lang}.png")


def package():
    DIST.mkdir(exist_ok=True)
    target = DIST / "BalatroPilot-Windows-x64.zip"
    with tempfile.TemporaryDirectory(dir=DIST) as tmp:
        folder = Path(tmp)
        subprocess.run(
            [
                "dotnet",
                "publish",
                "launcher/BalatroPilot.csproj",
                "-c",
                "Release",
                "-p:NuGetAudit=false",
                "-o",
                str(folder / "bin"),
            ],
            cwd=ROOT,
            check=True,
        )
        exe = folder / "bin/BalatroPilot.exe"
        archive = folder / "player.zip"
        write_archive(archive, exe, ROOT)
        verify_archive(archive, folder)
        archive.replace(target)
        # Never truncate the working launcher if the copy fails.
        staged = folder / "BalatroPilot.exe"
        shutil.copyfile(exe, staged)
        staged.replace(ROOT / "BalatroPilot.exe")
    print(target)


if __name__ == "__main__":
    package()

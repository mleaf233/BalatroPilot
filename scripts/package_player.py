"""Publish a minimal, self-contained Windows player launcher with its resources."""
import shutil
import subprocess
import tempfile
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED

ROOT = Path(__file__).resolve().parents[1]
DIST = ROOT / "dist"


def package():
    DIST.mkdir(exist_ok=True)
    target = DIST / "BalatroPilot-Windows-x64.zip"
    with tempfile.TemporaryDirectory(dir=DIST) as tmp:
        folder = Path(tmp)
        subprocess.run(["dotnet", "publish", "launcher/BalatroPilot.csproj", "-c", "Release",
                        "-p:NuGetAudit=false", "-o", str(folder / "bin")], cwd=ROOT, check=True)
        exe = folder / "bin/BalatroPilot.exe"
        resources = ["Pilot.cmd", "Setup.cmd", "launchers/Start.cmd", "launchers/Python.cmd",
                     "pyproject.toml", "uv.lock",
                     "LICENSE", "runtime/runtime-v1.json",
                     "scripts/bootstrap.ps1", "scripts/setup_models.py", "scripts/mirrors.json",
                     "scripts/vcredist.ps1",
                     "profiles/jimbomind-v2.toml", "profiles/u33550.toml"]
        resources += [str(p.relative_to(ROOT)) for p in (ROOT/"src/balatropilot").rglob("*.py")]
        resources += [str(p.relative_to(ROOT)) for p in (ROOT/"mod/BalatroPilot").iterdir()
                      if p.suffix in (".toml", ".lua") or p.name == "smods.json"]
        archive = folder / "player.zip"
        with ZipFile(archive, "w", compression=ZIP_DEFLATED, compresslevel=4) as z:
            z.write(exe, "BalatroPilot/BalatroPilot.exe")
            z.write(ROOT/"launcher/Readme.txt", "BalatroPilot/Readme.txt")
            z.write(ROOT/"docs/remote.md", "BalatroPilot/Remote.md")
            for name in ("Start-JimboMind.cmd", "Start-U33550.cmd"):
                z.write(ROOT/name, "BalatroPilot/" + name)
            for name in sorted(resources):
                z.write(ROOT/name, "BalatroPilot/resources/"+name)
        with ZipFile(archive) as z:
            if z.testzip():
                raise ValueError("ZIP verification failed")
            z.extractall(folder/"check")
        subprocess.run([folder/"check/BalatroPilot/BalatroPilot.exe", "--self-test"],
                       cwd=folder, check=True, timeout=45)
        for lang in ("zh", "en"):
            preview = folder/f"preview-{lang}.png"
            if preview.stat().st_size < 8000:
                raise ValueError("Launcher rendering failed")
            shutil.copyfile(preview, DIST/f"launcher-{lang}.png")
        archive.replace(target)
        # Never truncate the working launcher if the copy fails.
        staged = folder / "BalatroPilot.exe"
        shutil.copyfile(exe, staged)
        staged.replace(ROOT/"BalatroPilot.exe")
    print(target)


if __name__ == "__main__":
    package()

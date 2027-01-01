"""Source dependency checks and Windows command shims, isolated from player data."""

import os
from pathlib import Path
import shutil
import subprocess
import sys

import pytest

from balatropilot import ROOT
from scripts import check_dev


def test_missing_dependencies_and_wrong_architecture(monkeypatch, tmp_path):
    monkeypatch.setattr(check_dev, "ROOT", tmp_path)
    monkeypatch.setattr(sys, "prefix", str(tmp_path / ".venv"))
    monkeypatch.setattr(check_dev.sysconfig, "get_platform", lambda: "win-amd64")
    versions = dict(torch="2.8.0", numpy="2.0.0", cryptography="46.0", ifaddr="0.2.0", h11="0.16")
    monkeypatch.setattr(check_dev, "version", versions.__getitem__)
    assert not check_dev.compatible()
    versions.update(torch="2.16.0+cpu", h11="0.15.0")
    assert not check_dev.compatible()
    versions.update(h11="0.16.0", ifaddr="1.0")
    assert not check_dev.compatible()
    monkeypatch.setattr(check_dev.sysconfig, "get_platform", lambda: "win32")
    versions.clear()
    assert not check_dev.compatible()


windows = pytest.mark.skipif(os.name != "nt", reason="Windows launch scripts")


@windows
def test_command_selects_only_valid_source_environment(tmp_path):
    root = tmp_path / "本地 project"
    (root / "launchers").mkdir(parents=True)
    (root / "scripts").mkdir()
    shutil.copy(ROOT / "launchers/Python.cmd", root / "launchers")
    subprocess.run([sys.executable, "-B", "-m", "venv", "--without-pip", root / ".venv"],
                   check=True, timeout=30)
    probe = root / "scripts/check_dev.py"

    (root / "probe.cmd").write_text(
        "@echo off\ncall launchers\\Python.cmd u33550 || exit /b 1\n"
        "echo %BP_DEV%,%BP_MODEL_READY%,%PY%\n")

    def select():
        result = subprocess.run(["cmd.exe", "/d", "/c", "probe.cmd"],
                                cwd=root, capture_output=True, timeout=20, check=True)
        return result.stdout.strip().replace(b"/", b"\\")

    # Packaged mode never evaluates an incidental .venv.
    assert select().endswith(rb".tools\player\Scripts\python.exe")
    shutil.copy(ROOT / "scripts/check_dev.py", probe)
    assert select().endswith(rb".tools\player\Scripts\python.exe")
    for code, flags in [(0, b"1,1,"), (10, b"1,,"), (1, b",,")]:
        probe.write_text(f"raise SystemExit({code})")
        result = select()
        assert result.startswith(flags)
        assert result.endswith(rb".tools\player\Scripts\python.exe" if code == 1
                               else rb".venv\Scripts\python.exe")


@windows
@pytest.mark.parametrize("mirror", ["cn", "off"])
def test_bootstrap_keeps_uv_cache_local(tmp_path, mirror):
    root = tmp_path / "test install"
    scripts = root / "scripts"
    tools = root / ".tools"
    scripts.mkdir(parents=True)
    tools.mkdir()
    for name in ("mirrors.json", "bootstrap.ps1"):
        shutil.copy(ROOT / "scripts" / name, scripts)
    for name in ("pyproject.toml", "uv.lock"):
        shutil.copy(ROOT / name, root)
    # Replace the uv executable with a local recorder. Simulate mirror failure once.
    (tools / "uv.cmd").write_text(
        '@echo off\n>>paths.txt echo "%UV_CACHE_DIR%" "%UV_PROJECT_ENVIRONMENT%"\n'
        'if "%BP_MIRROR%"=="cn" if not exist tried (echo.>tried & exit /b 1)\nexit /b 0\n')
    bootstrap = scripts / "bootstrap.ps1"
    bootstrap.write_text(bootstrap.read_text().replace("'uv.exe'", "'uv.cmd'"))
    env = dict(os.environ, BP_MIRROR=mirror, UV_CACHE_DIR=str(tmp_path / "outside"))
    subprocess.run(["powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File",
                    str(bootstrap)], cwd=tmp_path, env=env, check=True, timeout=20)
    rows = (root / "paths.txt").read_text(encoding="oem").splitlines()
    expected = f'"{tools / "cache"}" "{tools / "player"}"'
    assert rows == [expected] * (2 if mirror == "cn" else 1)

"""Observe the actual files opened by the CLI and the spawned JimboMind worker."""

import importlib.util
import os
import shutil
import subprocess
import sys
from pathlib import Path

import pytest

from balatropilot import ROOT
from balatropilot.registry import get_profile

# Python imports this in the temporary subprocess and in its spawned workers.
AUDIT = r"""
import sys
from pathlib import Path

def observe(event, args):
    if event == "open" and isinstance(args[0], str):
        path = Path(args[0])
        if path.suffix == ".pt" or path.name in ("model_config.json", "id_mappings.json"):
            print("MODEL_READ", path.resolve(), file=sys.stderr, flush=True)

sys.addaudithook(observe)
"""


@pytest.mark.parametrize("name", ["jimbomind-v2", "u33550"])
@pytest.mark.parametrize("override", [False, True], ids=["default", "override"])
def test_actual_model_reads(tmp_path, monkeypatch, name, override):
    snapshot = os.environ.get("PILOT_TEST_SNAPSHOT")
    if not snapshot or not importlib.util.find_spec("torch"):
        pytest.skip("needs PILOT_TEST_SNAPSHOT and local inference runtime")
    monkeypatch.delenv("JIMBOMIND_MODEL", raising=False)
    profile = get_profile(name)
    if not all(path.is_file() for path in profile.model_files):
        pytest.skip("needs local weights")
    if profile.adapter == "jimbomind":
        runtime = profile.native / "jimbomind_native.pyd"
    elif name == "u33550":
        runtime = profile.home / "models/v4/runtime/jackdaw/_core.pyd"
    if not runtime.exists():
        pytest.skip("needs local runtime")

    (tmp_path / "sitecustomize.py").write_text(AUDIT, encoding="utf8")
    env = dict(os.environ, PYTHONPATH=os.pathsep.join([str(tmp_path), str(ROOT / "src")]))
    args = [sys.executable, "-B", "-X", "utf8", "-m", "balatropilot",
            "check", "--model", name, "--snapshot", str(Path(snapshot).resolve())]
    if override:
        selected = tmp_path / "指定 模型.pt"
        shutil.copyfile(profile.weights, selected)
        if name == "u33550":
            for path in profile.model_files[1:]:
                shutil.copyfile(path, tmp_path / path.name)
        env["JIMBOMIND_MODEL"] = str(tmp_path / "must-not-load.pt")
        args.extend(["--weights", selected.name])
        profile = get_profile(name, weights=selected)
    elif not (ROOT / f"profiles/{name}.local.toml").exists() and not (
        name == "u33550" and (ROOT / "profiles/v4.local.toml").exists()
    ):
        assert all(path.is_relative_to(ROOT / "models") for path in profile.model_files)
    result = subprocess.run(args, cwd=tmp_path, env=env, capture_output=True,
                            encoding="utf8", timeout=100)
    assert result.returncode == 0, result.stderr
    if name == "u33550":
        assert result.stdout.startswith("U33550 ")
        assert "|V4|" in result.stdout and 0 <= int(result.stdout.rsplit("|", 1)[1]) <= 1000
    if name == "jimbomind-v2" and "CashOut|" not in result.stdout:
        win, blind = map(int, result.stdout.split("|JM|")[1].split("|"))
        assert 0 <= win <= blind <= 1000
    reads = {Path(line.removeprefix("MODEL_READ ")) for line in result.stderr.splitlines()
             if line.startswith("MODEL_READ ")}
    assert reads == set(profile.model_files)
    print(result.stdout.strip(), *sorted(reads), sep="\n")

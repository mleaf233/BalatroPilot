"""Exercise real heartbeat, service lock, worker, request and reply without live game writes."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

import pytest

from balatropilot import MOD, ROOT
from balatropilot.registry import get_profile
from balatropilot.service import serve


def test_service_roundtrip(tmp_path, monkeypatch):
    profile = get_profile()
    if not profile.weights.is_file() or not (profile.native / "jimbomind_native.pyd").is_file():
        pytest.skip("needs compatible JimboMind runtime and weights")
    pytest.importorskip("torch")
    folder = tmp_path / MOD

    def requests(folder, policy):
        from balatropilot.service import process
        import time

        for _ in range(100):
            if int((folder / "alive.txt").read_text()) > 0:
                break
            time.sleep(0.02)
        assert int((folder / "alive.txt").read_text()) > 0
        assert (folder / "mode.txt").read_text() == profile.mode
        if os.name == "nt":
            with pytest.raises(SystemExit):
                serve(folder, profile, files=True)
        snapshot = os.environ.get("PILOT_TEST_SNAPSHOT")
        req = json.loads(Path(snapshot).read_bytes()) if snapshot else {"board": {"phase": "round_eval"}}
        req["token"] = "42-1"
        (folder / "request.json").write_text(json.dumps(req))
        assert process(folder, policy, None) == "42-1"
        reply = (folder / "reply.txt").read_text(encoding="utf8")
        assert reply.startswith("42-1|") and "|Error|" not in reply
        if snapshot:
            print(reply)
        else:
            assert reply == "42-1|CashOut|0|-|-|-"

    monkeypatch.setattr("balatropilot.service.poll_requests", requests)
    serve(folder, profile, files=True)
    assert (folder / "alive.txt").read_text() == "0"


@pytest.mark.skipif(not shutil.which("lua"), reason="needs Lua")
def test_cli_import_roundtrip(tmp_path):
    pytest.importorskip("jackdaw")
    command = [sys.executable, "-m", "balatropilot", "--save", str(tmp_path), "import",
               str(ROOT / "tests/fixtures/12345678.json")]
    env = dict(os.environ, PYTHONPATH=str(ROOT / "src"))
    subprocess.run(command, check=True, env=env)
    path = tmp_path / MOD / "routes/12345678.tsv"
    subprocess.run(["lua", "tests/lua/check_routes.lua", tmp_path, path.name], check=True)
    path.write_bytes(b"other")
    assert subprocess.run(command, env=env).returncode != 0
    assert path.read_bytes() == b"other"

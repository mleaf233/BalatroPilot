import json
import shutil
import subprocess
import threading
import time

import pytest

from balatropilot import MOD, ROOT
from balatropilot.installer import install
from balatropilot.registry import get_profile, load_advisor
from balatropilot.service import poll, process

profile = get_profile()


def test_install_includes_jimbomind(tmp_path):
    assert profile.mode == "JimboMind-v2"
    install(tmp_path)
    install(tmp_path)
    mod = tmp_path / "Mods" / MOD
    for name in ("advisor.lua", "actions.lua", "jimbo.lua", "locale.lua", "hud.lua", "lovely.toml"):
        assert (mod / name).read_bytes() == (ROOT / "mod" / MOD / name).read_bytes()


@pytest.mark.skipif(not shutil.which("lua"), reason="needs Lua")
@pytest.mark.parametrize("name", ["ai", "drag", "growth", "jimbomind", "library", "loop", "manual", "network", "connection"])
def test_lua(name):
    subprocess.run(["lua", f"tests/lua/advisor_{name}.lua"], check=True)


def test_late_reply_is_dropped(tmp_path):
    discarded = []

    class Policy:
        def discard_snapshot(self):
            discarded.append(True)

        def advise_snapshot(self, board, rejected, *, episode=None):
            assert rejected == ["action"]
            path.write_text(json.dumps(dict(token="123-2", board={})))
            return "CashOut|0|-|-|-"

        def record(self, *args):
            pass

    path = tmp_path / "request.json"
    path.write_text(json.dumps(dict(token="123-1", board={}, rejected=["action"])))
    assert process(tmp_path, Policy(), None) is None
    assert discarded == [True]
    assert not (tmp_path / "reply.txt").exists()


def test_heartbeat_during_decision(tmp_path, monkeypatch):
    def long_poll(folder, policy):
        deadline = time.monotonic() + 4
        values = set()
        while time.monotonic() < deadline and len(values) < 2:
            if (folder / "alive.txt").exists():
                values.add((folder / "alive.txt").read_text())
            time.sleep(0.05)
        assert len(values) == 2

    monkeypatch.setattr("balatropilot.service.poll_requests", long_poll)
    poll(tmp_path, None)
    assert not any(t.name == "advisor-heartbeat" for t in threading.enumerate())


@pytest.mark.skipif(
    not profile.weights.is_file()
    or not (profile.native / "jimbomind_native.pyd").is_file()
    or not (profile.home / "src/jimbomind/own/net.py").is_file(),
    reason="needs local Windows JimboMind runtime and weights",
)
def test_worker_restart(tmp_path):
    pytest.importorskip("torch")
    policy = load_advisor(profile)
    try:
        policy.process.terminate()
        policy.process.join()
        path = tmp_path / "request.json"
        board = {"phase": "round_eval"}
        path.write_text(json.dumps(dict(token="123-1", board=board)))
        process(tmp_path, policy, None)
        assert "|Error|" in (tmp_path / "reply.txt").read_text(encoding="utf8")
        path.write_text(json.dumps(dict(token="123-2", board=board)))
        process(tmp_path, policy, "123-1")
        assert (tmp_path / "reply.txt").read_text() == "123-2|CashOut|0|-|-|-"
    finally:
        policy.close()


class _SlowEngine:
    def __init__(self, profile):
        pass

    def new_session(self):
        return self

    def advise_snapshot(self, board, rejected, *, episode):
        if board.get("hang"):
            time.sleep(20)
        return episode, rejected


def test_timeout_discards_pipe_and_restarts():
    from dataclasses import replace

    from balatropilot.adapters.worker import ModelWorker

    worker = ModelWorker(replace(get_profile("u33550"), inference_timeout=1), _SlowEngine)
    try:
        with pytest.raises(TimeoutError):
            worker.advise_snapshot({"hang": True}, episode="old")
        assert worker.process is None and worker.pipe is None
        assert worker.advise_snapshot({}, ["skip"], episode="new") == ("new", ["skip"])
    finally:
        worker.close()


class _CountingEngine:
    def __init__(self, profile):
        self.created = 0

    def new_session(self):
        self.created += 1
        return _Counter(self.created)


class _Counter:
    def __init__(self, number):
        self.number, self.steps = number, 0

    def advise_snapshot(self, board, rejected, *, episode):
        self.steps += 1
        return self.number, self.steps


def test_discard_only_resets_its_own_session():
    from balatropilot.adapters.worker import ModelWorker

    worker = ModelWorker(get_profile("u33550"), _CountingEngine)
    try:
        assert worker.advise_snapshot({}, session=b"a") == (1, 1)
        assert worker.advise_snapshot({}, session=b"b") == (2, 1)
        worker.discard_snapshot(b"a")
        assert worker.advise_snapshot({}, session=b"b") == (2, 2)
        assert worker.advise_snapshot({}, session=b"a") == (3, 1)
    finally:
        worker.close()


def test_max_poll_only_while_active(tmp_path, monkeypatch):
    from balatropilot import service

    class Policy:
        def advise_snapshot(self, *args, **kwargs):
            return "CashOut|0|-|-|-"

    path = tmp_path / "request.json"
    def send(i, speed):
        path.write_text(json.dumps(dict(token=f"42-{i}", board={}, max_speed=speed)))
        import os
        os.utime(path, (100 + i, 100 + i))

    delays = []
    clock = [0]
    def sleep(seconds):
        delays.append(seconds)
        if len(delays) == 1:
            clock[0] += 3
        elif len(delays) == 2:
            send(2, False)
        else:
            raise StopIteration

    send(1, True)
    monkeypatch.setattr(service.time, "monotonic", lambda: clock[0])
    monkeypatch.setattr(service.time, "sleep", sleep)
    with pytest.raises(StopIteration):
        service.poll_requests(tmp_path, Policy())
    assert delays == [0.004, 0.1, 0.02]

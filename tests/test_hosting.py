"""Exercise the model script menu without starting a real game or editing its save."""

from ipaddress import IPv4Interface
from pathlib import Path
import sys

import pytest

from balatropilot import hosting, lan
from balatropilot.__main__ import main
from scripts import setup_models


@pytest.fixture
def console(monkeypatch, tmp_path):
    calls = []
    monkeypatch.setattr(Path, "home", lambda: tmp_path)
    monkeypatch.setattr(hosting, "install", lambda save: calls.append("install"))
    monkeypatch.setattr(lan, "interfaces", lambda: {
        IPv4Interface("192.168.1.25/24"): "Wi-Fi",
        IPv4Interface("10.1.0.9/16"): "Ethernet",
    })

    def serve(folder, profile, *, endpoints, max_clients, on_ready):
        assert endpoints[0] == hosting.Endpoint()
        assert max_clients == (8 if "--max-clients" in sys.argv else 4)
        calls.append((profile.mode, endpoints[1] if len(endpoints) > 1 else None))
        if on_ready:
            on_ready()

    monkeypatch.setattr(hosting, "serve", serve)

    def run(*args, answers=(), tty=True):
        calls.clear()
        inputs = iter(answers)
        monkeypatch.setattr(sys.stdin, "isatty", lambda: tty)
        monkeypatch.setattr(sys.stdout, "isatty", lambda: tty)
        monkeypatch.setattr("builtins.input", lambda prompt: next(inputs))
        monkeypatch.setattr(sys, "argv", ["pilot", "--save", str(tmp_path), "start", *args])
        main()
        return calls

    return run


def test_menu_defaults_to_local_and_allows_exit(console, tmp_path):
    assert console("jimbomind-v2", answers=[""]) == ["install", ("JimboMind-v2", None)]
    assert console("jimbomind-v2", "local") == ["install", ("JimboMind-v2", None)]
    assert console("u33550", tty=False) == ["install", ("U33550", None)]
    assert console("u33550", answers=["invalid", "0"]) == []
    assert not (tmp_path / ".balatropilot").exists()


def test_lan_selection_reuses_key_without_logging(console, capsys, tmp_path):
    ((model, endpoint),) = console("u33550", answers=["2", "1"])
    secret = (tmp_path / ".balatropilot/lan.key").read_text()
    assert (model, endpoint.host, endpoint.port) == ("U33550", "192.168.1.25", 27842)
    assert endpoint.tls is None and str(endpoint.subnet) == "192.168.1.0/24"
    assert secret not in repr(endpoint)
    assert f"lan://192.168.1.25:27842 {secret}" in capsys.readouterr().out
    ((_, second),) = console("jimbomind-v2", "lan", "--bind", "10.1.0.9", "--port", "22001", tty=False)
    assert second.port == 22001 and second.access == secret.encode()
    assert secret not in capsys.readouterr().out
    assert not (tmp_path / ".balatropilot/public.key").exists()


@pytest.mark.parametrize("options", [
    ("local", "--bind", "0.0.0.0"), ("local", "--address", "example.com"),
    ("lan", "--bind", "0.0.0.0"), ("lan", "--bind", "192.168.1.2"),
    ("lan", "--cert", "server.pem"), ("lan", "--bind", "10.1.0.9", "--port", "0"),
    ("local", "--max-clients", "0"), ("lan", "--max-clients", "1"),
    ("lan", "--lan-bind", "10.1.0.9"), ("lan", "--max-clients", "65"),
    ("lan",), ("public",), ("public", "--address", "http://example.com"),
    ("public", "--address", "example.com", "--cert", "cert.pem"),
])
def test_no_implicit_network_or_fallback(console, options):
    with pytest.raises(ValueError):
        console("u33550", *options, tty=False)


def test_lan_only_updates_managed_install(console, tmp_path):
    mod = tmp_path / "Mods" / hosting.MOD
    mod.mkdir(parents=True)
    options = ("u33550", "lan", "--bind", "10.1.0.9", "--max-clients", "8")
    assert len(console(*options)) == 1
    (mod / hosting.MARK).touch()
    assert console(*options)[0] == "install"


def test_script_provisions_only_selected_model(monkeypatch):
    calls = []
    monkeypatch.setattr(setup_models, "deploy", lambda key, repair: calls.append(key))
    monkeypatch.setattr(setup_models.subprocess, "run", lambda cmd, **kwargs: calls.append(cmd[-3:]))
    monkeypatch.setattr(sys, "argv", ["setup_models.py", "2", "--no-mod"])
    setup_models.main()
    assert calls == ["u33550", ["check", "--model", "u33550"]]

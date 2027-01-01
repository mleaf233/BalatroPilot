import json
import os
import shutil
import subprocess
import sys

import pytest

from balatropilot import ROOT
from balatropilot.registry import get_profile, load_advisor, profiles
from balatropilot.service import process


@pytest.mark.parametrize("name, filename", [
    ("jimbomind-v2", "jimbomind-v2.pt"),
    ("u33550", "u33550/model_ema.pt"),
])
def test_model_location(monkeypatch, tmp_path, name, filename):
    (tmp_path / "profiles").mkdir()
    shutil.copyfile(ROOT / f"profiles/{name}.toml", tmp_path / f"profiles/{name}.toml")
    monkeypatch.setattr("balatropilot.registry.ROOT", tmp_path)
    monkeypatch.chdir(tmp_path.parent)
    runtime = tmp_path / "runtime"
    monkeypatch.setenv("JIMBOMIND_HOME", str(runtime))
    monkeypatch.setenv("BALATRONET_HOME", str(runtime))
    monkeypatch.delenv("JIMBOMIND_MODEL", raising=False)
    profile = get_profile(name)
    assert profile.home == runtime
    assert profile.weights == tmp_path / "models" / filename
    assert get_profile(name, weights="selected.pt").weights == tmp_path.parent / "selected.pt"


def test_local_and_environment_paths(monkeypatch, tmp_path):
    monkeypatch.delenv("JIMBOMIND_MODEL", raising=False)
    path = tmp_path / "jimbomind-v2.toml"
    path.write_bytes((ROOT / "profiles" / path.name).read_bytes())
    local = path.with_suffix(".local.toml")
    local.write_text('[runtime]\nweights = "models/local.pt"')
    assert profiles(tmp_path)["jimbomind-v2"].weights == ROOT / "models/local.pt"
    external = tmp_path / "external.pt"
    local.write_text(f'[runtime]\nweights = "{external.as_posix()}"')
    assert profiles(tmp_path)["jimbomind-v2"].weights == external
    monkeypatch.setenv("JIMBOMIND_MODEL", str(tmp_path / "other.pt"))
    assert profiles(tmp_path)["jimbomind-v2"].weights == tmp_path / "other.pt"
    assert get_profile("JimboMind-v2", weights=external).weights == external


def test_missing_default_never_uses_runtime_weights(monkeypatch, tmp_path):
    monkeypatch.delenv("JIMBOMIND_MODEL", raising=False)
    monkeypatch.setattr("balatropilot.registry.ROOT", tmp_path)
    (tmp_path / "profiles").mkdir()
    name = "jimbomind-v2.toml"
    (tmp_path / "profiles" / name).write_bytes((ROOT / "profiles" / name).read_bytes())
    runtime = tmp_path / "runtime"
    monkeypatch.setenv("JIMBOMIND_HOME", str(runtime))
    (runtime / "models").mkdir(parents=True)
    (runtime / "models/jimbomind-v2.pt").touch()
    with pytest.raises(FileNotFoundError) as error:
        load_advisor(get_profile())
    assert str(tmp_path / "models/jimbomind-v2.pt") in str(error.value)


def test_u33550_alias_and_local_settings(tmp_path, monkeypatch):
    monkeypatch.setattr("balatropilot.registry.ROOT", tmp_path)
    folder = tmp_path / "profiles"
    folder.mkdir()
    shutil.copyfile(ROOT / "profiles/u33550.toml", folder / "u33550.toml")
    (folder / "v4.local.toml").write_text('[runtime]\nthreads = 2\nweights = "old.pt"')
    assert list(profiles()) == ["u33550"]
    assert get_profile("V4") == get_profile("U33550")
    assert get_profile("v4").weights == tmp_path / "old.pt"
    (folder / "u33550.local.toml").write_text('[runtime]\nweights = "new.pt"')
    profile = get_profile("v4")
    assert profile.name == profile.mode == "U33550"
    assert profile.weights == tmp_path / "new.pt" and profile.threads == 2


def test_u33550_requires_matching_metadata(tmp_path):
    weights = tmp_path / "custom.pt"
    weights.touch()
    profile = get_profile("u33550", weights=weights)
    with pytest.raises(FileNotFoundError) as error:
        load_advisor(profile)
    assert str(tmp_path / "model_config.json") in str(error.value)


def test_serve_weights_take_precedence(tmp_path, monkeypatch):
    from balatropilot import __main__ as cli

    monkeypatch.chdir(tmp_path)
    monkeypatch.setenv("JIMBOMIND_MODEL", str(tmp_path / "env.pt"))
    monkeypatch.setattr(sys, "argv", ["Pilot", "serve", "--weights", "service.pt"])
    loaded = []
    monkeypatch.setattr(cli, "serve", lambda folder, profile, **kwargs: loaded.append(profile.weights))
    cli.main()
    assert loaded == [tmp_path / "service.pt"]


def test_install_without_model_or_site_packages(tmp_path):
    env = dict(os.environ, PYTHONPATH=str(ROOT / "src"), JIMBOMIND_HOME=str(tmp_path / "absent"))
    subprocess.run([sys.executable, "-S", "-m", "balatropilot", "--save", str(tmp_path), "install"],
                   check=True, env=env, cwd=tmp_path)
    assert (tmp_path / "Mods/BalatroPilot/recorder.lua").is_file()


def test_partial_stale_and_rejected(tmp_path):
    class Adapter:
        def advise_snapshot(self, board, rejected, *, episode=None):
            assert rejected == ["SkipBlind"] and board == {"phase": "blind_select"}
            return "SelectBlind|0|-|-|-"

    path = tmp_path / "request.json"
    path.write_text("{")
    assert process(tmp_path, Adapter(), None) is None
    path.write_text(json.dumps(dict(token="123-1", board={"phase": "blind_select"},
                                    rejected=["SkipBlind"])))
    assert process(tmp_path, Adapter(), None) == "123-1"
    assert (tmp_path / "reply.txt").read_text() == "123-1|SelectBlind|0|-|-|-"
    (tmp_path / "reply.txt").unlink()
    assert process(tmp_path, Adapter(), "123-1") == "123-1"
    assert not (tmp_path / "reply.txt").exists()

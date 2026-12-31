import json
from pathlib import Path
import tomllib

import pytest

from balatropilot import MOD, VERSION, ROOT
from balatropilot.installer import LEGACY, install, rollback


def legacy(save):
    old = save / "Mods" / LEGACY
    old.mkdir(parents=True)
    (old / ".balatronet").touch()
    (old / "custom.zip").write_bytes(b"original")
    data = save / LEGACY
    (data / "routes").mkdir(parents=True)
    (data / "routes" / "12345678.tsv").write_bytes(b"replay")
    for name in ("continuous.txt", "manual-wins.txt", "jm_mouse.txt", "history.tsv",
                 "alive.txt", "mode.txt", "request.json", "reply.txt"):
        (data / name).write_bytes(b"1")
    return old


def test_migration_is_repeatable(tmp_path):
    old = legacy(tmp_path)
    dest = tmp_path / MOD
    dest.mkdir()
    (dest / "continuous.txt").write_bytes(b"0")
    install(tmp_path)
    assert not old.exists()
    assert (dest / "routes/12345678.tsv").read_bytes() == b"replay"
    assert (tmp_path / LEGACY / "routes/12345678.tsv").read_bytes() == b"replay"
    assert (dest / "continuous.txt").read_bytes() == b"0"
    for name in ("manual-wins.txt", "jm_mouse.txt", "history.tsv"):
        assert (dest / name).read_bytes() == b"1"
    for name in ("alive.txt", "mode.txt", "request.json", "reply.txt"):
        assert not (dest / name).exists()
    (dest / "routes/12345678.tsv").unlink()
    install(tmp_path)
    assert not (dest / "routes/12345678.tsv").exists()
    assert len(list((dest / "backups").iterdir())) == 1
    rollback(tmp_path)
    assert (old / "custom.zip").read_bytes() == b"original"
    assert not (tmp_path / "Mods" / MOD).exists()
    assert (dest / "history.tsv").is_file()


@pytest.mark.parametrize("name", [LEGACY, MOD])
def test_preserves_unmanaged_mod(tmp_path, name):
    folder = tmp_path / "Mods" / name
    folder.mkdir(parents=True)
    (folder / "custom.lua").write_bytes(b"original")
    with pytest.raises(FileExistsError):
        install(tmp_path)
    assert (folder / "custom.lua").read_bytes() == b"original"


def test_failed_switch_restores_old(tmp_path, monkeypatch):
    old = legacy(tmp_path)
    rename = Path.rename

    def fail(self, target):
        if target == tmp_path / "Mods" / MOD:
            raise PermissionError("in use")
        return rename(self, target)

    monkeypatch.setattr(Path, "rename", fail)
    with pytest.raises(PermissionError):
        install(tmp_path)
    assert (old / "custom.zip").read_bytes() == b"original"


def test_mod_manifest():
    folder = ROOT / "mod" / MOD
    smods = json.loads((folder / "smods.json").read_bytes())
    assert smods["id"] == MOD and smods["version"] == VERSION
    assert (folder / smods["main_file"]).is_file()
    patches = tomllib.loads((folder / "lovely.toml").read_text(encoding="utf8"))["patches"]
    modules = {p["module"]["name"]: p["module"]["source"] for p in patches if "module" in p}
    for key, name in modules.items():
        assert key == "balatropilot." + Path(name).stem
        assert (folder / name).is_file()
    assert set(modules.values()) == {p.name for p in folder.glob("*.lua")} - {"advisor.lua", "smods.lua"}

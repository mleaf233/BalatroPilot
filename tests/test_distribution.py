import json
import shutil
import tomllib
from hashlib import sha256
from io import BytesIO
from zipfile import ZipFile

import pytest

from balatropilot import MOD, ROOT, VERSION
from balatropilot.installer import MARK, install
from scripts import package_mod, package_player, release, setup_models


def test_packages_match_installed_mod(tmp_path):
    # Build both archives without running dotnet or writing into the real dist directory.
    source = ROOT / "mod" / MOD
    checkout = tmp_path / "checkout"
    shutil.copytree(source, checkout / "mod" / MOD)
    (checkout / "mod" / MOD / "connection.txt").write_text("local settings")
    standalone = package_mod.package(checkout)
    player = tmp_path / "player.zip"
    exe = tmp_path / "launcher.exe"
    exe.touch()
    package_player.write_archive(player, exe, ROOT)
    install(tmp_path)
    dest = tmp_path / "Mods" / MOD
    expected = {p.name: p.read_bytes() for p in dest.iterdir()}
    assert expected[MARK] == VERSION.encode()
    assert "history.lua" in expected and "connection.txt" not in expected

    with ZipFile(standalone) as archive:
        assert {n: archive.read(n) for n in archive.namelist()} == {
            f"{MOD}/{name}": data for name, data in expected.items()
        }
    with ZipFile(player) as archive:
        prefix = f"{MOD}/resources/"
        resources = {n.removeprefix(prefix) for n in archive.namelist() if n.startswith(prefix)}
        assert "scripts/check_dev.py" not in resources
        assert not any(name.endswith(".local.toml") for name in resources)
        assert {"src/balatropilot/sessions.py", "src/balatropilot/inference.py"} <= resources
        mod = f"mod/{MOD}/"
        assert {
            n.removeprefix(mod): archive.read(prefix + n) for n in resources if n.startswith(mod)
        } == {name: data for name, data in expected.items() if name != MARK}


def test_stamp_release(tmp_path):
    for name in release.FIELDS:
        path = tmp_path / name
        path.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(ROOT / name, path)
    release.stamp(tmp_path, "v2.10.3")
    project = tomllib.loads((tmp_path / "pyproject.toml").read_text("utf8"))
    lock = tomllib.loads((tmp_path / "uv.lock").read_text("utf8"))
    mod = json.loads((tmp_path / "mod/BalatroPilot/smods.json").read_bytes())
    assert project["project"]["version"] == mod["version"] == "2.10.3"
    assert next(p for p in lock["package"] if p["name"] == "balatropilot")["version"] == "2.10.3"
    assert "<Version>2.10.3</Version>" in (tmp_path / "launcher/BalatroPilot.csproj").read_text()
    assert 'VERSION = "2.10.3"' in (tmp_path / "src/balatropilot/__init__.py").read_text()


@pytest.mark.parametrize("tag", ["runtime-v1", "v01.2.3", "v0.1.0-beta", "v1.2", "v1.2.65535"])
def test_invalid_release(tmp_path, tag):
    with pytest.raises(ValueError):
        release.stamp(tmp_path, tag)


@pytest.mark.parametrize("preview", [False, True])
def test_release_assets(tmp_path, preview):
    dist = tmp_path / "dist"
    dist.mkdir()
    (tmp_path / "pyproject.toml").write_text('[project]\nversion = "1.2.3"')
    (dist / "private.zip").touch()
    names = ["BalatroPilot-Windows-x64.zip", "BalatroPilot-Mod-1.2.3.zip"]
    for name in names:
        (dist / name).write_bytes(name.encode())
    release.stage(tmp_path, preview=preview)
    if preview:
        names[1] = "BalatroPilot-Mod-preview.zip"
    output = dist / "release"
    assert sorted(p.name for p in output.iterdir()) == sorted([*names, "SHA256SUMS.txt"])
    assert (output / "SHA256SUMS.txt").read_bytes() == b"".join(
        f"{sha256((output / name).read_bytes()).hexdigest()}  {name}\n".encode() for name in names
    )


def test_bad_mirror_falls_back_and_reports_bytes(tmp_path, monkeypatch, capsys):
    monkeypatch.setenv("BP_MIRROR", "cn")
    monkeypatch.setenv("BP_LAUNCHER", "1")
    requests = []
    url = setup_models.JM + "model.pt"
    target = tmp_path / "model.pt"
    digest = sha256(b"model").hexdigest()

    def open_url(source, **kwargs):
        requests.append(source)
        data = b"model" if source == url else b"invalid"
        response = BytesIO(data)
        response.url = source
        response.headers = {"Content-Length": str(len(data))}
        return response

    monkeypatch.setattr(setup_models, "urlopen", open_url)
    setup_models.fetch(target, url, digest)
    setup_models.fetch(target, url, digest)
    assert len(requests) == 2 and requests[0].endswith(url) and requests[1] == url
    assert target.read_bytes() == b"model"
    output = capsys.readouterr().out
    assert "BP_FALLBACK" in output and "BP_BYTES 5 5 model.pt" in output
    target.write_bytes(b"custom")
    with pytest.raises(ValueError):
        setup_models.fetch(target, url, digest)
    assert target.read_bytes() == b"custom"
    assert len(requests) == 2

"""Install or roll back a managed Lovely mod. Never overwrite other mod folders."""

import json
import shutil
import tempfile
import uuid
from pathlib import Path

from . import MOD, ROOT, VERSION

LEGACY = "BalatroNetAdvisor"
MARK = ".balatropilot"
DATA = ("history.tsv", "continuous.txt", "manual-wins.txt", "jm_mouse.txt")


def mod_files(source: Path) -> list[Path]:
    """Select the same Mod payload for local installs and both release archives."""
    return sorted(
        path
        for path in source.iterdir()
        if path.is_file() and (path.suffix in (".lua", ".toml") or path.name == "smods.json")
    )


def _managed(path, marker):
    if path.is_symlink() or path.is_junction() or (path.exists() and not (path / marker).is_file()):
        raise FileExistsError(f"该目录不由安装器管理，请检查 {path}")


def migrate(save: Path):
    """Only copy persistent records, never a stale live request, response or heartbeat."""
    old, new = save / LEGACY, save / MOD
    _check_data_dirs(old, new)
    flag = new / ".migrated-v1"
    if flag.exists() or not old.is_dir():
        return 0
    sources = [old / name for name in DATA] + sorted((old / "routes").glob("*.tsv"))
    copied = 0
    for source in sources:
        if source.is_symlink() or not source.is_file():
            continue
        target = new / source.relative_to(old)
        if target.exists():
            continue
        target.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(dir=target.parent) as temp:
            stage = Path(temp) / target.name
            shutil.copy2(source, stage)
            if not target.exists():
                stage.rename(target)
                copied += 1
    new.mkdir(exist_ok=True)
    flag.touch()
    return copied


def _check_data_dirs(*paths):
    for path in paths:
        for folder in (path, path / "routes", path / "backups"):
            if folder.is_symlink() or folder.is_junction():
                raise ValueError(f"迁移目标不能是目录链接 {folder}")


def _archive(save, path):
    parent = save / MOD / "backups"
    parent.mkdir(parents=True, exist_ok=True)
    target = parent / f"{path.name}-{uuid.uuid4().hex[:12]}"
    path.rename(target)
    return target


def install(save: Path):
    mods = save / "Mods"
    old, dest = mods / LEGACY, mods / MOD
    _check_data_dirs(save / MOD)
    _managed(old, ".balatronet")
    _managed(dest, MARK)
    source = ROOT / "mod" / MOD
    files = mod_files(source)
    if json.loads((source / "smods.json").read_bytes())["id"] != MOD:
        raise ValueError("Mod 标识不一致")
    mods.mkdir(parents=True, exist_ok=True)
    copied = migrate(save)
    if (
        not old.exists()
        and dest.exists()
        and all(
            (dest / p.name).is_file() and (dest / p.name).read_bytes() == p.read_bytes()
            for p in files
        )
    ):
        print(f"已安装 {MOD} {VERSION}，迁移 {copied} 个文件")
        return
    moved = []
    # Stage outside Mods so Lovely never sees a partial or second installation.
    with tempfile.TemporaryDirectory(dir=save) as temp:
        stage = Path(temp) / MOD
        stage.mkdir()
        for path in files:
            shutil.copyfile(path, stage / path.name)
        (stage / MARK).write_text(VERSION, encoding="utf-8")
        try:
            for existing in (old, dest):
                if existing.exists():
                    moved.append((existing, _archive(save, existing)))
            stage.rename(dest)
        except BaseException:
            for original, backup in reversed(moved):
                backup.rename(original)
            raise
    for original, backup in moved:
        print(f"已保留 {original.name} 备份 {backup}")
    print(f"已安装 {dest}，迁移 {copied} 个文件。更新后请完整重启游戏。")


def rollback(save: Path):
    """Restore the most recent managed legacy installation without touching save data."""
    mods = save / "Mods"
    dest, old = mods / MOD, mods / LEGACY
    _managed(dest, MARK)
    _check_data_dirs(save / MOD)
    if old.exists() or not dest.exists():
        raise ValueError("请检查当前安装，无法安全回退")
    backups = (save / MOD / "backups").glob(f"{LEGACY}-*")
    previous = max(
        (p for p in backups if (p / ".balatronet").is_file()),
        key=lambda p: p.stat().st_ctime_ns,
        default=None,
    )
    if previous is None:
        raise FileNotFoundError("没有找到旧版安装备份")
    _managed(previous, ".balatronet")
    current = _archive(save, dest)
    try:
        previous.rename(old)
    except BaseException:
        current.rename(dest)
        raise
    print(f"已恢复 {old}，保留新版备份 {current}。请重启游戏。")

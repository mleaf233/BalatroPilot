"""Resolve local profiles without importing PyTorch or any upstream project."""

import os
import tomllib
from dataclasses import dataclass, replace
from pathlib import Path

from . import ROOT

DEFAULT = "jimbomind-v2"
ALIASES = {"v4": "u33550"}


@dataclass(frozen=True)
class Profile:
    mode: str
    name: str
    adapter: str
    home: Path
    weights: Path
    threads: int
    startup_timeout: int
    inference_timeout: int

    @property
    def model_files(self):
        if self.adapter == "balatronet":
            from .adapters.balatronet import model_files

            return model_files(self)
        return (self.weights,)

    @property
    def native(self):
        return self.home / "native/target/release"


def profiles(directory=None):
    directory = directory or ROOT / "profiles"
    result = {}
    for path in sorted(directory.glob("*.toml")):
        if path.name.endswith(".local.toml"):
            continue
        data = tomllib.loads(path.read_text("utf-8-sig"))
        info, runtime = data["model"], data["runtime"]
        key = info["id"].lower()
        # Merge old local settings first, allowing the new file to override them per key.
        names = [old for old, target in ALIASES.items() if target == key]
        for name in [*names, path.stem]:
            local = path.with_name(f"{name}.local.toml")
            if local.exists():
                runtime.update(tomllib.loads(local.read_text("utf-8-sig"))["runtime"])
        if key in result:
            raise ValueError(f"模型编号重复 {key}")
        if info["adapter"] not in ("jimbomind", "balatronet"):
            raise ValueError(f"{path.name} 缺少对应的引擎或游戏端支持")
        if info["adapter"] == "jimbomind" and info["id"] != "JimboMind-v2":
            raise ValueError("当前游戏端仅接受 JimboMind-v2 的牌序和重试协议")
        prefix = info["adapter"].upper()
        installed = ROOT / "runtime" / "installed" / key
        default_home = runtime["home"]
        if (installed / ".ready").is_file() and default_home in ("../JimboMind", "../balatronet"):
            default_home = str(installed)
        home = (ROOT / os.getenv(f"{prefix}_HOME", default_home)).resolve()
        weights = runtime["weights"]
        if info["adapter"] == "jimbomind":
            weights = os.getenv("JIMBOMIND_MODEL", weights)
        # Runtime repositories supply code only. Profile paths belong to this checkout.
        weights = (ROOT / weights).resolve()
        limits = [runtime.get("threads", 1), runtime.get("startup_timeout", 30),
                  runtime.get("inference_timeout", 38)]
        if any(type(n) is not int or n < 1 for n in limits):
            raise ValueError(f"{path.name} 的线程数和超时必须是正整数")
        result[key] = Profile(info["id"], info["name"], info["adapter"], home, weights, *limits)
    return result


def get_profile(name=DEFAULT, *, weights=None):
    available = profiles()
    key = ALIASES.get(name.lower(), name.lower())
    if key not in available:
        raise ValueError(f"未知模型 {name}。可用模型 {', '.join(available)}")
    profile = available[key]
    if weights is not None:
        # Resolve explicit command-line paths before spawning inference workers.
        profile = replace(profile, weights=Path(weights).resolve())
    return profile


def load_advisor(profile):
    if profile.adapter == "jimbomind":
        from .adapters.jimbomind.runtime import JimboMind

        return JimboMind(profile)
    if profile.adapter == "balatronet":
        from .adapters.balatronet import BalatroNet

        return BalatroNet(profile)
    raise ValueError(f"未注册的适配器 {profile.adapter}")

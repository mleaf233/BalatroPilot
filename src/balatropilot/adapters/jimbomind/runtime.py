"""Isolate the JimboMind engine from the file service and the game."""

import os
import shutil
import subprocess
import sys

from ...registry import Profile
from ..worker import ModelWorker


def prepare(profile: Profile):
    if not profile.weights.is_file():
        raise FileNotFoundError(f"找不到权重 {profile.weights}，请检查模型目录、--weights 或 JIMBOMIND_MODEL")
    if not (profile.home / "src/jimbomind/own/net.py").is_file():
        raise FileNotFoundError(f"找不到 JimboMind 运行时 {profile.home}，请检查 JIMBOMIND_HOME")
    target = profile.native / "jimbomind_native.pyd"
    if not target.exists():
        env = dict(os.environ, PYO3_PYTHON=sys.executable)
        subprocess.run(["cargo", "build", "--release", "--locked"], cwd=profile.home / "native",
                       check=True, env=env)
        shutil.copyfile(target.with_suffix(".dll"), target)


class _Engine:
    def __init__(self, profile):
        sys.path[:0] = [str(profile.home / "src"), str(profile.native)]
        os.environ.setdefault("RAYON_NUM_THREADS", "2")
        from .decision import Advisor, Table

        if not all(hasattr(Table, m) for m in ("template", "live_view", "live_action")):
            raise RuntimeError("JimboMind 缺少实机接口，请按 runtime/README.md 构建")
        self.model = Advisor(profile.weights, profile.threads)

    def advise_snapshot(self, board, rejected, *, episode):
        return self.model.decide(board, rejected)


class JimboMind(ModelWorker):
    def __init__(self, profile):
        prepare(profile)
        super().__init__(profile, _Engine)

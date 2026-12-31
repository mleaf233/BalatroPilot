"""Isolate the JimboMind engine from the file service and the game."""

import logging
import multiprocessing
import os
import shutil
import subprocess
import sys
import traceback
from logging.handlers import RotatingFileHandler

from ...registry import Profile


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


def _run(pipe, profile):
    sys.path[:0] = [str(profile.home / "src"), str(profile.native)]
    os.environ.setdefault("RAYON_NUM_THREADS", "2")
    try:
        try:
            from .decision import Advisor, Table

            if not all(hasattr(Table, m) for m in ("template", "live_view", "live_action")):
                raise RuntimeError("JimboMind 缺少实机接口，请按 runtime/README.md 构建")
            model = Advisor(profile.weights, profile.threads)
        except Exception:
            pipe.send((False, traceback.format_exc()))
            return
        pipe.send((True, "ready"))
        while True:
            snapshot, rejected = pipe.recv()
            try:
                result = model.decide(snapshot, rejected)
            except ValueError as exc:
                pipe.send((False, str(exc)))
            except Exception:
                pipe.send((False, traceback.format_exc()))
            else:
                pipe.send((True, result))
    except EOFError:
        pass
    finally:
        pipe.close()


class JimboMind:
    def __init__(self, profile):
        prepare(profile)
        self.profile = profile
        self.process = self.pipe = self.log = None
        self.start()

    def start(self):
        ctx = multiprocessing.get_context("spawn")
        self.pipe, child = ctx.Pipe()
        self.process = ctx.Process(target=_run, args=(child, self.profile), daemon=True)
        try:
            self.process.start()
            child.close()
            if not self.pipe.poll(self.profile.startup_timeout):
                raise RuntimeError("JimboMind 模型启动超时")
            ok, message = self.pipe.recv()
            if not ok:
                raise RuntimeError(message)
        except BaseException:
            self.stop_worker()
            raise
        finally:
            child.close()

    def stop_worker(self):
        if self.process is None:
            return
        self.pipe.close()
        if self.process.pid is not None:
            if self.process.is_alive():
                self.process.terminate()
            self.process.join()
        self.process.close()
        self.process = self.pipe = None

    def close(self):
        self.stop_worker()
        if self.log:
            for handler in list(self.log.handlers):
                self.log.removeHandler(handler)
                handler.close()
            self.log = None

    def advise_snapshot(self, board, rejected=(), *, episode=None):
        if self.process is None:
            self.start()
        try:
            self.pipe.send((board, rejected))
            if not self.pipe.poll(self.profile.inference_timeout):
                raise TimeoutError(f"JimboMind 推理超过 {self.profile.inference_timeout} 秒")
            ok, result = self.pipe.recv()
        except (OSError, EOFError):
            self.stop_worker()
            raise
        if not ok:
            raise ValueError(result)
        return result

    def record(self, folder, request, reply, duration):
        try:
            if self.log is None:
                handler = RotatingFileHandler(
                    folder / "jm_service.log", maxBytes=2_000_000, backupCount=2, encoding="utf8"
                )
                handler.setFormatter(logging.Formatter("%(asctime)s %(message)s"))
                self.log = logging.Logger("jimbomind", logging.INFO)
                self.log.addHandler(handler)
            board = request.get("board")
            phase = board.get("phase") if isinstance(board, dict) else "-"
            self.log.info("%s %s %.3fs %s", request["token"], phase, duration, reply)
        except OSError as exc:
            print("写入 JimboMind 日志失败", exc)

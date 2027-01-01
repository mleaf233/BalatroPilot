"""One disposable process owns the weights and all session-local model contexts."""

import logging
import multiprocessing
import traceback
from logging.handlers import RotatingFileHandler


def _run(pipe, profile, load):
    try:
        try:
            model = load(profile)
        except Exception:
            pipe.send((False, traceback.format_exc()))
            return
        pipe.send((True, "ready"))
        sessions = {}
        while True:
            session, payload = pipe.recv()
            if payload is None:
                sessions.pop(session, None)
                continue
            board, rejected, episode = payload
            try:
                if session not in sessions:
                    sessions[session] = model.new_session()
                result = sessions[session].advise_snapshot(board, rejected, episode=episode)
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


class ModelWorker:
    def __init__(self, profile, load):
        self.load = load
        self.profile = profile
        self.process = self.pipe = self.log = None
        self.start()

    def start(self):
        ctx = multiprocessing.get_context("spawn")
        self.pipe, child = ctx.Pipe()
        self.process = ctx.Process(target=_run, args=(child, self.profile, self.load), daemon=True)
        try:
            self.process.start()
            child.close()
            if not self.pipe.poll(self.profile.startup_timeout):
                raise TimeoutError(f"{self.profile.name} 模型启动超时")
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

    def discard_snapshot(self, session=None):
        # Same pipe as decisions. FIFO guarantees cleanup precedes the next inference.
        if self.process is not None:
            try:
                self.pipe.send((session, None))
            except (OSError, EOFError):
                self.stop_worker()
                raise

    def advise_snapshot(self, board, rejected=(), *, episode=None, session=None):
        if self.process is None:
            try:
                self.start()
            except Exception as exc:
                raise RuntimeError(f"{self.profile.name} 模型重启失败") from exc
        try:
            self.pipe.send((session, (board, rejected, episode)))
            if not self.pipe.poll(self.profile.inference_timeout):
                raise TimeoutError(f"{self.profile.name} 推理超过 {self.profile.inference_timeout} 秒")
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
                prefix = "jm" if self.profile.adapter == "jimbomind" else "u33550"
                filename = f"{prefix}_service.log"
                handler = RotatingFileHandler(
                    folder / filename, maxBytes=2_000_000, backupCount=2, encoding="utf8"
                )
                handler.setFormatter(logging.Formatter("%(asctime)s %(message)s"))
                self.log = logging.Logger(self.profile.adapter, logging.INFO)
                self.log.addHandler(handler)
            board = request.get("board")
            phase = board.get("phase") if isinstance(board, dict) else "-"
            self.log.info("%s %s %.3fs %s", request["token"], phase, duration, reply)
        except OSError as exc:
            print(f"写入 {self.profile.name} 日志失败", exc)

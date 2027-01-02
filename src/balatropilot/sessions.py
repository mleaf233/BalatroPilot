"""Track advisor sessions and serialize requests to the shared model worker."""

import secrets
import threading
import time
from concurrent.futures import Future, ThreadPoolExecutor
from dataclasses import dataclass

from .inference import LIMIT, decide, decode

LEASE = 15
DECISION_TIMEOUT = 44  # Includes queueing. The game stops waiting at 45 seconds.


@dataclass
class Session:
    kind: str
    peer: str
    expires: float
    previous: bytes | None = None
    reply: bytes | None = None
    pending: bytes | None = None
    future: Future | None = None
    duration: float | None = None


class Advisor:
    """One FIFO for the model pipe. Each session can occupy at most one position."""

    def __init__(self, policy, mode, folder, *, max_clients=4, reserve_local=False):
        if not 1 <= max_clients <= 64 or (reserve_local and max_clients < 2):
            raise ValueError("连接上限为 1–64，同时开启本机和远程服务时至少需要 2 个名额")
        self.policy, self.mode, self.folder = policy, mode, folder
        self.limit = max_clients
        self.remote_limit = max_clients - int(reserve_local)
        self.sessions = {}
        self.lock = threading.Lock()
        self.pool = ThreadPoolExecutor(max_workers=1, thread_name_prefix="inference")
        self.closed = False

    def close(self):
        with self.lock:
            self.closed = True
            for key in list(self.sessions):
                self._drop(key)
        self.pool.shutdown(wait=True)

    def _drop(self, key):
        state = self.sessions.pop(key)
        if (state.previous or state.pending) and hasattr(self.policy, "discard_snapshot"):
            self.pool.submit(self._release, key)

    def _release(self, key):
        try:
            self.policy.discard_snapshot(key)
        except (OSError, EOFError):
            self._lost_worker()

    def _lost_worker(self):
        # Queued decisions check membership before using the (restarted) worker.
        with self.lock:
            self.sessions.clear()
        print("推理进程中断，重新连接后将加载模型。", flush=True)

    def _expire(self, now):
        for key, state in list(self.sessions.items()):
            if state.expires <= now:
                self._drop(key)

    def expire(self):
        with self.lock:
            self._expire(time.monotonic())

    def status(self):
        with self.lock:
            rows = []
            for state in self.sessions.values():
                label = "本机" if state.kind == "local" else state.peer
                timing = "等待牌局" if state.duration is None else f"{state.duration * 1000:.1f} ms"
                rows.append(f"{label}  {'分析中' if state.pending else timing}")
            return (f"已连接 {len(rows)}/{self.limit}", *rows)

    def _open(self, kind, peer, now):
        # Expiry and admission run under the session lock.
        self._expire(now)
        states = self.sessions.values()
        if len(states) >= self.limit:
            return 409, b"busy"
        if kind != "local" and sum(s.kind != "local" for s in states) >= self.remote_limit:
            return 409, b"busy"
        key = secrets.token_hex(16).encode()
        self.sessions[key] = Session(kind, peer, now + LEASE)
        return 200, b"BP1|" + self.mode.encode() + b"|" + key

    def exchange(self, frame, kind="local", peer=""):
        with self.lock:
            if self.closed:
                return 503, b"closed"
            now = time.monotonic()
            if frame == b"BP1":
                return self._open(kind, peer, now)

            key, _, payload = frame.partition(b" ")
            state = self.sessions.get(key)
            if not state or state.kind != kind:
                return 409, b"expired"
            if state.expires <= now:
                self._drop(key)
                return 409, b"expired"
            if payload == b"bye":
                self._drop(key)
                return 200, b"bye"
            if payload == b"ping":
                if not state.pending:
                    state.expires = now + LEASE
                return 200, b"pong"

        # Never hold the session table lock across JSON decoding, IPC or inference.
        ack, _, body = payload.partition(b" ")
        if len(body) > LIMIT:
            return 413, b"too large"
        request = decode(body)
        if not request or not isinstance(request.get("board"), dict):
            return 400, b"invalid"
        rejected = request.get("rejected", [])
        if not isinstance(rejected, list) or not all(isinstance(r, str) for r in rejected):
            return 400, b"invalid"
        return self._request(key, state, ack, request)

    def _request(self, key, state, ack, request):
        """Reuse the last reply or join an in-flight decision with the same token."""
        token = request["token"].encode()
        with self.lock:
            if self.sessions.get(key) is not state:
                return 409, b"expired"
            if state.pending:
                if token != state.pending:
                    return 409, b"pending"
            elif token == state.previous:
                state.expires = time.monotonic() + LEASE
                return 200, state.reply
            else:
                state.pending = token
                state.expires = time.monotonic() + DECISION_TIMEOUT
                state.future = self.pool.submit(self._infer, key, state, ack, request)
            future = state.future
            deadline = state.expires
        try:
            return future.result(timeout=max(0, deadline - time.monotonic()))
        except TimeoutError:
            with self.lock:
                if self.sessions.get(key) is state and state.future is future:
                    self._drop(key)
            return 503, b"timeout"

    def _infer(self, key, state, ack, request):
        with self.lock:
            if self.sessions.get(key) is not state:
                return 409, b"expired"
        folder = self.folder if state.kind == "local" else None
        try:
            if (
                state.previous
                and state.previous != ack
                and hasattr(self.policy, "discard_snapshot")
            ):
                self.policy.discard_snapshot(key)
            answer, duration = decide(self.policy, request, folder, session=key)
        except (OSError, EOFError, RuntimeError):
            self._lost_worker()
            return 503, b"worker lost"
        if folder is not None and hasattr(self.policy, "record"):
            self.policy.record(folder, request, answer, duration)
        with self.lock:
            if self.sessions.get(key) is not state:
                return 409, b"expired"
            state.reply = state.pending + b"|" + answer.encode()
            state.previous, state.pending, state.future = state.pending, None, None
            state.duration = duration
            state.expires = time.monotonic() + LEASE
            return 200, state.reply

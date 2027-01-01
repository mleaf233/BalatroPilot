"""Shared model lifecycle, decision handling and legacy file transport."""

import json
import os
import re
import sys
import tempfile
import threading
import time
import traceback
from pathlib import Path

from .registry import load_advisor


def publish(path: Path, text: str):
    with tempfile.NamedTemporaryFile("w", dir=path.parent, delete=False, encoding="utf-8") as f:
        f.write(text)
    tmp = Path(f.name)
    try:
        # LÖVE may be reading the previous file while Windows tries to replace it.
        for attempt in range(6):
            try:
                tmp.replace(path)
                break
            except PermissionError:
                if attempt == 5:
                    raise
                time.sleep(0.015)
    finally:
        tmp.unlink(missing_ok=True)


LIMIT = 2_000_000
TOKEN = re.compile(r"[0-9-]{3,80}")


def decode(data: bytes):
    try:
        request = json.loads(data)
    except (ValueError, RecursionError):
        return None
    token = request.get("token") if isinstance(request, dict) else None
    if isinstance(token, str) and TOKEN.fullmatch(token):
        return request


def process(folder: Path, policy, previous: str | None, *, on_request=None):
    # The game writes once per stable position. A partial write is retried next tick.
    path = folder / "request.json"
    if not path.is_file() or path.stat().st_size > LIMIT:
        return previous
    request = decode(path.read_bytes())
    if not request or request["token"] == previous:
        return previous
    token = request["token"]
    if on_request is not None:
        on_request(request)
    reply, duration = decide(policy, request, folder)
    try:
        latest = json.loads(path.read_bytes())
    except (ValueError, OSError):
        latest = None
    if not isinstance(latest, dict) or latest.get("token") != token:
        if hasattr(policy, "discard_snapshot"):
            policy.discard_snapshot()
        return previous
    publish(folder / "reply.txt", f"{token}|{reply}")
    if hasattr(policy, "record"):
        policy.record(folder, request, reply, duration)
    print(time.strftime("%H:%M:%S"), reply, flush=True)
    return token


def decide(policy, request, folder=None, *, session=None):
    """Remote calls omit the diagnostic folder to keep snapshots private."""
    token = request["token"]
    start = time.monotonic()
    try:
        options = {"session": session} if session is not None else {}
        reply = policy.advise_snapshot(
            request["board"], request.get("rejected", ()), episode=token.rsplit("-", 1)[0], **options
        )
    except Exception as exc:
        if session is not None and isinstance(exc, (OSError, EOFError, RuntimeError)):
            raise  # A dead worker lost all contexts. Force fresh handshakes.
        board = request.get("board")
        phase = str(board.get("phase")) if isinstance(board, dict) else None
        scene = {
            "blind_select": "选盲注",
            "selecting_hand": "手牌",
            "round_eval": "结算",
            "shop": "商店",
            "pack_opening": "开包",
        }.get(phase, "牌局")
        hint = f"{scene}分析失败，按 F9 重试"
        if isinstance(exc, (TimeoutError, EOFError, BrokenPipeError)):
            hint = "推理进程中断，重试将重新加载"
        elif str(exc) == "仅支持普通局前八底注":
            hint = str(exc)
        elif str(exc) in ("incomplete deck", "incomplete unseen cards", "hand/deck mismatch"):
            hint = "牌数尚未同步，稍后按 F9"
        if folder is not None:
            trace = traceback.format_exc()
            print(trace, flush=True)
            # Keep just the last failed public snapshot, even after normal play resumes.
            diagnostic = dict(
                time=time.strftime("%Y-%m-%d %H:%M:%S"),
                phase=phase,
                error=type(exc).__name__,
                traceback=trace,
                request=request,
            )
            try:
                publish(
                    folder / "last_error.json", json.dumps(diagnostic, ensure_ascii=False, indent=2)
                )
            except OSError as log_error:
                print(f"无法保存诊断：{log_error}", flush=True)
        reply = f"Error|0|-|{hint}|-"
    duration = time.monotonic() - start
    return reply, duration


def serve(folder: Path, profile, *, files=False, endpoints=(), max_clients=4, on_ready=None):
    folder.mkdir(parents=True, exist_ok=True)
    # The launcher also checks this lock before installing or changing models.
    with (folder / "service.lock").open("a+b") as lock:
        if os.name == "nt":
            import msvcrt

            lock.seek(0)
            try:
                msvcrt.locking(lock.fileno(), msvcrt.LK_NBLCK, 1)
            except OSError:
                raise SystemExit("已有顾问运行，请先关闭旧控制台再切换。") from None
        else:
            import fcntl

            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        if files:
            publish(folder / "alive.txt", "0")
        print(f"加载 {profile.name}  {profile.weights}", flush=True)
        policy = load_advisor(profile)

        def ready():
            print(f"{profile.name} 已就绪。", flush=True)
            if on_ready:
                on_ready()
            elif not endpoints or endpoints[0].kind == "local":
                print("默认仅建议，F9 单步，F10 开关托管。", flush=True)
            if os.environ.get("BP_LAUNCHER") == "1":
                print("BP_READY", flush=True)

        try:
            if files:
                publish(folder / "mode.txt", profile.mode)
                ready()
                poll(folder, policy)
            else:
                from .network import Endpoint, listeners

                with listeners(endpoints or [Endpoint()], policy, profile.mode, folder, max_clients) as servers:
                    for server in servers:
                        host, port = server.server_address
                        print(f"顾问监听 {host}:{port}", flush=True)
                    primary = servers[0]
                    if os.name == "nt" and sys.stdin.isatty() and sys.stdout.isatty():
                        primary.monitor = console_status(primary.advisor)
                    ready()
                    primary.serve_forever(poll_interval=.25)
        finally:
            if hasattr(policy, "close"):
                policy.close()
            if files:
                publish(folder / "alive.txt", "0")


def console_status(advisor):
    import msvcrt

    print(f"最多连接 {advisor.limit} 台设备，按 S 查看连接和最近推理耗时。")
    count = 0

    def update():
        nonlocal count
        requested = msvcrt.kbhit() and msvcrt.getwch().lower() == "s"
        status = advisor.status()
        if requested or len(status) != count:
            print(*status, sep="\n  ", flush=True)
            count = len(status)

    return update


def poll(folder: Path, policy):
    stop = threading.Event()
    def keep_alive():
        # Policy inference can take longer than the game's liveness
        # window. Publish from another thread so a slow decision doesn't look
        # like a dead advisor and cancel automatic play.
        while not stop.is_set():
            try:
                publish(folder / "alive.txt", str(int(time.time())))
            except OSError as exc:
                print(exc, flush=True)
            stop.wait(1)

    pulse = threading.Thread(target=keep_alive, name="advisor-heartbeat", daemon=True)
    pulse.start()
    try:
        poll_requests(folder, policy)
    finally:
        stop.set()
        pulse.join()


def poll_requests(folder: Path, policy):
    last = stamp = None
    active_until = 0
    interval = 0.02

    def select_interval(request):
        nonlocal interval
        interval = 0.004 if request.get("max_speed") is True else 0.02

    while True:
        try:
            path = folder / "request.json"
            if path.is_file():
                changed = path.stat().st_mtime_ns
                if changed != stamp:
                    token = process(folder, policy, last, on_request=select_interval)
                    if token != last:
                        active_until = time.monotonic() + 2
                        last, stamp = token, changed
        except OSError as exc:
            print(exc, flush=True)
            time.sleep(0.5)
        time.sleep(interval if time.monotonic() < active_until else 0.1)

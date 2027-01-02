"""Shared model lifecycle, decision handling and legacy file transport."""

import json
import os
import sys
import threading
import time
from pathlib import Path

from .inference import LIMIT, decide, decode, publish
from .registry import load_advisor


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

                with listeners(
                    endpoints or [Endpoint()], policy, profile.mode, folder, max_clients
                ) as servers:
                    for server in servers:
                        host, port = server.server_address
                        print(f"顾问监听 {host}:{port}", flush=True)
                    primary = servers[0]
                    if os.name == "nt" and sys.stdin.isatty() and sys.stdout.isatty():
                        primary.monitor = console_status(primary.advisor)
                    ready()
                    primary.serve_forever(poll_interval=0.25)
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

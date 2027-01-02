"""Request decoding, model calls and local diagnostics shared by both transports."""

import json
import re
import tempfile
import time
import traceback
from pathlib import Path

LIMIT = 2_000_000
TOKEN = re.compile(r"[0-9-]{3,80}")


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


def decode(data: bytes):
    try:
        request = json.loads(data)
    except (ValueError, RecursionError):
        return None
    token = request.get("token") if isinstance(request, dict) else None
    if isinstance(token, str) and TOKEN.fullmatch(token):
        return request


def decide(policy, request, folder=None, *, session=None):
    """Remote calls omit the diagnostic folder to keep snapshots private."""
    token = request["token"]
    start = time.monotonic()
    try:
        options = {"session": session} if session is not None else {}
        reply = policy.advise_snapshot(
            request["board"],
            request.get("rejected", ()),
            episode=token.rsplit("-", 1)[0],
            **options,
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

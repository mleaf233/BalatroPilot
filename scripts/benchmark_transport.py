"""Run the shipped LÖVE worker against a temporary TCP or paired LAN advisor."""

import argparse
from contextlib import closing, nullcontext
import json
import secrets
import shutil
import subprocess
import sys
import tempfile
import threading
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "src"))

from balatropilot import lan
from balatropilot.network import Endpoint, listeners
from balatropilot.registry import get_profile, load_advisor


class Echo:
    def advise_snapshot(self, board, rejected, *, episode, session):
        return "CashOut|0|-|-|-"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("snapshot", type=Path)
    parser.add_argument("--love", default="love", help="Use lovec.exe on Windows")
    parser.add_argument("--count", type=int, default=1000)
    parser.add_argument("--model", help="Include actual model inference (default: fixed reply)")
    parser.add_argument("--clients", type=int, default=1, help="Concurrent LÖVE clients (1–64)")
    parser.add_argument("--lan", metavar="IP", help="Use an encrypted listener on this LAN interface")
    args = parser.parse_args()
    if not 1 <= args.clients <= 64 or args.count <= 0:
        parser.error("Use 1–64 clients and a positive request count")
    data = json.loads(args.snapshot.read_bytes())
    board = json.dumps(data.get("board", data), ensure_ascii=False, separators=(",", ":"))
    profile = get_profile(args.model) if args.model else None
    with tempfile.TemporaryDirectory() as tmp:
        with closing(load_advisor(profile)) if profile else nullcontext(Echo()) as policy:
            folder = Path(tmp)
            shutil.copytree(ROOT / "tests/love", folder, dirs_exist_ok=True)
            for name in ("network.lua", "transport.lua", "lan.lua", "aead.lua"):
                shutil.copy(ROOT / "mod/BalatroPilot" / name, folder)
            (folder / "board.json").write_text(board, encoding="utf8")
            mode = profile.mode if profile else "echo"
            endpoints = [Endpoint(port=0)]
            if args.lan:
                interface = lan.choose_interface(args.lan)
                endpoint = Endpoint(args.lan, 0, access=secrets.token_urlsafe(32).encode(),
                                    subnet=interface.network)
                endpoints.append(endpoint)
            with listeners(endpoints, policy, mode, folder, max(2, args.clients)) as servers:
                server = servers[0]
                if args.lan:
                    code = f"lan://{endpoint.host}:{servers[1].server_address[1]} {endpoint.access.decode()}"
                    (folder / "pair.txt").write_text(code, encoding="ascii")
                thread = threading.Thread(target=server.serve_forever, daemon=True)
                thread.start()
                try:
                    subprocess.run([args.love, tmp, str(server.server_address[1]), str(args.count),
                                    str(args.clients)],
                                   check=True, timeout=60 + args.count * (45 if profile else .1))
                finally:
                    server.shutdown()
                    thread.join()


if __name__ == "__main__":
    main()

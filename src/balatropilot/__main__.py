"""CLI for a source checkout. Installation and model listing use only the standard library."""

import argparse
import json
import os
import subprocess
import sys
from pathlib import Path

from . import MOD, VERSION
from .installer import install, rollback
from .registry import DEFAULT, get_profile, load_advisor, profiles
from .service import serve


def main():
    parser = argparse.ArgumentParser(prog="BalatroPilot")
    parser.add_argument("--version", action="version", version=VERSION)
    parser.add_argument("--save", type=Path, default=Path(os.getenv("APPDATA", ".")) / "Balatro")
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("install", help="安装模组并迁移配置和回放")
    commands.add_parser("rollback", help="恢复旧版安装，保留两份数据")
    commands.add_parser("models", help="列出已配置的模型")
    check = commands.add_parser("check", help="加载模型，可选用快照进行离线推理")
    check.add_argument("--snapshot", type=Path)
    run = commands.add_parser("serve", help="启动顾问服务")
    run.add_argument("--files", action="store_true", help="兼容旧版文件通信")
    run.add_argument("--https", metavar="IP", help="启用 HTTPS，指定服务器监听 IP")
    run.add_argument("--port", type=int, help="本机默认 27841，HTTPS 默认 8443")
    run.add_argument("--cert", type=Path, help="HTTPS 证书链 PEM")
    run.add_argument("--key", type=Path, help="HTTPS 证书私钥 PEM")
    run.add_argument("--access-file", type=Path, help="独立访问密钥文件")
    generate = commands.add_parser("keygen", help="生成远程访问密钥，已有文件不会覆盖")
    generate.add_argument("path", type=Path)
    for cmd in (check, run):
        cmd.add_argument("--model", default=DEFAULT)
        cmd.add_argument("--weights", type=Path, help="本次使用的主权重文件，相对路径从当前目录解析")
    replay = commands.add_parser("import", help="从求解器 JSON 导入路线，需要 importer 依赖")
    replay.add_argument("path", type=Path)
    replay.add_argument("--back")
    replay.add_argument("--stake", type=int, choices=range(1, 9))
    args = parser.parse_args()
    save = args.save.absolute()
    if args.command == "install":
        install(save)
    elif args.command == "rollback":
        rollback(save)
    elif args.command == "keygen":
        import secrets

        fd = os.open(args.path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        with os.fdopen(fd, "w", encoding="ascii") as out:
            out.write(secrets.token_urlsafe(32))
        print("已生成访问密钥，请妥善保存。")
    elif args.command == "models":
        for key, p in profiles().items():
            missing = [str(path) for path in p.model_files if not path.is_file()]
            status = "缺少 " + "、".join(missing) if missing else "已找到"
            print(f"{key}  {p.name}  {p.weights}  {status}")
    elif args.command == "import":
        try:
            from .importer import import_route
        except ModuleNotFoundError as exc:
            raise RuntimeError("导入 JSON 需要 uv sync --locked --all-extras") from exc
        print(import_route(args.path, save / MOD, args.back, args.stake))
    elif args.command == "check":
        profile = get_profile(args.model, weights=args.weights)
        policy = load_advisor(profile)
        try:
            print(f"{profile.name} 加载成功  {profile.weights}")
            if args.snapshot:
                data = json.loads(args.snapshot.read_bytes())
                board = data.get("board", data)
                print(board["phase"], policy.advise_snapshot(board, data.get("rejected", ())))
        finally:
            policy.close()
    else:
        profile = get_profile(args.model, weights=args.weights)
        if args.https is not None or args.cert or args.key or args.access_file or args.port is not None:
            if args.files:
                parser.error("--files 不能与网络选项同时使用")
            from .network import Endpoint

            endpoint = Endpoint.configure(args.https, args.port, args.cert, args.key, args.access_file)
            serve(save / MOD, profile, endpoint=endpoint)
        elif args.files:
            serve(save / MOD, profile, files=True)
        else:
            serve(save / MOD, profile)


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        print("顾问已关闭。")
    except (OSError, RuntimeError, ValueError, EOFError, subprocess.CalledProcessError) as exc:
        print(f"BalatroPilot  {exc}", file=sys.stderr)
        sys.exit(1)

"""Console shortcuts shared by both model scripts, independent of the Windows launcher."""

from datetime import datetime, timezone
from ipaddress import ip_address
import os
from pathlib import Path
import re
import secrets
import sys

from . import MOD, lan
from .installer import MARK, install
from .network import Endpoint
from .service import serve


def generate_key(path):
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    with os.fdopen(fd, "w", encoding="ascii") as out:
        out.write(secrets.token_urlsafe(32))


def default_key(mode):
    folder = Path.home() / ".balatropilot"
    folder.mkdir(mode=0o700, exist_ok=True)
    path = folder / f"{mode}.key"
    if not path.exists():
        generate_key(path)
    return path


def choose_mode():
    if not sys.stdin.isatty():
        return "local"
    print("1. 仅本机玩  ·  安装或更新 Mod，其他设备无法连接")
    print("2. 局域网    ·  本机和同一网络的手机、电脑同时使用")
    print("3. 公网 HTTPS  ·  本机和外部设备同时使用，需要公网地址和证书")
    print("0. 退出")
    while True:
        choice = input("请选择 [回车默认 1] > ").strip() or "1"
        if choice in ("0", "1", "2", "3"):
            return (None, "local", "lan", "public")[int(choice)]


def required(value, option, prompt):
    if value:
        return value
    if sys.stdin.isatty():
        value = input(prompt + " > ").strip().strip('"')
        if value:
            return value
    raise ValueError(f"公网服务需要 {option}，请提供{prompt}")


def public_settings(args):
    address = required(args.address, "--address", "公网域名或 IP（不含协议和端口）")
    if len(address) > 253 or not all(
        re.fullmatch(r"[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?", label)
        for label in address.split(".")
    ):
        raise ValueError("公网地址只需填写域名或 IP，例如 ai.example.com")
    cert = Path(required(args.cert, "--cert", "证书链 PEM 路径")).expanduser()
    key = Path(required(args.key, "--key", "证书私钥 PEM 路径")).expanduser()
    # Prevent a typo in the advertised host from sending a code to the wrong server.
    try:
        from cryptography import x509
    except ImportError as exc:
        raise RuntimeError("缺少证书检查依赖，请运行 Setup.cmd host 或 uv sync --extra jimbomind") from exc

    leaf = x509.load_pem_x509_certificate(cert.read_bytes())
    if not leaf.not_valid_before_utc <= datetime.now(timezone.utc) <= leaf.not_valid_after_utc:
        raise ValueError("证书不在有效期内")
    try:
        names = leaf.extensions.get_extension_for_class(x509.SubjectAlternativeName).value
    except x509.ExtensionNotFound:
        raise ValueError("证书缺少域名或 IP 信息") from None
    try:
        ip = ip_address(address)
    except ValueError:
        host = address.lower()
        allowed = {host}
        if host.count(".") >= 2:
            allowed.add("*." + host.split(".", 1)[1])
        matches = any(n.lower() in allowed for n in names.get_values_for_type(x509.DNSName))
    else:
        matches = ip in names.get_values_for_type(x509.IPAddress)
    if not matches:
        raise ValueError("公网地址与证书不匹配，请核对域名或 IP")
    return address, cert, key


def start(args, save, profile):
    mode = args.mode or choose_mode()
    if not mode:
        return
    if mode != "public" and any((args.address, args.cert, args.key, args.lan_bind)):
        raise ValueError("只有 public 模式支持公网地址、证书和 --lan-bind")
    if not (1 if mode == "local" else 2) <= args.max_clients <= 64:
        raise ValueError("本机连接上限为 1–64，远程模式为 2–64，包含一个本机预留名额")

    endpoints = [Endpoint()]
    codes = []

    def add_lan(bind, port=None, access_file=None):
        interface = lan.choose_interface(bind, interactive=sys.stdin.isatty())
        path = access_file or default_key("lan")
        endpoint = Endpoint.local_network(interface, port, path)
        endpoints.append(endpoint)
        codes.append((f"lan://{endpoint.host}:{endpoint.port}", endpoint, path))
        print(f"局域网入口仅允许同一子网 {endpoint.subnet} 访问。请勿映射此端口。")

    if mode == "local":
        if args.bind or args.access_file or args.port is not None:
            raise ValueError("本机模式仅使用 127.0.0.1:27841")
    elif mode == "lan":
        add_lan(args.bind, args.port, args.access_file)
    elif mode == "public":
        print("公网 HTTPS 模式。请自行配置防火墙和外网访问，勿分享证书私钥。")
        address, cert, key = public_settings(args)
        path = args.access_file or default_key(mode)
        endpoint = Endpoint.configure(args.bind or "0.0.0.0", args.port, cert, key, path)
        endpoints.append(endpoint)
        codes.append((f"https://{address}:{endpoint.port}", endpoint, path))
        if args.lan_bind:
            add_lan(args.lan_bind)
            if endpoints[-1].access == endpoint.access:
                raise ValueError("局域网与公网请使用不同的访问密钥")
    else:
        raise ValueError("未知服务范围")

    # Never create a game installation on a dedicated host or replace a manual install.
    if mode == "local" or (save / "Mods" / MOD / MARK).is_file():
        install(save)

    def show_code():
        print("在本机游戏选择「本机 AI」，无需连接码。")
        for url, endpoint, path in codes:
            print(f"服务地址 {url}  ·  访问密钥文件 {path}")
            if sys.stdout.isatty():
                print("在其他设备的「AI 连接」中粘贴下面整行。请勿截图分享。")
                print(f"{url} {endpoint.access.decode('ascii')}")
        print("保持窗口打开，按 Ctrl+C 停止服务。", flush=True)

    serve(save / MOD, profile, endpoints=endpoints, max_clients=args.max_clients, on_ready=show_code)

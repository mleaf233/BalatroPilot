"""Authenticated, length-prefixed LAN records for the LÖVE socket worker."""

from ipaddress import IPv4Address, IPv4Network, IPv4Interface
import secrets

PRIVATE = tuple(map(IPv4Network, ("10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16")))
MAGIC = b"BPL1"
PORT = 27842


def private(address):
    return any(IPv4Address(address) in block for block in PRIVATE)


def interfaces():
    try:
        import ifaddr
        from cryptography.hazmat.primitives.ciphers.aead import ChaCha20Poly1305  # noqa: F401
    except ImportError as exc:
        raise RuntimeError("缺少局域网依赖，请运行 Setup.cmd host 或 uv sync --extra jimbomind") from exc
    return {
        IPv4Interface((ip.ip, ip.network_prefix)): adapter.nice_name
        for adapter in ifaddr.get_adapters()
        for ip in adapter.ips if ip.is_IPv4 and private(ip.ip)
    }


def choose_interface(host=None, *, interactive=False):
    options = interfaces()
    if not options:
        raise ValueError("没有可用的内网 IPv4 地址，请连接 Wi-Fi 或网线")
    if host:
        for interface in options:
            if str(interface.ip) == host:
                return interface
        raise ValueError("请指定本机网卡的内网 IPv4 地址")
    if len(options) == 1:
        return next(iter(options))
    print("请选择与手机处于同一网络的网卡")
    for index, (interface, name) in enumerate(options.items(), 1):
        print(f"  {index}. {interface.ip}  {name}")
    if interactive:
        choice = input("网卡编号 > ").strip()
        if choice.isdecimal() and 1 <= int(choice) <= len(options):
            return list(options)[int(choice) - 1]
    raise ValueError("请选择网卡编号，或使用 --bind 指定内网 IP")


def read_exact(stream, count):
    data = stream.read(count)
    if len(data) != count:
        raise ConnectionError("incomplete record")
    return data


class Records:
    """A new key pair on every TCP connection, one ordered counter per direction."""

    def __init__(self, sock, stream, access):
        from cryptography.hazmat.primitives import hashes
        from cryptography.hazmat.primitives.ciphers.aead import ChaCha20Poly1305
        from cryptography.hazmat.primitives.kdf.hkdf import HKDF

        self.sock, self.stream = sock, stream
        server = secrets.token_bytes(32)
        sock.sendall(MAGIC + server)
        client = read_exact(stream, 32)
        keys = HKDF(algorithm=hashes.SHA256(), length=64, salt=server + client,
                    info=MAGIC).derive(access)
        self.rx = ChaCha20Poly1305(keys[:32])
        self.tx = ChaCha20Poly1305(keys[32:])
        self.received = self.sent = 0

    def read(self, limit):
        from cryptography.exceptions import InvalidTag

        header = read_exact(self.stream, 4)
        size = int.from_bytes(header, "big")
        if not 16 <= size <= limit + 16:
            raise ConnectionError("invalid record length")
        try:
            data = self.rx.decrypt(self.received.to_bytes(12), read_exact(self.stream, size), header)
        except InvalidTag:
            raise ConnectionError("invalid record") from None
        self.received += 1
        return data

    def write(self, data):
        header = (len(data) + 16).to_bytes(4)
        sealed = self.tx.encrypt(self.sent.to_bytes(12), data, header)
        self.sent += 1
        self.sock.sendall(header + sealed)

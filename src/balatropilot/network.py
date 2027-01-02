"""Serve independent sessions over loopback TCP, paired LAN and authenticated HTTPS."""

import errno
import ipaddress
import re
import secrets
import socket
import socketserver
import ssl
import threading
import time
from contextlib import ExitStack, contextmanager
from dataclasses import dataclass, field

from . import lan
from .inference import LIMIT
from .sessions import LEASE, Advisor

try:
    import h11
except ImportError:
    # Local TCP also works in player environments installed before HTTPS support.
    h11 = None

FRAME_LIMIT = LIMIT + 128


def _check_port(port):
    if port is not None and not 1 <= port <= 65535:
        raise ValueError("端口范围为 1–65535")


def read_access(path):
    access = path.read_bytes().strip()
    if not re.fullmatch(rb"[\w-]{43}", access):
        raise ValueError("访问密钥无效，请使用 keygen 生成")
    return access


@dataclass(frozen=True)
class Endpoint:
    host: str = "127.0.0.1"
    port: int = 27841
    tls: ssl.SSLContext | None = None
    access: bytes = field(default=b"", repr=False)
    subnet: ipaddress.IPv4Network | None = None

    @property
    def kind(self):
        return "https" if self.tls else "lan" if self.subnet else "local"

    @classmethod
    def local_network(cls, interface, port, access_file):
        _check_port(port)
        return cls(
            str(interface.ip),
            port or lan.PORT,
            access=read_access(access_file),
            subnet=interface.network,
        )

    @classmethod
    def configure(cls, host, port, cert, key, access_file):
        _check_port(port)
        if host is None and not any((cert, key, access_file)):
            return cls(port=port or 27841)
        if not all((host, cert, key, access_file)):
            raise ValueError("远程服务需要 --https IP --cert PEM --key PEM --access-file FILE")
        if h11 is None:
            raise RuntimeError("请重新运行 Setup.cmd 或 uv sync 安装 HTTPS 依赖 h11")
        access = read_access(access_file)
        tls = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        tls.minimum_version = ssl.TLSVersion.TLSv1_2
        tls.load_cert_chain(cert, key)
        return cls(str(ipaddress.IPv4Address(host)), port or 8443, tls, access)


class Lines:
    def __init__(self, sock, stream):
        self.sock, self.stream = sock, stream

    def read(self, limit):
        line = self.stream.readline(limit + 1)
        if not line.endswith(b"\n"):
            raise ConnectionError("incomplete line")
        return line[:-1]

    def write(self, data):
        self.sock.sendall(data + b"\n")


class Handler(socketserver.BaseRequestHandler):
    def handle(self):
        ip = self.client_address[0].split(".")
        self.peer = f"{ip[0]}.{ip[1]}.*.{ip[3]}"
        sock = self.request
        try:
            sock.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
            sock.settimeout(LEASE)
            endpoint = self.server.endpoint
            tls = endpoint.tls
            if not tls:
                with sock.makefile("rb") as stream:
                    frames = (
                        lan.Records(sock, stream, endpoint.access)
                        if endpoint.subnet
                        else Lines(sock, stream)
                    )
                    return self.tcp(frames)
            with tls.wrap_socket(sock, server_side=True) as conn:
                try:
                    self.http(conn)
                except h11.ProtocolError:
                    return
        except OSError:
            # Peer closed, timed out or failed TLS negotiation.
            return

    def exchange(self, frame):
        return self.server.advisor.exchange(frame, self.server.endpoint.kind, self.peer)

    def tcp(self, frames):
        exchange = self.exchange
        if frames.read(3) != b"BP1":
            return
        status, greeting = exchange(b"BP1")
        if status != 200:
            frames.write(b"busy")
            return
        session = greeting.rsplit(b"|", 1)[1]
        try:
            frames.write(greeting)
            while True:
                frame = frames.read(FRAME_LIMIT)
                if not frame.startswith(session + b" "):
                    return
                status, reply = exchange(frame)
                if status != 200:
                    return
                frames.write(reply)
                if reply == b"bye":
                    return
        finally:
            exchange(session + b" bye")

    def http(self, sock):
        conn = h11.Connection(h11.SERVER)
        expected = b"Bearer " + self.server.endpoint.access
        body = bytearray()
        deadline = time.monotonic() + LEASE
        while True:
            event = conn.next_event()
            if event is h11.NEED_DATA:
                timeout = deadline - time.monotonic()
                if timeout <= 0:
                    return
                sock.settimeout(timeout)
                data = sock.recv(16384)
                if not data:
                    return
                conn.receive_data(data)
                continue
            if isinstance(event, h11.Request):
                auth = [v for k, v in event.headers if k == b"authorization"]
                if len(auth) != 1 or not secrets.compare_digest(auth[0], expected):
                    status, reply = 401, b"unauthorized"
                elif event.method != b"POST" or event.target != b"/v1/advisor":
                    status, reply = 404, b"not found"
                elif int(dict(event.headers).get(b"content-length", b"0")) > FRAME_LIMIT:
                    status, reply = 413, b"too large"
                else:
                    if conn.they_are_waiting_for_100_continue:
                        sock.sendall(
                            conn.send(h11.InformationalResponse(status_code=100, headers=[]))
                        )
                    continue
            elif isinstance(event, h11.Data):
                body.extend(event.data)
                if len(body) <= FRAME_LIMIT:
                    continue
                status, reply = 413, b"too large"
            elif isinstance(event, h11.EndOfMessage):
                status, reply = self.exchange(bytes(body))
            else:
                return

            headers = [
                (b"Content-Length", str(len(reply)).encode()),
                (b"Content-Type", b"text/plain; charset=utf-8"),
                (b"Cache-Control", b"no-store"),
            ]
            if status != 200:
                headers.append((b"Connection", b"close"))
            sock.sendall(
                conn.send(h11.Response(status_code=status, headers=headers))
                + conn.send(h11.Data(data=reply))
                + conn.send(h11.EndOfMessage())
            )
            if status != 200:
                # Headers and body can arrive in separate TLS records. Closing with
                # an unread body can reset the socket on Windows and lose the error.
                # Give the peer a bounded opportunity to receive it and close.
                sock.settimeout(0.1)
                for _ in range(4):
                    if not sock.recv(16384):
                        break
                return
            if conn.our_state is not h11.DONE or conn.their_state is not h11.DONE:
                return
            conn.start_next_cycle()
            body.clear()
            deadline = time.monotonic() + LEASE


class Server(socketserver.ThreadingTCPServer):
    daemon_threads = True
    monitor = None

    def __init__(self, endpoint, advisor, owner):
        self.endpoint, self.advisor, self.owner = endpoint, advisor, owner
        self.slots = threading.BoundedSemaphore(max(16, advisor.limit + 4))
        super().__init__((endpoint.host, endpoint.port), Handler)

    def verify_request(self, request, client_address):
        subnet = self.endpoint.subnet
        if subnet and (
            not lan.private(client_address[0])
            or ipaddress.IPv4Address(client_address[0]) not in subnet
        ):
            return False
        return self.slots.acquire(blocking=False)

    def process_request_thread(self, request, client_address):
        try:
            super().process_request_thread(request, client_address)
        finally:
            self.slots.release()

    def service_actions(self):
        if self.owner:
            self.advisor.expire()
            if self.monitor:
                self.monitor()

    def server_close(self):
        super().server_close()
        if self.owner:
            self.advisor.close()


def _bind(endpoint, advisor, owner):
    if endpoint.subnet:
        if (
            endpoint.tls
            or not lan.private(endpoint.host)
            or ipaddress.IPv4Address(endpoint.host) not in endpoint.subnet
            or not re.fullmatch(rb"[\w-]{43}", endpoint.access)
        ):
            raise ValueError("局域网需要本机内网地址和访问密钥")
    elif endpoint.tls:
        if not endpoint.access:
            raise ValueError("HTTPS 需要访问密钥")
    elif endpoint.host != "127.0.0.1" or endpoint.access:
        raise ValueError("明文 TCP 仅限本机")
    try:
        return Server(endpoint, advisor, owner)
    except OSError as exc:
        if exc.errno != errno.EADDRINUSE and getattr(exc, "winerror", None) != 10048:
            raise
        hint = (
            "请先关闭原来的顾问。"
            if not endpoint.access
            else "请关闭原服务或用 --port 换一个端口。"
        )
        raise RuntimeError(f"{endpoint.host}:{endpoint.port} 已被占用。{hint}") from None


def listen(endpoint, policy, mode, folder=None, *, max_clients=4):
    advisor = Advisor(policy, mode, None if endpoint.access else folder, max_clients=max_clients)
    return _bind(endpoint, advisor, True)


@contextmanager
def listeners(endpoints, policy, mode, folder, max_clients):
    """Bind every endpoint before serving any. The first listener closes the shared pool last."""
    kinds = {e.kind for e in endpoints}
    shared = "local" in kinds and len(kinds) > 1
    advisor = Advisor(policy, mode, folder, max_clients=max_clients, reserve_local=shared)
    with ExitStack() as stack:
        servers = [stack.enter_context(_bind(e, advisor, i == 0)) for i, e in enumerate(endpoints)]
        for server in servers[1:]:
            thread = threading.Thread(target=server.serve_forever, args=(0.2,), daemon=True)
            thread.start()
            stack.callback(thread.join)
            stack.callback(server.shutdown)
        yield servers

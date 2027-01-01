"""Exercise the real TCP and TLS listeners, without touching the game or model files."""

from concurrent.futures import ThreadPoolExecutor
from contextlib import contextmanager, ExitStack
from dataclasses import replace
from http.client import HTTPSConnection
from ipaddress import IPv4Interface, IPv4Network
from types import SimpleNamespace
import os
from pathlib import Path
import shutil
import socket
import ssl
import subprocess
import sys
import threading
import time

import pytest

from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.ciphers.aead import ChaCha20Poly1305
from cryptography.hazmat.primitives.kdf.hkdf import HKDF

from balatropilot import ROOT, hosting, lan
from balatropilot.network import Advisor, Endpoint, FRAME_LIMIT, listen, listeners

BODY = b'{"token":"11-1","board":{"phase":"shop"},"rejected":["Buy"]}'
ANSWER = b"11-1|CashOut|0|-|-|-"


class Policy:
    def __init__(self):
        self.calls = []
        self.resets = 0

    def advise_snapshot(self, board, rejected, *, episode, session):
        self.calls.append((board, rejected, episode))
        return "CashOut|0|-|-|-"

    def discard_snapshot(self, session):
        self.resets += 1


@contextmanager
def running(endpoint=Endpoint(port=0), folder=None, max_clients=1):
    with listen(endpoint, Policy(), "U33550", folder, max_clients=max_clients) as server:
        thread = threading.Thread(target=server.serve_forever, args=(.02,))
        thread.start()
        try:
            yield server
        finally:
            server.shutdown()
            thread.join()


def test_tcp_reuse_fragmentation_and_ack(tmp_path):
    with running(folder=tmp_path) as server:
        policy = server.advisor.policy
        with socket.create_connection(server.server_address, timeout=3) as sock, sock.makefile("rb") as stream:
            sock.sendall(b"BP1\n")
            greeting = stream.readline().strip()
            assert greeting.startswith(b"BP1|U33550|")
            session = greeting.split(b"|")[2]
            request = session + b" - " + BODY + b"\n"
            sock.sendall(request[:48])
            sock.sendall(request[48:] + request + session + b" ping\n")
            assert stream.readline() == stream.readline() == ANSWER + b"\n"
            assert stream.readline() == b"pong\n"
            assert policy.calls == [({"phase": "shop"}, ["Buy"], "11")]
            sock.sendall(session + b" 11-1 " + BODY.replace(b"11-1", b"11-2") + b"\n")
            assert stream.readline().startswith(b"11-2|")
            assert policy.resets == 0
            sock.sendall(request.replace(b"11-1", b"11-3"))
            assert stream.readline().startswith(b"11-3|")
            assert policy.resets == 1
            with socket.create_connection(server.server_address, timeout=3) as other:
                other.sendall(b"BP1\n")
                assert other.recv(64) == b"busy\n"
            sock.sendall(session + b" bye\n")
            assert stream.readline() == b"bye\n"
        with socket.create_connection(server.server_address, timeout=3) as next_sock:
            next_sock.sendall(b"BP1\n")
            next_id = next_sock.recv(100).strip().split(b"|")[2]
            assert next_id != session
            next_sock.sendall(request.replace(session, next_id))
            assert next_sock.recv(128).startswith(ANSWER)
            assert policy.resets == 2
        assert not list(tmp_path.iterdir())


def test_expired_invalid_and_busy():
    policy = Policy()
    advisor = Advisor(policy, "U33550", None, max_clients=1)
    session = advisor.exchange(b"BP1")[1].split(b"|")[2]
    for data in (b"[]", b"{", b'{"board":{},"token":"bad"}', BODY.replace(b'["Buy"]', b"{}")):
        assert advisor.exchange(session + b" - " + data)[0] == 400
    assert advisor.exchange(session + b" - " + b"x" * FRAME_LIMIT)[0] == 413
    assert advisor.exchange(b"BP1") == (409, b"busy")
    advisor.sessions[session].expires = 0
    assert advisor.exchange(session + b" - " + BODY)[0] == 409
    assert advisor.exchange(b"BP1")[0] == 200
    advisor.close()
    assert not policy.calls


def test_forbid_plaintext_and_partial_tls(tmp_path):
    with pytest.raises(ValueError):
        listen(Endpoint("0.0.0.0", 0), Policy(), "U33550")
    with pytest.raises(ValueError):
        Endpoint.configure("0.0.0.0", None, None, None, None)
    with pytest.raises(ValueError):
        Endpoint.configure(None, 65536, None, None, None)
    with pytest.raises(ValueError):
        Endpoint.configure(None, None, tmp_path, tmp_path, tmp_path)
    access = tmp_path / "access.txt"
    access.write_bytes(b"test")
    with pytest.raises(ValueError):
        Endpoint.configure("127.0.0.1", None, tmp_path, tmp_path, access)


@pytest.fixture
def tls(tmp_path):
    git = shutil.which("git")
    openssl = shutil.which("openssl")
    if not openssl and git:
        openssl = Path(git).parents[1] / "usr/bin/openssl.exe"
    if not openssl or not Path(openssl).exists():
        pytest.skip("OpenSSL required for ephemeral TLS test certificate")
    cert, key, access = (tmp_path / name for name in ("cert.pem", "key.pem", "access.txt"))
    subprocess.run([openssl, "req", "-x509", "-nodes", "-newkey", "rsa:2048",
                    "-keyout", key, "-out", cert, "-days", "1", "-subj", "/CN=localhost",
                    "-addext", "subjectAltName=IP:127.0.0.1"], check=True)
    cmd = [sys.executable, "-B", "-m", "balatropilot", "keygen", access]
    env = dict(os.environ, PYTHONPATH=str(ROOT / "src"))
    result = subprocess.run(cmd, env=env, check=True, capture_output=True)
    secret = access.read_bytes()
    assert len(secret) == 43 and secret not in result.stdout + result.stderr
    assert subprocess.run(cmd, env=env, capture_output=True).returncode != 0
    assert access.read_bytes() == secret
    endpoint = Endpoint.configure("127.0.0.1", None, cert, key, access)
    assert endpoint.port == 8443 and secret.decode() not in repr(endpoint)
    return replace(endpoint, port=0), ssl.create_default_context(cafile=str(cert))


def test_https_auth_cert_keepalive_and_new_connections(tls, tmp_path):
    endpoint, trust = tls
    with running(endpoint, tmp_path) as server:
        addr = server.server_address
        with pytest.raises(ssl.SSLCertVerificationError):
            HTTPSConnection(*addr, timeout=3).connect()
        client = HTTPSConnection(*addr, context=trust, timeout=3)
        auth = {"Authorization": "Bearer " + endpoint.access.decode()}

        def post(data, headers=auth, path="/v1/advisor"):
            client.request("POST", path, data, headers)
            response = client.getresponse()
            return response.status, response.read()

        try:
            assert post(b"BP1", {})[0] == 401
            assert post(b"BP1", {"Authorization": "Bearer bad"})[0] == 401
            assert post(b"BP1", path="/other")[0] == 404
            large = {**auth, "Content-Length": str(FRAME_LIMIT + 1)}
            for _ in range(5):
                assert post(b"BP1", large) == (413, b"too large")
            assert not server.advisor.policy.calls
            status, hello = post(b"BP1")
            assert status == 200 and hello.startswith(b"BP1|U33550|")
            session = hello.rsplit(b"|", 1)[1]
            first = client.sock
            assert post(session + b" ping") == (200, b"pong")
            assert post(session + b" - " + BODY) == (200, ANSWER)
            assert client.sock is first and first is not None
            client.close()
            assert post(session + b" - " + BODY) == (200, ANSWER)
            assert len(server.advisor.policy.calls) == 1
            assert post(b"BP1")[0] == 409
            assert post(session + b" bye") == (200, b"bye")
            assert post(session + b" - " + BODY)[0] == 409
            assert not (tmp_path / "last_error.json").exists()
        finally:
            client.close()


def test_public_script_requires_matching_address_and_key(tls, tmp_path, monkeypatch, capsys):
    endpoint, _ = tls
    args = SimpleNamespace(mode="public", address="127.0.0.1", bind="127.0.0.1",
                           cert=tmp_path/"cert.pem", key=tmp_path/"key.pem",
                           port=8443, access_file=tmp_path/"access.txt", max_clients=4, lan_bind=None)
    calls = []

    def serve(folder, profile, *, endpoints, max_clients, on_ready):
        assert endpoints[0] == Endpoint() and max_clients == 4
        calls.append(endpoints[1])
        on_ready()

    monkeypatch.setattr(hosting, "serve", serve)
    monkeypatch.setattr(sys.stdout, "isatty", lambda: True)
    hosting.start(args, tmp_path, None)
    assert calls[0].tls and calls[0].access == endpoint.access
    assert f"https://127.0.0.1:8443 {endpoint.access.decode()}" in capsys.readouterr().out
    assert not (tmp_path / "Mods").exists()

    def combined(folder, profile, *, endpoints, max_clients, on_ready):
        local, public, wifi = endpoints
        assert local == Endpoint() and public.tls and wifi.subnet
        assert public.access != wifi.access and max_clients == 4

    monkeypatch.setattr(hosting, "serve", combined)
    monkeypatch.setattr(Path, "home", lambda: tmp_path)
    monkeypatch.setattr(lan, "interfaces", lambda: {IPv4Interface("192.168.1.23/24"): "Wi-Fi"})
    args.lan_bind = "192.168.1.23"
    hosting.start(args, tmp_path, None)
    args.address = "wrong.example"
    with pytest.raises(ValueError, match="不匹配"):
        hosting.start(args, tmp_path, None)
    assert len(calls) == 1


def test_port_conflict_reports_address():
    with running() as server:
        host, port = server.server_address
        with pytest.raises(RuntimeError, match=f"{port} 已被占用"):
            listen(Endpoint(host, port), Policy(), "V4")


def test_lan_address_scope():
    for host in ("0.0.0.0", "127.0.0.1", "169.254.1.1", "8.8.8.8", "172.32.0.1"):
        assert not lan.private(host)
    for host in ("10.0.0.1", "172.16.0.1", "172.31.0.1", "192.168.0.1"):
        assert lan.private(host)
    with pytest.raises(ValueError):
        listen(Endpoint("192.168.10.1", 0, subnet=IPv4Network("192.168.10.0/24")), Policy(), "V4")


@contextmanager
def lan_client(server, access):
    with socket.create_connection(server.server_address, timeout=3) as sock, sock.makefile("rb") as stream:
        assert stream.read(4) == b"BPL1"
        server_nonce = stream.read(32)
        client_nonce = os.urandom(32)
        material = HKDF(algorithm=hashes.SHA256(), length=64,
                        salt=server_nonce + client_nonce, info=b"BPL1").derive(access)
        tx, rx = ChaCha20Poly1305(material[:32]), ChaCha20Poly1305(material[32:])
        sock.sendall(client_nonce)

        def send(frame, seq):
            header = (len(frame) + 16).to_bytes(4)
            sock.sendall(header + tx.encrypt(seq.to_bytes(12), frame, header))

        def receive(seq):
            header = stream.read(4)
            data = stream.read(int.from_bytes(header))
            return rx.decrypt(seq.to_bytes(12), data, header)

        yield send, receive, stream

def test_lan_records_and_session_lifecycle(tmp_path, monkeypatch):
    # Exercise a real server without binding a test service on any external interface.
    monkeypatch.setattr(lan, "PRIVATE", (IPv4Network("127.0.0.0/8"),))
    key = tmp_path / "lan.key"
    hosting.generate_key(key)
    endpoint = Endpoint.local_network(IPv4Interface("127.0.0.1/24"), None, key)
    assert endpoint.port == 27842

    with running(replace(endpoint, port=0), tmp_path) as server:
        assert server.advisor.folder is None
        assert not server.verify_request(None, ("127.0.1.1", 3333))
        assert not server.verify_request(None, ("192.168.1.2", 3333))
        with lan_client(server, b"x"*43) as (send, _, stream):
            send(b"BP1", 0)
            assert stream.read(1) == b""
            assert not server.advisor.sessions
        with lan_client(server, endpoint.access) as (send, receive, stream):
            send(b"BP1", 0)
            session = receive(0).split(b"|")[2]
            with lan_client(server, endpoint.access) as (other_send, other_receive, _):
                other_send(b"BP1", 0)
                assert other_receive(0) == b"busy"
            send(session + b" ping", 1)
            assert receive(1) == b"pong"
            send(session + b" - " + BODY, 2)
            assert receive(2) == ANSWER
            # A frame from a previous sequence must never reach the advisor.
            send(session + b" - " + BODY, 2)
            assert stream.read(1) == b""
            assert len(server.advisor.policy.calls) == 1
        with lan_client(server, endpoint.access) as (send, receive, _):
            send(b"BP1", 0)
            next_session = receive(0).split(b"|")[2]
            assert next_session != session
            send(next_session + b" bye", 1)
            assert receive(1) == b"bye"


def test_three_listeners_sessions_privacy_and_local_reservation(tls, tmp_path, monkeypatch):
    monkeypatch.setattr(lan, "PRIVATE", (IPv4Network("127.0.0.0/8"),))
    https, trust = tls
    encrypted = Endpoint(port=0, access=b"k"*43, subnet=IPv4Network("127.0.0.0/8"))
    logged = []

    class Echo(Policy):
        def advise_snapshot(self, board, rejected, *, episode, session):
            self.calls.append((session, board["phase"]))
            return board["phase"]

        def record(self, folder, request, reply, duration):
            logged.append(reply)

    policy = Echo()
    with listeners([Endpoint(port=0), encrypted, https], policy, "V4", tmp_path, 4) as servers:
        local, wifi, public = servers
        thread = threading.Thread(target=local.serve_forever, args=(.02,))
        thread.start()
        with ExitStack() as stack:
            stack.callback(thread.join)
            stack.callback(local.shutdown)
            a, ar, _ = stack.enter_context(lan_client(wifi, encrypted.access))
            b, br, _ = stack.enter_context(lan_client(wifi, encrypted.access))
            a(b"BP1", 0)
            b(b"BP1", 0)
            first, second = ar(0).split(b"|")[2], br(0).split(b"|")[2]
            client = HTTPSConnection(*public.server_address, context=trust, timeout=3)
            stack.callback(client.close)

            def post(data):
                auth = {"Authorization": "Bearer " + https.access.decode()}
                client.request("POST", "/v1/advisor", data, auth)
                response = client.getresponse()
                return response.status, response.read()

            third = post(b"BP1")[1].split(b"|")[2]
            assert post(b"BP1") == (409, b"busy")
            assert post(first + b" bye") == (409, b"expired")
            sock = stack.enter_context(socket.create_connection(local.server_address, timeout=3))
            stream = stack.enter_context(sock.makefile("rb"))
            sock.sendall(b"BP1\n")
            fourth = stream.readline().strip().split(b"|")[2]
            assert len({first, second, third, fourth}) == 4
            a(first + b" - " + BODY, 1)
            b(second + b" - " + BODY.replace(b"shop", b"pack_opening"), 1)
            sock.sendall(fourth + b" - " + BODY.replace(b"shop", b"round_eval") + b"\n")
            assert post(third + b" - " + BODY.replace(b"shop", b"blind_select")) == (
                200, b"11-1|blind_select")
            assert ar(1) == b"11-1|shop"
            assert br(1) == b"11-1|pack_opening"
            assert stream.readline() == b"11-1|round_eval\n"
            assert logged == ["round_eval"] and len(policy.calls) == 4
            a(first + b" bye", 2)
            assert ar(2) == b"bye"
            b(second + b" - " + BODY.replace(b"shop", b"pack_opening"), 2)
            assert br(2) == b"11-1|pack_opening" and len(policy.calls) == 4
            assert post(b"BP1")[0] == 200
            assert post(third + b" ping") == (200, b"pong")
            assert "127.0.0.1" not in str(local.advisor.status())


def test_inference_fifo_duplicate_heartbeats_and_cancel():
    entered, resume = threading.Event(), threading.Event()

    class Block(Policy):
        def advise_snapshot(self, board, rejected, *, episode, session):
            self.calls.append(session)
            if len(self.calls) == 1:
                entered.set()
                assert resume.wait(5)
            return "CashOut|0|-|-|-"

    policy = Block()
    advisor = Advisor(policy, "V4", None)
    with ExitStack() as stack:
        stack.callback(advisor.close)
        pool = stack.enter_context(ThreadPoolExecutor(max_workers=6))
        stack.callback(resume.set)
        send = advisor.exchange
        a, b, c, d = (send(b"BP1")[1].split(b"|")[2] for _ in range(4))

        def submit(key):
            task = pool.submit(send, key + b" - " + BODY)
            end = time.monotonic() + 2
            while not advisor.sessions[key].pending:
                assert time.monotonic() < end
                time.sleep(.001)
            return task

        first = submit(a)
        assert entered.wait(2)
        repeat = submit(a)
        assert send(a + b" - " + BODY.replace(b"11-1", b"11-2")) == (409, b"pending")
        second, cancelled, last = submit(b), submit(c), submit(d)
        assert send(c + b" bye") == (200, b"bye")
        assert send(b + b" ping") == (200, b"pong")
        assert send(b"BP1")[0] == 200
        resume.set()
        assert first.result() == repeat.result() == second.result() == last.result() == (200, ANSWER)
        assert cancelled.result() == (409, b"expired")
        assert policy.calls == [a, b, d]


def test_worker_loss_and_stale_ack_are_scoped():
    class Fault(Policy):
        def __init__(self):
            self.released = []

        def discard_snapshot(self, session):
            self.released.append(session)

        def advise_snapshot(self, board, rejected, *, episode, session):
            if board["phase"] == "lost":
                raise EOFError
            if board["phase"] == "bad":
                raise ValueError("bad board")
            return "CashOut|0|-|-|-"

    policy = Fault()
    advisor = Advisor(policy, "V4", None)
    send = advisor.exchange
    try:
        a, b = (send(b"BP1")[1].split(b"|")[2] for _ in range(2))
        assert send(a + b" - " + BODY) == send(b + b" - " + BODY) == (200, ANSWER)
        assert b"Error|" in send(a + b" - " + BODY.replace(b"11-1", b"11-2").replace(
            b"shop", b"bad"))[1]
        assert policy.released == [a]
        assert send(b + b" - " + BODY) == (200, ANSWER)
        assert send(a + b" 11-2 " + BODY.replace(b"shop", b"lost"))[0] == 503
        assert not advisor.sessions
        assert send(b + b" ping") == (409, b"expired")
        fresh = send(b"BP1")[1].split(b"|")[2]
        assert send(fresh + b" - " + BODY) == (200, ANSWER)
        advisor.sessions[fresh].expires = 0
        advisor.expire()
        assert not advisor.sessions
    finally:
        advisor.close()
    assert policy.released == [a, fresh]


def test_multi_bind_failure_releases_first_listener():
    with running() as occupied:
        with socket.socket() as probe:
            probe.bind(("127.0.0.1", 0))
            available = Endpoint(*probe.getsockname())
        with pytest.raises(RuntimeError, match="已被占用"):
            with listeners([available, Endpoint(*occupied.server_address)], Policy(), "V4", None, 4):
                pytest.fail("partial startup")
        with running(available):
            pass

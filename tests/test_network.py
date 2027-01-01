"""Exercise the real TCP and TLS listeners, without touching the game or model files."""

from contextlib import contextmanager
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

import pytest

from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.ciphers.aead import ChaCha20Poly1305
from cryptography.hazmat.primitives.kdf.hkdf import HKDF

from balatropilot import ROOT, hosting, lan
from balatropilot.network import Advisor, Endpoint, FRAME_LIMIT, listen

BODY = b'{"token":"11-1","board":{"phase":"shop"},"rejected":["Buy"]}'
ANSWER = b"11-1|CashOut|0|-|-|-"


class Policy:
    def __init__(self):
        self.calls = []
        self.resets = 0

    def advise_snapshot(self, board, rejected, *, episode):
        self.calls.append((board, rejected, episode))
        return "CashOut|0|-|-|-"

    def discard_snapshot(self):
        self.resets += 1


@contextmanager
def running(endpoint=Endpoint(port=0), folder=None):
    with listen(endpoint, Policy(), "U33550", folder) as server:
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
    advisor = Advisor(policy, "U33550", None)
    session = advisor.exchange(b"BP1")[1].split(b"|")[2]
    for data in (b"[]", b"{", b'{"board":{},"token":"bad"}', BODY.replace(b'["Buy"]', b"{}")):
        assert advisor.exchange(session + b" - " + data)[0] == 400
    assert advisor.exchange(session + b" - " + b"x" * FRAME_LIMIT)[0] == 413
    with advisor.lock:
        assert advisor.exchange(session + b" - " + BODY)[0] == 409
    advisor.expires = 0
    assert advisor.exchange(session + b" - " + BODY)[0] == 409
    assert advisor.exchange(b"BP1")[0] == 200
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
                           port=8443, access_file=tmp_path/"access.txt")
    calls = []

    def serve(folder, profile, *, endpoint, on_ready):
        calls.append(endpoint)
        on_ready()

    monkeypatch.setattr(hosting, "serve", serve)
    monkeypatch.setattr(sys.stdout, "isatty", lambda: True)
    hosting.start(args, tmp_path, None)
    assert calls[0].tls and calls[0].access == endpoint.access
    assert f"https://127.0.0.1:8443 {endpoint.access.decode()}" in capsys.readouterr().out
    assert not (tmp_path / "Mods").exists()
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


def test_lan_records_and_session_lifecycle(tmp_path, monkeypatch):
    # Exercise a real server without binding a test service on any external interface.
    monkeypatch.setattr(lan, "PRIVATE", (IPv4Network("127.0.0.0/8"),))
    key = tmp_path / "lan.key"
    hosting.generate_key(key)
    endpoint = Endpoint.local_network(IPv4Interface("127.0.0.1/24"), None, key)
    assert endpoint.port == 27842

    @contextmanager
    def connect(access=endpoint.access):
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

    with running(replace(endpoint, port=0), tmp_path) as server:
        assert server.advisor.folder is None
        assert not server.verify_request(None, ("127.0.1.1", 3333))
        assert not server.verify_request(None, ("192.168.1.2", 3333))
        with connect(b"x"*43) as (send, _, stream):
            send(b"BP1", 0)
            assert stream.read(1) == b""
            assert not server.advisor.session
        with connect() as (send, receive, stream):
            send(b"BP1", 0)
            session = receive(0).split(b"|")[2]
            with connect() as (other_send, other_receive, _):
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
        with connect() as (send, receive, _):
            send(b"BP1", 0)
            next_session = receive(0).split(b"|")[2]
            assert next_session != session
            send(next_session + b" bye", 1)
            assert receive(1) == b"bye"

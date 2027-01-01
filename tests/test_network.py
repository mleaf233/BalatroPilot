"""Exercise the real TCP and TLS listeners, without touching the game or model files."""

from contextlib import contextmanager
from dataclasses import replace
from http.client import HTTPSConnection
import os
from pathlib import Path
import shutil
import socket
import ssl
import subprocess
import sys
import threading

import pytest

from balatropilot import ROOT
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

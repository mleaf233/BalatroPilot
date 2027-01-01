"""Read-only probe for the source checkout. This file is omitted from player ZIPs."""

from importlib.metadata import version
from pathlib import Path
import re
import sys
import sysconfig

ROOT = Path(__file__).resolve().parents[1]
NEEDS_MODEL = 10


def compatible():
    if (sys.implementation.name != "cpython" or not (3, 12) <= sys.version_info[:2] < (3, 15)
            or sysconfig.get_platform() != "win-amd64" or Path(sys.prefix) != ROOT / ".venv"):
        return False

    # Check the direct runtime requirements, including the LAN and HTTPS dependencies.
    # A development environment may have newer versions than the frozen player bundle.
    def release(name):
        return tuple(map(int, re.match(r"(\d+)\.(\d+)", version(name)).groups()))

    if not (release("torch") >= (2, 9) and release("numpy") >= (2, 0)
            and release("cryptography") >= (46, 0)
            and (0, 16) <= release("h11") < (1, 0)
            and (0, 2) <= release("ifaddr") < (1, 0)):
        return False

    import h11
    import ifaddr
    import numpy
    import torch
    from cryptography.hazmat.primitives.ciphers.aead import ChaCha20Poly1305

    # Exercise the native bindings too. Missing DLLs can leave valid package metadata.
    ChaCha20Poly1305.generate_key()
    return (callable(ifaddr.get_adapters) and callable(h11.Connection)
            and torch.from_numpy(numpy.zeros(1)).numel() == 1)


def has_model(key):
    sys.path.insert(0, str(ROOT / "src"))
    from balatropilot.registry import get_profile

    profile = get_profile(key)
    if profile.adapter == "jimbomind":
        runtime = [profile.home / "src/jimbomind/own/net.py",
                   profile.native / "jimbomind_native.pyd"]
    else:
        bundle = profile.home / "models/v4"
        runtime = [bundle / "runtime/jackdaw/_core.pyd", bundle / "inference_example.py",
                   bundle / "balatro_v4_model.py"]
    return all(p.is_file() for p in (*profile.model_files, *runtime))


if __name__ == "__main__":
    try:
        if not compatible():
            sys.exit(1)
        if len(sys.argv) > 1 and not has_model(sys.argv[1]):
            sys.exit(NEEDS_MODEL)
    except Exception as exc:
        print(f"Development environment unavailable: {exc}", file=sys.stderr)
        sys.exit(1)

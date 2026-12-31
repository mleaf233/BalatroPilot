"""Package already-built Windows x64 ABI3 extensions. Run from the repository root."""
from pathlib import Path
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED
import hashlib
import json

out = Path("dist/runtime-v1")
out.mkdir(parents=True, exist_ok=True)
dll = Path("build/target/release")
jack = Path("build/jack")
jm = Path("../JimboMind")
packages = {
    "jimbomind-v2": {
        "native/target/release/jimbomind_native.pyd": dll / "jimbomind_native.dll",
        "LICENSE-JimboMind": jm / "LICENSE",
        "LICENSE-AnteZero": next((Path.home()/".cargo/git/checkouts").glob("antezero-*/87d4e9e/LICENSE")),
        **{"src/jimbomind/own/" + n: jm / "src/jimbomind/own" / n for n in ("net.py", "value.py")},
        "src/jimbomind/__init__.py": None,
        "src/jimbomind/own/__init__.py": None,
    },
    "u33550": {
        "LICENSE-Jackdaw": jack / "LICENSE",
        "models/v4/runtime/jackdaw/_core.pyd": dll / "_core.dll",
        "models/v4/runtime/jackdaw/env/__init__.py": None,
        **{"models/v4/runtime/jackdaw/"+s+".py": jack / "jackdaw" / (s+".py") for s in (
            "__init__", "core/__init__", "core/game", "core/builder", "core/views", "core/tracker",
            "engine/__init__", "engine/actions", "env/action_space", "env/game_spec", "env/rust_env")},
    }
}
manifest = {}
for key, files in packages.items():
    archive = out / (key+"-win-x64.zip")
    with ZipFile(archive, "w") as z:
        for name, source in files.items():
            data = source.read_bytes() if source else b""
            for path in (str(Path.home()), str(Path.cwd().parent)):
                if any(path.lower().encode(enc) in data.lower() for enc in ("utf8", "utf-16le")):
                    raise ValueError(f"Local path in {name}")
            z.writestr(ZipInfo(name), data, compress_type=ZIP_DEFLATED)
    manifest[archive.name] = hashlib.sha256(archive.read_bytes()).hexdigest()
Path("runtime/runtime-v1.json").write_text(json.dumps(manifest, indent=2)+"\n", encoding="utf8")
print(manifest)

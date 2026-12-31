"""Install only verified assets into this checkout. No git or compiler required."""
from hashlib import sha256
from pathlib import Path
import json
import os
import subprocess
import sys
import tempfile
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[1]
TAG = "runtime-v1"
ASSETS = f"https://github.com/mleaf233/BalatroPilot/releases/download/{TAG}/"
JM = "https://github.com/qiyi71w/JimboMind/releases/download/v2/"
AI = ("https://raw.githubusercontent.com/WalterSumbon/balatro-ai/"
      "c2565fe31f2578b60cf87d4b9fc713a433b516ce/balatro_v4_mod_bundle/")
FILES = {
    "jimbomind-v2.pt": "8b8206f8f4bdb519d3b7ea89da57dcb5052801a17a9a26edb33d6b521e11c5f3",
    "model_ema.pt": "325f1db617e9fd53db23c1c2f1f09433fd06a3326489f9d9c4008b444a753f9c",
    "model_config.json": "be897daabd0e445892387255bc1f236e6dc44283e8026c6ea28bd480fd12b416",
    "id_mappings.json": "7122f94a35412c60a569199dfc56d53f5db9a982da7db27e641cc4b4a52afcb2",
    "inference_example.py": "4f266ca26a56551e4d7c4a5bf8e07296bf29ee06ca922e1e787002651c4d1856",
    "balatro_v4_model.py": "53552f7a4a898afca27a827822f5da798dc6b21ac6534267120c76bf95196f56",
}


def fetch(target, url, digest):
    print(f"检查 {target.name}", flush=True)
    if target.exists():
        if sha256(target.read_bytes()).hexdigest() != digest:
            raise ValueError(f"文件与官方版本不同，已保留。请移走该文件后重试：{target}")
        return
    target.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=target.parent) as tmp:
        part = Path(tmp) / target.name
        subprocess.run(["curl.exe", "-fL", "--proto", "=https", "--retry", "2",
                        "--connect-timeout", "20", "--max-time", "600", "-o", str(part), url],
                       check=True)
        if sha256(part.read_bytes()).hexdigest() != digest:
            raise ValueError(f"{target.name} 下载校验失败，请检查网络后重试")
        part.rename(target)


def deploy(key):
    manifest = json.loads((ROOT / "runtime" / (TAG+".json")).read_bytes())
    name = key+"-win-x64.zip"
    digest = manifest[name]
    archive = ROOT / "dist" / TAG / name
    home = ROOT / "runtime/installed" / key
    marker = home / ".ready"
    if not marker.exists() or marker.read_text() != digest:
        fetch(archive, ASSETS+name, digest)
        home.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(dir=home.parent) as tmp:
            stage = Path(tmp) / key
            with ZipFile(archive) as z:
                z.extractall(stage)
            if key == "u33550":
                for file in ("balatro_v4_model.py", "inference_example.py"):
                    fetch(stage / "models/v4" / file, AI+file, FILES[file])
            (stage / ".ready").write_text(digest)
            old = Path(tmp) / "previous"
            if home.exists():
                if not marker.exists():
                    raise ValueError(f"请先备份并移走未受管理的目录 {home}")
                home.rename(old)
            try:
                stage.rename(home)
            except OSError:
                if old.exists():
                    old.rename(home)
                raise
    if key == "jimbomind-v2":
        fetch(ROOT / "models/jimbomind-v2.pt", JM+"jimbomind-v2.pt", FILES["jimbomind-v2.pt"])
    else:
        for file in ("model_ema.pt", "model_config.json", "id_mappings.json"):
            fetch(ROOT / "models/u33550" / file, AI+file, FILES[file])


def main():
    choices = {"1": ["jimbomind-v2"], "2": ["u33550"], "3": ["jimbomind-v2", "u33550"]}
    keys = choices.get(sys.argv[1], [])
    env = dict(os.environ, PYTHONPATH=str(ROOT/"src"))
    cmd = [sys.executable, "-B", "-X", "utf8", "-m", "balatropilot"]
    for key in keys:
        deploy(key)
        subprocess.run([*cmd, "check", "--model", key], env=env, cwd=ROOT, check=True)
    subprocess.run([*cmd, "install"], env=env, cwd=ROOT, check=True)
    print("安装完成。请先双击对应的启动脚本，再手动打开游戏。")
    for key in keys:
        print("Start-JimboMind.cmd" if key == "jimbomind-v2" else "Start-U33550.cmd")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.CalledProcessError) as exc:
        sys.exit(f"安装未完成：{exc}")

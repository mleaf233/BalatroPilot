"""Load BalatroNet policies with Pilot-owned model files and upstream code."""

import sys

from .. import ROOT


# R805 uses these four pinned checkpoints even when the actor is overridden.
STELLAR_SUPPORT = {
    "BASE": "stellar-19/best.pt",
    "SHOP": "stellar-25/round-000009.pt",
    "FILE": "stellar-26/value.pt",
    "GROWTH": "stellar-26/growth.pt",
}


def _stellar_files(weights):
    return {
        "R805_P01": weights,
        **{key: ROOT / "models" / path for key, path in STELLAR_SUPPORT.items()},
    }


def model_files(profile):
    if profile.mode == "U33550":
        folder = profile.weights.parent
        return profile.weights, folder / "model_config.json", folder / "id_mappings.json"
    if profile.mode == "stellar-26-r805-p01":
        return tuple(_stellar_files(profile.weights).values())
    raise ValueError(f"未注册 BalatroNet 模型文件布局 {profile.mode}")


def _load_stellar(profile):
    from balatronet.advisor import load_advisor
    from balatronet.advisor.stellar import release

    # The upstream release and compact.assemble() share module-level paths.
    # Only bind them during single-policy startup, preserving all upstream
    # checkpoint hashes, compatibility checks and live-policy settings.
    paths = _stellar_files(profile.weights)
    saved = {name: getattr(release, name) for name in paths}
    try:
        for name, path in paths.items():
            setattr(release, name, path)
        return load_advisor(profile.mode)[0]
    finally:
        for name, path in saved.items():
            setattr(release, name, path)


class BalatroNet:
    def __init__(self, profile):
        for path in model_files(profile):
            if not path.is_file():
                raise FileNotFoundError(f"缺少模型文件 {path}")
        if not (profile.home / "balatronet/live.py").is_file():
            raise FileNotFoundError(f"找不到 BalatroNet 运行时 {profile.home}")
        if profile.mode == "U33550":
            # Import code only from the runtime, never from a user-selected weights directory.
            # BalatroNet keeps the compiled balatro-ai runtime under its original name.
            bundle = profile.home / "models/v4"
            if not (bundle / "runtime/jackdaw/_core.pyd").is_file():
                raise FileNotFoundError(f"请先在 BalatroNet 准备 U33550 专用 Jackdaw 运行时 {bundle}")
            sys.path[:0] = [str(bundle / "runtime"), str(bundle)]
        sys.path.insert(0, str(profile.home))
        try:
            import torch
            from balatronet.live import advise

            torch.set_num_threads(profile.threads)
            if profile.mode == "U33550":
                from .u33550 import U33550

                self.policy = U33550(profile.weights)
            else:
                self.policy = _load_stellar(profile)
        except ModuleNotFoundError as exc:
            raise RuntimeError(
                f"无法加载 {exc.name}，请检查上游环境并执行 uv sync --locked --all-extras"
            ) from exc
        self.advise = advise

    def advise_snapshot(self, board, rejected=(), *, episode=None):
        return self.advise(board, self.policy, episode=episode, rejected=rejected)

    def close(self):
        if hasattr(self.policy, "close"):
            self.policy.close()

"""Load the dedicated Jackdaw binding before importing U33550."""
import sys


def model_files(profile):
    folder = profile.weights.parent
    return profile.weights, folder / "model_config.json", folder / "id_mappings.json"


class BalatroNet:
    def __init__(self, profile):
        for path in model_files(profile):
            if not path.is_file():
                raise FileNotFoundError(f"缺少模型文件 {path}")
        bundle = profile.home / "models/v4"
        if not (bundle / "runtime/jackdaw/_core.pyd").is_file():
            raise FileNotFoundError("请运行 Setup.cmd 安装 U33550 运行时")
        sys.path[:0] = [str(bundle / "runtime"), str(bundle)]
        import torch
        from .u33550 import U33550, advise

        torch.set_num_threads(profile.threads)
        self.policy = U33550(profile.weights)
        self.advise = advise

    def advise_snapshot(self, board, rejected=(), *, episode=None):
        return self.advise(board, self.policy, episode=episode, rejected=rejected)

    def close(self):
        pass

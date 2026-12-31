"""U33550 from balatro-ai. Import only after selecting the private Jackdaw runtime."""

import json

import torch
from balatro_v4_model import BalatroV4PointerNet
from balatronet.v4 import V4
from inference_example import BalatroV4Agent
from jackdaw import _core
from jackdaw.env.action_space import ActionType


class _Agent(BalatroV4Agent):
    """Keep upstream inference but allow a checkpoint with any filename."""

    def __init__(self, weights, config):
        self.bundle_dir = weights.parent
        self.device = torch.device("cpu")
        keys = ("d_model", "n_layers", "n_heads", "d_ff", "rope_base", "num_value_bins",
                "vmin", "vmax", "use_stake_features")
        self.model = BalatroV4PointerNet(**{k: config[k] for k in keys if k in config})
        state = torch.load(weights, map_location=self.device, weights_only=True)
        self.model.load_state_dict(state, strict=True)
        self.model.eval()
        self.prev_ctx = torch.zeros((1, self.model.d_model), dtype=torch.float32)


class U33550(V4):
    """The upstream V4 constructor reads metadata relative to its source tree."""

    def __init__(self, weights):
        for method in ("red_deck_observation", "red_deck_masks", "red_deck_pointer"):
            if not callable(getattr(_core.Game, method, None)):
                raise RuntimeError(f"U33550 需要专用 Jackdaw，缺少 {method}")
        folder = weights.parent
        ids = json.loads((folder / "id_mappings.json").read_bytes()).get("action_types")
        config = json.loads((folder / "model_config.json").read_bytes())
        expected = {k.name: int(k) for k in ActionType}
        if ids != expected or config.get("num_action_types") != len(expected):
            raise ValueError("U33550 动作映射与 Jackdaw 不匹配")
        self.dims = config["obs_dims"]
        # Use the original balatro-ai loader when its fixed filename is available.
        if weights.name == "model_ema.pt":
            self.agent = BalatroV4Agent(folder)
        else:
            self.agent = _Agent(weights, config)
        self.episode = None
        self.reset()

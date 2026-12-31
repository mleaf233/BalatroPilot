# BalatroPilot

[简体中文](README.md) · **English**

Replay winning runs, get AI advice, or let the AI play Balatro. Runs on Windows with Lovely. Steamodded is optional.

![Expanded, collapsed and end-of-run panels](docs/hud-preview.png)

## Replays only

1. Extract the `BalatroPilot` folder from the mod archive into `%APPDATA%\Balatro\Mods`. With the source code and uv installed, you can also run `launchers\Install-Mod.cmd`.
2. Restart Balatro and press **F6** during a run to open the replay library. Playback requires no Python or model files.

BalatroPilot automatically saves manual and AI-assisted wins, excluding challenges and replays. **Starting a replay from the beginning replaces your current run.**

## AI advisor

Install uv and follow the [model setup guide](models/README.md) to prepare the weights and runtime. Weights load from `models/` by default. Use `--weights` to specify another path.

Run one command from the project root. Once the service is ready, **start Balatro manually** and keep the advisor window open.

| Model | Command |
| --- | --- |
| [JimboMind v2](runtime/README.md) | `.\Start-JimboMind.cmd` |
| [U33550](docs/architecture.md#u33550) | `.\launchers\Start.cmd u33550` |
| Stellar 26 R805 P01 | `.\launchers\Start.cmd stellar-26-r805-p01` |

The advisor starts in suggestion mode. Select **托管** (Autoplay) to let the AI take actions that affect your save.

Win chance (胜率) and blind clear chance (过盲率) are off by default. Enable either in **设置** (Settings) or **Mods → BalatroPilot → Config**. JimboMind v2 supports both. U33550 supports win chance only.

## Shortcuts

| Key | Action |
| --- | --- |
| F6 / F7 | Open the library / Load the current seed’s route or exit replay |
| F8 / F9 | Toggle the panel size / Step or retry |
| F10 / F11 | Start or pause / Change speed |

[Architecture and replay format](docs/architecture.md) · [JimboMind license](runtime/JimboMind-LICENSE)

Parts of the code come from BalatroNetAdvisor. Check each project’s and model’s license before redistributing.

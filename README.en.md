# BalatroPilot

[简体中文](README.md) · **English**

In-game advice, autoplay and winning-run replays for Balatro. Windows only. Lovely is required. Steamodded is optional.

![BalatroPilot panel](docs/hud-preview.png)

## Install

1. Install [Lovely](https://github.com/ethangreen-dev/lovely-injector).
2. Download and extract the project.
3. Double-click `Setup.cmd` and choose JimboMind v2, U33550, or both.
4. Run `Start-JimboMind.cmd` or `Start-U33550.cmd`. Once the service is ready, start Balatro manually.

Setup downloads Python, inference runtimes and model weights. An internet connection is required. Downloads are verified. Windows x64 only.

## Replays and autoplay

Press **F6** during a run to open the replay library. Wins are saved by default, except challenges and replays. **Starting a replay from the beginning replaces your current run.**

The advisor suggests moves by default. Select **托管** (Autoplay) or press **F10** to let the AI play. Autoplay changes your save. Win chance (胜率) and blind clear chance (过盲率) are off by default and can be enabled separately in Settings. JimboMind v2 supports both. U33550 supports win chance.

| Key | Action |
| --- | --- |
| F6 / F7 | Replay library / Current-seed route or exit replay |
| F8 / F9 | Resize panel / Step or retry |
| F10 / F11 | Autoplay or pause / Change speed |

[Architecture and replay format](docs/architecture.md) · [JimboMind runtime](runtime/README.md)

Parts of the code come from BalatroNetAdvisor, JimboMind, balatro-ai and Jackdaw. Follow each project's license when redistributing.

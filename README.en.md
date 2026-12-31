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

### Speed and recovery

**F11** cycles through Slow, Normal, Fast, Turbo and Max. The selected speed is saved. Fast keeps the previous Max timing with a 150 ms stability check and 50 ms polling. Turbo reduces these to 50 ms and 25 ms. Both act on the next poll after a valid reply. Max is for automation tests. It requests a decision after two matching frames, rechecks the board and acts on the frame the reply arrives. Continuous play skips the two-second pause once results and win recording are ready. Game animations and model inference still take time. Settings shows snapshot time and the last request-to-reply time.

JimboMind retries up to five times on an unchanged board. If the board stalls after an action, verify that the action did not take effect before pressing **F9**.

If a replay fails to save, keep the game running. Check the save folder and free disk space, then open the library from Settings or press **F6** during an active run to retry. Pending replays are held in memory and will be lost when you exit.

## Language

The mod UI follows Balatro's language setting. It uses Simplified Chinese for language codes beginning with `zh` and English for other languages.

[Architecture and replay format](docs/architecture.md) · [JimboMind runtime](runtime/README.md)

Parts of the code come from BalatroNetAdvisor, JimboMind, balatro-ai and Jackdaw. Follow each project's license when redistributing.

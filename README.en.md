# BalatroPilot

[简体中文](README.md) · **English**

Get AI advice during a Balatro run, let the AI play, or replay your wins.

**[Download for Windows x64](https://github.com/mleaf233/BalatroPilot/releases/latest/download/BalatroPilot-Windows-x64.zip)** · [Release notes and mirror](https://github.com/mleaf233/BalatroPilot/releases/latest) · [Preview](https://github.com/mleaf233/BalatroPilot/releases/tag/preview)

## Quick start

1. Close Balatro and extract the entire ZIP. Keep the `resources` folder next to `BalatroPilot.exe`.
2. Run `BalatroPilot.exe`. If the launcher can't find the game, click **Locate game** and select `Balatro.exe`.
3. Select **JimboMind v2** (recommended) or **U33550**, then click **Install and play**. **Replays only** skips model downloads.

AI setup requires internet access. Follow the prompts to install Lovely and the Visual C++ x64 runtime if needed. Steamodded is optional. For slow downloads, try **Use China mirrors**.

<details>
<summary>Downloads, repairs and removal</summary>

- Verify a mirrored ZIP against the SHA-256 on the official release page. The launcher retries failed mirror downloads from the original source.
- If setup fails, click **Repair** or check **Logs**.
- **Remove mod** backs up the mod and keeps your settings, replays, models and Lovely.

</details>

**Prefer scripts?** Run `Start-JimboMind.cmd` or `Start-U33550.cmd` and choose local, LAN or public HTTPS. A PC hosting AI for another device needs no game installation.

Play on both devices at once. Choose LAN in the script and **Local AI** in the host PC’s game. On the phone, open **Settings → AI connection → Connect to remote AI**, paste the entire code and verify the address. [LAN and public setup](docs/remote.md#english)

## In-game controls

The advisor suggests moves by default. **Autoplay affects your save. Starting a replay from the beginning replaces your current run.**

| Key | Action |
| --- | --- |
| F6 | Open the replay library |
| F7 | View the route for the current seed or exit a replay |
| F8 | Collapse or expand the panel |
| F9 | Play one step or retry |
| F10 | Start or pause autoplay |
| F11 | Change speed. Fast previews each move for about half a second |

Winning runs are saved automatically, except for challenges and replays. The mod follows the game's language and supports English and Simplified Chinese.

Drag **Panel size** in advisor **Settings** to scale the panel from 50% to 150%. **Reset** restores 75% on mobile or 100% on desktop.

When JimboMind v2 suggests a reorder, **Hand order** or **Joker order** appears before you step. Hand cards show their rank and suit. Jokers show their current positions from the left. Colored boxes mark the targets. F9 applies the order before executing the move.

**Highlight hand** is on by default. Turn it off in **Settings** to hide hand outlines and arrows during advice, autoplay and replays. **Order suggestions** separately controls JimboMind's hand and joker order preview and is on by default. Other target markers and card selection stay unchanged. The mod saves your preferences.

Win chance and blind clear odds are off by default. Enable them in **Settings**. JimboMind v2 supports both. U33550 supports win chance only.

![BalatroPilot in-game panel](docs/hud-preview.png)

## Development and releases

| Task | Steps |
| --- | --- |
| Run from source | Install [Lovely](https://github.com/ethangreen-dev/lovely-injector) and run `Setup.cmd` to choose a model. Run `Start-JimboMind.cmd` or `Start-U33550.cmd`. Wait for the advisor to be ready before starting Balatro. |
| Build locally | On Windows with Python and the .NET 9 SDK, run `python scripts/package_player.py`. The ZIP goes in `dist/`. |
| [Publish](.github/workflows/release.yml) | Push to `main` to refresh the preview or push a `vX.Y.Z` tag for a stable release. |

[Architecture and replay format](docs/architecture.md) · [Model runtimes](runtime/README.md)

Parts of the code come from BalatroNetAdvisor, JimboMind, balatro-ai and Jackdaw. Follow each project's license when redistributing.

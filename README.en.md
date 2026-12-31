# BalatroPilot

[简体中文](README.md) · **English**

In-game advice, autoplay and winning-run replays for Balatro. Windows only. Lovely is required. Steamodded is optional.

![BalatroPilot panel](docs/hud-preview.png)

## Install

### Windows x64 player package

1. Download BalatroPilot-Windows-x64.zip from a stable version tagged with `v` on [Releases](https://github.com/mleaf233/BalatroPilot/releases). Close Balatro and extract the entire archive.
2. Open BalatroPilot.exe with the resources folder beside it. Use Locate game to select Balatro.exe if needed.
3. Choose JimboMind v2 or U33550 and click Install and play. Lovely installation requires confirmation. First-time AI setup needs internet. Replays only skips AI downloads.
4. The launcher remembers your choice. By default it opens Balatro when ready and stops its advisor when the game exits. Turn off automatic launch to start from Steam yourself.

For slow connections, enable **Use China mirrors**. The launcher remembers this setting. By default it uses official downloads. When enabled, it tries gh-proxy.com for GitHub files and Aliyun for uv, PyPI and PyTorch, then falls back to the original sources on failure. Verify a mirrored player ZIP against the SHA-256 on the official GitHub release page.

If AI setup needs the **Visual C++ x64 Redistributable**, the launcher asks before downloading it from Microsoft, verifying its signature and opening setup. Follow the prompts and restart Windows if requested. The launcher shows the active step, elapsed time and current downloads. Dependency installation may take several minutes.

Use Repair or Logs for troubleshooting. Remove mod moves the mod into backups and keeps settings, replays, models and Lovely. Updates checks stable releases and offers to open the download page.

### Build the player package

On Windows with the .NET 9 SDK and Python, run `python scripts/package_player.py` from the repository root. Distribute the complete `dist/BalatroPilot-Windows-x64.zip` archive. The build checks replay deployment and both interface languages in a temporary folder.

### GitHub Actions releases

The latest successful push to `main` refreshes the rolling [preview](https://github.com/mleaf233/BalatroPilot/releases/tag/preview) without changing the latest stable release. Pull requests and manual runs from **Actions → Build and release → Run workflow** only test and package the project. Actions artifacts expire after 1 day. Release downloads remain available.

To publish a [stable release](https://github.com/mleaf233/BalatroPilot/releases/latest), tag a pushed commit with `vMAJOR.MINOR.PATCH`, for example with `git tag v0.1.0` followed by `git push origin v0.1.0`. The workflow updates versions only in the build checkout, tests the packages, verifies checksums and publishes the player ZIP, `BalatroPilot-Mod-0.1.0.zip` and `SHA256SUMS.txt`. Rerunning the original tag workflow refreshes that version’s assets and notes. Other releases, `runtime-v1` and model weights are left untouched.

### From source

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

## Language

The mod UI follows Balatro's language setting. It uses Simplified Chinese for language codes beginning with `zh` and English for other languages.

[Architecture and replay format](docs/architecture.md) · [JimboMind runtime](runtime/README.md)

Parts of the code come from BalatroNetAdvisor, JimboMind, balatro-ai and Jackdaw. Follow each project's license when redistributing.

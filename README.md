# BalatroPilot

**简体中文** · [English](README.en.md)

Balatro 的 AI 出牌顾问，支持自动托管和胜局回放。

**[下载 Windows x64 正式版](https://github.com/mleaf233/BalatroPilot/releases/latest/download/BalatroPilot-Windows-x64.zip)** · [发布说明与镜像](https://github.com/mleaf233/BalatroPilot/releases/latest) · [预览版](https://github.com/mleaf233/BalatroPilot/releases/tag/preview)

## 快速开始

1. 退出 Balatro，完整解压 ZIP，保留与启动器同目录的 `resources` 文件夹。
2. 双击 `BalatroPilot.exe`。若未找到游戏，点击「选择游戏」，选中 `Balatro.exe`。
3. 选择 **JimboMind v2**（推荐）或 **U33550**，点击「安装并启动」。选「仅回放」可跳过模型下载。

首次安装 AI 需要联网。按提示安装 Lovely 和所需的 VC++ x64 运行库，Steamodded 可选。下载慢时可勾选「国内镜像加速」。

<details>
<summary>下载、修复与卸载</summary>

- 从镜像下载玩家包后，请核对对应发布页上的 SHA-256。启动器内的镜像下载失败时会自动切回官方源。
- 安装失败可点击「修复安装」，或用「查看日志」排查问题。
- 「卸载模组」会备份模组，保留设置、回放、模型和 Lovely。

</details>

**喜欢用脚本？** 双击 `Start-JimboMind.cmd` 或 `Start-U33550.cmd`，选择本机、局域网或公网 HTTPS。只在电脑上跑 AI 时无需安装游戏。

电脑和手机可以同时玩。在同一 Wi-Fi 下，启动脚本选「局域网」，电脑游戏选「本机 AI」。手机默认离线，在「设置 → AI 连接 → 连接远程 AI」粘贴整行连接码，核对地址后确认。[连接与公网配置](docs/remote.md)

## 局内操作

顾问默认只提供建议。**托管会影响存档，从头回放会替换当前牌局。**

| 快捷键 | 操作 |
| --- | --- |
| F6 | 打开回放库 |
| F7 | 查看当前种子的路线或退出回放 |
| F8 | 收起或展开面板 |
| F9 | 单步执行或重试 |
| F10 | 开启或暂停托管 |
| F11 | 切换速度。「快速」会先显示动作约半秒，方便看清顺序 |

模组自动保存胜局，挑战局和回放除外。界面跟随游戏语言，支持简体中文和英文。

在顾问「设置」里拖动「面板大小」可调整到 50%–150%，手机默认 75%，电脑默认 100%。点「重置」恢复默认大小。

JimboMind v2 建议换位时，单步执行前会显示「手牌顺序」或「小丑顺序」。手牌显示点数和花色，小丑显示当前从左到右的位置编号，彩色底标出操作目标。按 F9 会先排牌再执行，无需手动换位。

「高亮手牌」默认开启。关闭后，顾问和回放会隐藏手牌上的彩框和箭头，其他目标提示和实际选牌不受影响。「牌序建议」可单独控制 JimboMind 的手牌与小丑顺序预览，默认开启。设置会自动保存。

胜率和过盲率默认关闭，可在「设置」中开启。JimboMind v2 支持两项，U33550 仅支持胜率。

![BalatroPilot 局内面板](docs/hud-preview.png)

## 开发与发布

| 任务 | 操作 |
| --- | --- |
| 源码运行 | 安装 [Lovely](https://github.com/ethangreen-dev/lovely-injector)，运行 `Setup.cmd` 选择模型。双击 `Start-JimboMind.cmd` 或 `Start-U33550.cmd`，等顾问就绪后启动游戏。 |
| 本地打包 | 在 Windows 上安装 .NET 9 SDK 和 Python，运行 `python scripts/package_player.py`。输出目录为 `dist/`。 |
| [自动发布](.github/workflows/release.yml) | 推送到 `main` 更新预览版，推送 `vX.Y.Z` 标签发布正式版。 |

[架构与回放协议](docs/architecture.md) · [模型运行时](runtime/README.md)

部分代码源自 BalatroNetAdvisor、JimboMind、balatro-ai 和 Jackdaw。分发时请遵守各项目的许可。

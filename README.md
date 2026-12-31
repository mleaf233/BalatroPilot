# BalatroPilot

**简体中文** · [English](README.en.md)

Balatro 局内顾问，支持胜局回放、AI 建议和自动托管。适用于 Windows，依赖 Lovely，Steamodded 可选。

![顾问面板的展开、收起和结算状态](docs/hud-preview.png)

## 只用回放

1. 将 Mod 压缩包中的 `BalatroPilot` 文件夹解压到 `%APPDATA%\Balatro\Mods`。使用源码和 uv 时，也可双击 `launchers\Install-Mod.cmd` 安装。
2. 重启游戏，局内按 **F6** 打开回放库。无需 Python 或模型。

默认自动保存手动和 AI 参与的胜局，挑战局和回放除外。**从头回放会替换当前牌局。**

## 启动 AI 顾问

安装 uv，按[模型文件说明](models/README.md)准备权重和运行时。权重默认从项目的 `models/` 读取，可用 `--weights` 指定其他路径。

在项目根目录运行对应命令，等服务就绪后**手动启动游戏**，保持顾问窗口打开。

| 模型 | 启动命令 |
| --- | --- |
| [JimboMind v2](runtime/README.md) | `.\Start-JimboMind.cmd` |
| [U33550](docs/architecture.md#u33550) | `.\launchers\Start.cmd u33550` |
| Stellar 26 R805 P01 | `.\launchers\Start.cmd stellar-26-r805-p01` |

默认只给建议。点击「托管」后，AI 会实际操作并影响存档。

「胜率」和「过盲率」默认关闭，可在顾问「设置」或「模组 → BalatroPilot → 配置」中分别开启。JimboMind v2 支持两项，U33550 仅支持胜率。

## 快捷键

| 按键 | 操作 |
| --- | --- |
| F6 / F7 | 打开回放库 / 加载当前种子路线或退出回放 |
| F8 / F9 | 收起或展开面板 / 单步或重试 |
| F10 / F11 | 开始或暂停 / 调速 |

[架构与回放协议](docs/architecture.md) · [JimboMind 许可](runtime/JimboMind-LICENSE)

部分代码源自 BalatroNetAdvisor。分发前请分别确认各项目和模型的许可。

# BalatroPilot

**简体中文** · [English](README.en.md)

Balatro 局内回放、模型建议与自动托管。适用于 Windows，依赖 Lovely，Steamodded 可选。

![BalatroPilot 面板](docs/hud-preview.png)

## 安装

1. 安装 [Lovely](https://github.com/ethangreen-dev/lovely-injector)。
2. 下载项目文件并解压。
3. 双击 `Setup.cmd`，选择 JimboMind v2、U33550 或同时安装两者。
4. 安装完成后双击对应的 `Start-JimboMind.cmd` 或 `Start-U33550.cmd`。等待服务就绪后，再手动启动 Balatro。

首次安装会自动准备 Python、推理运行时和模型权重。需要网络连接，下载文件会校验完整性。安装器只支持 Windows x64。

## 回放与托管

局内按 **F6** 打开回放库。默认自动保存胜局，挑战局和回放除外。**从头播放回放会替换当前牌局。**

顾问默认只提供建议。点「托管」或按 **F10** 后，AI 会实际操作并影响存档。胜率和过盲率默认关闭，可在「设置」中分别开启。JimboMind v2 支持两项，U33550 支持胜率。

| 快捷键 | 操作 |
| --- | --- |
| F6 / F7 | 回放库 / 当前种子路线或退出回放 |
| F8 / F9 | 收起或展开 / 单步或重试 |
| F10 / F11 | 托管或暂停 / 调速 |

[架构与回放协议](docs/architecture.md) · [JimboMind 运行时](runtime/README.md)

部分代码源自 BalatroNetAdvisor、JimboMind、balatro-ai 和 Jackdaw。分发前请遵守各项目的许可。

# BalatroPilot

**简体中文** · [English](README.en.md)

Balatro 局内回放、模型顾问与自动托管打牌。适用于 Windows，依赖 Lovely，Steamodded 可选。

![BalatroPilot 面板](docs/hud-preview.png)

## 安装

### 玩家版（Windows x64）

1. 在 [Releases](https://github.com/mleaf233/BalatroPilot/releases) 选择版本号以 `v` 开头的正式版，下载并完整解压 `BalatroPilot-Windows-x64.zip`，保留同目录的 `resources`，先退出游戏。
2. 双击 `BalatroPilot.exe`。若未找到游戏，点击「选择游戏」，选中 `Balatro.exe`。
3. 推荐选择 JimboMind v2，点击「安装并启动」。缺少 Lovely 时会先询问。首次安装 AI 需要联网，选择「仅回放」可跳过 AI 下载。
4. 以后直接打开启动器。默认在顾问就绪后启动游戏，退出游戏后自动关闭本次顾问。取消自动启动后可从 Steam 手动打开游戏。

下载慢时可勾选 **国内镜像加速**，启动器会记住选择。默认直连官方源。开启后，Python、Lovely、模型和推理运行时的 GitHub 下载优先走 gh-proxy.com，uv、PyPI 和 PyTorch 依赖优先走阿里云。镜像失败会重试官方源。通过第三方镜像下载玩家包时，请先对照 GitHub 官方发布页上的 SHA-256 校验压缩包。

首次使用 AI 若提示缺少 **Visual C++ x64 运行库**，同意后启动器会从微软下载、验证签名并打开安装程序。按提示安装，若要求重启，请重启后再次打开启动器。安装时可查看步骤、已用时间和当前下载，依赖安装阶段可能需要几分钟。

遇到问题可点击「修复安装」或「查看日志」。卸载模组会将其移入备份，保留设置、回放、模型和 Lovely。启动器的「检查更新」只检查正式发布，确认后打开下载页。

### 构建玩家包

在装有 .NET 9 SDK 和 Python 的 Windows 电脑上，从项目根目录执行 `python scripts/package_player.py`。脚本生成根目录启动器和 `dist/BalatroPilot-Windows-x64.zip`，并在临时目录验证解压、回放安装和双语界面。发行时提供完整 ZIP。

### GitHub Actions 自动发布

每次向 `main` 推送，最新提交通过测试和打包后，会更新同一个 [预览版](https://github.com/mleaf233/BalatroPilot/releases/tag/preview)。预览版不会占用正式版的 Latest 标记。PR 和 **Actions → Build and release → Run workflow** 手动构建仅供验证。Actions 工件保留 1 天，Release 附件不受此期限影响。

确认目标提交已推送后，在该提交创建并推送稳定版本标签，例如依次执行 `git tag v0.1.0` 和 `git push origin v0.1.0`。工作流仅在构建副本中同步版本号，通过测试和校验后自动发布[正式版](https://github.com/mleaf233/BalatroPilot/releases/latest)，包含玩家包、`BalatroPilot-Mod-0.1.0.zip` 和 `SHA256SUMS.txt`。重新运行原标签的发布工作流会刷新该版本的附件和说明。其他正式版本、`runtime-v1` 和模型权重保持不变。

### 源码版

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

## 语言

Mod 界面会跟随 Balatro 的语言设置。语言代码以 `zh` 开头时显示简体中文，其他语言显示英文。

[架构与回放协议](docs/architecture.md) · [JimboMind 运行时](runtime/README.md)

部分代码源自 BalatroNetAdvisor、JimboMind、balatro-ai 和 Jackdaw。分发前请遵守各项目的许可。

# Windows 运行时

双击 `Setup.cmd` 选择模型。安装器会校验运行时和模型，测试加载后再安装 Mod。

源码目录中的启动器和脚本会检查 `.venv` 的 Python 版本、架构和 AI 依赖。检查通过就直接复用，缺失或不兼容时使用独立的 `.tools/player` 环境（Python 3.12）。安装和修复都不会向 `.venv` 写入依赖。发行包始终使用 `resources/.tools/player`。

安装器将 uv 下载缓存放在 `.tools/cache`（发行包为 `resources/.tools/cache`）。原有系统缓存和手动运行 uv 时的配置保持不变。

运行时 ZIP 通过 BalatroPilot GitHub Release 分发，不纳入 Git。固定版本号和 SHA-256 清单位于 `runtime/runtime-v1.json`。ZIP 内包含对应的 Windows x64、Python 3.12+ 兼容原生模块及必要的 Python 接口。

JimboMind 运行时代码来自 [JimboMind](https://github.com/qiyi71w/JimboMind)，模拟器来自 AnteZero。U33550 使用 [balatro-ai](https://github.com/WalterSumbon/balatro-ai) 推理实现和 [Jackdaw](https://github.com/TylerFlar/jackdaw-balatro) 专用扩展。安装器会校验上游文件的 SHA-256。

手动重新打包时先编译 Windows x64 扩展，运行 `scripts/package_runtime.py`。新包必须发布为对应版本的 GitHub Release 附件，并同步更新 SHA-256 清单。发布脚本为 `scripts/publish_runtime.ps1`。

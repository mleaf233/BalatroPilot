# Windows 运行时

首次使用请从项目根目录双击 `Setup.cmd`。它会准备项目专用 Python 3.12 环境、选择并下载运行时和模型，验证文件后加载测试，再安装 Mod。

运行时 ZIP 通过 BalatroPilot GitHub Release 分发，不纳入 Git。固定版本号和 SHA-256 清单位于 `runtime/runtime-v1.json`。ZIP 内包含对应的 Windows x64、Python 3.12+ 兼容原生模块及必要的 Python 接口。

JimboMind 运行时代码来自 [JimboMind](https://github.com/qiyi71w/JimboMind)，模拟器来自 AnteZero。U33550 使用 [balatro-ai](https://github.com/WalterSumbon/balatro-ai) 推理实现和 [Jackdaw](https://github.com/TylerFlar/jackdaw-balatro) 专用扩展。安装器会校验上游文件的 SHA-256。

手动重新打包时先编译 Windows x64 扩展，运行 `scripts/package_runtime.py`。新包必须发布为对应版本的 GitHub Release 附件，并同步更新 SHA-256 清单。发布脚本为 `scripts/publish_runtime.ps1`。

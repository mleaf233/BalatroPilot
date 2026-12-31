# 模型文件

在仓库根目录运行 `Setup.cmd`，安装器会下载所选模型并验证 SHA-256。

- JimboMind v2 权重来自 [JimboMind v2 Release](https://github.com/qiyi71w/JimboMind/releases/tag/v2)。
- U33550 权重和配置来自 [balatro-ai](https://github.com/WalterSumbon/balatro-ai) 的 `balatro_v4_mod_bundle`。

Windows x64 原生推理包通过 BalatroPilot GitHub Release 单独分发，**不进入 Git 版本管理**。首次安装需要网络，并会自动建立项目专用 Python 环境。

默认目录如下。模型权重由 `.gitignore` 排除。

```text
models/
├── jimbomind-v2.pt
└── u33550/
    ├── model_ema.pt
    ├── model_config.json
    └── id_mappings.json
```

自定义 JimboMind 路径可以设置环境变量 `JIMBOMIND_MODEL`，或运行 CLI 时使用 `--weights`。更完整的技术说明见[运行时准备](../runtime/README.md)。

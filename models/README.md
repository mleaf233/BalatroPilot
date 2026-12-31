# 本机模型目录

BalatroPilot 默认从本目录读取所有模型数据。相邻 JimboMind 和 balatronet 项目只提供运行代码和原生模块。模型文件已被 Git 忽略，换机器时请单独复制所需文件。

```text
models/
├── jimbomind-v2.pt
├── stellar-19/best.pt
├── stellar-25/round-000009.pt
├── stellar-26/
│   ├── cloud/stellar26-R805-p01.pt
│   ├── growth.pt
│   └── value.pt
└── u33550/
    ├── model_ema.pt
    ├── model_config.json
    └── id_mappings.json
```

只使用 JimboMind 时只需第一份文件。Stellar R805 P01 使用全部五份 Stellar 权重，会校验每份权重的哈希和版本。U33550 的三个数据文件来自 `balatro-ai/balatro_v4_mod_bundle`。将它们一起放入本项目的 `models/u33550`。运行时由 `balatronet/models/v4` 提供，包含推理代码和专用 Jackdaw。

旧版使用 `models/v4`。升级时将 BalatroPilot 中的这个目录改名为 `models/u33550`，保留相邻 balatronet 项目中的运行时目录名。若已显式指定旧文件路径，请同步更新。

## 指定其他主权重

路径优先级从高到低排列。

1. `Pilot.cmd check` 或 `Pilot.cmd serve` 的 `--weights` 参数。相对路径从调用命令的当前工作目录解析。
2. `JIMBOMIND_MODEL` 环境变量，仅对 JimboMind 生效。
3. `profiles/<配置名称>.local.toml` 中的 `runtime.weights`。
4. 随项目提供的 `profiles/<配置名称>.toml` 中的 `runtime.weights`。

U33550 使用 `profiles/u33550.local.toml`，并兼容旧的 `profiles/v4.local.toml`。两个文件中同名的设置以新文件为准。

环境变量和 TOML 中的相对路径从 BalatroPilot 根目录解析。要长期指定其他文件，可新建 `profiles/jimbomind-v2.local.toml`，写入以下内容。

```toml
[runtime]
weights = "D:/Models/custom.pt"
```

指定 U33550 主权重时请一并准备同目录的两个 JSON 文件。指定 Stellar 主权重时，四份辅助权重仍按上方布局放在本目录，主权重仍需通过 R805 P01 校验。缺少文件时不会自动使用外部仓库里的副本。

运行 `Pilot.cmd models` 检查文件，使用 `Pilot.cmd check --model u33550` 等命令验证推理引擎。更新文件或更改路径后请重启对应的顾问服务。

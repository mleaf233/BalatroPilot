# JimboMind 原生接口

本机 JimboMind 已经实现实时接口，并且已有编译后的模块，可以直接运行 `Pilot.cmd check`。这里的补丁用于在未适配的上游源码上复现构建，不会在顾问启动时修改任何源代码。

上游基线为 JimboMind 的 `3264659a72ab91ff7c2c6c2c4cbcac0bcef9a4bff7df3074bf9ff6fafd3b054b`。在保持相邻目录结构的情况下，从 BalatroPilot 根目录执行以下步骤。仅在干净的基线上应用一次补丁，检查失败时先确认是否已适配或上游有变化。

```powershell
git -C ..\JimboMind apply --check ../BalatroPilot/runtime/jimbomind-live.patch
git -C ..\JimboMind apply ../BalatroPilot/runtime/jimbomind-live.patch
uv sync --locked --extra jimbomind
$env:PYO3_PYTHON = (Resolve-Path .venv\Scripts\python.exe).Path
cargo build --locked --release --manifest-path ..\JimboMind\native\Cargo.toml
Copy-Item ..\JimboMind\native\target\release\jimbomind_native.dll ..\JimboMind\native\target\release\jimbomind_native.pyd
.\Pilot.cmd check
```

使用 Rust 工具链和 Windows C++ 构建工具。首次构建需要能够获取 Cargo.lock 引用的依赖。缺失 .pyd 时会自动尝试构建。已有 .pyd 而源码有更新时，请退出相关模型服务再重建。程序会检查 Table.template、live_view 和 live_action，模型输入版本由上游 net.load 检查。

将权重放在 BalatroPilot 项目的 models/jimbomind-v2.pt。JIMBOMIND_HOME 和 BALATRONET_HOME 只设置外部运行时代码目录。配置中的 runtime.home 和 runtime.weights 分别从 BalatroPilot 根目录解析，均可使用绝对路径。单次替换主权重可在 check 或 serve 时传入 --weights。详细的文件布局和覆盖顺序见 [模型文件](../models/README.md)。

本项目已独立维护快照转换和动作解码，不需要上游旧版的 own/live.py。请保留 JimboMind 的原生模拟器及 own/net.py。

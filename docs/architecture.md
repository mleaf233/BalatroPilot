# 0.1.0 架构和兼容约定

## 模块边界

- 游戏只加载 mod/BalatroPilot。Lovely 将 Lua 模块注册到 balatropilot 命名空间，advisor.lua 在主入口后安装回调。Steamodded 配置页和局内设置复用同一组控件。
- snapshot.lua 生成公开局面，jimbo.lua 按需补充字段、验证卡牌重排和等待操作结果。actions.lua 供托管和回放共享，检查阶段、目标、强制选牌及按钮状态。
- Python 入口在 src/balatropilot。registry.py 读取 profiles 和本机覆盖文件。适配器实现 advise_snapshot(board, rejected, *, episode) 和 close()，可选提供 record()。添加新引擎时在注册表加入明确的加载器，定义兼容的模式名和 Lua 侧能力。
- JimboMind 在独立工作进程中调用 Rust 引擎和 Torch 模型。BalatroNet 适配器按需调用外部项目已有的模型加载与决策接口。每次只运行一个模型，启动锁置于数据目录。新模型采用不同的游戏动作、布局或评估字段时需要同步扩展游戏端。
- 核心安装逻辑和回放播放器不导入推理库。可选 importer.py 仅在转换求解器 JSON 时需要 Jackdaw。

## 文件通信

继续读写旧版兼容格式，数据根目录名改为 BalatroPilot。Lua 向 request.json 写入 token、board 和可选的 rejected 数组。token 标记当前请求，末段之前为本局标识。Python 忽略未写完的 JSON，发布前再检查一次请求号，Lua 也只读取匹配请求号的回复。alive.txt 用独立线程更新，mode.txt 在策略加载成功后写入。

reply.txt 依次包含请求号、动作、对象索引、手牌位置、牌型和预估分数，字段间用竖线分割。对象和手牌从 1 开始，0 表示没有对象，短横线表示缺省。JimboMind 使用 L 后缀携带手牌和小丑牌的目标顺序。U33550 沿用 `|V4|` 后缀携带千分制通关预测，部分 Stellar 模型使用 G26 后缀。解析动作时只接受允许的动作类型。

## U33550

模型来源为 `balatro-ai` 项目（本机核对版本 `c2565fe31f2578b60cf87d4b9fc713a433b516ce`）的 `balatro_v4_mod_bundle`。原始 `model_ema.pt` 的 SHA-256 为 `325f1db617e9fd53db23c1c2f1f09433fd06a3326489f9d9c4008b444a753f9c`。网络类名保留上游使用的 V4 架构名。权重和两个 JSON 配置文件从同一目录加载，启动时检查动作表以及 Jackdaw 的局面编码、合法动作和逐牌预览接口。

BalatroPilot 使用公开局面重建 Jackdaw 状态。原项目的 RedDeckAI 使用 BalatroBot 快照，能保留部分公开局面缺少的历史计数。两边的可执行动作也受各自游戏端约束。对比推理时，需让两边使用相同的公开局面、注级和跨步记忆。新服务写入的 `mode.txt` 和新增战绩使用 `U33550`，Lua 读取旧服务标识和历史记录时将 `V4` 归入同一模型。

本机验证使用 `RedDeckAI/autoplay.py` 的 `decide` 作为参照。对 15 个原版牌组和 8 个注级的选盲注及首手分别推理（Jackdaw 种子 `SAMPLE`），再用 `balatronet.episodes.environment()` 以种子 `10000002` 运行 262 步。每一步按 BalatroPilot 的建议推进，参照实现读取相同进度的完整模拟器状态。502 次比较的观测、动作、跨步记忆和预测值一致（预测值容差 0.000001）。这一结果只覆盖以上样本。

## 本地路线

routes 下每份 TSV 的首行记录版本、种子、牌组、注级和步骤数。BNR1 记录局面、动作、对象和目标牌身份，BNR2 还记录三块牌区的顺序。route.lua 仅解析数据，不执行回放内的代码。recorder.lua 在游戏回调中记录操作，将进行中的动作和参与的模型标识随存档保存。读取旧存档时会在内存中转换记录字段。library.lua 只在选择回放时读取完整文件。

手动胜局沿用 manual- 文件名前缀，顾问执行过操作的胜局使用 ai-<模型编号>- 前缀，多模型共同参与时编号为 mixed。其余字段依次为种子、时间戳、序号。两个来源共享 BNR2 格式和牌序恢复逻辑。进入回放时取消本局记录，避免重复收录。自动保存开关沿用 manual-wins.txt。

当前不提供任意跳转、游戏内热切换模型或远程服务。

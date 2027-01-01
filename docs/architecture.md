# 0.1.0 架构和兼容约定

## 模块边界

- 游戏只加载 mod/BalatroPilot。Lovely 将 Lua 模块注册到 balatropilot 命名空间，advisor.lua 在主入口后安装回调。Steamodded 配置页和局内设置复用同一组控件。
- snapshot.lua 生成公开局面，jimbo.lua 按需补充字段、验证卡牌重排和等待操作结果。actions.lua 供托管和回放共享，检查阶段、目标、强制选牌及按钮状态。
- Python 入口在 src/balatropilot。registry.py 读取 profiles 和本机覆盖文件。适配器实现 advise_snapshot(board, rejected, *, episode) 和 close()，可选提供 record()。添加新引擎时在注册表加入明确的加载器，定义兼容的模式名和 Lua 侧能力。
- 两个模型都通过 adapters/worker.py 在独立进程中加载。启动、推理默认分别限时 30 秒、38 秒，超时后销毁进程，下一次请求重新启动。JimboMind 调用 Rust 引擎和 Torch 模型。U33550 适配器加载安装器部署的 Jackdaw 和 balatro-ai 推理实现。每次只运行一个模型，启动锁置于数据目录。新模型采用不同的游戏动作、布局或评估字段时需要同步扩展游戏端。
- 核心安装逻辑和回放播放器不导入推理库。可选 importer.py 仅在转换求解器 JSON 时需要 Jackdaw。

## 顾问通信

- 默认使用本机 `127.0.0.1:27841` 的 TCP 长连接，两端开启 `TCP_NODELAY`。跨设备使用 [HTTPS](remote.md)。网络请求由 `network.lua` 在 LÖVE 工作线程中收发，主线程通过 `transport.lua` 的非阻塞队列取结果。新回复在下一帧触发局面复核，保留两次快照确认和动作防重。回放不需要服务。
- 每个服务实例只接受一个活跃会话。客户端空闲 4 秒发一次心跳，服务端会话空闲 15 秒过期。模型执行期间独占会话，其他请求会收到忙碌响应。游戏等待决策的上限是 45 秒。断线时暂停托管，清除待执行动作。重连后重新采集，玩家手动恢复托管。
- 本机用换行分帧，远程用 `POST /v1/advisor` 的正文分帧，携带 `Authorization: Bearer <访问密钥>`。HTTPS 支持复用连接，实际复用取决于客户端。每次握手发送 `BP1`，返回 `BP1|模型名|会话号`。后续发送 `会话号 ping`、`会话号 bye` 或 `会话号 已采纳的上一请求号 JSON`。首次请求用 `-` 表示尚未采纳回复。
- JSON 最多 2,000,000 字节，包含 `token`、`board` 和可选的 `rejected`、`max_speed`。请求号最后一段之前为本局标识。同一会话重复发送最近一次请求号时复用回复。会话变化或上一请求未被采纳时，U33550 重置跨步记忆。
- 回复依次包含请求号、动作、对象索引、手牌位置、牌型和预估分数，用竖线分割。对象和手牌从 1 开始，0 表示没有对象，短横线表示缺省。JimboMind 的 `L` 后缀指定手牌和小丑顺序，U33550 的 `V4` 后缀携带千分制通关预测。Lua 校验请求号、当前局面和动作白名单。
- 旧版文件通信仅供兼容和调试。退出游戏，将存档目录下的 `BalatroPilot/connection.txt` 内容替换为单行 `files`，运行 `Pilot.cmd serve --files`。该模式沿用 `request.json`、`reply.txt`、`alive.txt` 和 `mode.txt`。本机服务记录模型耗时与回复，HTTPS 服务不写牌局诊断或逐步日志。

### 测量延迟

在装有 LÖVE 的开发环境执行以下命令，将路径换成本机的控制台程序和快照文件。

```powershell
python scripts/benchmark_transport.py request.json --love C:\love\lovec.exe --count 1000
python scripts/benchmark_transport.py request.json --love C:\love\lovec.exe --count 100 --model u33550
```

第一条使用固定回复，第二条加载模型。测试使用临时目录与随机回环端口，预热 10 次后统计 P50、P95、P99。每次更换对局编号以避开相同局面缓存。计时包含 LÖVE 队列、TCP 收发和服务处理，不含快照生成、帧调度或游戏动画。

## U33550

模型来源为 `balatro-ai` 项目（本机核对版本 `c2565fe31f2578b60cf87d4b9fc713a433b516ce`）的 `balatro_v4_mod_bundle`。原始 `model_ema.pt` 的 SHA-256 为 `325f1db617e9fd53db23c1c2f1f09433fd06a3326489f9d9c4008b444a753f9c`。网络类名保留上游使用的 V4 架构名。权重和两个 JSON 配置文件从同一目录加载，启动时检查动作表以及 Jackdaw 的局面编码、合法动作和逐牌预览接口。

BalatroPilot 使用公开局面重建 Jackdaw 状态。原项目的 RedDeckAI 使用 BalatroBot 快照，能保留部分公开局面缺少的历史计数。两边的可执行动作也受各自游戏端约束。对比推理时，需让两边使用相同的公开局面、注级和跨步记忆。服务握手和新增战绩使用 `U33550`，Lua 读取旧服务标识和历史记录时将 `V4` 归入同一模型。

本机验证使用 `RedDeckAI/autoplay.py` 的 `decide` 作为参照。对 15 个原版牌组和 8 个注级的选盲注及首手分别推理（Jackdaw 种子 `SAMPLE`），再用 `balatronet.episodes.environment()` 以种子 `10000002` 运行 262 步。每一步按 BalatroPilot 的建议推进，参照实现读取相同进度的完整模拟器状态。502 次比较的观测、动作、跨步记忆和预测值一致（预测值容差 0.000001）。这一结果只覆盖以上样本。

## 本地路线

routes 下每份 TSV 的首行记录版本、种子、牌组、注级和步骤数。BNR1 记录局面、动作、对象和目标牌身份，BNR2 还记录三块牌区的顺序。route.lua 仅解析数据，不执行回放内的代码。recorder.lua 在游戏回调中记录操作，将进行中的动作和参与的模型标识随存档保存。读取旧存档时会在内存中转换记录字段。library.lua 只在选择回放时读取完整文件。

手动胜局沿用 manual- 文件名前缀，顾问执行过操作的胜局使用 ai-<模型编号>- 前缀，多模型共同参与时编号为 mixed。其余字段依次为种子、时间戳、序号。两个来源共享 BNR2 格式和牌序恢复逻辑。进入回放时取消本局记录，避免重复收录。自动保存开关沿用 manual-wins.txt。

胜局写入前先冻结种子、牌组、注级和操作内容。写盘失败后在 1、2、4 秒间隔后自动重试，仍未保存时暂停连续开局，打开回放库可手动重试。待写入数据不跨游戏进程保存。

当前不提供回放任意跳转或游戏内热切换模型。

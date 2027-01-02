# 远程 AI

一台 Windows x64 电脑运行一个模型，电脑、手机和平板可同时进行各自的牌局。作为服务端的电脑不需要 Balatro、Lovely 或图形启动器。手机使用 h-launcher 加载独立 Mod 包即可。

## 同一 Wi-Fi

1. 先关闭已有的顾问服务。在电脑上双击 `Start-JimboMind.cmd` 或 `Start-U33550.cmd`。首次启动按提示准备模型，可选国内镜像。
2. 选 **2 局域网**。若有多张网卡，选连接同一路由器的 Wi-Fi 或以太网网卡。只允许受信任的专用网络通过防火墙。
3. 等待「已就绪」，将 `lan://` 开头的整行连接码私下复制到手机。保持脚本窗口打开。
4. 在手机或其他电脑的游戏内打开「设置 → AI 连接 → 连接远程 AI」（电脑端为「远程 AI」），点「粘贴连接码」，核对 IP 和端口后确认。看到「已连接 / 局域网 AI」即可使用。
5. 在运行脚本的电脑上玩时，选择「本机 AI」，无需粘贴连接码。

**重启后连接码相同是正常的。** 同一用户重启服务或切换模型时，默认会复用局域网密钥。只要电脑的 IP、端口和密钥都没变，其他设备就能继续用原来的码。同一 Wi-Fi 下的不同电脑各自生成密钥。

**连不上时**，确认两台设备在同一子网，关闭访客网络的设备隔离或改用家庭 Wi-Fi。检查电脑防火墙是否允许该专用网络访问 TCP 27842。电脑 IP 变化后，请点「更换服务器」粘贴新码。

## 脚本参数

两个脚本参数相同。双击后按回车默认选本机。也可以在脚本所在目录用 PowerShell 直接启动。

```powershell
.\Start-JimboMind.cmd local
.\Start-U33550.cmd lan
.\Start-JimboMind.cmd lan --bind 192.168.1.25 --port 27842 --max-clients 8
```

本机模式会安装或更新 Mod。局域网和公网模式只更新已由安装器管理的 Mod，未安装时直接运行 AI。更新后请完整重启游戏。局域网有多张网卡时可用 `--bind` 指定本机内网 IP。

默认最多同时连接 4 个客户端，远程模式为本机预留 1 个名额。要让 4 台远程设备同时玩，可加 `--max-clients 5`。本机模式允许 1–64 个名额，远程模式允许 2–64 个。在 Windows 脚本窗口按 S 查看连接和最近推理耗时。

## 公网 HTTPS

选 **3 公网 HTTPS**，按提示输入对外域名或 IP、客户端信任的 PEM 证书链路径和证书私钥路径。也可直接运行以下命令。

```powershell
.\Start-JimboMind.cmd public --address ai.example.com --cert "C:\tls\fullchain.pem" --key "C:\tls\privkey.pem" --port 8443
```

公网模式默认同时提供本机和 HTTPS 入口。如需额外开启局域网入口，追加 `--lan-bind 192.168.1.25`，将示例地址换成本机内网 IP。脚本会分别显示公网和局域网连接码。

脚本检查证书有效期、域名或 IP 以及私钥，默认监听所有 IPv4 网卡的 TCP 8443。可用 `--bind` 限定地址。自行配置公网路由、防火墙及必要的端口转发，保持对外和监听端口一致。**不要转发本机 27841 或局域网 27842。** 游戏端粘贴 `https://` 开头的整行连接码。请勿分享证书私钥。

## 密钥和会话

- 连接码包含地址和访问密钥。脚本分别在 `%USERPROFILE%\.balatropilot\lan.key` 和 `public.key` 生成并复用密钥。只在交互终端显示完整连接码，重定向输出时仅显示地址和文件路径。
- 如需轮换，停止服务，移走对应的密钥文件后重新启动，重新配对。也可以用 `Pilot.cmd keygen 路径` 生成新文件，用 `--access-file 路径` 指定。玩家包的 `Pilot.cmd` 在 `resources` 下。已有 HTTPS 部署可继续用 `Pilot.cmd serve --https IP --cert PEM --key PEM --access-file FILE`。
- 只连接可信电脑。服务端接收公开局面及被拒绝的动作。游戏在存档目录的 `BalatroPilot/connection.txt` 明文保存连接码，其他模组可能读取。使用后清空剪贴板，分享存档前点「断开连接」或切回本机。
- 各设备的推理记忆、回放和战绩独立。主动断开会释放名额，失去心跳的空闲会话在 15 秒后释放。断线会暂停托管，重连后需手动恢复。网络延迟来自心跳，上次响应包含推理和游戏更新等待。回放可离线使用。

## English

Run either model script on a Windows x64 PC. First run prepares the model. **1 Local** (Enter) installs the mod on that PC. **2 LAN** and **3 Public HTTPS** need no game or launcher on the host.

**LAN** — Choose the adapter connected to the same router as the phone. Allow TCP 27842 on your trusted private network only. Keep the window open and privately copy the whole `lan://` line. Use the standalone mod on the phone. Open **Settings → AI connection → Connect to remote AI → Paste connection code**, verify the address and connect. On the host PC choose **Local AI**. On other PCs choose **Remote AI**. If needed, check subnet, guest isolation and firewall settings. The same user can restart the service or switch models without pairing again. Paste a new code if the host IP, port or access key changes.

**Multiple players** — The host and remote devices can play at once. Four slots are available by default, including one reserved for the host. Use `--max-clients 8` for eight slots. Press S in the Windows console for connection details. LAN and public modes update an existing managed mod. Restart the game after updates.

**Public HTTPS** — Supply the hostname or IP, a client-trusted PEM chain and its private key. The default is all IPv4 interfaces on TCP 8443. Configure routing and firewall access yourself. Share only the `https://` code. Never forward ports 27841 or 27842. See the PowerShell examples above for both scripts. Use `--bind` for a specific interface. To also offer LAN access, add `--lan-bind 192.168.1.25` with your private IP.

**Privacy** — Each mode reuses its own access key in `%USERPROFILE%\.balatropilot`. Move the corresponding key file and restart to rotate it. The console hides secrets when redirected. The host receives the public board and rejected moves. The game stores the code in plain text in `BalatroPilot/connection.txt` under the save directory. Clear the clipboard and disconnect before sharing saves. Idle sessions expire after 15 seconds without a heartbeat. Resume autoplay manually after reconnecting. Replays work offline.

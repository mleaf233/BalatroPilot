# 远程 AI

模型在 Windows x64 主机运行。游戏端只需要能加载 BalatroPilot 的 Lovely 环境，以及 LÖVE 线程和支持 POST 的 `https` 模块。使用 h-launcher 时安装独立 Mod 包即可，无需修改启动器。

## 玩家连接

1. 向服务提供者索取连接码，格式为 `https://ai.example.com:8443 访问密钥`。只使用你信任的服务器。
2. 复制整行，在游戏内打开「设置 → AI 连接」，选择「远程 AI」或手机上的「连接远程 AI」。
3. 点击「粘贴连接码」，核对服务器地址后点「确认连接」。状态变为「已连接」后，回到牌桌即可开启托管。
4. 选择「更换服务器」可重新粘贴连接码。「断开连接」或切到「本机 AI」会清除保存的远程密钥。回放无需联网。

「网络延迟」来自空闲时的心跳往返，「上次响应」还包含模型推理和等待游戏更新的时间。暂时没有测量结果时显示 `--`。

远程模式会把公开局面和被拒绝的动作发给服务端。连接信息以明文保存在游戏存档目录的 `BalatroPilot/connection.txt`，其他能读取存档的模组也能看到。请清空剪贴板，分享存档前清除密钥。

## 搭建服务

1. 先用 Windows 启动器安装所需模型，再关闭本机顾问。在玩家包的 `resources` 目录或源码根目录打开 PowerShell。
2. 准备可从外网到达的主机、域名、与域名匹配且客户端信任的 TLS 证书链及私钥。示例使用 TCP 8443，请按需配置防火墙和端口转发。请勿转发本机 TCP 27841。
3. 在私人目录生成访问密钥，只需生成一次。替换下面的证书路径并启动服务。

```powershell
.\Pilot.cmd keygen "$HOME\pilot-access.key"
.\Pilot.cmd serve --model jimbomind-v2 --https 0.0.0.0 --port 8443 --cert C:\tls\fullchain.pem --key C:\tls\privkey.pem --access-file "$HOME\pilot-access.key"
```

如需 U33550，改用 `--model u33550`。使用下列命令将域名和访问密钥复制到剪贴板，通过私密渠道传给游戏端。请勿发送证书私钥。

```powershell
Set-Clipboard ("https://ai.example.com:8443 " + (Get-Content -Raw "$HOME\pilot-access.key").Trim())
```

一个服务同时供一局使用。出现「AI 正在使用中」时，请断开原设备，或等旧会话空闲 15 秒。断网会暂停托管，恢复后需手动开启。若密钥泄露，用新文件生成密钥并重启服务。旧环境提示缺少 h11 时，请用启动器「修复安装」。

## English

**Players** can use the standalone mod with Lovely, LÖVE threads and a POST-capable `https` module. Copy the entire line supplied by a trusted host, formatted as `https://ai.example.com:8443 ACCESS_KEY`. Open **Settings → AI connection**, choose **Remote AI** or **Connect to remote AI**, then **Paste connection code**. Check the address and select **Connect**. Wait for **Connected** before resuming play. **Change server** lets you paste a new code. **Disconnect** or **Local AI** removes the saved key.

**Network delay** measures an idle heartbeat round trip. **Last reply** includes inference and the wait for a game update. A dash means no sample is available yet.

The host receives the public board and rejected moves. Replays stay on the device. The game stores the key in plain text in `BalatroPilot/connection.txt` inside the save directory. Other mods may be able to read it. Clear your clipboard and remove the key before sharing saves.

**Hosts** should install a model on Windows x64, stop the local advisor and open PowerShell in the player's `resources` folder or the source root. Use the commands above to generate a private access key once and start the server. Substitute your own domain, trusted certificate chain and private key paths. Allow TCP 8443 through the firewall and configure forwarding as needed. Keep port 27841 local. Share only the HTTPS address and access key privately. To rotate credentials, generate a new access file and restart the server.

One active session is allowed per server. A disconnected session expires after 15 idle seconds. Resume autoplay manually after reconnecting. Use **Repair** to install h11 in older environments.

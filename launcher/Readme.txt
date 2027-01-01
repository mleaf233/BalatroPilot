BalatroPilot  |  Windows x64

完整解压到可写文件夹，保留 resources 目录。关闭游戏后双击 BalatroPilot.exe。
第一次建议选择 JimboMind v2。点击“安装并启动”，首次准备 AI 需要网络连接。
下载慢可勾选“国内镜像加速”，优先使用阿里云和 gh-proxy.com，失败时回退到官方源。
若提示需要微软 VC++ x64 运行库，请按安装窗口提示操作。仅回放无需安装该运行库。
如果未找到游戏，选择 Steam 游戏目录中的 Balatro.exe。缺少 Lovely 时会先询问。
游戏中按 F10 开关托管，F6 查看回放。托管会影响存档，默认只显示建议。
也可以直接运行 Start-JimboMind.cmd 或 Start-U33550.cmd，选择本机、局域网或公网 HTTPS。
运行脚本的电脑选「本机 AI」，其他设备可同时玩。在其他设备的游戏「设置 → AI 连接 → 远程 AI」粘贴整行连接码，核对地址后确认。详见 Remote.md。
退出游戏后本机顾问会自动停止。卸载模组会保留设置、回放和 Lovely。
如需清理下载的模型和环境，退出启动器后删除解压文件夹即可。

Extract the entire archive to a writable folder. Keep resources next to BalatroPilot.exe.
Close Balatro, open BalatroPilot.exe, choose a model and click Install and play.
If prompted, locate Balatro.exe. Lovely installation requires confirmation.
First-time AI setup requires internet. Replays only skips AI downloads.
Use China mirrors tries Aliyun and gh-proxy.com, then falls back to official sources.
Follow the Microsoft VC++ x64 setup prompts if requested. Replays only skips this step.
F6 opens replays. F10 toggles autoplay, which affects your save.
Run Start-JimboMind.cmd or Start-U33550.cmd for local, LAN or public HTTPS mode.
On the host PC choose Local AI. To play on other devices at the same time, paste the full code under Settings → AI connection and verify the address. See Remote.md.
Removing the mod keeps Lovely, preferences and replays. To remove AI downloads,
close the launcher and delete the extracted folder.

using System;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Net.Http;
using System.Text.Json;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using Microsoft.Win32;

namespace Pilot;

internal record Preferences(string Game, string Model, bool Chinese, bool AutoStart, bool Mirror=false);

public partial class MainWindow : Window
{
    readonly Player player;
    string game="";
    bool zh=CultureInfo.CurrentUICulture.TwoLetterISOLanguageName=="zh";
    bool initialized;
    CancellationTokenSource? session;
    Process? advisor;
    readonly System.Windows.Forms.NotifyIcon tray=new();
    string Key=>Replay.IsChecked==true ? "replay" : Other.IsChecked==true ? "u33550" : "jimbomind-v2";
    string T(string cn,string en)=>zh?cn:en;

    [STAThread]
    public static int Main(string[] args)
    {
        var root=AppContext.BaseDirectory;
        if(Directory.Exists(Path.Combine(root,"resources","mod"))) root=Path.Combine(root,"resources");
        var app=new Application();
        bool smoke=args.Length==1 && args[0]=="--self-test";
        string save=smoke ? Directory.CreateTempSubdirectory("BP-check-").FullName :
            Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData),"Balatro");
        var player=new Player(root,save);
        try {
            Directory.CreateDirectory(player.Data);
            using var mutex=new Mutex(true,smoke?null:@"Local\BalatroPilot.Launcher",out var first);
            if(!first) { MessageBox.Show("BalatroPilot 已在运行，请检查系统托盘。\nCheck the system tray.","BalatroPilot"); return 0; }
            var window=new MainWindow(player);
            if(smoke) {
                try { window.Verify(); }
                finally { Directory.Delete(save,true); }
                return 0;
            }
            return app.Run(window);
        } catch(Exception e) {
            if(smoke) Console.Error.WriteLine(e);
            else MessageBox.Show("请完整解压到可写文件夹。\nExtract the entire ZIP to a writable folder.\n"+e.Message,"BalatroPilot");
            return 1;
        }
    }
    internal MainWindow(Player p)
    {
        player=p;
        InitializeComponent();
        Preferences? prefs=null;
        try { if(File.Exists(p.Settings)) prefs=JsonSerializer.Deserialize<Preferences>(File.ReadAllText(p.Settings)); }
        catch(Exception e) { p.Write(e.Message); }
        try { game=Player.ValidGame(prefs?.Game??"") ? prefs!.Game : Player.FindGame(); }
        catch(Exception e) { p.Write(e.Message); }
        zh=prefs?.Chinese??zh;
        Auto.IsChecked=prefs?.AutoStart??true;
        Mirror.IsChecked=player.UseMirror=prefs?.Mirror??false;
        (prefs?.Model switch {"replay"=>Replay,"u33550"=>Other,_=>Jimbo}).IsChecked=true;
        initialized=true;
        Refresh();
        tray.Icon=System.Drawing.Icon.ExtractAssociatedIcon(Environment.ProcessPath!);
        tray.Text="BalatroPilot";
        tray.Click+=(_,_)=>Dispatcher.Invoke(RestoreWindow);
        StateChanged+=(_,_)=>{
            if(WindowState==WindowState.Minimized && advisor!=null) {tray.Visible=true; Hide();}
        };
        Closing+=(_,e)=>{
            if(session==null) return;
            e.Cancel=true;
            if(Confirm(T("停止本次任务并关闭启动器？游戏将保持运行。","Stop this session and close the launcher? Your game will stay open."))) {
                closePending=true;
                session.Cancel();
            }
        };
        Closed+=(_,_)=>tray.Dispose();
    }
    bool closePending;
    void RestoreWindow() {tray.Visible=false; Show(); WindowState=WindowState.Normal; Activate();}
    bool Confirm(string message)=>MessageBox.Show(this,message,Title,MessageBoxButton.YesNo,MessageBoxImage.Question,MessageBoxResult.No)==MessageBoxResult.Yes;
    void Save()
    {
        player.UseMirror=Mirror.IsChecked==true;
        try {File.WriteAllText(player.Settings,JsonSerializer.Serialize(new Preferences(game,Key,zh,Auto.IsChecked==true,player.UseMirror)));}
        catch(Exception e) {player.Write(e.Message);}
    }
    void Refresh()
    {
        if(!initialized) return;
        bool found=Player.ValidGame(game), loader=Player.HasLoader(game);
        bool installed=File.Exists(Path.Combine(player.Mod,".balatropilot"));
        bool run=Auto.IsChecked==true;
        Lang.Content=T("English","简体中文");
        Browse.Content=T("选择游戏","Locate game");
        GameStatus.Text=(found ? "Balatro  ✓" : T("未找到游戏","Game not found"))+
            (found ? (loader?T("    Lovely 加载文件已找到","    Loader file found"):T("    缺少 Lovely","    Lovely missing")):"")+
            (installed?T("    模组已安装","    Mod installed"):T("    模组待安装","    Mod not installed"));
        PathLabel.Text=found?game:T("请选择游戏文件夹中的 Balatro.exe","Select Balatro.exe in the game folder.");
        PathLabel.ToolTip=PathLabel.Text;
        ModesTitle.Text=T("选择游玩方式","Choose how to play");
        JDetail.Text=T("推荐  ·  操作建议、自动托管、胜率和过盲率","Recommended  ·  Advice, autoplay, win and blind odds");
        UDetail.Text=T("操作建议、自动托管和胜率","Advice, autoplay and win odds");
        ReplayTitle.Text=T("仅回放","Replays only");
        ReplayDetail.Text=T("无需模型或 Python，局内按 F6 打开回放库","No AI downloads. Press F6 during a run to open replays.");
        string Badge(string key)=>player.HasModel(key)?T("已安装","Installed"):T("待安装","Install");
        JStatus.Text=Badge("jimbomind-v2");
        UStatus.Text=Badge("u33550");
        Auto.Content=T("就绪后自动启动游戏","Start Balatro when ready");
        Mirror.Content=T("国内镜像加速","Use China mirrors");
        Mirror.ToolTip=T("优先使用阿里云和 gh-proxy.com，失败时回退到官方源。","Try Aliyun and gh-proxy.com first, then fall back to official sources.");
        Repair.Content=T("修复安装","Repair");
        Logs.Content=T("查看日志","Logs");
        Routes.Content=T("回放目录","Replays");
        Updates.Content=T("检查更新","Updates");
        Remove.Content=T("卸载模组","Remove mod");
        Remove.IsEnabled=installed && session==null;
        bool need=!installed || !loader || !player.HasModel(Key) || (Key!="replay" && !Player.HasVcRuntime());
        Primary.Content=!found?Browse.Content:need?(run?T("安装并启动","Install and play"):T("安装组件","Install")):
            run?T("启动游戏","Play Balatro"):Key=="replay"?T("同步模组","Sync mod"):T("启动顾问","Start advisor");
        Status.Text=Player.GameRunning()?T("游戏正在运行，请先保存并退出游戏。","Save and exit Balatro before installing or starting a new session."):
            !loader && found?T("安装 Lovely 前会先征得你的同意。","You will be asked before installing Lovely."):
            Key=="replay"?T("仅安装游戏模组，保留现有战绩与回放。","Only the mod is installed. Existing replays are preserved."):
            need?T("首次安装需要联网。完成后会记住你的选择。","First setup requires internet. Your selection will be saved."):
            T("游戏退出后，本次启动的顾问会自动关闭。","The advisor stops when Balatro exits.");
    }
    void ModeChanged(object sender,RoutedEventArgs e) { if(initialized) {Save(); Refresh();} }
    void SwitchLanguage(object sender,RoutedEventArgs e) {zh=!zh; Save(); Refresh();}
    void PickGame(object sender,RoutedEventArgs e)
    {
        var dialog=new OpenFileDialog{Filter="Balatro|Balatro.exe",CheckFileExists=true};
        if(dialog.ShowDialog(this)==true && Player.ValidGame(dialog.FileName)) {game=dialog.FileName; Save(); Refresh();}
    }
    void Open(string path)
    {
        try { Process.Start(new ProcessStartInfo(path){UseShellExecute=true}); }
        catch(Exception e) {Status.Text=e.Message;}
    }
    void OpenLogs(object sender,RoutedEventArgs e) {player.Write("Log opened"); Open(player.Log);}
    void OpenRoutes(object sender,RoutedEventArgs e)
    {
        try { Open(Directory.CreateDirectory(Path.Combine(player.Data,"routes")).FullName); }
        catch(Exception ex) {Status.Text=ex.Message;}
    }
    async void CheckUpdates(object sender,RoutedEventArgs e)
    {
        Updates.IsEnabled=false;
        try {
            using var req=new HttpRequestMessage(HttpMethod.Get,"https://api.github.com/repos/mleaf233/BalatroPilot/releases");
            req.Headers.UserAgent.ParseAdd("BalatroPilot/0.1");
            using var response=await Player.Web.SendAsync(req);
            response.EnsureSuccessStatusCode();
            using var json=JsonDocument.Parse(await response.Content.ReadAsStringAsync());
            var version=typeof(MainWindow).Assembly.GetName().Version!;
            foreach(var r in json.RootElement.EnumerateArray()){
                var tag=r.GetProperty("tag_name").GetString();
                if(!r.GetProperty("prerelease").GetBoolean() && Version.TryParse(tag?.TrimStart('v'),out var v) && v>version){
                    if(Confirm(T("发现新版，打开下载页？","Update available. Open downloads?")+" "+tag)) Open(Player.Repo+"/releases");
                    return;
                }
            }
            MessageBox.Show(this,T("未发现更高版本的正式发布。","No newer stable release found."),Title);
        } catch(Exception ex) {player.Write(ex.Message); Status.Text=T("无法检查更新，请检查网络。","Could not check updates. Check your connection.");}
        finally {Updates.IsEnabled=true;}
    }
    bool CanStart()
    {
        if(Player.GameRunning()) { Status.Text=T("请先保存并退出 Balatro。","Save and close Balatro first."); return false; }
        if(player.Busy()) { Status.Text=T("已有顾问运行，请先关闭旧顾问。","Close the running advisor first."); return false; }
        return true;
    }
    void Uninstall(object sender,RoutedEventArgs e)
    {
        if(!CanStart() || !Confirm(T("将 BalatroPilot 移至备份？保留 Lovely、模型、设置和回放。","Move the mod to backups? Lovely, models, settings and replays will be kept."))) return;
        try {player.Archive(); Refresh(); Status.Text=T("模组已移至备份。","Mod moved to backups.");}
        catch(Exception ex){Status.Text=ex.Message;}
    }
    void Run(object sender,RoutedEventArgs e)
    {
        if(session!=null) {session.Cancel(); return;}
        Begin(false);
    }
    void Fix(object sender,RoutedEventArgs e)=>Begin(true);
    void SetBusy(bool busy)
    {
        Modes.IsEnabled=Browse.IsEnabled=Repair.IsEnabled=Auto.IsEnabled=Mirror.IsEnabled=Lang.IsEnabled=Remove.IsEnabled=!busy;
        Progress.IsIndeterminate=busy;
        if(busy) Primary.Content=T("取消","Cancel");
    }
    async void Begin(bool repair)
    {
        if(!CanStart()) return;
        if(!Player.ValidGame(game)) PickGame(this,new RoutedEventArgs());
        if(!Player.ValidGame(game)) return;
        bool missing=!Player.HasLoader(game);
        bool needVc=Key!="replay" && !Player.HasVcRuntime();
        bool install=Key!="replay" && (needVc || repair || !player.HasModel(Key));
        if(needVc && !Confirm(T("AI 需要微软 Visual C++ x64 运行库。是否从微软下载、验证签名并打开安装程序？请按提示完成安装。仅回放无需安装。",
            "AI requires Microsoft Visual C++ x64. Download from Microsoft, verify its signature and open setup? Follow the prompts. Replays only does not require it."))) {
            Status.Text=T("未安装 VC++。可选择「仅回放」，或再次点击安装。","VC++ is missing. Choose Replays only or retry installation.");
            return;
        }
        if(missing && !Confirm(T("下载并校验 Lovely v0.10.0，安装到下方游戏目录。继续吗？",
            "Download and verify Lovely v0.10.0 and install it here?")+"\n"+Path.Combine(Path.GetDirectoryName(game)!,"winmm.dll"))) return;
        Save();
        session=new CancellationTokenSource();
        var ct=session.Token;
        SetBusy(true);
        bool checkDev=Key!="replay" && player.CanCheckDev;
        string python=player.PlayerPython;
        StartProgress((needVc?1:0)+(missing?1:0)+(checkDev?1:0)+(install?2:1)+(Key!="replay" && !repair?1:0));
        string result=T("操作完成。","Done.");
        string failure=T("请检查游戏目录和文件权限。","Check the game folder and file permissions.");
        try {
            player.CheckManaged();
            if(needVc){
                NextStep(T("正在从微软下载 VC++ x64…","Downloading VC++ x64 from Microsoft…"));
                failure=T("VC++ 安装未完成，请完成微软安装程序后重试。","Finish Microsoft VC++ x64 setup and try again.");
                await player.Execute("powershell.exe",["-NoProfile","-ExecutionPolicy","Bypass","-File",player.FileAt("scripts/vcredist.ps1")],Report,ct);
                if(!Player.HasVcRuntime()) throw new IOException("Missing Visual C++ runtime");
            }
            if(missing){
                NextStep(T("正在下载并校验 Lovely…","Downloading and verifying Lovely…"));
                failure=T("无法安装 Lovely，请检查网络和游戏文件夹权限。","Check your connection and write access to the game folder.");
                await player.InstallLovely(game,Report,ct);
            }
            failure=T("无法安装模组，请检查游戏目录和文件权限。","Check the game folder and write permissions.");
            if(Key=="replay"){
                NextStep(T("正在同步回放模组…","Installing replay mod…"));
                player.InstallMod();
            } else {
                failure=T("环境准备失败，请检查网络和磁盘空间后点击修复。","Check network and disk space, then click Repair.");
                if(checkDev) {
                    NextStep(T("正在检查已有开发环境…","Checking the existing development environment…"));
                    python=await player.SelectPython(ct);
                    install |= !File.Exists(python);
                }
                bool bootstrap=install && python==player.PlayerPython;
                steps=step+1+(bootstrap?1:0)+(repair?0:1);
                if(bootstrap){
                    NextStep(T("准备运行环境，首次下载可能需要几分钟…","Preparing the environment. The first download may take a few minutes…"));
                    await player.Execute("powershell.exe",["-NoProfile","-ExecutionPolicy","Bypass","-File",player.FileAt("scripts/bootstrap.ps1")],Report,ct);
                }
                if(install){
                    NextStep(T("正在下载并验证模型…","Downloading and verifying the model…"));
                    failure=T("模型安装失败，请查看日志，检查网络或冲突的模型文件。","Model setup failed. Check Logs for download errors or conflicting files.");
                    await player.Execute(python,["-B","-X","utf8","scripts/setup_models.py",Key=="u33550"?"2":"1",..(repair?new[]{"--repair"}:Array.Empty<string>())],
                        Report,ct);
                } else {
                    NextStep(T("同步游戏模组…","Syncing mod…"));
                    await player.Execute(python,["-B","-m","balatropilot","install"],_=>{},ct);
                }
            }
            ct.ThrowIfCancellationRequested();
            if(repair){result=T("修复完成。","Repair complete."); return;}
            if(Key!="replay"){
                NextStep(T("正在加载模型…","Loading the model…"));
                failure=T("顾问未能就绪，请查看日志或修复安装。","Advisor did not start. Check Logs or click Repair.");
                var ready=new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
                advisor=player.Start(python,["-B","-u","-m","balatropilot","serve","--model",Key],
                    line=>{if(line=="BP_READY") ready.TrySetResult();});
                var exit=advisor.WaitForExitAsync();
                var first=await Task.WhenAny(ready.Task,exit).WaitAsync(TimeSpan.FromSeconds(90),ct);
                if(first==exit || advisor.HasExited) throw new IOException("Advisor exited before ready");
            }
            ct.ThrowIfCancellationRequested();
            EndProgress();
            Progress.Value=100;
            Primary.Content=T("停止顾问","Stop advisor");
            if(Auto.IsChecked==true){
                failure=T("游戏无法启动，请检查路径并确认 Steam 正在运行。","Check the game path and make sure Steam is running.");
                if(!Player.GameRunning()){
                    if(File.Exists(Path.GetFullPath(Path.Combine(Path.GetDirectoryName(game)!,"../../appmanifest_2379780.acf"))))
                        Process.Start(new ProcessStartInfo("steam://rungameid/2379780"){UseShellExecute=true})?.Dispose();
                    else
                        Process.Start(new ProcessStartInfo(game){WorkingDirectory=Path.GetDirectoryName(game)!,UseShellExecute=true})?.Dispose();
                }
            }
            if(advisor==null) {result=T("回放已就绪，局内按 F6。","Replays ready. Press F6 during a run."); return;}
            bool seen=false;
            int absent=0;
            Status.Text=T("顾问就绪。可手动启动游戏，最小化后驻留托盘。","Advisor ready. Start Balatro if needed. Minimize to tray.");
            while(!ct.IsCancellationRequested){
                if(advisor.HasExited) {result=T("顾问意外退出，请查看日志。","Advisor closed unexpectedly. Check Logs."); break;}
                if(Player.GameRunning()){
                    if(!seen && Auto.IsChecked==true) WindowState=WindowState.Minimized;
                    seen=true;
                    absent=0;
                    Status.Text=T("顾问运行中，游戏退出后自动停止。","Advisor running until the game exits.");
                } else if(seen && ++absent>=3) {result=T("游戏已退出，顾问已停止。","Game closed. Advisor stopped."); break;}
                await Task.Delay(1000,ct);
            }
        } catch(OperationCanceledException) when(ct.IsCancellationRequested) {result=T("已停止。","Stopped.");}
        catch(System.ComponentModel.Win32Exception ex) when(ex.NativeErrorCode==3010) {
            result=T("VC++ 安装完成，请重启 Windows 后重新打开启动器。","Restart Windows to finish VC++ setup, then reopen the launcher.");
        }
        catch(Exception ex){
            player.Write(ex.ToString());
            result=ex.Message.StartsWith("Unmanaged") || ex.Message.StartsWith("Legacy") ?
                T("已有同名或旧版模组，请先备份并移出 Mods。","Move the existing unmanaged or legacy mod out of Mods first.") : failure;
        } finally {
            if(advisor!=null) {
                try { Player.Stop(advisor); }
                catch(Exception e) {player.Write(e.Message); result=T("顾问未能自动关闭，请查看日志。","Advisor may still be running. Check Logs.");}
                advisor.Dispose();
                advisor=null;
            }
            EndProgress();
            session.Dispose();
            session=null;
            SetBusy(false);
            Progress.Value=0;
            Refresh();
            Status.Text=result;
            if(closePending) _ = Dispatcher.InvokeAsync(Close);
            else if(!IsVisible) RestoreWindow();
        }
    }
    void Verify()
    {
        if(!File.Exists(player.FileAt("launchers/Python.cmd")) ||
            !File.Exists(player.FileAt("scripts/setup_models.py")) ||
            !File.Exists(player.FileAt("scripts/vcredist.ps1")) ||
            !player.GithubMirror.StartsWith("https://") ||
            !File.Exists(player.FileAt("src/balatropilot/service.py")) ||
            !File.Exists(player.FileAt("uv.lock"))) throw new Exception("Incomplete package");
        player.InstallMod();
        if(File.ReadAllText(Path.Combine(player.Mod,".balatropilot"))!=typeof(MainWindow).Assembly.GetName().Version!.ToString(3))
            throw new Exception("Launcher and mod versions differ");
        player.InstallMod();
        player.Archive();
        if(Directory.Exists(player.Mod)) throw new IOException("Archive failed");
        Directory.CreateDirectory(player.Mod);
        try {player.InstallMod(); throw new Exception("Accepted unmanaged folder");}
        catch(IOException e) when(e.Message.StartsWith("Unmanaged")) {}
        var view=(FrameworkElement)Content;
        Content=null;
        var host=new System.Windows.Controls.Border{Child=view, Background=Background};
        System.Windows.Documents.TextElement.SetForeground(host,Foreground);
        System.Windows.Documents.TextElement.SetFontFamily(host,FontFamily);
        System.Windows.Documents.TextElement.SetFontSize(host,FontSize);
        host.Resources=Resources;
        foreach(bool lang in new[]{true,false}){
            zh=lang;
            StartProgress(3);
            NextStep("Python");
            Report("Downloading torch (125.9MiB)");
            Report("Downloading numpy (13.4MiB)");
            Report(" Downloading numpy");
            if(!Status.Text.Contains("torch") || Status.Text.Contains("numpy") || Elapsed.Text=="")
                throw new Exception("Parallel downloads missing");
            NextStep("Model");
            Report("BP_BYTES 512 1024 model.pt");
            if(Progress.IsIndeterminate || Progress.Value!=50 || !Status.Text.Contains("2/3"))
                throw new Exception("Download progress missing");
            Report("BP_FALLBACK");
            if(!Progress.IsIndeterminate) throw new Exception("Stale progress");
            EndProgress();
            Progress.Value=0;
            Refresh();
            host.Measure(new Size(814,710));
            host.Arrange(new Rect(0,0,814,710));
            host.UpdateLayout();
            if(Primary.ActualWidth<300 || Jimbo.ActualHeight<30) throw new Exception("Layout failed");
            var image=new RenderTargetBitmap(814,710,96,96,PixelFormats.Pbgra32);
            image.Render(host);
            var encoder=new PngBitmapEncoder();
            encoder.Frames.Add(BitmapFrame.Create(image));
            using var file=File.Create(T("preview-zh.png","preview-en.png"));
            encoder.Save(file);
        }
    }
}

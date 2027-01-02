using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Net.Http;
using System.Security.Cryptography;
using System.Text.Json;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.Win32;

namespace Pilot;

internal sealed class Player(string root, string save)
{
    internal const string Repo = "https://github.com/mleaf233/BalatroPilot";
    internal const string LovelyRelease = "https://github.com/ethangreen-dev/lovely-injector/releases/download/v0.10.0/lovely-x86_64-pc-windows-msvc.zip";
    internal const string LovelyHash = "7f481f984ab8ee633c90ce18220c88a2da8f93ca86b6c3e3ff70a725c05807ab";
    internal static readonly HttpClient Web = new() { Timeout = TimeSpan.FromMinutes(3) };
    public readonly string Root=root;
    public readonly string Save=save;
    public string Data => Path.Combine(Save,"BalatroPilot");
    public string Mod => Path.Combine(Save,"Mods","BalatroPilot");
    public string PlayerPython => FileAt(".tools/player/Scripts/python.exe");
    private string DevPython => FileAt(".venv/Scripts/python.exe");
    private string DevProbe => FileAt("scripts/check_dev.py");
    public bool CanCheckDev => File.Exists(DevProbe) && File.Exists(DevPython);

    public async Task<string> SelectPython(CancellationToken ct)
    {
        if(!CanCheckDev) return PlayerPython;
        using var timeout=CancellationTokenSource.CreateLinkedTokenSource(ct);
        timeout.CancelAfter(TimeSpan.FromSeconds(30));
        try {
            using var probe=Start(DevPython,["-I","-B","-X","utf8",DevProbe],_=>{});
            using var cancel=timeout.Token.Register(()=>Stop(probe));
            await probe.WaitForExitAsync().ConfigureAwait(false);
            ct.ThrowIfCancellationRequested();
            if(probe.ExitCode==0 && !timeout.IsCancellationRequested) {
                Write("Using development environment: "+DevPython);
                return DevPython;
            }
        } catch(Exception e) when(e is IOException or System.ComponentModel.Win32Exception) {
            Write(e.Message);
        }
        Write("Development environment unavailable. Using "+PlayerPython);
        return PlayerPython;
    }
    public string Log => Path.Combine(Data,"launcher.log");
    public string Settings => Path.Combine(Data,"launcher.json");
    public bool UseMirror { get; set; }
    public string GithubMirror => JsonSerializer.Deserialize<Dictionary<string,string>>(
        File.ReadAllText(FileAt("scripts/mirrors.json")))!["github"];
    public string FileAt(string name) => Path.Combine(Root,name);
    public string Backup => Path.Combine(Data,"backups","BalatroPilot-"+Guid.NewGuid().ToString("N"));
    public static bool HasVcRuntime() =>
        new[]{"vcruntime140.dll","vcruntime140_1.dll","msvcp140.dll"}
            .All(name=>File.Exists(Path.Combine(Environment.SystemDirectory,name)));
    public static string FindGame()
    {
        string? steam=Registry.GetValue(@"HKEY_CURRENT_USER\Software\Valve\Steam","SteamPath",null) as string;
        var paths=new List<string>{steam ?? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFilesX86),"Steam")};
        var vdf=Path.Combine(paths[0],"steamapps/libraryfolders.vdf");
        if(File.Exists(vdf))
            foreach(Match m in Regex.Matches(File.ReadAllText(vdf),@"""path""\s+""([^""]+)"""))
                paths.Add(m.Groups[1].Value.Replace(@"\\",@"\"));
        return paths.Select(p=>Path.GetFullPath(Path.Combine(p,"steamapps/common/Balatro/Balatro.exe")))
                    .FirstOrDefault(File.Exists) ?? "";
    }
    public static bool ValidGame(string path) => File.Exists(path) &&
        string.Equals(Path.GetFileName(path),"Balatro.exe",StringComparison.OrdinalIgnoreCase);
    public static bool HasLoader(string game) => ValidGame(game) &&
        new[]{"winmm.dll","version.dll"}.Any(n=>File.Exists(Path.Combine(Path.GetDirectoryName(game)!,n)));
    static async Task<byte[]> DownloadLovely(string url, Action<string> report, CancellationToken ct)
    {
        using var timeout=CancellationTokenSource.CreateLinkedTokenSource(ct);
        timeout.CancelAfter(TimeSpan.FromMinutes(2));
        using var response=await Web.GetAsync(url,HttpCompletionOption.ResponseHeadersRead,timeout.Token);
        response.EnsureSuccessStatusCode();
        using var input=await response.Content.ReadAsStreamAsync(timeout.Token);
        using var output=new MemoryStream();
        var buffer=new byte[65536];
        long total=response.Content.Headers.ContentLength??0;
        int count;
        while((count=await input.ReadAsync(buffer,timeout.Token))>0){
            output.Write(buffer,0,count);
            if(output.Length>16*1024*1024) throw new InvalidDataException("Unexpected Lovely file size");
            report($"BP_BYTES {output.Length} {total} Lovely");
        }
        var bytes=output.ToArray();
        if(!Convert.ToHexString(SHA256.HashData(bytes)).Equals(LovelyHash,StringComparison.OrdinalIgnoreCase))
            throw new InvalidDataException("Lovely checksum mismatch");
        return bytes;
    }
    public async Task InstallLovely(string game, Action<string> report, CancellationToken ct)
    {
        if(!ValidGame(game) || HasLoader(game)) throw new InvalidOperationException();
        byte[]? bytes=null;
        if(UseMirror){
            try { bytes=await DownloadLovely(GithubMirror+LovelyRelease,report,ct); }
            catch(Exception e) when(!ct.IsCancellationRequested &&
                e is HttpRequestException or IOException or InvalidDataException or OperationCanceledException){
                Write(e.Message);
                report("BP_FALLBACK");
            }
        }
        bytes??=await DownloadLovely(LovelyRelease,report,ct);
        using var zip=new ZipArchive(new MemoryStream(bytes));
        var entry=zip.Entries.Single(e=>e.Name=="winmm.dll");
        var folder=Path.GetDirectoryName(game)!;
        var tmp=Path.Combine(folder,Guid.NewGuid()+".tmp");
        try {
            entry.ExtractToFile(tmp);
            ct.ThrowIfCancellationRequested();
            File.Move(tmp,Path.Combine(folder,"winmm.dll"));
        } finally { File.Delete(tmp); }
    }
    public bool HasModel(string key)
    {
        if(key=="replay") return true;
        if(!File.Exists(PlayerPython) && !CanCheckDev) return false;
        var home=FileAt("runtime/installed/"+key);
        var marker=Path.Combine(home,".ready");
        if(!File.Exists(marker)) return false;
        using var manifest=JsonDocument.Parse(File.ReadAllBytes(FileAt("runtime/runtime-v1.json")));
        if(File.ReadAllText(marker)!=manifest.RootElement.GetProperty(key+"-win-x64.zip").GetString()) return false;
        return key=="jimbomind-v2" ?
            File.Exists(FileAt("models/jimbomind-v2.pt")) && File.Exists(Path.Combine(home,"native/target/release/jimbomind_native.pyd")) :
            new[]{"model_ema.pt","model_config.json","id_mappings.json"}.All(n=>File.Exists(FileAt("models/u33550/"+n))) &&
            File.Exists(Path.Combine(home,"models/v4/runtime/jackdaw/_core.pyd"));
    }
    static void Plain(string dir)
    {
        if(Directory.Exists(dir) && File.GetAttributes(dir).HasFlag(FileAttributes.ReparsePoint))
            throw new IOException("Linked folder: "+dir);
    }
    public void CheckManaged()
    {
        foreach(var dir in new[]{Data,Path.Combine(Data,"backups"),Mod}) Plain(dir);
        if(Directory.Exists(Mod) && !File.Exists(Path.Combine(Mod,".balatropilot")))
            throw new IOException("Unmanaged Mod: "+Mod);
    }
    public void Archive()
    {
        CheckManaged();
        if(!Directory.Exists(Mod)) return;
        var backup=Backup;
        Directory.CreateDirectory(Path.GetDirectoryName(backup)!);
        Directory.Move(Mod,backup);
    }
    private static readonly string[] RequiredModFiles = [
        "lovely.toml", "smods.json", "smods.lua", "advisor.lua",
        "actions.lua", "aead.lua", "connection.lua", "history.lua", "hud.lua", "jimbo.lua",
        "lan.lua", "library.lua", "locale.lua", "network.lua", "recorder.lua", "route.lua",
        "snapshot.lua", "transport.lua"
    ];

    // The replay-only install runs without Python. Stage outside the Mods tree.
    public void InstallMod()
    {
        CheckManaged();
        var legacy=Path.Combine(Save,"Mods","BalatroNetAdvisor");
        if(Directory.Exists(legacy)) throw new IOException("Legacy mod: "+legacy);
        var files=Directory.GetFiles(FileAt("mod/BalatroPilot"))
            .Where(p=>Path.GetExtension(p) is ".lua" or ".toml" || Path.GetFileName(p)=="smods.json").ToArray();
        foreach (var name in RequiredModFiles)
            if (!files.Any(p => Path.GetFileName(p) == name)) throw new FileNotFoundException(name);
        using var meta=JsonDocument.Parse(File.ReadAllBytes(FileAt("mod/BalatroPilot/smods.json")));
        if(meta.RootElement.GetProperty("id").GetString()!="BalatroPilot") throw new InvalidDataException();
        if(files.All(p=>{
            var dest=Path.Combine(Mod,Path.GetFileName(p));
            return File.Exists(dest) && File.ReadAllBytes(dest).SequenceEqual(File.ReadAllBytes(p));
        })) return;
        var stage=Path.Combine(Data,"stage-"+Guid.NewGuid().ToString("N"));
        var backup=Backup;
        Directory.CreateDirectory(stage);
        try {
            foreach(var source in files) File.Copy(source,Path.Combine(stage,Path.GetFileName(source)));
            File.WriteAllText(Path.Combine(stage,".balatropilot"),meta.RootElement.GetProperty("version").GetString());
            Directory.CreateDirectory(Path.GetDirectoryName(Mod)!);
            Directory.CreateDirectory(Path.GetDirectoryName(backup)!);
            if(Directory.Exists(Mod)) Directory.Move(Mod,backup);
            try { Directory.Move(stage,Mod); }
            catch { if(Directory.Exists(backup)) Directory.Move(backup,Mod); throw; }
        } finally { if(Directory.Exists(stage)) Directory.Delete(stage,true); }
    }
    public bool Busy()
    {
        var path=Path.Combine(Data,"service.lock");
        if(!File.Exists(path)) return false;
        try {
            using var file=File.Open(path,FileMode.Open,FileAccess.ReadWrite,FileShare.ReadWrite);
            file.Lock(0,1);
            file.Unlock(0,1);
            return false;
        } catch(IOException) {return true;}
    }
    public static bool GameRunning()
    {
        var games=Process.GetProcessesByName("Balatro");
        foreach(var p in games) p.Dispose();
        return games.Length>0;
    }
    private readonly object logLock=new();
    public void Write(string msg)
    {
        lock(logLock) try { File.AppendAllText(Log,$"{DateTime.Now:HH:mm:ss} {msg}\n"); }
        catch(IOException) {} catch(UnauthorizedAccessException) {}
    }
    public Process Start(string exe, string[] args, Action<string> receive)
    {
        var info=new ProcessStartInfo(exe){WorkingDirectory=Root,UseShellExecute=false,CreateNoWindow=true,
            RedirectStandardOutput=true,RedirectStandardError=true,StandardOutputEncoding=System.Text.Encoding.UTF8,
            StandardErrorEncoding=System.Text.Encoding.UTF8};
        foreach(var arg in args) info.ArgumentList.Add(arg);
        info.Environment["PYTHONPATH"]=FileAt("src");
        info.Environment["PYTHONUTF8"]="1";
        info.Environment["BP_LAUNCHER"]="1";
        info.Environment["BP_MIRROR"]=UseMirror?"cn":"off";
        info.Environment["APPDATA"]=Directory.GetParent(Save)!.FullName;
        var proc=new Process{StartInfo=info};
        void Output(object sender,DataReceivedEventArgs e) {
            if(string.IsNullOrWhiteSpace(e.Data)) return;
            if(!e.Data.StartsWith("BP_BYTES ")) Write(e.Data);
            receive(e.Data);
        }
        proc.OutputDataReceived+=Output;
        proc.ErrorDataReceived+=Output;
        proc.Start();
        proc.BeginOutputReadLine();
        proc.BeginErrorReadLine();
        return proc;
    }
    public static void Stop(Process proc)
    {
        try { if(!proc.HasExited) proc.Kill(true); }
        catch(InvalidOperationException) {}
    }
    public async Task Execute(string exe,string[] args,Action<string> receive,CancellationToken ct)
    {
        ct.ThrowIfCancellationRequested();
        using var proc=Start(exe,args,receive);
        using var cancel=ct.Register(()=>Stop(proc));
        await proc.WaitForExitAsync();
        ct.ThrowIfCancellationRequested();
        if(proc.ExitCode!=0) throw new System.ComponentModel.Win32Exception(proc.ExitCode,"Setup failed: "+proc.ExitCode);
    }
}

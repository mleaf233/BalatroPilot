using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Windows.Threading;

namespace Pilot;

public partial class MainWindow
{
    readonly Stopwatch elapsed=new();
    readonly DispatcherTimer timer=new(){Interval=TimeSpan.FromSeconds(1)};
    readonly Dictionary<string,string> downloads=new();
    int step, steps;

    void Tick(object? sender,EventArgs e)
    {
        Elapsed.Text=$"{(int)elapsed.Elapsed.TotalMinutes:00}:{elapsed.Elapsed.Seconds:00}";
    }
    void StartProgress(int count)
    {
        step=0;
        steps=count;
        elapsed.Restart();
        Tick(null,EventArgs.Empty);
        timer.Tick+=Tick;
        timer.Start();
    }
    void EndProgress()
    {
        timer.Stop();
        timer.Tick-=Tick;
        elapsed.Stop();
        Elapsed.Text="";
        Progress.IsIndeterminate=false;
    }
    void NextStep(string message)
    {
        step++;
        downloads.Clear();
        ShowProgress(message);
    }
    void ShowProgress(string message,double? percent=null)
    {
        Status.Text=$"{step}/{steps}   {message}";
        Progress.IsIndeterminate=percent==null;
        Progress.Value=percent??0;
    }
    void Report(string line)
    {
        if(!Dispatcher.CheckAccess()) {
            Dispatcher.InvokeAsync(()=>Report(line));
            return;
        }
        if(!elapsed.IsRunning) return;
        if(line.StartsWith("BP_BYTES ")) {
            var fields=line.Split(' ',4);
            if(fields.Length!=4 || !long.TryParse(fields[1],out var bytes) ||
                !long.TryParse(fields[2],out var total)) return;
            double? percent=total>0 ? Math.Min(100,bytes*100.0/total) : null;
            var size=total>0 ? $"{bytes/1048576d:F1} / {total/1048576d:F1} MiB   {percent:F0}%" :
                $"{bytes/1048576d:F1} MiB";
            ShowProgress($"{fields[3]}   ·   {size}",percent);
        } else if(line.TrimStart().StartsWith("Downloading ")) {
            // uv writes a size when a transfer starts, and the same name without a size at completion.
            var item=line.Trim()[12..];
            var key=item.Split(' ')[0];
            if(item.EndsWith("B)")) downloads[key]=key.StartsWith("cpython-") ? "Python 3.12" : item;
            else downloads.Remove(key);
            ShowProgress(downloads.Count==0 ? T("正在解压并安装依赖…","Unpacking and installing dependencies…") :
                T("正在下载 ","Downloading ")+string.Join(", ",downloads.Values));
        } else if(line.StartsWith("检查 ")) {
            ShowProgress(T("正在校验或下载 ","Checking or downloading ")+line[3..]);
        } else if(line.StartsWith("Prepared ") || line.StartsWith("Creating virtual environment")) {
            ShowProgress(T("正在安装 Python 依赖…","Installing Python dependencies…"));
        } else {
            string? message=line switch {
                "BP_UV"=>T("正在下载环境管理器 uv…","Downloading uv…"),
                "BP_ENV"=>T("正在准备 Python 3.12…","Preparing Python 3.12…"),
                "BP_VC_INSTALL"=>T("请在微软安装窗口中完成 VC++ 安装。","Complete VC++ setup in the Microsoft installer."),
                "BP_FALLBACK"=>T("镜像不可用，正在切换到官方源…","Mirror unavailable. Trying the official source…"),
                "BP_RETRY"=>T("下载中断，正在重试…","Download interrupted. Retrying…"),
                "BP_CHECK"=>T("正在测试模型加载…","Testing model loading…"),
                "BP_MOD"=>T("正在安装游戏模组…","Installing the mod…"),
                _=>null
            };
            if(line=="BP_FALLBACK" || line=="BP_RETRY") downloads.Clear();
            if(message!=null) ShowProgress(message);
        }
    }
}

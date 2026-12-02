param(
    [switch]$Quiet,
    [string]$MarkerPath = "",
    [int]$IdleSeconds = 60
)

# 重载策略：
# - Paseo 不在前台：切到前台发 Ctrl+R，再把原窗口切回去；
# - Paseo 在前台但已空闲 IdleSeconds 秒：直接发 Ctrl+R（不打断输入）；
# - Paseo 在前台且正在输入：跳过，等下一次检查。
# 任何情况下拿不到焦点都不发按键。
$ErrorActionPreference = "Stop"
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}

Add-Type -AssemblyName System.Windows.Forms
Add-Type @"
using System;
using System.Runtime.InteropServices;
public class PaseoFg {
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
    [DllImport("user32.dll")] public static extern bool BringWindowToTop(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern void SwitchToThisWindow(IntPtr hWnd, bool fAltTab);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);
    [DllImport("user32.dll")] public static extern bool AttachThreadInput(uint idAttach, uint idAttachTo, bool fAttach);
    [DllImport("kernel32.dll")] public static extern uint GetCurrentThreadId();
    [DllImport("kernel32.dll")] public static extern uint GetTickCount();
    [DllImport("user32.dll")] public static extern bool GetLastInputInfo(ref LASTINPUTINFO plii);
    [StructLayout(LayoutKind.Sequential)]
    public struct LASTINPUTINFO { public uint cbSize; public uint dwTime; }
}
"@

function Say([string]$m) { if (-not $Quiet) { Write-Host $m } }

function Get-IdleSeconds {
    $info = New-Object 'PaseoFg+LASTINPUTINFO'
    $info.cbSize = [uint32][System.Runtime.InteropServices.Marshal]::SizeOf($info)
    if (-not [PaseoFg]::GetLastInputInfo([ref]$info)) { return 0 }
    $elapsed = ([PaseoFg]::GetTickCount() - $info.dwTime) / 1000
    if ($elapsed -lt 0) { return 0 }
    return [int]$elapsed
}

$proc = Get-Process Paseo -ErrorAction SilentlyContinue |
    Where-Object { $_.MainWindowHandle -ne 0 } |
    Select-Object -First 1
if (-not $proc) { Say "没有找到 Paseo 窗口"; exit 1 }

# 窗口在补丁写入之后才启动：它加载的就是新页面，不需要重载
if ($MarkerPath -and (Test-Path $MarkerPath)) {
    $markerTime = (Get-Item $MarkerPath).LastWriteTime
    if ($proc.StartTime -gt $markerTime) {
        Say "窗口在补丁之后启动，无需重载"
        exit 0
    }
}

$target = $proc.MainWindowHandle
$foreground = [PaseoFg]::GetForegroundWindow()

if ($foreground -eq $target) {
    $idle = Get-IdleSeconds
    if ($idle -lt $IdleSeconds) {
        Say "Paseo 在前台且 $idle 秒前仍有输入，跳过自动重载"
        exit 2
    }
    [System.Windows.Forms.SendKeys]::SendWait("^r")
    Say "Paseo 空闲 $idle 秒，已发送重载"
    exit 0
}

$previous = $foreground
$currentThread = [PaseoFg]::GetCurrentThreadId()
$pidBuffer = 0
$foregroundThread = [PaseoFg]::GetWindowThreadProcessId($foreground, [ref]$pidBuffer)
$targetThread = [PaseoFg]::GetWindowThreadProcessId($target, [ref]$pidBuffer)

if ($foregroundThread -ne 0) { [PaseoFg]::AttachThreadInput($currentThread, $foregroundThread, $true) | Out-Null }
if ($targetThread -ne 0) { [PaseoFg]::AttachThreadInput($currentThread, $targetThread, $true) | Out-Null }

[PaseoFg]::ShowWindow($target, 9) | Out-Null
[PaseoFg]::BringWindowToTop($target) | Out-Null
[PaseoFg]::SetForegroundWindow($target) | Out-Null
Start-Sleep -Milliseconds 150

if ([PaseoFg]::GetForegroundWindow() -ne $target) {
    [PaseoFg]::SwitchToThisWindow($target, $true)
    Start-Sleep -Milliseconds 250
}

if ($foregroundThread -ne 0) { [PaseoFg]::AttachThreadInput($currentThread, $foregroundThread, $false) | Out-Null }
if ($targetThread -ne 0) { [PaseoFg]::AttachThreadInput($currentThread, $targetThread, $false) | Out-Null }

if ([PaseoFg]::GetForegroundWindow() -ne $target) {
    Say "无法把 Paseo 切到前台，跳过（不会发送按键）"
    exit 3
}

[System.Windows.Forms.SendKeys]::SendWait("^r")
Start-Sleep -Milliseconds 500

if ($previous -ne [IntPtr]::Zero) {
    [PaseoFg]::SetForegroundWindow($previous) | Out-Null
}

Say "已发送重载"
exit 0

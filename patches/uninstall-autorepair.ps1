$ErrorActionPreference = "Stop"
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}

$taskName = "Paseo Tabs Drawer Auto Repair"

$task = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
if (-not $task) {
    Write-Host "没有安装自动修复任务"
    return
}

Unregister-ScheduledTask -TaskName $taskName -Confirm:$false
Write-Host "已移除：$taskName"

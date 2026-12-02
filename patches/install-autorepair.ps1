param(
    [int]$IntervalMinutes = 5
)

$ErrorActionPreference = "Stop"
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}

$taskName = "Paseo Tabs Drawer Auto Repair"
$apply = Join-Path $PSScriptRoot "apply.ps1"
if (-not (Test-Path $apply)) { throw "找不到 apply.ps1" }

# 只注册一个重复触发器。实测把 AtLogOn 和重复触发器一起注册时，
# Task Scheduler 会把间隔改写成 1 小时；单一重复触发器稳定为 PT5M。
$action = New-ScheduledTaskAction -Execute "powershell.exe" `
    -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$apply`" -Quiet -AutoReload"
$repeat = New-ScheduledTaskTrigger -Once -At ((Get-Date).AddMinutes(1)) `
    -RepetitionInterval (New-TimeSpan -Minutes $IntervalMinutes)
$settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries `
    -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 5)
$principal = New-ScheduledTaskPrincipal -UserId "$env:USERDOMAIN\$env:USERNAME" `
    -LogonType Interactive -RunLevel Limited

Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $repeat `
    -Settings $settings -Principal $principal -Force | Out-Null

Start-ScheduledTask -TaskName $taskName
Start-Sleep -Seconds 3
$info = Get-ScheduledTaskInfo -TaskName $taskName
$interval = (Get-ScheduledTask -TaskName $taskName).Triggers[0].Repetition.Interval

Write-Host "已安装计划任务：$taskName"
Write-Host "触发：每 $IntervalMinutes 分钟（实际 $interval）；上次结果 $($info.LastTaskResult)（0 = 成功）"

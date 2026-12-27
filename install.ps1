# Records usage every 30 minutes with Windows Task Scheduler. No admin rights needed.
$ErrorActionPreference = 'Stop'
$script = Join-Path $PSScriptRoot 'collect.ps1'
$name = 'Claude usage tracker'

Write-Host 'Taking a first reading...'
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $script
if ($LASTEXITCODE -ne 0) {
    Write-Host 'It failed, so nothing was scheduled:' -ForegroundColor Red
    Get-Content (Join-Path $PSScriptRoot 'data\errors.log') -Tail 1
    exit 1
}

$arguments = '--headless powershell.exe -NoProfile -ExecutionPolicy Bypass -File "{0}"' -f $script
$action = New-ScheduledTaskAction -Execute 'conhost.exe' -Argument $arguments
$trigger = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) -RepetitionInterval (New-TimeSpan -Minutes 30)
$settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 5)
Register-ScheduledTask -TaskName $name -Action $action -Trigger $trigger -Settings $settings -Force | Out-Null

Write-Host "Done. A reading is saved every 30 minutes." -ForegroundColor Green
Start-Process (Join-Path $PSScriptRoot 'dashboard.html')

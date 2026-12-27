# Counts Claude Code tokens now and then every hour. No admin rights needed.
$ErrorActionPreference = 'Stop'
$script = Join-Path $PSScriptRoot 'tokens.ps1'
Write-Host 'Counting tokens and activity from your Claude Code history. The first run can take a few minutes...'
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $script
if ($LASTEXITCODE -ne 0) {
    Write-Host 'It failed, so nothing was scheduled:' -ForegroundColor Red
    Get-Content (Join-Path $PSScriptRoot 'data\errors.log') -Tail 1
    exit 1
}
$arguments = '--headless powershell.exe -NoProfile -ExecutionPolicy Bypass -File "{0}"' -f $script
$action = New-ScheduledTaskAction -Execute 'conhost.exe' -Argument $arguments
$trigger = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(5) -RepetitionInterval (New-TimeSpan -Hours 1)
$settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 30)
Register-ScheduledTask -TaskName 'Claude token tracker' -Action $action -Trigger $trigger -Settings $settings -Force | Out-Null
Write-Host 'Done. Tokens and activity are recorded every hour.' -ForegroundColor Green

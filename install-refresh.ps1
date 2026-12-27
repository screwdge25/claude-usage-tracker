# Registers the claudeusage:// link for your user, so the dashboard buttons "Refresh stats" and
# "Import claude.ai export" can talk to this folder. No admin rights needed. Keep plain ASCII.
$ErrorActionPreference = 'Stop'
$handler = Join-Path $PSScriptRoot 'handle-url.ps1'
$base = 'HKCU:\Software\Classes\claudeusage'
New-Item -Path "$base\shell\open\command" -Force | Out-Null
Set-ItemProperty -Path $base -Name '(default)' -Value 'URL:Claude Usage Tracker'
New-ItemProperty -Path $base -Name 'URL Protocol' -Value '' -PropertyType String -Force | Out-Null
$cmd = '"{0}\System32\conhost.exe" --headless powershell.exe -NoProfile -ExecutionPolicy Bypass -File "{1}" "%1"' -f $env:SystemRoot, $handler
Set-ItemProperty -Path "$base\shell\open\command" -Name '(default)' -Value $cmd
Write-Host 'Dashboard buttons enabled (claudeusage:// link registered for your user).' -ForegroundColor Green

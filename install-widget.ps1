# Starts the desktop card now and each time you sign in to Windows.
$ErrorActionPreference = 'Stop'
$script = Join-Path $PSScriptRoot 'widget.ps1'
$link = Join-Path ([Environment]::GetFolderPath('Startup')) 'Claude usage widget.lnk'
$shortcut = (New-Object -ComObject WScript.Shell).CreateShortcut($link)
$shortcut.TargetPath = "$env:SystemRoot\System32\conhost.exe"
$shortcut.Arguments = '--headless powershell.exe -STA -NoProfile -ExecutionPolicy Bypass -File "{0}"' -f $script
$ico = Join-Path $PSScriptRoot 'icon.ico'
if (Test-Path $ico) { $shortcut.IconLocation = "$ico,0" }
$shortcut.Save()
Start-Process $link
Write-Host 'Widget started. It appears at the top right of your screen.' -ForegroundColor Green

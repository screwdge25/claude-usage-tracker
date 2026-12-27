# Removes the scheduled tasks and the startup shortcut. Your data folder stays.
# Start it with: right-click this file > Run with PowerShell.
$host.UI.RawUI.WindowTitle = 'Claude Usage Tracker - portable remove'
foreach ($s in 'uninstall-refresh.ps1', 'uninstall-widget.ps1', 'uninstall-tokens.ps1', 'uninstall.ps1') {
    & (Join-Path $PSScriptRoot $s)
}
Write-Host ''
Write-Host ' Removed. You can delete this folder now (keep the data folder if you want your history).'
[void](Read-Host ' Press Enter to close')

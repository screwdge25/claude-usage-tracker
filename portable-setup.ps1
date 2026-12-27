# Portable setup: registers the recorder, the card and the token counter so they run from THIS folder.
# Keep the folder where it is afterwards. If you move it, run this file again.
# Start it with: right-click this file > Run with PowerShell.
$host.UI.RawUI.WindowTitle = 'Claude Usage Tracker - portable setup'
Write-Host ''
Write-Host ' Claude Usage Tracker - portable setup'
Write-Host (' Folder: ' + $PSScriptRoot)
Write-Host ''
Write-Host ' Needs Claude Code installed and signed in (test it: claude -p "/usage").'
Write-Host ''
[void](Read-Host ' Press Enter to continue')
foreach ($s in 'install.ps1', 'install-widget.ps1', 'install-tokens.ps1', 'install-refresh.ps1') {
    & (Join-Path $PSScriptRoot $s)
}
Write-Host ''
Write-Host ' Done. The card is on your desktop and starts with Windows.'
[void](Read-Host ' Press Enter to close')

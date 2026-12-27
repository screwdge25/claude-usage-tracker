# Stops the card from starting with Windows. Close the open one with right-click > Close.
Remove-Item (Join-Path ([Environment]::GetFolderPath('Startup')) 'Claude usage widget.lnk')
Write-Host 'Removed from startup.'

Remove-Item -Path 'HKCU:\Software\Classes\claudeusage' -Recurse -Force -ErrorAction SilentlyContinue
Write-Host 'claudeusage:// link removed.'

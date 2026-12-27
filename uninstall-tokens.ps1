Unregister-ScheduledTask -TaskName 'Claude token tracker' -Confirm:$false
Write-Host 'Stopped. The token history stays in the data folder.'

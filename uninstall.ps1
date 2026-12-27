# Stops the automatic readings. Your saved history stays.
Unregister-ScheduledTask -TaskName 'Claude usage tracker' -Confirm:$false
Write-Host 'Stopped. History is still in the data folder.'

# Refreshes everything now: one usage reading, then the token and activity counts.
# Started by the card's "Refresh stats now" or by the dashboard's "Refresh stats" button. Keep plain ASCII.
$ErrorActionPreference = 'Continue'
$root = $PSScriptRoot
$data = Join-Path $root 'data'
New-Item -ItemType Directory -Force -Path $data | Out-Null

$created = $false
$mutex = New-Object System.Threading.Mutex($true, 'Local\ClaudeUsageTrackerRefresh', [ref]$created)
if (-not $created) { exit 0 }   # a refresh is already running
try {
    $ps = 'powershell.exe'
    $common = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File')
    & $ps @common (Join-Path $root 'collect.ps1')
    $tokens = Join-Path $root 'tokens.ps1'      # also runs activity.ps1
    if (Test-Path $tokens) { & $ps @common $tokens }
    $stamp = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ss.fffZ', [Globalization.CultureInfo]::InvariantCulture)
    $tmp = Join-Path $data 'refresh.js.tmp'
    Set-Content -Path $tmp -Value ('window.REFRESH={"done":"' + $stamp + '"};') -Encoding ASCII
    Move-Item -Path $tmp -Destination (Join-Path $data 'refresh.js') -Force
} finally {
    $mutex.ReleaseMutex()
    $mutex.Dispose()
}

# Reads your plan usage with Claude Code's own /usage command and saves one reading.
# Keep this file plain ASCII (Windows PowerShell 5.1).
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$data = Join-Path $root 'data'
New-Item -ItemType Directory -Force -Path $data | Out-Null
$csv = Join-Path $data 'readings.csv'
$log = Join-Path $data 'errors.log'
$inv = [Globalization.CultureInfo]::InvariantCulture

function Write-Problem($text) {
    Add-Content -Path $log -Encoding UTF8 -Value ("{0}  {1}" -f (Get-Date -Format 's'), $text)
}

# Reads text like "Dec 22 at 11pm (Europe/Warsaw)" or "Dec 25, 2am (...)".
function ConvertFrom-ResetText([string]$text) {
    $m = [regex]::Match($text, '([A-Z][a-z]{2})\s+(\d{1,2})(?:,|\s+at)\s+(\d{1,2})(?::(\d{2}))?\s*(am|pm)')
    if (-not $m.Success) { return $null }
    $now = Get-Date
    $mins = if ($m.Groups[4].Success) { $m.Groups[4].Value } else { '00' }
    $stamp = '{0} {1} {2} {3}:{4} {5}' -f $m.Groups[1].Value, $m.Groups[2].Value, $now.Year, $m.Groups[3].Value, $mins, $m.Groups[5].Value.ToUpper()
    try { $d = [datetime]::ParseExact($stamp, 'MMM d yyyy h:mm tt', $inv) } catch { return $null }
    if ($d -lt $now.AddDays(-30)) { $d = $d.AddYears(1) }
    return $d
}

try {
    $claude = (Get-Command claude -ErrorAction SilentlyContinue | Select-Object -First 1).Source
    if (-not $claude) {
        $guess = Join-Path $HOME '.local\bin\claude.exe'
        if (Test-Path $guess) { $claude = $guess }
    }
    if (-not $claude) { throw 'Claude Code (the "claude" command) was not found.' }

    # An API key would make /usage report API costs instead of your Pro plan.
    Remove-Item Env:ANTHROPIC_API_KEY -ErrorAction SilentlyContinue

    try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}
    Push-Location $data   # a folder with no project settings or hooks
    $ErrorActionPreference = 'Continue'
    $out = ($null | & $claude -p '/usage' 2>&1 | Out-String)
    $ErrorActionPreference = 'Stop'
    Pop-Location

    $week = [regex]::Match($out, 'Current week \(all models\):\s*([\d.]+)% used(?:[^\r\n]*?resets ([^\r\n]+))?')
    $session = [regex]::Match($out, 'Current session:\s*([\d.]+)% used(?:[^\r\n]*?resets ([^\r\n]+))?')
    if (-not $week.Success) { throw ("No weekly percentage in the output: " + ($out -replace '\s+', ' ').Trim()) }

    $row = [pscustomobject]@{
        time    = [DateTimeOffset]::Now.ToString('yyyy-MM-ddTHH:mm:sszzz', $inv)
        week    = $week.Groups[1].Value
        session = $(if ($session.Success) { $session.Groups[1].Value } else { '' })
        resets  = $week.Groups[2].Value.Trim()
    }
    $row | Export-Csv -Path $csv -Append -NoTypeInformation -Encoding UTF8

    # When the current session resets (for the desktop card countdown).
    Set-Content -Path (Join-Path $data 'session-reset.txt') -Value $session.Groups[2].Value.Trim() -Encoding UTF8

    # Refresh the file the dashboard reads.
    $items = Import-Csv $csv | ForEach-Object {
        $s = if ($_.session) { $_.session } else { 'null' }
        '["{0}",{1},{2}]' -f $_.time, $_.week, $s
    }
    $js = 'window.READINGS=[' + ($items -join ",`n") + '];'
    Set-Content -Path (Join-Path $data 'readings.js') -Value $js -Encoding UTF8

    # Weekly reset moment, detected from Claude's own text (used by the card and the pages).
    $reset = ConvertFrom-ResetText $week.Groups[2].Value
    if ($reset) {
        $state = 'window.STATE={"weekReset":"' + $reset.ToString('yyyy-MM-ddTHH:mm:ss', $inv) + '"};'
        Set-Content -Path (Join-Path $data 'state.js') -Value $state -Encoding ASCII
    }
}
catch {
    Write-Problem $_.Exception.Message
    exit 1
}

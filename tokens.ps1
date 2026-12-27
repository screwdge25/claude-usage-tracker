# Counts tokens from Claude Code's local logs (terminal and VS Code extension). Keep plain ASCII.
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$data = Join-Path $root 'data'
New-Item -ItemType Directory -Force -Path $data | Out-Null
$csv = Join-Path $data 'tokens.csv'
$log = Join-Path $data 'errors.log'
$inv = [Globalization.CultureInfo]::InvariantCulture

try {
    $projects = Join-Path $HOME '.claude\projects'
    if (-not (Test-Path $projects)) { throw "Folder not found: $projects" }

    # First run reads everything. Later runs only redo yesterday and today.
    $existing = @{}
    $since = [datetime]'2000-01-01'
    if (Test-Path $csv) {
        foreach ($r in (Import-Csv $csv)) {
            $existing[('{0}|{1}|{2}' -f $r.date, $r.hour, $r.model)] = @([long]$r.input, [long]$r.output, [long]$r.cache_write, [long]$r.cache_read)
        }
        $since = (Get-Date).Date.AddDays(-1)
    }

    $fresh = @{}
    $seen = New-Object 'System.Collections.Generic.HashSet[string]'
    $files = Get-ChildItem $projects -Recurse -Filter *.jsonl -File | Where-Object { $_.LastWriteTime -ge $since }
    foreach ($f in $files) {
        foreach ($line in [IO.File]::ReadLines($f.FullName)) {
            if ($line.IndexOf('"usage"') -lt 0) { continue }
            $ts = [regex]::Match($line, '"timestamp":"([^"]+)"')
            if (-not $ts.Success) { continue }
            try { $o = $line | ConvertFrom-Json } catch { continue }
            $u = $o.message.usage
            $model = [string]$o.message.model
            if (-not $u -or -not $model -or $model.StartsWith('<')) { continue }
            # Resumed sessions repeat old messages; count each message once.
            if ($o.message.id -and -not $seen.Add(([string]$o.message.id + '|' + [string]$o.requestId))) { continue }
            $t = [DateTimeOffset]::Parse($ts.Groups[1].Value, $inv).LocalDateTime
            if ($t -lt $since) { continue }
            $k = '{0}|{1}|{2}' -f $t.ToString('yyyy-MM-dd', $inv), $t.Hour, $model
            if (-not $fresh.ContainsKey($k)) { $fresh[$k] = @(0L, 0L, 0L, 0L) }
            $fresh[$k][0] += [long]$u.input_tokens
            $fresh[$k][1] += [long]$u.output_tokens
            $fresh[$k][2] += [long]$u.cache_creation_input_tokens
            $fresh[$k][3] += [long]$u.cache_read_input_tokens
        }
    }

    $cut = $since.ToString('yyyy-MM-dd', $inv)
    foreach ($k in @($existing.Keys)) { if ($k.Substring(0, 10) -ge $cut) { $existing.Remove($k) } }
    foreach ($k in $fresh.Keys) { $existing[$k] = $fresh[$k] }

    $rows = foreach ($k in ($existing.Keys | Sort-Object)) {
        $p = $k.Split('|')
        [pscustomobject]@{ date = $p[0]; hour = $p[1]; model = $p[2]; input = $existing[$k][0]; output = $existing[$k][1]; cache_write = $existing[$k][2]; cache_read = $existing[$k][3] }
    }
    $rows | Export-Csv -Path $csv -NoTypeInformation -Encoding UTF8

    $items = $rows | ForEach-Object { '["{0}",{1},"{2}",{3},{4},{5},{6}]' -f $_.date, $_.hour, $_.model, $_.input, $_.output, $_.cache_write, $_.cache_read }
    Set-Content -Path (Join-Path $data 'tokens.js') -Value ('window.TOKENS=[' + ($items -join ",`n") + '];') -Encoding UTF8

    # Also record activity (prompts, tools, lines, sessions, projects). Counts only.
    $activity = Join-Path $root 'activity.ps1'
    if (Test-Path $activity) { & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $activity }
}
catch {
    Add-Content -Path $log -Encoding UTF8 -Value ("{0}  tokens: {1}" -f (Get-Date -Format 's'), $_.Exception.Message)
    exit 1
}

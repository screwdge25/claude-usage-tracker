# Reads Claude Code's local logs and keeps COUNTS only (no prompt text, no code):
# prompts, tool use, lines changed, sessions and tokens per project. Keep plain ASCII.
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$data = Join-Path $root 'data'
New-Item -ItemType Directory -Force -Path $data | Out-Null
$actCsv = Join-Path $data 'activity.csv'
$sesCsv = Join-Path $data 'sessions.csv'
$log = Join-Path $data 'errors.log'
$inv = [Globalization.CultureInfo]::InvariantCulture
$idleCap = [TimeSpan]::FromMinutes(10)   # gaps longer than this do not count as active time

function Get-LineCount($text) {
    if ([string]::IsNullOrEmpty($text)) { return 0 }
    return ($text.Length - $text.Replace("`n", '').Length) + 1
}
function ConvertTo-JsText($text) { return ([string]$text).Replace('\', '\\').Replace('"', '\"') }

try {
    $projects = Join-Path $HOME '.claude\projects'
    if (-not (Test-Path $projects)) { throw "Folder not found: $projects" }

    # Counter slots: 0 prompts, 1 tool calls, 2 edits, 3 commands, 4 reads, 5 searches, 6 web, 7 agents,
    #                8 lines added, 9 lines removed, 10 fresh tokens, 11 cache-read tokens
    $existing = @{}
    $since = [datetime]'2000-01-01'
    if (Test-Path $actCsv) {
        foreach ($r in (Import-Csv $actCsv)) {
            if ($r.entrypoint -eq 'sdk-cli' -and [long]$r.tool_calls -eq 0 -and [long]$r.fresh_tokens -eq 0) { continue }
            $existing[('{0}|{1}|{2}|{3}' -f $r.date, $r.hour, $r.project, $r.entrypoint)] = @(
                [long]$r.prompts, [long]$r.tool_calls, [long]$r.edits, [long]$r.commands, [long]$r.reads, [long]$r.searches,
                [long]$r.web, [long]$r.agents, [long]$r.lines_added, [long]$r.lines_removed, [long]$r.fresh_tokens, [long]$r.cache_read_tokens)
        }
        $since = (Get-Date).Date.AddDays(-1)
    }

    $fresh = @{}
    $sess = @{}
    $seenMsg = New-Object 'System.Collections.Generic.HashSet[string]'
    $seenTool = New-Object 'System.Collections.Generic.HashSet[string]'
    $files = Get-ChildItem $projects -Recurse -Filter *.jsonl -File | Where-Object { $_.LastWriteTime -ge $since }
    foreach ($f in $files) {
        foreach ($line in [IO.File]::ReadLines($f.FullName)) {
            $ts = [regex]::Match($line, '"timestamp":"([^"]+)"')
            if (-not $ts.Success) { continue }
            $sm = [regex]::Match($line, '"sessionId":"([^"]+)"')
            if (-not $sm.Success) { continue }
            $sid = $sm.Groups[1].Value
            try { $t = [DateTimeOffset]::Parse($ts.Groups[1].Value, $inv).LocalDateTime } catch { continue }

            if (-not $sess.ContainsKey($sid)) {
                $sess[$sid] = @{ first = $t; last = $t; active = [TimeSpan]::Zero; prompts = 0; calls = 0; proj = ''; entry = '' }
            }
            $s = $sess[$sid]
            if ($t -gt $s.last) {
                $gap = $t - $s.last
                if ($gap -le $idleCap) { $s.active = $s.active + $gap }
                $s.last = $t
            } elseif ($t -lt $s.first) { $s.first = $t }
            if (-not $s.proj) {
                $cm = [regex]::Match($line, '"cwd":"((?:[^"\\]|\\.)*)"')
                if ($cm.Success) {
                    $seg = @($cm.Groups[1].Value -split '[\\/]+' | Where-Object { $_ })
                    if ($seg.Count -gt 0) { $s.proj = $seg[$seg.Count - 1] }
                }
            }
            if (-not $s.entry) {
                $em = [regex]::Match($line, '"entrypoint":"([^"]+)"')
                if ($em.Success) { $s.entry = $em.Groups[1].Value }
            }

            if ($t -lt $since) { continue }
            $proj = if ($s.proj) { $s.proj } else { 'unknown' }
            $entry = if ($s.entry) { $s.entry } else { 'unknown' }
            $key = '{0}|{1}|{2}|{3}' -f $t.ToString('yyyy-MM-dd', $inv), $t.Hour, $proj, $entry

            if ($line.Contains('"type":"user"')) {
                # A prompt you typed: not a tool result, not a subagent, not an injected or command-output line.
                if (-not $line.Contains('"isSidechain":true') -and -not $line.Contains('"isMeta":true') -and
                    -not $line.Contains('"type":"tool_result"') -and -not $line.Contains('local-command-') -and
                    -not $line.Contains('<command-name>')) {
                    if (-not $fresh.ContainsKey($key)) { $fresh[$key] = New-Object 'long[]' 12 }
                    $fresh[$key][0] += 1
                    $s.prompts = $s.prompts + 1
                }
                continue
            }
            if (-not ($line.Contains('"usage"') -or $line.Contains('"type":"tool_use"'))) { continue }
            try { $o = $line | ConvertFrom-Json } catch { continue }
            $m = $o.message
            if (-not $m) { continue }
            if (-not $fresh.ContainsKey($key)) { $fresh[$key] = New-Object 'long[]' 12 }
            $a = $fresh[$key]

            # Tokens, each message once (resumed sessions repeat old messages).
            $u = $m.usage
            $model = [string]$m.model
            if ($u -and $model -and -not $model.StartsWith('<')) {
                $dup = $m.id -and -not $seenMsg.Add(([string]$m.id + '|' + [string]$o.requestId))
                if (-not $dup) {
                    $a[10] += [long]$u.input_tokens + [long]$u.output_tokens + [long]$u.cache_creation_input_tokens
                    $a[11] += [long]$u.cache_read_input_tokens
                }
            }

            # Tool calls, each once.
            if ($m.content -and ($m.content -isnot [string])) {
                foreach ($c in $m.content) {
                    if ($c.type -ne 'tool_use') { continue }
                    if ($c.id -and -not $seenTool.Add([string]$c.id)) { continue }
                    $name = [string]$c.name
                    $inp = $c.input
                    $a[1] += 1
                    $s.calls = $s.calls + 1
                    if ($name -eq 'Edit') {
                        $a[2] += 1
                        $a[8] += Get-LineCount $inp.new_string
                        $a[9] += Get-LineCount $inp.old_string
                    } elseif ($name -eq 'MultiEdit') {
                        $a[2] += 1
                        foreach ($ed in @($inp.edits)) {
                            $a[8] += Get-LineCount $ed.new_string
                            $a[9] += Get-LineCount $ed.old_string
                        }
                    } elseif ($name -eq 'Write') {
                        $a[2] += 1
                        $a[8] += Get-LineCount $inp.content
                    } elseif ($name -eq 'NotebookEdit') {
                        $a[2] += 1
                        $a[8] += Get-LineCount $inp.new_source
                    } elseif ($name -eq 'Bash' -or $name -eq 'PowerShell') { $a[3] += 1 }
                    elseif ($name -eq 'Read') { $a[4] += 1 }
                    elseif ($name -eq 'Grep' -or $name -eq 'Glob') { $a[5] += 1 }
                    elseif ($name -eq 'WebSearch' -or $name -eq 'WebFetch') { $a[6] += 1 }
                    elseif ($name -eq 'Task' -or $name -eq 'Agent') { $a[7] += 1 }
                }
            }
        }
    }

    # Merge with older rows (only yesterday and today are redone).
    $cut = $since.ToString('yyyy-MM-dd', $inv)
    foreach ($k in @($existing.Keys)) { if ($k.Substring(0, 10) -ge $cut) { $existing.Remove($k) } }
    foreach ($k in $fresh.Keys) { $existing[$k] = $fresh[$k] }

    $rows = foreach ($k in ($existing.Keys | Sort-Object)) {
        $p = $k.Split('|'); $v = $existing[$k]
        [pscustomobject]@{
            date = $p[0]; hour = $p[1]; project = $p[2]; entrypoint = $p[3]
            prompts = $v[0]; tool_calls = $v[1]; edits = $v[2]; commands = $v[3]; reads = $v[4]; searches = $v[5]
            web = $v[6]; agents = $v[7]; lines_added = $v[8]; lines_removed = $v[9]; fresh_tokens = $v[10]; cache_read_tokens = $v[11]
        }
    }
    $rows | Export-Csv -Path $actCsv -NoTypeInformation -Encoding UTF8

    # Sessions: whole session logs seen in this run replace the older entry.
    $old = @{}
    if (Test-Path $sesCsv) { foreach ($r in (Import-Csv $sesCsv)) {
        if ($r.entrypoint -eq 'sdk-cli' -and [long]$r.tool_calls -eq 0) { continue }
        $old[$r.session] = $r } }
    foreach ($id in $sess.Keys) {
        $s = $sess[$id]
        if ($s.prompts -eq 0 -and $s.calls -eq 0) { continue }
        $short = $id.Substring(0, [Math]::Min(8, $id.Length))
        $old[$short] = [pscustomobject]@{
            session = $short
            date = $s.first.ToString('yyyy-MM-dd', $inv)
            start = $s.first.ToString('yyyy-MM-ddTHH:mm', $inv)
            end = $s.last.ToString('yyyy-MM-ddTHH:mm', $inv)
            active_minutes = [Math]::Round($s.active.TotalMinutes, 1).ToString($inv)
            prompts = $s.prompts
            tool_calls = $s.calls
            project = $(if ($s.proj) { $s.proj } else { 'unknown' })
            entrypoint = $(if ($s.entry) { $s.entry } else { 'unknown' })
        }
    }
    $sesRows = @($old.Values | Sort-Object start)
    $sesRows | Export-Csv -Path $sesCsv -NoTypeInformation -Encoding UTF8

    $a1 = $rows | ForEach-Object {
        '["{0}",{1},"{2}","{3}",{4},{5},{6},{7},{8},{9},{10},{11},{12},{13},{14},{15}]' -f $_.date, $_.hour, (ConvertTo-JsText $_.project), (ConvertTo-JsText $_.entrypoint),
            $_.prompts, $_.tool_calls, $_.edits, $_.commands, $_.reads, $_.searches, $_.web, $_.agents, $_.lines_added, $_.lines_removed, $_.fresh_tokens, $_.cache_read_tokens
    }
    $s1 = $sesRows | ForEach-Object {
        '["{0}","{1}","{2}","{3}",{4},{5},{6},"{7}","{8}"]' -f $_.session, $_.date, $_.start, $_.end, $_.active_minutes, $_.prompts, $_.tool_calls, (ConvertTo-JsText $_.project), (ConvertTo-JsText $_.entrypoint)
    }
    $js = 'window.ACTIVITY=[' + ($a1 -join ",`n") + '];' + "`n" + 'window.SESSIONS=[' + ($s1 -join ",`n") + '];'
    Set-Content -Path (Join-Path $data 'activity.js') -Value $js -Encoding UTF8

    # The numbers behind Claude Code's /stats screen (counts only). Claude Code keeps this file
    # longer than the transcripts, so it covers older months too.
    $cc = Join-Path $HOME '.claude\stats-cache.json'
    if (Test-Path $cc) {
        try {
            $raw = (Get-Content $cc -Raw).Trim()
            [void]($raw | ConvertFrom-Json)
            Set-Content -Path (Join-Path $data 'cc-stats.js') -Value ('window.CCSTATS=' + $raw + ';') -Encoding UTF8
        } catch {
            Add-Content -Path $log -Encoding UTF8 -Value ("{0}  stats-cache.json not readable: {1}" -f (Get-Date -Format 's'), $_.Exception.Message)
        }
    }
}
catch {
    Add-Content -Path $log -Encoding UTF8 -Value ("{0}  activity: {1}" -f (Get-Date -Format 's'), $_.Exception.Message)
    exit 1
}

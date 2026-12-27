# Handles claudeusage:// links sent by the dashboard buttons. Only two kinds are accepted:
#   claudeusage://refresh            -> runs refresh.ps1
#   claudeusage://import?d=<data>    -> saves your claude.ai chat counts to data\chats.js
# Anything else is ignored. The link carries no commands, only counts. Keep plain ASCII.
param([Parameter(ValueFromRemainingArguments = $true)] $UrlArgs)
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$data = Join-Path $root 'data'
$url = ([string]($UrlArgs -join ' ')).Trim().Trim('"')

if ($url -match '^claudeusage://refresh/?$') {
    & (Join-Path $root 'refresh.ps1')
    exit 0
}

if ($url -match '^claudeusage://import/?\?d=([A-Za-z0-9_-]{1,60000})/?$') {
    try {
        $b = $Matches[1].Replace('-', '+').Replace('_', '/')
        while ($b.Length % 4) { $b += '=' }
        $ms = New-Object System.IO.MemoryStream (, [Convert]::FromBase64String($b))
        $gz = New-Object System.IO.Compression.GZipStream ($ms, [System.IO.Compression.CompressionMode]::Decompress)
        $sr = New-Object System.IO.StreamReader ($gz, [System.Text.Encoding]::UTF8)
        $sb = New-Object System.Text.StringBuilder
        $buf = New-Object char[] 65536
        while (($n = $sr.Read($buf, 0, $buf.Length)) -gt 0) {
            [void]$sb.Append($buf, 0, $n)
            if ($sb.Length -gt 4000000) { throw 'Data too large' }
        }
        $o = $sb.ToString() | ConvertFrom-Json
        if ($o.v -ne 1) { throw 'Unknown format' }
        $days = @($o.days)
        if ($days.Count -lt 1 -or $days.Count -gt 20000) { throw 'Unexpected number of days' }
        $parts = New-Object System.Collections.Generic.List[string]
        foreach ($d in $days) {
            if ([string]$d.d -notmatch '^\d{4}-\d{2}-\d{2}$') { continue }
            $c = [Math]::Max(0, [Math]::Min(1000000, [long]$d.c))
            $h = [Math]::Max(0, [Math]::Min(1000000, [long]$d.h))
            $a = [Math]::Max(0, [Math]::Min(1000000, [long]$d.a))
            $parts.Add(('["{0}",{1},{2},{3}]' -f $d.d, $c, $h, $a))
        }
        if ($parts.Count -eq 0) { throw 'No valid days' }
        New-Item -ItemType Directory -Force -Path $data | Out-Null
        $stamp = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ss.fffZ', [Globalization.CultureInfo]::InvariantCulture)
        $tmp = Join-Path $data 'chats.js.tmp'
        Set-Content -Path $tmp -Value ('window.CHATS={"imported":"' + $stamp + '","days":[' + ($parts -join ',') + ']};') -Encoding ASCII
        Move-Item -Path $tmp -Destination (Join-Path $data 'chats.js') -Force
    } catch {
        Add-Content -Path (Join-Path $data 'errors.log') -Value ((Get-Date -Format s) + ' import: ' + $_.Exception.Message)
    }
    exit 0
}
exit 1

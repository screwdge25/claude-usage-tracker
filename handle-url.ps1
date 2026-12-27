# Handles claudeusage:// links sent by the dashboard buttons. Only two kinds are accepted:
#   claudeusage://refresh                 -> runs refresh.ps1
#   claudeusage://import?d=<days>         -> saves your claude.ai chat counts to data\chats.js
# <days> is plain text: entries like 20261227.3.12.14 (date.chats.sent.received) joined by _ .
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

if ($url -match '^claudeusage://import/?\?d=([0-9._]{1,60000})/?$') {
    try {
        $list = $Matches[1].Split('_')
        $parts = New-Object System.Collections.Generic.List[string]
        foreach ($e in $list) {
            if ($e -notmatch '^(\d{4})(\d{2})(\d{2})\.(\d{1,7})\.(\d{1,7})\.(\d{1,7})$') { continue }
            $y = $Matches[1]; $m = [int]$Matches[2]; $d = [int]$Matches[3]
            if ($m -lt 1 -or $m -gt 12 -or $d -lt 1 -or $d -gt 31) { continue }
            $parts.Add(('["{0}-{1:00}-{2:00}",{3},{4},{5}]' -f $y, $m, $d, [long]$Matches[4], [long]$Matches[5], [long]$Matches[6]))
            if ($parts.Count -gt 20000) { throw 'Too many days' }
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

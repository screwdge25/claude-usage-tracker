# Creates the Start Menu entries (run by the installer). Keep plain ASCII.
param([string]$Exe)
$ErrorActionPreference = 'Stop'
$dir = $PSScriptRoot
$menu = Join-Path ([Environment]::GetFolderPath('Programs')) 'Claude Usage Tracker'
New-Item -ItemType Directory -Force -Path $menu | Out-Null
$shell = New-Object -ComObject WScript.Shell
$items = @(
    @('Claude usage widget', '--widget'),
    @('Claude usage dashboard', '--dashboard'),
    @('Claude Wrapped', '--wrapped'),
    @('Uninstall Claude Usage Tracker', '--uninstall')
)
foreach ($i in $items) {
    $l = $shell.CreateShortcut((Join-Path $menu ($i[0] + '.lnk')))
    $l.TargetPath = $Exe
    $l.Arguments = $i[1]
    $l.WorkingDirectory = $dir
    if (Test-Path (Join-Path $dir 'icon.ico')) { $l.IconLocation = (Join-Path $dir 'icon.ico') + ',0' }
    $l.Save()
}

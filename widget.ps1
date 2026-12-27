# Small desktop card showing the saved usage. Keep this file plain ASCII.
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$csv = Join-Path $root 'data\readings.csv'
$posFile = Join-Path $root 'data\widget-position.txt'
$openFile = Join-Path $root 'data\widget-expanded.txt'
$resetFile = Join-Path $root 'data\session-reset.txt'
$inv = [Globalization.CultureInfo]::InvariantCulture
$cfgFile = Join-Path $root 'data\config.js'
$script:cfg = @{}
$script:renewals = @()
$script:resetDay = 1; $script:resetHour = 0; $script:resetMin = 0
$script:lastResetsText = ''

# Settings live in data\config.js (written by the Settings window, or edit by hand).
function Load-Config {
    $c = @{ resetMode = 'auto'; resetDay = 1; resetHour = 0; resetMinute = 0; cycleDay = 1; renewals = @(); planPrice = 20 }
    if (Test-Path $cfgFile) {
        try {
            $raw = (Get-Content $cfgFile -Raw) -replace '^\s*window\.CONFIG\s*=\s*', '' -replace ';\s*$', ''
            $j = $raw | ConvertFrom-Json
            if ($j.resetMode) { $c.resetMode = [string]$j.resetMode }
            if ($null -ne $j.resetDay) { $c.resetDay = [int]$j.resetDay }
            if ($null -ne $j.resetHour) { $c.resetHour = [int]$j.resetHour }
            if ($null -ne $j.resetMinute) { $c.resetMinute = [int]$j.resetMinute }
            if ($j.planPrice -and [double]$j.planPrice -gt 0) { $c.planPrice = [double]$j.planPrice }
            if ($j.cycleDay) { $c.cycleDay = [Math]::Max(1, [Math]::Min(31, [int]$j.cycleDay)) }
            foreach ($s in @($j.renewals)) {
                try { $c.renewals += [datetime]::ParseExact([string]$s, 'yyyy-MM-dd', $inv) } catch {}
            }
        } catch {}
    }
    $c.renewals = @($c.renewals | Sort-Object)
    $script:cfg = $c
}
Load-Config
$seenFile = Join-Path $root 'data\wrapped-seen.txt'
$script:sparkleKey = ''

$first = $false
$mutex = New-Object Threading.Mutex($true, 'ClaudeUsageWidget', [ref]$first)
if (-not $first) { exit }

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$script:tray = $null

$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Claude usage" Width="200" SizeToContent="Height" WindowStyle="None"
        AllowsTransparency="True" Background="Transparent" ShowInTaskbar="False"
        ResizeMode="NoResize" FontFamily="Segoe UI" FontSize="12" Foreground="#F3ECE2">
  <Window.ContextMenu>
    <ContextMenu>
      <MenuItem Header="Open dashboard"/>
      <MenuItem Header="Open Wrapped"/>
      <MenuItem Header="Refresh stats now"/>
      <MenuItem Header="Settings..."/>
      <MenuItem Header="Always on top" IsCheckable="True"/>
      <MenuItem Header="Hide to tray"/>
      <MenuItem Header="Exit"/>
    </ContextMenu>
  </Window.ContextMenu>
  <Border Background="#F216130F" BorderBrush="#332D25" BorderThickness="1" CornerRadius="12" Padding="12,8,12,10">
    <StackPanel>
      <DockPanel>
        <Image x:Name="Logo" DockPanel.Dock="Left" Width="16" Height="16" Margin="0,0,6,0" VerticalAlignment="Center" RenderOptions.BitmapScalingMode="HighQuality"/>
        <Button x:Name="Sparkle" DockPanel.Dock="Right" Content="&#10022;" Visibility="Collapsed" Background="Transparent" Foreground="#F5C84C" BorderThickness="0" Padding="4,0" FontSize="15" Cursor="Hand" RenderTransformOrigin="0.5,0.5">
          <Button.RenderTransform><ScaleTransform x:Name="SparkScale" ScaleX="1" ScaleY="1"/></Button.RenderTransform>
        </Button>
        <Button x:Name="Gear" DockPanel.Dock="Right" Content="&#9881;" Background="Transparent" Foreground="#A1968A" BorderThickness="0" Padding="4,0" Cursor="Hand" ToolTip="Settings"/>
        <Button x:Name="Refresh" DockPanel.Dock="Right" Content="&#8635;" Background="Transparent" Foreground="#A1968A" BorderThickness="0" Padding="4,0" Cursor="Hand" ToolTip="Refresh stats now"/>
        <Button x:Name="Toggle" DockPanel.Dock="Right" Content="&#9662;" Background="Transparent" Foreground="#A1968A" BorderThickness="0" Padding="6,0" Cursor="Hand" ToolTip="Show more"/>
        <TextBlock Text="Week" Foreground="#A1968A" VerticalAlignment="Center"/>
      </DockPanel>
      <DockPanel>
        <TextBlock x:Name="Week" DockPanel.Dock="Right" FontFamily="Georgia" FontSize="24"/>
        <TextBlock x:Name="WeekLeft" Foreground="#A1968A" VerticalAlignment="Bottom" FontSize="11"/>
      </DockPanel>
      <Grid x:Name="WeekBar" Height="4" Margin="0,3,0,0">
        <Grid.ColumnDefinitions>
          <ColumnDefinition Width="0*"/>
          <ColumnDefinition Width="100*"/>
        </Grid.ColumnDefinitions>
        <Border Grid.ColumnSpan="2" CornerRadius="2">
          <Border.Background>
            <LinearGradientBrush StartPoint="0,0" EndPoint="1,0">
              <GradientStop Color="#7FB069" Offset="0"/>
              <GradientStop Color="#E08A5B" Offset="0.6"/>
              <GradientStop Color="#E0654F" Offset="0.85"/>
              <GradientStop Color="#D64545" Offset="1"/>
            </LinearGradientBrush>
          </Border.Background>
        </Border>
        <Border Grid.Column="1" Background="#332D25" CornerRadius="0,2,2,0"/>
      </Grid>
      <TextBlock x:Name="WeekReset" Foreground="#A1968A" FontSize="11" Margin="0,4,0,0"/>
      <DockPanel Margin="0,8,0,0">
        <TextBlock x:Name="Session" DockPanel.Dock="Right"/>
        <TextBlock Text="Session" Foreground="#A1968A"/>
      </DockPanel>
      <TextBlock x:Name="SessionReset" Foreground="#A1968A" FontSize="11"/>
      <StackPanel x:Name="More" Visibility="Collapsed" Margin="0,10,0,0">
        <DockPanel>
          <TextBlock x:Name="Today" DockPanel.Dock="Right"/>
          <TextBlock Text="Today (session use)" Foreground="#A1968A"/>
        </DockPanel>
        <DockPanel Margin="0,3,0,0">
          <TextBlock x:Name="WeekUse" DockPanel.Dock="Right"/>
          <TextBlock x:Name="SinceLabel" Text="Since reset (session use)" Foreground="#A1968A"/>
        </DockPanel>
        <UniformGrid x:Name="Bars" Rows="1" Height="56" Margin="0,10,0,0"/>
        <TextBlock x:Name="Updated" FontSize="10" Foreground="#A1968A" Margin="0,6,0,0"/>
        <UniformGrid Columns="2" Margin="0,8,0,0">
          <Button x:Name="OpenStats" Content="Full stats" Margin="0,0,3,0" Padding="0,3" Background="#332D25" Foreground="#F3ECE2" BorderThickness="0" Cursor="Hand"/>
          <Button x:Name="OpenWrapped" Content="Wrapped" Margin="3,0,0,0" Padding="0,3" Background="#E08A5B" Foreground="#16130F" BorderThickness="0" Cursor="Hand"/>
        </UniformGrid>
      </StackPanel>
    </StackPanel>
  </Border>
</Window>
'@
$w = [Windows.Markup.XamlReader]::Parse($xaml)
$ui = @{}
foreach ($n in 'Toggle','Week','WeekLeft','WeekBar','WeekReset','Session','SessionReset','More','Today','WeekUse','Bars','Updated','OpenStats','OpenWrapped','Sparkle','SparkScale','Gear','SinceLabel','Logo','Refresh') { $ui[$n] = $w.FindName($n) }
$logoFile = Join-Path $root 'icon.png'
if (Test-Path $logoFile) {
    $bi = New-Object System.Windows.Media.Imaging.BitmapImage
    $bi.BeginInit(); $bi.UriSource = New-Object System.Uri($logoFile); $bi.CacheOption = 'OnLoad'; $bi.EndInit()
    $ui.Logo.Source = $bi
} else { $ui.Logo.Visibility = 'Collapsed' }

function Get-WeekStart([datetime]$d) {
    $s = $d.Date.AddHours($script:resetHour).AddMinutes($script:resetMin).AddDays(-((([int]$d.DayOfWeek - [int]$script:resetDay) + 7) % 7))
    if ($s -gt $d) { $s = $s.AddDays(-7) }
    return $s
}

# Bar fill plus a warning colour for the number: cream, then orange, then red.
function Set-Meter([double]$v) {
    $v = [Math]::Max(0, [Math]::Min(100, $v))
    $cols = $ui.WeekBar.ColumnDefinitions
    $cols[0].Width = New-Object Windows.GridLength($v, 'Star')
    $cols[1].Width = New-Object Windows.GridLength((100 - $v), 'Star')
    $hex = if ($v -ge 85) { '#E0654F' } elseif ($v -ge 60) { '#E08A5B' } else { '#F3ECE2' }
    $ui.Week.Foreground = (New-Object Windows.Media.BrushConverter).ConvertFromString($hex)
}

function Format-Span([timespan]$t) {
    if ($t.TotalMinutes -lt 1) { return 'under 1m' }
    if ($t.Days -gt 0) { return '{0}d {1}h' -f $t.Days, $t.Hours }
    if ($t.Hours -gt 0) { return '{0}h {1}m' -f $t.Hours, $t.Minutes }
    return '{0}m' -f $t.Minutes
}

# Reads text like "Dec 22 at 11pm (Europe/Warsaw)" or "Dec 25, 2am (...)".
function ConvertFrom-ResetText([string]$text, [datetime]$now) {
    $m = [regex]::Match($text, '([A-Z][a-z]{2})\s+(\d{1,2})(?:,|\s+at)\s+(\d{1,2})(?::(\d{2}))?\s*(am|pm)')
    if (-not $m.Success) { return $null }
    $mins = if ($m.Groups[4].Success) { $m.Groups[4].Value } else { '00' }
    $stamp = '{0} {1} {2} {3}:{4} {5}' -f $m.Groups[1].Value, $m.Groups[2].Value, $now.Year, $m.Groups[3].Value, $mins, $m.Groups[5].Value.ToUpper()
    try { $d = [datetime]::ParseExact($stamp, 'MMM d yyyy h:mm tt', $inv) } catch { return $null }
    if ($d -lt $now.AddDays(-30)) { $d = $d.AddYears(1) }
    return $d
}

function Get-SessionReset([datetime]$now) {
    if (-not (Test-Path $resetFile)) { return $null }
    return ConvertFrom-ResetText (Get-Content $resetFile -Raw) $now
}

# Weekly reset: detected from the latest reading, unless set by hand in Settings.
function Set-ResetRule([datetime]$now) {
    $c = $script:cfg
    $script:resetDay = [int]$c.resetDay; $script:resetHour = [int]$c.resetHour; $script:resetMin = [int]$c.resetMinute
    if ($c.resetMode -eq 'manual') { return }
    $d = ConvertFrom-ResetText $script:lastResetsText $now
    if ($d) { $script:resetDay = [int]$d.DayOfWeek; $script:resetHour = $d.Hour; $script:resetMin = $d.Minute }
}

function Get-MonthlyDates([int]$day, [datetime]$from, [datetime]$to) {
    $out = @()
    $y = $from.Year; $m = $from.Month
    while ($true) {
        $dt = New-Object DateTime $y, $m, ([Math]::Min($day, [DateTime]::DaysInMonth($y, $m)))
        if ($dt -gt $to) { break }
        if ($dt -ge $from) { $out += $dt }
        $m++
        if ($m -gt 12) { $m = 1; $y++ }
    }
    $out
}

# Billing periods: between your renewal dates, projected monthly beyond them (calendar months if none).
function Get-PeriodStart([datetime]$d) {
    $from = (Get-Date).Date.AddDays(-400); $to = (Get-Date).Date.AddDays(62)
    $r = @($script:cfg.renewals)
    if ($r.Count -eq 0) {
        $starts = @(Get-MonthlyDates ([int]$script:cfg.cycleDay) $from $to)
    } else {
        $first = $r[0]; $last = $r[$r.Count - 1]
        $starts = @(Get-MonthlyDates $first.Day $from $first.AddDays(-1)) + $r + @(Get-MonthlyDates $last.Day $last.AddDays(1) $to)
    }
    $hit = @($starts | ForEach-Object { $_ } | Where-Object { $_ -is [datetime] -and $_ -le $d.Date } | Sort-Object)
    if ($hit.Count -eq 0) { return New-Object DateTime $d.Year, $d.Month, 1 }
    return $hit[$hit.Count - 1]
}

function Update-Card {
    Load-Config
    if (-not (Test-Path $csv)) { $ui.Updated.Text = 'No readings yet'; return }
    $sess = @{}; $prevSession = $null; $last = $null
    $curP = Get-PeriodStart (Get-Date)
    $prevP = Get-PeriodStart ($curP.AddDays(-1))
    $hasPrev = $false
    foreach ($r in (Import-Csv $csv)) {
        $at = [DateTimeOffset]::Parse($r.time, $inv).LocalDateTime
        $key = $at.ToString('yyyy-MM-dd', $inv)
        if (-not $sess.ContainsKey($key)) { $sess[$key] = 0.0 }
        $sNow = if ($r.session -ne '') { [double]::Parse($r.session, $inv) } else { $null }
        if ($null -ne $sNow -and $null -ne $prevSession) {
            if ($sNow -ge $prevSession) { $sess[$key] += $sNow - $prevSession } else { $sess[$key] += $sNow }
        }
        $prevSession = $sNow
        if ($at -ge $prevP -and $at -lt $curP) { $hasPrev = $true }
        $last = @{ at = $at; week = [double]::Parse($r.week, $inv); session = $r.session }
        $script:lastResetsText = [string]$r.resets
    }
    if ($null -eq $last) { return }

    # A sparkle appears once a finished month has data you have not opened yet.
    $script:sparkleKey = $prevP.ToString('yyyy-MM-dd', $inv)
    $seen = if (Test-Path $seenFile) { (Get-Content $seenFile -Raw).Trim() } else { '' }
    $ui.Sparkle.Visibility = if ($hasPrev -and $seen -ne $script:sparkleKey) { 'Visible' } else { 'Collapsed' }
    $ui.Sparkle.ToolTip = 'Your Wrapped is ready'

    $now = Get-Date
    Set-ResetRule $now
    $weekStart = Get-WeekStart $now
    $ui.SinceLabel.Text = 'Since ' + $weekStart.ToString('dddd', $inv) + ' (session use)'
    if ((Get-WeekStart $last.at) -eq $weekStart) {
        $ui.Week.Text = '{0:0}%' -f $last.week
        $ui.WeekLeft.Text = '{0:0}% left' -f (100 - $last.week)
        Set-Meter $last.week
    } else {
        $ui.Week.Text = '-'; $ui.WeekLeft.Text = ''; Set-Meter 0
    }
    $ui.WeekReset.Text = 'resets in ' + (Format-Span ($weekStart.AddDays(7) - $now))

    $ui.Session.Text = if ($last.session) { $last.session + '%' } else { '-' }
    $sr = Get-SessionReset $now
    $ui.SessionReset.Text = if ($sr -and $sr -gt $now) { 'resets in ' + (Format-Span ($sr - $now)) } else { 'no active session' }

    $ui.Today.Text = '{0:0}%' -f [double]$sess[$now.ToString('yyyy-MM-dd', $inv)]
    $sinceFriday = 0.0
    foreach ($k in $sess.Keys) {
        if ([datetime]::ParseExact($k, 'yyyy-MM-dd', $inv) -ge $weekStart.Date) { $sinceFriday += $sess[$k] }
    }
    $ui.WeekUse.Text = '{0:0}%' -f $sinceFriday

    $values = 6..0 | ForEach-Object { [double]$sess[$now.AddDays(-$_).ToString('yyyy-MM-dd', $inv)] }
    $max = [Math]::Max(1, ($values | Measure-Object -Maximum).Maximum)
    $ui.Bars.Children.Clear()
    for ($i = 0; $i -lt 7; $i++) {
        $day = $now.AddDays($i - 6)
        $column = New-Object Windows.Controls.StackPanel
        $column.VerticalAlignment = 'Bottom'
        $column.ToolTip = '{0}: {1:0}%' -f $day.ToString('ddd d MMM', $inv), $values[$i]
        $bar = New-Object Windows.Controls.Border
        $bar.Width = 14
        $bar.Height = 2 + 34 * $values[$i] / $max
        $bar.CornerRadius = 3
        $bar.Background = '#E08A5B'
        $label = New-Object Windows.Controls.TextBlock
        $label.Text = $day.ToString('ddd', $inv).Substring(0, 2)
        $label.FontSize = 9
        $label.Foreground = '#A1968A'
        $label.HorizontalAlignment = 'Center'
        [void]$column.Children.Add($bar)
        [void]$column.Children.Add($label)
        [void]$ui.Bars.Children.Add($column)
    }
    $ui.Updated.Text = 'Last reading ' + $last.at.ToString('d MMM, HH:mm', $inv)
    if ($script:tray) { $script:tray.Text = 'Claude usage: week ' + $ui.Week.Text + ', session ' + $ui.Session.Text }
}

function Set-Expanded([bool]$open) {
    $ui.More.Visibility = if ($open) { 'Visible' } else { 'Collapsed' }
    $ui.Toggle.Content = if ($open) { [string][char]0x25B4 } else { [string][char]0x25BE }
    $ui.Toggle.ToolTip = if ($open) { 'Show less' } else { 'Show more' }
    Set-Content $openFile ([string]$open)
}

# Position: last saved one if still on screen, otherwise top right.
$screen = [Windows.SystemParameters]::WorkArea
$w.Left = $screen.Right - 220
$w.Top = $screen.Top + 20
if (Test-Path $posFile) {
    $p = (Get-Content $posFile) -split ';'
    $left = [double]::Parse($p[0], $inv); $top = [double]::Parse($p[1], $inv)
    $vl = [Windows.SystemParameters]::VirtualScreenLeft
    $vt = [Windows.SystemParameters]::VirtualScreenTop
    if ($left -ge $vl -and $top -ge $vt -and
        $left -lt $vl + [Windows.SystemParameters]::VirtualScreenWidth - 50 -and
        $top -lt $vt + [Windows.SystemParameters]::VirtualScreenHeight - 50) {
        $w.Left = $left; $w.Top = $top
    }
}

$settingsXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Claude usage - Settings" Width="400" SizeToContent="Height" ResizeMode="NoResize"
        WindowStartupLocation="CenterScreen" Background="#16130F" Foreground="#F3ECE2"
        FontFamily="Segoe UI" FontSize="12">
  <StackPanel Margin="18">
    <TextBlock Text="Weekly reset" FontSize="14" FontWeight="SemiBold"/>
    <RadioButton x:Name="ResetAuto" Content="Detect automatically (recommended)" Margin="0,8,0,0" Foreground="#F3ECE2"/>
    <TextBlock x:Name="Detected" Foreground="#A1968A" Margin="20,2,0,0"/>
    <RadioButton x:Name="ResetManual" Content="Set it myself" Margin="0,8,0,0" Foreground="#F3ECE2"/>
    <StackPanel x:Name="ManualRow" Orientation="Horizontal" Margin="20,4,0,0">
      <ComboBox x:Name="DayBox" Width="120" Foreground="#000000"/>
      <TextBox x:Name="TimeBox" Width="60" Margin="8,0,0,0" Padding="3" Background="#332D25" Foreground="#F3ECE2" CaretBrush="#F3ECE2" ToolTip="24-hour time, for example 02:00"/>
    </StackPanel>
    <TextBlock Text="Billing renewals" FontSize="14" FontWeight="SemiBold" Margin="0,16,0,0"/>
    <TextBlock TextWrapping="Wrap" Foreground="#A1968A" Margin="0,4,0,6"
               Text="Wrapped 'months' run from one renewal to the next. Pick a date you were billed in the calendar and it is added to the list (the last two or three are enough). Later months are projected on the same day. No dates = calendar months."/>
    <DatePicker x:Name="RenewalPicker" Width="170" HorizontalAlignment="Left" Foreground="#000000" SelectedDateFormat="Short"/>
    <ListBox x:Name="RenewalList" Height="84" Margin="0,6,0,0" Background="#332D25" Foreground="#F3ECE2" BorderThickness="0"/>
    <Button x:Name="RemoveRenewal" Content="Remove selected" HorizontalAlignment="Left" Margin="0,6,0,0" Padding="10,3" Background="#332D25" Foreground="#F3ECE2" BorderThickness="0"/>
    <TextBlock x:Name="Err" Foreground="#E0654F" Margin="0,8,0,0" TextWrapping="Wrap"/>
    <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,14,0,0">
      <Button x:Name="Cancel" Content="Cancel" Width="80" Padding="0,4" Background="#332D25" Foreground="#F3ECE2" BorderThickness="0"/>
      <Button x:Name="Save" Content="Save" Width="80" Margin="8,0,0,0" Padding="0,4" Background="#E08A5B" Foreground="#16130F" BorderThickness="0"/>
    </StackPanel>
  </StackPanel>
</Window>
'@

function Save-Settings {
    $e = $script:dlgUi
    $e.Err.Text = ''
    $manual = [bool]$e.ResetManual.IsChecked
    $h = [int]$script:cfg.resetHour; $mi = [int]$script:cfg.resetMinute
    $tm = [regex]::Match($e.TimeBox.Text.Trim(), '^(\d{1,2}):(\d{2})$')
    if ($tm.Success -and [int]$tm.Groups[1].Value -le 23 -and [int]$tm.Groups[2].Value -le 59) {
        $h = [int]$tm.Groups[1].Value; $mi = [int]$tm.Groups[2].Value
    } elseif ($manual) {
        $e.Err.Text = 'Time must look like 02:00 (24-hour).'
        return
    }
    $dates = @()
    foreach ($t in @($e.RenewalList.Items)) {
        try { $dates += [datetime]::ParseExact([string]$t, 'yyyy-MM-dd', $inv) } catch {}
    }
    $dates = @($dates | Sort-Object)
    $list = (@($dates | ForEach-Object { '"' + $_.ToString('yyyy-MM-dd', $inv) + '"' }) -join ',')
    $mode = if ($manual) { 'manual' } else { 'auto' }
    $day = [Math]::Max(0, [int]$e.DayBox.SelectedIndex)
    $json = 'window.CONFIG={{"resetMode":"{0}","resetDay":{1},"resetHour":{2},"resetMinute":{3},"cycleDay":{4},"renewals":[{5}],"planPrice":{6}}};' -f $mode, $day, $h, $mi, [int]$script:cfg.cycleDay, $list, ([double]$script:cfg.planPrice).ToString($inv)
    Set-Content -Path $cfgFile -Value $json -Encoding ASCII
    $script:dlgWin.Close()
    try { Update-Card } catch {}
}

function Open-Settings {
    $d = [Windows.Markup.XamlReader]::Parse($settingsXaml)
    $e = @{}
    foreach ($n in 'ResetAuto','ResetManual','Detected','ManualRow','DayBox','TimeBox','RenewalPicker','RenewalList','RemoveRenewal','Err','Save','Cancel') { $e[$n] = $d.FindName($n) }
    $script:dlgWin = $d; $script:dlgUi = $e
    foreach ($n in 'Sunday','Monday','Tuesday','Wednesday','Thursday','Friday','Saturday') { [void]$e.DayBox.Items.Add($n) }
    Load-Config
    $c = $script:cfg
    $manual = ($c.resetMode -eq 'manual')
    $e.DayBox.SelectedIndex = [Math]::Max(0, [Math]::Min(6, [int]$c.resetDay))
    $e.TimeBox.Text = '{0:00}:{1:00}' -f [int]$c.resetHour, [int]$c.resetMinute
    $det = ConvertFrom-ResetText $script:lastResetsText (Get-Date)
    $e.Detected.Text = if ($det) { 'Detected from Claude: ' + $det.ToString('dddd HH:mm', $inv) } else { 'Not detected yet (needs one saved reading).' }
    $e.ResetAuto.IsChecked = (-not $manual)
    $e.ResetManual.IsChecked = $manual
    $e.ManualRow.IsEnabled = $manual
    $e.ResetManual.Add_Checked({ $script:dlgUi.ManualRow.IsEnabled = $true })
    $e.ResetAuto.Add_Checked({ $script:dlgUi.ManualRow.IsEnabled = $false })
    foreach ($rd in @($c.renewals)) { [void]$e.RenewalList.Items.Add($rd.ToString('yyyy-MM-dd', $inv)) }
    $e.RenewalPicker.Add_SelectedDateChanged({
        $u = $script:dlgUi
        $sel = $u.RenewalPicker.SelectedDate
        if ($null -eq $sel) { return }
        $txt = ([datetime]$sel).ToString('yyyy-MM-dd', $inv)
        $all = @($u.RenewalList.Items | ForEach-Object { [string]$_ })
        if ($all -notcontains $txt) { $all = @($all + $txt | Sort-Object) }
        $u.RenewalList.Items.Clear()
        foreach ($x in $all) { [void]$u.RenewalList.Items.Add($x) }
        $u.RenewalPicker.SelectedDate = $null
    })
    $e.RemoveRenewal.Add_Click({
        $u = $script:dlgUi
        if ($null -ne $u.RenewalList.SelectedItem) { $u.RenewalList.Items.Remove($u.RenewalList.SelectedItem) }
    })
    $e.Cancel.Add_Click({ $script:dlgWin.Close() })
    $e.Save.Add_Click({ Save-Settings })
    $d.Owner = $w
    [void]$d.ShowDialog()
}

# Refresh now: runs refresh.ps1 (usage reading, tokens, activity) hidden, then re-reads the card.
$script:refreshProc = $null
$script:refreshTimer = New-Object Windows.Threading.DispatcherTimer
$script:refreshTimer.Interval = [TimeSpan]::FromSeconds(2)
$script:refreshTimer.Add_Tick({
    if ($null -eq $script:refreshProc -or $script:refreshProc.HasExited) {
        $script:refreshTimer.Stop()
        try { Update-Card } catch { $ui.Updated.Text = 'Could not read the data' }
    }
})
function Start-Refresh {
    if ($null -ne $script:refreshProc -and -not $script:refreshProc.HasExited) { return }
    $ui.Updated.Text = 'Refreshing...'
    $args2 = '--headless powershell.exe -NoProfile -ExecutionPolicy Bypass -File "{0}"' -f (Join-Path $root 'refresh.ps1')
    $script:refreshProc = Start-Process -FilePath "$env:SystemRoot\System32\conhost.exe" -ArgumentList $args2 -PassThru
    $script:refreshTimer.Start()
}

# Tray icon (notification area): bring the card back, hide it, open pages, exit.
function Show-Card {
    $w.Show()
    if ($w.WindowState -eq 'Minimized') { $w.WindowState = 'Normal' }
    $w.Topmost = $true
    [void]$w.Activate()
    $w.Topmost = [bool]$menu[4].IsChecked
}
$iconFile = Join-Path $root 'icon.ico'
$script:tray = New-Object System.Windows.Forms.NotifyIcon
if (Test-Path $iconFile) {
    $script:tray.Icon = New-Object System.Drawing.Icon($iconFile, 16, 16)
} else {
    $bmp = New-Object System.Drawing.Bitmap 16, 16
    $gfx = [System.Drawing.Graphics]::FromImage($bmp)
    $gfx.SmoothingMode = 'AntiAlias'
    $gfx.FillEllipse((New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(224, 138, 91))), 1, 1, 14, 14)
    $gfx.Dispose()
    $script:tray.Icon = [System.Drawing.Icon]::FromHandle($bmp.GetHicon())
}
$script:tray.Text = 'Claude usage'
$tm = New-Object System.Windows.Forms.ContextMenuStrip
[void]$tm.Items.Add('Show card').Add_Click({ Show-Card })
[void]$tm.Items.Add('Hide card').Add_Click({ $w.Hide() })
[void]$tm.Items.Add('Settings...').Add_Click({ Show-Card; Open-Settings })
[void]$tm.Items.Add('Open dashboard').Add_Click({ Start-Process (Join-Path $root 'dashboard.html') })
[void]$tm.Items.Add('Open Wrapped').Add_Click({ Start-Process (Join-Path $root 'wrapped.html') })
[void]$tm.Items.Add('Refresh stats now').Add_Click({ Start-Refresh })
$script:trayTop = New-Object System.Windows.Forms.ToolStripMenuItem 'Always on top'
$script:trayTop.CheckOnClick = $true
$script:trayTop.Add_Click({ $w.Topmost = $script:trayTop.Checked; $menu[4].IsChecked = $script:trayTop.Checked })
[void]$tm.Items.Add($script:trayTop)
[void]$tm.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
[void]$tm.Items.Add('Exit').Add_Click({ $w.Close() })
$script:tray.ContextMenuStrip = $tm
$script:tray.Add_MouseClick({ if ($args[1].Button -eq [System.Windows.Forms.MouseButtons]::Left) { Show-Card } })
$script:tray.Visible = $true
$w.Add_Closed({ $script:tray.Visible = $false; $script:tray.Dispose() })

$w.Add_MouseLeftButtonDown({
    $w.DragMove()
    Set-Content $posFile ($w.Left.ToString($inv) + ';' + $w.Top.ToString($inv))
})
$ui.Toggle.Add_Click({ Set-Expanded ($ui.More.Visibility -ne 'Visible') })
$menu = $w.ContextMenu.Items
$menu[0].Add_Click({ Start-Process (Join-Path $root 'dashboard.html') })
$menu[1].Add_Click({ Start-Process (Join-Path $root 'wrapped.html') })
$menu[2].Add_Click({ Start-Refresh })
$menu[3].Add_Click({ Open-Settings })
$menu[4].Add_Click({ $w.Topmost = $menu[4].IsChecked; $script:trayTop.Checked = $menu[4].IsChecked })
$menu[5].Add_Click({ $w.Hide() })
$menu[6].Add_Click({ $w.Close() })
$ui.Gear.Add_Click({ Open-Settings })
$ui.Refresh.Add_Click({ Start-Refresh })
$ui.OpenStats.Add_Click({ Start-Process (Join-Path $root 'dashboard.html') })
$ui.OpenWrapped.Add_Click({ Start-Process (Join-Path $root 'wrapped.html') })

$ui.Sparkle.Add_Click({
    Set-Content $seenFile $script:sparkleKey
    $ui.Sparkle.Visibility = 'Collapsed'
    Start-Process ('file:///' + ((Join-Path $root 'wrapped.html') -replace '\\', '/') + '?month=' + $script:sparkleKey)
})
$glow = New-Object Windows.Media.Animation.DoubleAnimation
$glow.From = 0.35; $glow.To = 1
$glow.Duration = New-Object Windows.Duration ([TimeSpan]::FromSeconds(0.8))
$glow.AutoReverse = $true
$glow.RepeatBehavior = [Windows.Media.Animation.RepeatBehavior]::Forever
$ui.Sparkle.BeginAnimation([Windows.UIElement]::OpacityProperty, $glow)
$pulse = New-Object Windows.Media.Animation.DoubleAnimation
$pulse.From = 0.8; $pulse.To = 1.2
$pulse.Duration = New-Object Windows.Duration ([TimeSpan]::FromSeconds(0.8))
$pulse.AutoReverse = $true
$pulse.RepeatBehavior = [Windows.Media.Animation.RepeatBehavior]::Forever
$ui.SparkScale.BeginAnimation([Windows.Media.ScaleTransform]::ScaleXProperty, $pulse)
$ui.SparkScale.BeginAnimation([Windows.Media.ScaleTransform]::ScaleYProperty, $pulse)

$timer = New-Object Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromSeconds(30)
$timer.Add_Tick({ try { Update-Card } catch { $ui.Updated.Text = 'Could not read the data' } })
$timer.Start()
Set-Expanded ((Test-Path $openFile) -and ((Get-Content $openFile) -eq 'True'))
Update-Card
[void]$w.ShowDialog()

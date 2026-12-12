# The launcher window: the options of options.ini as choices, then starts the game as
# series-x.cmd or series-s.cmd would. Started by launcher.cmd in the package's folder.
# Everything it changes is written to options.ini (its comments are kept), so the .cmd files
# and the window always agree.
param([string]$Root = (Split-Path -Parent $PSScriptRoot), [switch]$NoStart)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
# The console this runs in is hidden here, not by `-WindowStyle Hidden` in launcher.cmd: Windows
# hands that "hidden" to the first window the process shows, which could be this window.
Add-Type -Namespace LarpLauncher -Name Native -MemberDefinition @'
[DllImport("kernel32.dll")] public static extern System.IntPtr GetConsoleWindow();
[DllImport("user32.dll")] public static extern bool ShowWindow(System.IntPtr window, int show);
'@
[void][LarpLauncher.Native]::ShowWindow([LarpLauncher.Native]::GetConsoleWindow(), 0)
[System.Windows.Forms.Application]::EnableVisualStyles()

$ini = Join-Path $Root 'options.ini'
$state = Join-Path $Root 'launcher.ini'

# --- options.ini: read and write single `key = value` lines, keeping everything else ---
function Read-Options {
    $o = @{}
    if (Test-Path $ini) {
        foreach ($line in Get-Content $ini) {
            $t = ($line -replace '[;#].*$', '').Trim()
            if (-not $t) { continue }
            $k, $v = $t -split '=', 2 | ForEach-Object { $_.Trim().ToLowerInvariant() }
            if ($null -ne $v) { $o[$k] = $v }
        }
    }
    $o
}
function Write-Options([hashtable]$values) {
    $lines = if (Test-Path $ini) { [System.Collections.Generic.List[string]](Get-Content $ini) } else { [System.Collections.Generic.List[string]]::new() }
    foreach ($k in $values.Keys) {
        $set = "$k = $($values[$k])"
        $at = -1
        for ($i = 0; $i -lt $lines.Count; $i++) {
            if ($lines[$i] -match "^\s*$([regex]::Escape($k))\s*=") { $at = $i; break }
        }
        if ($at -ge 0) { $lines[$at] = $set } else { $lines.Add($set) }
    }
    Set-Content -Path $ini -Value $lines -Encoding utf8
}

# --- the card, for the hint and "Auto" ---
$card = try {
    # The card the game runs on: a dedicated one before a CPU's built-in graphics (larp asks Windows for
    # the high-performance adapter; the first one Windows lists can be the built-in one).
    $all = @(Get-CimInstance Win32_VideoController | Where-Object { $_.Name -notmatch 'Basic|Virtual|Remote' })
    $builtIn = '^(AMD )?Radeon\(TM\) Graphics$|^AMD Radeon Graphics$|Radeon(\(TM\))? [0-9]+M|Vega [0-9]+ Graphics|Intel\(R\) (UHD|HD|Iris|Arc\(TM\) Graphics$)|^Intel\(R\) Graphics'
    $dedicated = @($all | Where-Object { $_.Name -notmatch $builtIn })
    if ($dedicated.Count -gt 0) { $dedicated | Select-Object -First 1 } else { $all | Select-Object -First 1 }
} catch { $null }
$gpu = if ($card) { $card.Name } else { 'unknown' }
$driver = if ($card) { $card.DriverVersion } else { '' }
$isRdna2 = $gpu -match 'RX\s*6\d{3}'
$isAmd = $gpu -match 'AMD|Radeon'

$opt = Read-Options
function Get-Opt([string]$k, [string]$fallback) { if ($opt.ContainsKey($k)) { $opt[$k] } else { $fallback } }
$console = 'x'
if (Test-Path $state) {
    $saved = (Get-Content $state -TotalCount 1).Trim()
    if ($saved -in 'x', 's') { $console = $saved }
}

# --- the window ---
$form = New-Object System.Windows.Forms.Form
$form.Text = 'larp-amd launcher'
$form.StartPosition = 'CenterScreen'
$form.FormBorderStyle = 'FixedDialog'
$form.MaximizeBox = $false
$form.Font = New-Object System.Drawing.Font('Segoe UI', 9)
$form.AutoScaleMode = 'Dpi'
$form.ClientSize = New-Object System.Drawing.Size(520, 470)

# Two tabs: what everyone sets, and what only helps when something goes wrong.
$tabs = New-Object System.Windows.Forms.TabControl
$tabs.Location = New-Object System.Drawing.Point(8, 8)
$tabs.Size = New-Object System.Drawing.Size(624, 600)
$basic = New-Object System.Windows.Forms.TabPage; $basic.Text = 'Settings'
$advanced = New-Object System.Windows.Forms.TabPage; $advanced.Text = 'Troubleshooting'
[void]$tabs.TabPages.Add($basic); [void]$tabs.TabPages.Add($advanced)
$form.Controls.Add($tabs)
$script:page = $basic

$y = 12
function Add-Label([string]$text, [int]$top, [int]$left = 10, [int]$width = 590, [bool]$dim = $false) {
    $l = New-Object System.Windows.Forms.Label
    $l.Text = $text
    $l.Location = New-Object System.Drawing.Point($left, $top)
    $l.Size = New-Object System.Drawing.Size($width, 18)
    if ($dim) { $l.ForeColor = [System.Drawing.Color]::DimGray }
    $script:page.Controls.Add($l)
    $l
}
function Add-Choice([string]$label, [object[]]$items, [int]$selected, [string]$hint) {
    Add-Label $label ($script:y + 3) 10 190 | Out-Null
    $c = New-Object System.Windows.Forms.ComboBox
    $c.DropDownStyle = 'DropDownList'
    $c.Location = New-Object System.Drawing.Point(200, $script:y)
    $c.Size = New-Object System.Drawing.Size(390, 24)
    foreach ($i in $items) { [void]$c.Items.Add($i[0]) }
    $c.SelectedIndex = [Math]::Max(0, $selected)
    $script:page.Controls.Add($c)
    if ($hint) {
        $h = Add-Label $hint ($script:y + 26) 200 390 $true
        $h.Size = New-Object System.Drawing.Size(390, 32)
        $script:y += 62
    } else { $script:y += 34 }
    $c
}
function Index-Of([object[]]$items, [string]$value) {
    for ($i = 0; $i -lt $items.Count; $i++) { if ($items[$i][1] -eq $value) { return $i } }
    0
}

# --- Settings: what everyone sets ---
$cardText = "Graphics card: $gpu" + $(if ($driver) { " (driver $driver)" } else { '' })
$card = Add-Label $cardText $y
$card.Font = New-Object System.Drawing.Font('Segoe UI', 9, [System.Drawing.FontStyle]::Bold)
$y += 22
(Add-Label 'The fixes for your card are chosen automatically. You do not need the Troubleshooting tab unless something goes wrong.' $y 10 590 $true).Size = New-Object System.Drawing.Size(590, 32)
$y += 44

$consoles = @(, @('Xbox Series X (best picture, 12 GB+ video memory)', 'x')) + , @('Xbox Series S (for cards with 8 GB)', 's')
$cConsole = Add-Choice 'Console' $consoles (Index-Of $consoles $console) ''

$rates = @(@('30 (the game''s own)', '30'), @('40', '40'), @('60', '60'))
$cRate = Add-Choice 'Frame rate limit' $rates (Index-Of $rates (Get-Opt 'frame_rate' '60')) ''

$mouse = @(@('Off (gamepad)', 'off'), @('On (1:1 mouse camera, keys from bindings.ini)', 'on'))
$cMouse = Add-Choice 'Mouse and keyboard' $mouse (Index-Of $mouse (Get-Opt 'darner_mouse' 'off')) ''

$xfg = @(@('FSR (set in the game, F10)', 'off'), @('Intel XeSS 2x', '2'), @('Intel XeSS 3x', '3'), @('Intel XeSS 4x', '4'))
$cXfg = Add-Choice 'Frame generation' $xfg (Index-Of $xfg (Get-Opt 'xess_fg' 'off')) 'XeSS takes the place of the one in F10. Its first start downloads Intel''s files once (77 MB).'

$lags = @(@('Choose in the game (F10)', 'menu'), @('On', 'on'), @('Off', 'off'))
$cLag = Add-Choice 'AMD Anti-Lag 2' $lags (Index-Of $lags (Get-Opt 'antilag2' 'menu')) 'Lower input lag on AMD cards. Pauses itself while frame generation runs. On or Off here overrides F10.'

$y += 10
(Add-Label 'In the game: F10 opens the settings (upscaler, frame generation, resolution). F9 shows frame rate and memory.' $y 10 590 $true).Size = New-Object System.Drawing.Size(590, 32)
$y += 40
(Add-Label 'The first start after an update builds the shaders once (a few minutes on most PCs). Later starts take seconds.' $y 10 590 $true).Size = New-Object System.Drawing.Size(590, 32)

# --- Troubleshooting: only when something goes wrong ---
$script:page = $advanced
$y = 12
(Add-Label 'Change these only to fix a problem, and one at a time. "Auto" is right for most PCs.' $y 10 590 $true).Size = New-Object System.Drawing.Size(590, 32)
$y += 36

$debug = @(@('Off', 'off'), @('On', 'on'))
$cDebug = Add-Choice 'GPU crash data' $debug (Index-Of $debug (Get-Opt 'gpu_debug' 'off')) 'Crashes with "device removed": turn on, play until it crashes, then send "Zip logs for a report".'

$waits = @(@('Full (always right)', 'full'), @('8 ms (smoother)', '8'), @('4 ms (smoothest)', '4'))
$cWait = Add-Choice 'Pipeline wait' $waits (Index-Of $waits (Get-Opt 'pipeline_wait' 'full')) 'Short stutters while driving: try 8 ms. Something can be missing for one frame.'

$holds = @(@('All shaders (default)', 'all'), @('Only those used before (faster)', 'drawn'))
$cHold = Add-Choice 'Start waits for' $holds (Index-Of $holds (Get-Opt 'pipeline_hold' 'all')) 'Faster to the menu; the rest is built while you play.'

$proxies = @(@('AMD swap chain (default, no ghosting)', 'on'), @('larp (more frames, some ghosting)', 'off'))
$cProxy = Add-Choice 'Frame generation pacing' $proxies (Index-Of $proxies (Get-Opt 'fg_proxy' 'on')) 'FSR frame generation: AMD''s swap chain shows no ghosting, larp''s shows a few frames more.'

$heap = @(@('Auto (on for RX 6000)', 'default'), @('On', 'on'), @('Off', 'off'))
$cHeap = Add-Choice 'RX 6000 crash fix' $heap (Index-Of $heap (Get-Opt 'heap_first_lane' 'default')) 'Keep Auto. A change builds all shaders again.'

$fg = @(@('Auto (newest)', 'default'), @('3.1', '3.1'), @('4.0', '4.0'))
$cFg = Add-Choice 'FSR frame generation version' $fg (Index-Of $fg (Get-Opt 'fsr_fg_version' 'default')) ''

$cores = @(@('Fast cores (default)', 'fast'), @('Free (Windows decides)', 'free'))
$cCores = Add-Choice 'CPU cores' $cores (Index-Of $cores (Get-Opt 'cpu_cores' 'fast')) 'Intel CPUs with E-cores and stutter: try Free.'

$threads = @(@('Default (3/4 of the CPU)', 'default'), @('Max (all of the CPU)', 'max'))
$cThreads = Add-Choice 'Shader build threads' $threads (Index-Of $threads (Get-Opt 'compile_threads' 'default')) ''

$waves = @(@('Auto', 'default'), @('32', '32'), @('64', '64'))
$cWave = Add-Choice 'Shader wave width' $waves (Index-Of $waves (Get-Opt 'wave_lanes' 'default')) ''

# --- Controls: the keys of bindings.ini (mouse and keyboard) ---
$keysPage = New-Object System.Windows.Forms.TabPage; $keysPage.Text = 'Controls'
[void]$tabs.TabPages.Add($keysPage)
$script:page = $keysPage
$bindFile = Join-Path $Root 'bindings.ini'
$bindLines = if (Test-Path $bindFile) { [System.Collections.Generic.List[string]](Get-Content $bindFile) } else { [System.Collections.Generic.List[string]]::new() }
$names = [ordered]@{ MoveUp = 'Move forward'; MoveDown = 'Move back'; MoveLeft = 'Move left'; MoveRight = 'Move right'
    RT = 'RT (right trigger)'; LT = 'LT (left trigger)'; A = 'A button'; B = 'B button'; X = 'X button'; Y = 'Y button'
    LB = 'LB (left bumper)'; RB = 'RB (right bumper)'; LS = 'Left stick click'; RS = 'Right stick click'
    Menu = 'Menu button'; View = 'View button'; DpadUp = 'D-pad up'; DpadDown = 'D-pad down'; DpadLeft = 'D-pad left'; DpadRight = 'D-pad right' }
(Add-Label 'Used with "Mouse and keyboard" on. Several keys: separate with commas. Keys: letters, digits, Space, Enter, Esc, Tab, Shift, Ctrl, Alt, Backspace, Up, Down, Left, Right, Mouse1 to Mouse5.' 8 10 590 $true).Size = New-Object System.Drawing.Size(590, 50)
$keyBoxes = @{}
$i = 0
foreach ($k in $names.Keys) {
    $cur = ''
    foreach ($line in $bindLines) { if ($line -match "^\s*$k\s*=\s*(.*?)\s*(#.*)?$") { $cur = $Matches[1]; break } }
    $col = [Math]::Floor($i / 10); $row = $i % 10
    $top = 70 + $row * 32; $left = 10 + $col * 300
    Add-Label $names[$k] ($top + 3) $left 135 | Out-Null
    $t = New-Object System.Windows.Forms.TextBox
    $t.Location = New-Object System.Drawing.Point(($left + 140), $top)
    $t.Size = New-Object System.Drawing.Size(150, 22)
    $t.Text = $cur
    $keysPage.Controls.Add($t)
    $keyBoxes[$k] = $t
    $i++
}
$keyNames = '^([A-Za-z0-9]|Space|Enter|Esc|Tab|Shift|Ctrl|Alt|Backspace|Up|Down|Left|Right|Mouse[1-5])$'
function Save-Keys {
    foreach ($k in $keyBoxes.Keys) {
        $keys = @($keyBoxes[$k].Text -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
        $bad = @($keys | Where-Object { $_ -notmatch $keyNames })
        if ($bad.Count) { throw "$($names[$k]): not a key: $($bad -join ', ')" }
        $set = "$k = " + ($keys -join ', ')
        $at = -1
        for ($j = 0; $j -lt $bindLines.Count; $j++) { if ($bindLines[$j] -match "^\s*$k\s*=") { $at = $j; break } }
        if ($at -ge 0) { $bindLines[$at] = $set } else { $bindLines.Add($set) }
    }
    Set-Content -Path $bindFile -Value $bindLines -Encoding utf8
}

$y = 616

function Save-Choices {
    try { Save-Keys } catch { [System.Windows.Forms.MessageBox]::Show("Controls: $($_.Exception.Message)", 'larp-amd') | Out-Null }
    $values = [ordered]@{
        frame_rate      = $rates[$cRate.SelectedIndex][1]
        heap_first_lane = $heap[$cHeap.SelectedIndex][1]
        darner_mouse    = $mouse[$cMouse.SelectedIndex][1]
        wave_lanes      = $waves[$cWave.SelectedIndex][1]
        fsr_fg_version  = $fg[$cFg.SelectedIndex][1]
        gpu_debug       = $debug[$cDebug.SelectedIndex][1]
        pipeline_wait   = $waits[$cWait.SelectedIndex][1]
        cpu_cores       = $cores[$cCores.SelectedIndex][1]
        compile_threads = $threads[$cThreads.SelectedIndex][1]
        pipeline_hold   = $holds[$cHold.SelectedIndex][1]
        fg_proxy        = $proxies[$cProxy.SelectedIndex][1]
        antilag2        = $lags[$cLag.SelectedIndex][1]
        xess_fg         = $xfg[$cXfg.SelectedIndex][1]
    }
    Write-Options $values
    Set-Content -Path $state -Value $consoles[$cConsole.SelectedIndex][1] -Encoding ascii
}

$start = New-Object System.Windows.Forms.Button
$start.Text = 'Start game'
$start.Location = New-Object System.Drawing.Point(420, $y)
$start.Size = New-Object System.Drawing.Size(100, 30)
$start.Add_Click({
    Save-Choices
    if (-not (Test-Path (Join-Path $Root 'game-dir.txt'))) {
        [System.Windows.Forms.MessageBox]::Show('Run configure.cmd once first (it asks for the game''s folder).', 'larp-amd') | Out-Null
        return
    }
    if (-not $NoStart) {
        $cmd = if ($consoles[$cConsole.SelectedIndex][1] -eq 's') { 'series-s.cmd' } else { 'series-x.cmd' }
        Start-Process -FilePath (Join-Path $Root $cmd) -WorkingDirectory $Root
    }
    $form.Close()
})
$form.Controls.Add($start)

$save = New-Object System.Windows.Forms.Button
$save.Text = 'Save'
$save.Location = New-Object System.Drawing.Point(530, $y)
$save.Size = New-Object System.Drawing.Size(95, 30)
$save.Add_Click({ Save-Choices; [System.Windows.Forms.MessageBox]::Show('Saved to options.ini.', 'larp-amd') | Out-Null })
$form.Controls.Add($save)

$logs = New-Object System.Windows.Forms.Button
$logs.Text = 'Open logs folder'
$logs.Location = New-Object System.Drawing.Point(14, $y)
$logs.Size = New-Object System.Drawing.Size(130, 30)
$logs.Add_Click({
    $dir = Join-Path $Root 'logs'
    New-Item -ItemType Directory -Force $dir | Out-Null
    Start-Process explorer.exe $dir
})
$form.Controls.Add($logs)

$zip = New-Object System.Windows.Forms.Button
$zip.Text = 'Zip logs for a report'
$zip.Location = New-Object System.Drawing.Point(150, $y)
$zip.Size = New-Object System.Drawing.Size(140, 30)
$zip.Add_Click({
    # logs\*.log, options.ini and the game's settings in one zip, the Windows user name taken out
    $tmp = Join-Path $env:TEMP ('larp-logs-' + [guid]::NewGuid().ToString('n'))
    New-Item -ItemType Directory -Force $tmp | Out-Null
    $files = @(Get-ChildItem (Join-Path $Root 'logs') -Filter *.log -ErrorAction SilentlyContinue)
    $files += @(Get-Item (Join-Path $Root 'options.ini') -ErrorAction SilentlyContinue)
    $files += @(Get-ChildItem (Join-Path $Root 'data') -Recurse -Include settings.ini, crashes.log -ErrorAction SilentlyContinue)
    foreach ($f in $files) {
        $text = [IO.File]::ReadAllText($f.FullName)
        $text = $text.Replace("\Users\$env:USERNAME", '\Users\<user>').Replace("/Users/$env:USERNAME", '/Users/<user>')
        [IO.File]::WriteAllText((Join-Path $tmp $f.Name), $text)
    }
    $made = Join-Path $Root ('larp-logs-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.zip')
    if ($files.Count -gt 0) {
        Compress-Archive -Path (Join-Path $tmp '*') -DestinationPath $made -Force
        Start-Process explorer.exe "/select,`"$made`""
    } else {
        [System.Windows.Forms.MessageBox]::Show('No logs yet: start the game once.', 'larp-amd') | Out-Null
    }
    Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
})
$form.Controls.Add($zip)

$form.AcceptButton = $start
$form.Add_Shown({ $form.Activate() })
$form.ClientSize = New-Object System.Drawing.Size(640, ($y + 44))
[void]$form.ShowDialog()

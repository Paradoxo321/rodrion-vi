# Starts the game with the program in this folder, in its window, and waits for it to end. Started by
# series-x.cmd (the game sees an Xbox Series X) and series-s.cmd (which passes -SeriesS); both hand on
# -Intro, which keeps the game's intro video.
#
# The game's folder is read from game-dir.txt, options from options.ini, and optional external shader
# cache folder from shader-cache-dir.txt, all in the package's folder, at each launch.
param([switch]$Intro, [switch]$SeriesS)
$ErrorActionPreference = 'Stop'
$bin = $PSScriptRoot
$here = Split-Path -Parent $bin
$parent = Split-Path -Parent $here

$gameFile = Join-Path $here 'game-dir.txt'
if (-not (Test-Path $gameFile)) { $gameFile = Join-Path $parent 'game-dir.txt' }
if (-not (Test-Path $gameFile)) { throw 'no game-dir.txt: run Rodrion-Launcher.exe or configure.cmd first' }
$gameDir = (Get-Content $gameFile -TotalCount 1).Trim()
$title = Join-Path $gameDir 'game_scarlett_master.exe'
if (-not (Test-Path $title)) { throw "no game at ${title}: run Rodrion-Launcher.exe or configure.cmd again" }

# True 64-bit GPU VRAM & CPU thread count detection for hardware auto-scaling.
$maxVramGb = 0.0
try {
    Get-ItemProperty 'HKLM:\SYSTEM\ControlSet001\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}\00*' -ErrorAction SilentlyContinue | ForEach-Object {
        $qw = $_.'HardwareInformation.qwMemorySize'
        if ($null -ne $qw) {
            $bytes = 0.0
            if ($qw -is [byte[]]) {
                if ($qw.Length -ge 8) { $bytes = [double][BitConverter]::ToUInt64($qw, 0) }
                elseif ($qw.Length -ge 4) { $bytes = [double][BitConverter]::ToUInt32($qw, 0) }
            } else {
                $bytes = [double]$qw
            }
            $gb = $bytes / 1GB
            if ($gb -gt $maxVramGb) { $maxVramGb = $gb }
        }
    }
} catch { }
if ($maxVramGb -lt 1.0) { $maxVramGb = 8.0 }
$logicalThreads = [Environment]::ProcessorCount

# options.ini: `key = value` lines, `;` starts a comment. A key left out keeps the value below.
$ini = Join-Path $here 'options.ini'
$opt = @{
    frame_rate = '60'
    ray_tracing = 'off'
    stream_budget = 'auto'
    texheap_mb = 'auto'
    wave_lanes = 'default'
    darner_mouse = 'off'
    fsr_fg_version = '3.1'
    gpu_debug = 'off'
    mesh_counts = 'default'
    heap_first_lane = 'default'
    audio_gain = 'default'
    audio_reverb = 'on'
    byte_views = 'default'
    shader_replace = 'on'
    pipeline_wait = '8'
    subrender_workers = 'auto'
    cpu_cores = 'fast'
    compile_threads = 'default'
    leave_out = 'none'
    fg_hudless = 'off'
    heap_nonuniform = 'default'
    no_live_quads = 'default'
    amd_leave_out = 'default'
    defer_discards = 'off'
    pipeline_hold = 'drawn'
    fg_proxy = 'on'
    antilag2 = 'menu'
    xess_fg = '2'
}
if (Test-Path $ini) {
    foreach ($line in Get-Content $ini) {
        $t = ($line -replace '[;#].*$', '').Trim()
        if (-not $t) { continue }
        $k, $v = $t -split '=', 2 | ForEach-Object { $_.Trim().ToLowerInvariant() }
        if ($null -eq $v -or -not $opt.ContainsKey($k)) { throw "${ini}: not an option: $line" }
        $opt[$k] = $v
    }
}
if ($opt['frame_rate'] -notin '30', '40', '60') {
    throw "${ini}: frame_rate is 30, 40 or 60, not $($opt['frame_rate'])"
}
if ($opt['ray_tracing'] -notin 'off', 'on') {
    throw "${ini}: ray_tracing is off or on, not $($opt['ray_tracing'])"
}
if ($opt['stream_budget'] -notmatch '^(auto|default|[1-9][0-9]{0,6})$') {
    throw "${ini}: stream_budget is auto, default or a number of MB (as 3500), not $($opt['stream_budget'])"
}
if ($opt['texheap_mb'] -notin 'auto', '16', '32', '64') {
    throw "${ini}: texheap_mb is auto, 16, 32 or 64, not $($opt['texheap_mb'])"
}
if ($opt['wave_lanes'] -notin 'default', '32', '64') {
    throw "${ini}: wave_lanes is default, 32 or 64, not $($opt['wave_lanes'])"
}
if ($opt['darner_mouse'] -notin 'off', 'on') {
    throw "${ini}: darner_mouse is off or on, not $($opt['darner_mouse'])"
}
if ($opt['fsr_fg_version'] -notin 'default', '3.1', '4.0') {
    throw "${ini}: fsr_fg_version is default, 3.1 or 4.0, not $($opt['fsr_fg_version'])"
}
if ($opt['gpu_debug'] -notin 'off', 'on') {
    throw "${ini}: gpu_debug is off or on, not $($opt['gpu_debug'])"
}
if ($opt['pipeline_wait'] -notmatch '^(full|[1-9][0-9]?)$') {
    throw "${ini}: pipeline_wait is full or a number of milliseconds (as 8), not $($opt['pipeline_wait'])"
}
if ($opt['subrender_workers'] -notin 'auto', 'default', '5', '6', '7', '8') {
    throw "${ini}: subrender_workers is auto, default, 5, 6, 7 or 8, not $($opt['subrender_workers'])"
}
if ($opt['cpu_cores'] -notin 'fast', 'free', 'title') {
    throw "${ini}: cpu_cores is fast, free or title, not $($opt['cpu_cores'])"
}
if ($opt['compile_threads'] -notmatch '^(default|low|medium|high|max|[1-9]|[12][0-9]|3[0-2])$') {
    throw "${ini}: compile_threads is default, max or a number from 1 to 32, not $($opt['compile_threads'])"
}
if ($opt['leave_out'] -notmatch '^(none|[0-9a-f]{16}(,[0-9a-f]{16})*)$') {
    throw "${ini}: leave_out is none or shader hashes of 16 hex digits separated by commas, not $($opt['leave_out'])"
}
if ($opt['fg_hudless'] -notin 'off', 'on') {
    throw "${ini}: fg_hudless is off or on, not $($opt['fg_hudless'])"
}
if ($opt['heap_nonuniform'] -notmatch '^(default|off|on|(default,)?[0-9a-f]{16}(,[0-9a-f]{16})*)$') {
    throw "${ini}: heap_nonuniform is default, on, off or shader hashes of 16 hex digits separated by commas, not $($opt['heap_nonuniform'])"
}
if ($opt['no_live_quads'] -notmatch '^(default|off|all|[0-9a-f]{16}(,[0-9a-f]{16})*)$') {
    throw "${ini}: no_live_quads is default, off, all or shader hashes of 16 hex digits separated by commas, not $($opt['no_live_quads'])"
}
if ($opt['amd_leave_out'] -notmatch '^(default|off|on|((default|on),)?[0-9a-f]{16}(,[0-9a-f]{16})*)$') {
    throw "${ini}: amd_leave_out is default, off, on or shader hashes of 16 hex digits separated by commas, not $($opt['amd_leave_out'])"
}
if ($opt['pipeline_hold'] -notin 'all', 'drawn') {
    throw "${ini}: pipeline_hold is all or drawn, not $($opt['pipeline_hold'])"
}
if ($opt['fg_proxy'] -notin 'off', 'on') {
    throw "${ini}: fg_proxy is off or on, not $($opt['fg_proxy'])"
}
if ($opt['xess_fg'] -notin 'off', '2', '3', '4') {
    throw "${ini}: xess_fg is off, 2, 3 or 4, not $($opt['xess_fg'])"
}
if ($opt['antilag2'] -notin 'menu', 'off', 'on') {
    throw "${ini}: antilag2 is menu, off or on, not $($opt['antilag2'])"
}
if ($opt['defer_discards'] -notin 'off', 'on') {
    throw "${ini}: defer_discards is off or on, not $($opt['defer_discards'])"
}
if ($opt['mesh_counts'] -notin 'default', 'exact') {
    throw "${ini}: mesh_counts is default or exact, not $($opt['mesh_counts'])"
}
if ($opt['heap_first_lane'] -notin 'default', 'on', 'off') {
    throw "${ini}: heap_first_lane is default, on or off, not $($opt['heap_first_lane'])"
}
if ($opt['audio_gain'] -notmatch '^(default|[0-4](\.[0-9]+)?)$') {
    throw "${ini}: audio_gain is default or a number from 0 to 4 (as 0.5), not $($opt['audio_gain'])"
}
if ($opt['audio_reverb'] -notin 'on', 'off') {
    throw "${ini}: audio_reverb is on or off, not $($opt['audio_reverb'])"
}
if ($opt['byte_views'] -notin 'default', 'off') {
    throw "${ini}: byte_views is default or off, not $($opt['byte_views'])"
}
if ($opt['shader_replace'] -notin 'on', 'off') {
    throw "${ini}: shader_replace is on or off, not $($opt['shader_replace'])"
}

# Resolve auto-scaled options from detected GPU VRAM & CPU thread count.
$resolvedStreamBudget = if ($opt['stream_budget'] -eq 'auto') {
    if ($maxVramGb -lt 10.0) { '3500' } else { 'default' }
} else { $opt['stream_budget'] }

$resolvedTexHeap = if ($opt['texheap_mb'] -eq 'auto') {
    if ($maxVramGb -lt 10.0) { '16' } else { '32' }
} else { $opt['texheap_mb'] }

$resolvedSubrender = if ($opt['subrender_workers'] -eq 'auto') {
    if ($logicalThreads -le 12) { '5' } else { 'default' }
} else { $opt['subrender_workers'] }

# Intel XeSS frame generation: Intel's own SDK release (v3.0.2), pre-bundled in bin\xess.
$XessUrl = 'https://github.com/intel/xess/releases/download/v3.0.2/XeSS_SDK_3.0.2.zip'
$XessSha = '88B8A373F30E33F3558A77A93E634F11B8132FC3047EA1A8EDEEAD32B8471990'
function Get-Xess {
    $dir = Join-Path $bin 'xess'
    if ((Test-Path (Join-Path $dir 'libxess_fg.dll')) -and (Test-Path (Join-Path $dir 'libxell.dll'))) { return $true }
    $tmp = Join-Path $env:TEMP "larp-xess-$(Get-Random)"
    try {
        New-Item -ItemType Directory -Force $tmp, $dir | Out-Null
        $zip = Join-Path $tmp 'xess.zip'
        Write-Host "Intel XeSS: downloading Intel's SDK once (77 MB) from github.com/intel/xess ..."
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        $ProgressPreference = 'SilentlyContinue'
        Invoke-WebRequest $XessUrl -OutFile $zip -UseBasicParsing -TimeoutSec 900
        if ((Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ne $XessSha) { throw 'the download is not Intel''s file (hash mismatch)' }
        Expand-Archive -LiteralPath $zip -DestinationPath (Join-Path $tmp 'x')
        foreach ($f in 'libxess_fg.dll', 'libxell.dll') { Copy-Item -LiteralPath (Join-Path $tmp "x\bin\$f") $dir -Force }
        Copy-Item -LiteralPath (Join-Path $tmp 'x\LICENSE.txt') (Join-Path $dir 'LICENSE-XeSS.txt') -Force
        $true
    } catch {
        Write-Host "Intel XeSS: not downloaded ($($_.Exception.Message)); this run uses the frame generation of F10."
        $false
    } finally { if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue } }
}
$xess = $opt['xess_fg'] -ne 'off' -and (Get-Xess)

# Shader cache folder: check shader-cache-dir.txt first (imported old-version cache), else local cache\.
$cacheDir = Join-Path $here 'cache'
$cacheMode = 'local'
$extCacheFile = Join-Path $here 'shader-cache-dir.txt'
if (Test-Path $extCacheFile) {
    $candidate = (Get-Content $extCacheFile | Where-Object { $_.Trim() -ne '' } | Select-Object -First 1)
    if ($candidate) {
        $candidate = $candidate.Trim().Trim('"')
        if (Test-Path -LiteralPath $candidate) {
            $cacheDir = $candidate
            $cacheMode = 'imported/external'
        }
    }
}

# Only these switches: none taken over from the shell this is started in.
Get-ChildItem env:LARP_* | ForEach-Object { Remove-Item "env:$($_.Name)" }
$env:LARP_TEXHEAP_MB = $resolvedTexHeap
$env:LARP_RAY_TRACING = $opt['ray_tracing']
$env:LARP_CACHE_DIR = $cacheDir
$env:LARP_DATA_DIR = Join-Path $here 'data'
$env:LARP_FRAME_RATE = $opt['frame_rate']
$env:LARP_DLSS_PATH = Join-Path $bin 'dlss'
$env:LARP_FSR_PATH = Join-Path $bin 'fsr'
$env:LARP_XESS_PATH = Join-Path $bin 'xess'
if ($opt['wave_lanes'] -ne 'default') { $env:LARP_HOST_MAX_WAVE = $opt['wave_lanes'] }
if ($opt['darner_mouse'] -eq 'on') { $env:LARP_MNK = '1' }
if ($opt['fsr_fg_version'] -ne 'default') { $env:LARP_FSR_FG_VERSION = $opt['fsr_fg_version'] }
if ($opt['gpu_debug'] -eq 'on') { $env:LARP_D3D12_DRED = '1' }
if ($opt['pipeline_wait'] -ne 'full') { $env:LARP_PIPELINE_WAIT_MS = $opt['pipeline_wait'] }
if ($resolvedSubrender -ne 'default') { $env:LARP_SUBRENDER_WORKERS = $resolvedSubrender }
if ($opt['cpu_cores'] -ne 'fast') { $env:LARP_CORES = $opt['cpu_cores'] }
if ($opt['compile_threads'] -ne 'default') { $env:LARP_PRELOAD_THREADS = $opt['compile_threads'] }
if ($opt['leave_out'] -ne 'none') { $env:LARP_LEAVE_OUT = $opt['leave_out'] }
if ($opt['fg_hudless'] -eq 'off') { $env:LARP_FG_HUDLESS = '0' }
if ($opt['heap_nonuniform'] -ne 'default') { $env:LARP_HEAP_NONUNIFORM = $opt['heap_nonuniform'] }
if ($opt['mesh_counts'] -eq 'exact') { $env:LARP_MESH_COUNTS = 'exact' }
if ($opt['no_live_quads'] -eq 'off') { $env:LARP_NO_LIVE_QUADS = '0' }
elseif ($opt['no_live_quads'] -ne 'default') { $env:LARP_NO_LIVE_QUADS = $opt['no_live_quads'] }
if ($opt['amd_leave_out'] -ne 'default') { $env:LARP_AMD_LEAVE_OUT = $opt['amd_leave_out'] }
if ($opt['defer_discards'] -eq 'on') { $env:LARP_DEFER_DISCARDS = '1' }
if ($opt['pipeline_hold'] -eq 'drawn') { $env:LARP_PIPELINE_HOLD = 'drawn' }
if ($opt['fg_proxy'] -eq 'on') { $env:LARP_FSR_FG_PROXY = '1' }
if ($xess) { $env:LARP_XESS_FG = $opt['xess_fg'] }
if ($opt['antilag2'] -eq 'on') { $env:LARP_ANTILAG2 = '1' }
if ($opt['antilag2'] -eq 'off') { $env:LARP_ANTILAG2 = '0' }
if ($opt['heap_first_lane'] -eq 'on') { $env:LARP_HEAP_FIRST_LANE = '1' }
if ($opt['heap_first_lane'] -eq 'off') { $env:LARP_HEAP_FIRST_LANE = '0' }
if ($opt['audio_gain'] -ne 'default') { $env:LARP_DSP_GAIN = $opt['audio_gain'] }
if ($opt['audio_reverb'] -eq 'off') { $env:LARP_DSP_CONVOLVE = '0' }
if ($opt['byte_views'] -eq 'off') { $env:LARP_BYTE_VIEWS = '0' }
if ($opt['shader_replace'] -eq 'off') { $env:LARP_SHADER_REPLACE = '0' }

$logs = Join-Path $here 'logs'
$screenshots = Join-Path $here 'screenshots'
$env:LARP_SCREENSHOT_DIR = $screenshots
New-Item -ItemType Directory -Force $env:LARP_CACHE_DIR, $env:LARP_DATA_DIR, $logs, $screenshots | Out-Null
$log = Join-Path $logs 'play.log'

# logs\system.log: the hardware and Windows of this PC, for bug reports (no user or machine names).
try {
    $gpu = Get-CimInstance Win32_VideoController | Where-Object { $_.Name -notmatch 'Basic|Virtual|Remote' }
    $cpu = (Get-CimInstance Win32_Processor | Select-Object -First 1).Name
    $os = Get-CimInstance Win32_OperatingSystem
    $sys = @(
        "graphics: " + (($gpu | ForEach-Object { "$($_.Name) (driver $($_.DriverVersion))" }) -join '; ')
        "vram_gb:  {0:N2} GB max detected; threads={1}" -f $maxVramGb, $logicalThreads
        "cpu:      $cpu"
        ("ram:      {0:N1} GB, commit limit (RAM + page file) {1:N1} GB" -f ($os.TotalVisibleMemorySize / 1MB), ($os.TotalVirtualMemorySize / 1MB))
        "windows:  $($os.Caption) $($os.Version) (build $($os.BuildNumber))"
        "console:  Xbox Series $(if ($SeriesS) { 'S' } else { 'X' })"
        "options:  " + (($opt.Keys | Sort-Object | ForEach-Object { "$_=$($opt[$_])" }) -join ' ')
    )
    Set-Content -Path (Join-Path $logs 'system.log') -Value $sys -Encoding utf8
} catch { }
Set-Location $here
$args_ = @('run', "`"$title`"", '--execute')
if ($SeriesS) { $args_ += @('--console', 'series-s') }
if ($resolvedStreamBudget -ne 'default') { $args_ += @('--stream-budget', $resolvedStreamBudget) }
$args_ += '--'
if (-not $Intro) { $args_ += '-skipToIIS' }
Write-Host ("build: Rodrion VI 2.1 (v1.2.8gb) | GPU ~{0:N1} GB VRAM | {1} CPU threads" -f $maxVramGb, $logicalThreads)
Write-Host "game: $title, as an Xbox Series $(if ($SeriesS) { 'S' } else { 'X' })"
Write-Host "cache: $cacheDir ($cacheMode)"
Write-Host "options: $($opt['frame_rate']) fps, ray_tracing=$($opt['ray_tracing']), xess_fg=$($opt['xess_fg']), fsr_fg_version=$($opt['fsr_fg_version']), stream_budget=$resolvedStreamBudget, texheap_mb=$resolvedTexHeap, subrender_workers=$resolvedSubrender"
Write-Host "log:  $log"
$p = Start-Process -FilePath (Join-Path $bin 'larp.exe') -ArgumentList $args_ -NoNewWindow -PassThru `
    -RedirectStandardOutput $log -RedirectStandardError "$log.err"
$null = $p.Handle
$p.WaitForExit()
Get-Content "$log.err" | Add-Content $log
Remove-Item -LiteralPath "$log.err"
Write-Host "exit $($p.ExitCode)"
exit $p.ExitCode

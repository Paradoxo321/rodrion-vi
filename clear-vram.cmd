@echo off
chcp 65001 >nul
setlocal EnableExtensions
title LARP - Limpar VRAM (Clear VRAM)

set "LARP_SELF=%~f0"
set "LARP_THRESHOLD_MB=25"
set "LARP_DRY_RUN=0"
set "INTERACTIVE=1"
if not "%~1"=="" set "INTERACTIVE=0"

:parse_args
if "%~1"=="" goto run_ps
if /I "%~1"=="--dry-run" (
    set "LARP_DRY_RUN=1"
    shift
    goto parse_args
)
if /I "%~1"=="-n" (
    set "LARP_DRY_RUN=1"
    shift
    goto parse_args
)
if /I "%~1"=="--help" goto show_help
if /I "%~1"=="-h" goto show_help
if /I "%~1"=="/?" goto show_help

set "ARG=%~1"
for /f "delims=0123456789" %%A in ("%ARG%") do (
    echo [AVISO] Argumento desconhecido: %~1
    shift
    goto parse_args
)
set "LARP_THRESHOLD_MB=%ARG%"
shift
goto parse_args

:show_help
echo.
echo Uso: clear-vram.cmd [THRESHOLD_MB] [--dry-run]
echo.
echo   THRESHOLD_MB   Minimo de VRAM em MB para encerrar processos (padrao: 25)
echo   --dry-run, -n  Apenas lista os processos alvo sem encerrar nada
echo.
exit /b 0

:run_ps
powershell -NoProfile -ExecutionPolicy Bypass -Command "$c = [IO.File]::ReadAllText($env:LARP_SELF, [Text.UTF8Encoding]::new($false)); $m = '#__PS_' + 'START__'; $i = $c.IndexOf($m); if ($i -ge 0) { Invoke-Expression $c.Substring($i + $m.Length) }"
set "EXIT_CODE=%ERRORLEVEL%"

if "%INTERACTIVE%"=="1" (
    echo.
    pause
)
exit /b %EXIT_CODE%

#__PS_START__
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)

$ThresholdMB = 25
if ($env:LARP_THRESHOLD_MB -as [int]) {
    $ThresholdMB = [Math]::Max(1, [int]$env:LARP_THRESHOLD_MB)
}
$DryRun = ($env:LARP_DRY_RUN -eq '1')

function Format-MB {
    param([double]$Bytes)
    $mb = $Bytes / 1MB
    if ($mb -ge 1024) {
        return ('{0:N0} MB ({1:N2} GB)' -f $mb, ($Bytes / 1GB))
    }
    return ('{0:N1} MB' -f $mb)
}

function Get-PrimaryGpuInfo {
    $name = 'GPU D3D12'
    $totalBytes = [uint64]0

    $regPaths = Get-ItemProperty 'HKLM:\SYSTEM\ControlSet001\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}\0*' -ErrorAction SilentlyContinue
    foreach ($entry in $regPaths) {
        $memObj = $entry.'HardwareInformation.qwMemorySize'
        $mem = [uint64]0
        if ($memObj -is [byte[]] -and $memObj.Length -ge 8) {
            $mem = [BitConverter]::ToUInt64($memObj, 0)
        } elseif ($memObj -is [byte[]] -and $memObj.Length -ge 4) {
            $mem = [uint64][BitConverter]::ToUInt32($memObj, 0)
        } elseif ($null -ne $memObj) {
            try { $mem = [uint64]$memObj } catch { $mem = 0 }
        }
        if ($mem -gt $totalBytes) {
            $totalBytes = $mem
            if ($entry.DriverDesc) { $name = [string]$entry.DriverDesc }
        }
    }

    if ($totalBytes -eq 0) {
        $vcs = Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue
        foreach ($vc in $vcs) {
            if ($vc.AdapterRAM -and [uint64]$vc.AdapterRAM -gt $totalBytes) {
                $totalBytes = [uint64]$vc.AdapterRAM
                $name = [string]$vc.Name
            }
        }
    }

    return [PSCustomObject]@{
        Name       = $name
        TotalBytes = [double]$totalBytes
    }
}

function Get-GpuMemorySnapshot {
    param([double]$TotalBytes, [string]$PreferredLuid = '')

    $adapters = @(Get-CimInstance Win32_PerfFormattedData_GPUPerformanceCounters_GPUAdapterMemory -ErrorAction SilentlyContinue)
    $picked = $null

    if ($PreferredLuid) {
        $picked = $adapters | Where-Object { $_.Name -eq $PreferredLuid } | Select-Object -First 1
    }
    if (-not $picked -and $adapters.Count -gt 0) {
        $picked = $adapters | Sort-Object DedicatedUsage, TotalCommitted -Descending | Select-Object -First 1
    }

    $usedBytes = 0.0
    $sharedBytes = 0.0
    $luid = ''
    if ($picked) {
        $usedBytes = [double]$picked.DedicatedUsage
        $sharedBytes = [double]$picked.SharedUsage
        $luid = [string]$picked.Name
    }

    $localCounters = @(Get-CimInstance Win32_PerfFormattedData_GPUPerformanceCounters_GPULocalAdapterMemory -ErrorAction SilentlyContinue)
    $localPicked = $null
    if ($luid) {
        $localPicked = $localCounters | Where-Object { $_.Name -eq $luid -or $_.Name.StartsWith($luid) } | Select-Object -First 1
    }
    $localBytes = if ($localPicked) { [double]$localPicked.LocalUsage } else { $usedBytes }

    $freeBytes = if ($TotalBytes -gt 0) { [Math]::Max(0.0, $TotalBytes - $usedBytes) } else { 0.0 }
    $pct = if ($TotalBytes -gt 0) { [Math]::Min(100.0, ($usedBytes / $TotalBytes) * 100.0) } else { 0.0 }

    return [PSCustomObject]@{
        Luid        = $luid
        UsedBytes   = $usedBytes
        LocalBytes  = $localBytes
        SharedBytes = $sharedBytes
        TotalBytes  = $TotalBytes
        FreeBytes   = $freeBytes
        UsedPercent = $pct
    }
}

function Get-AncestorPids {
    $ancestors = [System.Collections.Generic.HashSet[int]]::new()
    $map = @{}
    try {
        foreach ($wp in (Get-CimInstance Win32_Process -Property ProcessId, ParentProcessId -ErrorAction SilentlyContinue)) {
            $map[[int]$wp.ProcessId] = [int]$wp.ParentProcessId
        }
    } catch {}

    $curr = $PID
    $guard = 0
    while ($curr -gt 0 -and $guard -lt 32) {
        [void]$ancestors.Add($curr)
        if (-not $map.ContainsKey($curr)) { break }
        $next = $map[$curr]
        if ($next -le 0 -or $ancestors.Contains($next)) { break }
        $curr = $next
        $guard++
    }
    return $ancestors
}

$ProtectedNames = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
@(
    # File Manager & Windows Shell
    'explorer', 'shellexperiencehost', 'startmenuexperiencehost', 'shellhost',
    'searchhost', 'searchapp', 'textinputhost', 'runtimebroker', 'sihost',
    'applicationframehost', 'systemsettings', 'ctfmon', 'lockapp',
    'taskmgr', 'taskhostw', 'dllhost', 'smartscreen', 'comppkgsrv',
    'pickerhost', 'filecoauth',
    # Core Windows / Display / Audio / Terminal / Security
    'system', 'idle', 'registry', 'memory compression', 'smss', 'csrss',
    'wininit', 'winlogon', 'services', 'lsass', 'svchost', 'dwm',
    'fontdrvhost', 'wudfhost', 'dashost', 'spoolsv', 'audiodg',
    'conhost', 'openconsole', 'windowsterminal', 'cmd', 'powershell', 'pwsh',
    'securityhealthservice', 'securityhealthsystray', 'msmpeng', 'nissrv',
    'mpdefendercoreservice', 'sgrmbroker', 'searchindexer', 'wmprvse', 'wmiprvse',
    # GPU Driver Services
    'atiesrxx', 'atieclxx', 'amdfendrsr', 'amdnoisesuppression',
    'nvcontainer', 'nvdisplay.container', 'igfxcuiservice', 'igfxem',
    # Game / LARP
    'larp'
) | ForEach-Object { [void]$ProtectedNames.Add($_) }

function Get-VramProcessGroups {
    param(
        [string]$PrimaryLuid,
        [System.Collections.Generic.HashSet[int]]$AncestorPids,
        [int]$ThresholdMB
    )

    $rows = @(Get-CimInstance Win32_PerfFormattedData_GPUPerformanceCounters_GPUProcessMemory -ErrorAction SilentlyContinue)
    $procMap = @{}
    foreach ($p in (Get-Process -ErrorAction SilentlyContinue)) {
        $procMap[$p.Id] = $p.ProcessName
    }

    $byName = @{}
    foreach ($r in $rows) {
        if ($r.Name -notmatch '^pid_(\d+)_(.+)$') { continue }
        $pidNum = [int]$matches[1]
        $rowLuid = $matches[2]
        if ($PrimaryLuid -and $rowLuid -ne $PrimaryLuid) { continue }
        if (-not $procMap.ContainsKey($pidNum)) { continue }

        $pName = $procMap[$pidNum]
        if (-not $byName.ContainsKey($pName)) {
            $byName[$pName] = [PSCustomObject]@{
                Name           = $pName
                Pids           = [System.Collections.Generic.HashSet[int]]::new()
                LocalBytes     = 0.0
                DedicatedBytes = 0.0
                SharedBytes    = 0.0
                Protected      = $ProtectedNames.Contains($pName)
            }
        }

        $g = $byName[$pName]
        [void]$g.Pids.Add($pidNum)
        $g.LocalBytes     += [double]$r.LocalUsage
        $g.DedicatedBytes += [double]$r.DedicatedUsage
        $g.SharedBytes    += [double]$r.SharedUsage
        if ($AncestorPids.Contains($pidNum)) {
            $g.Protected = $true
        }
    }

    $threshBytes = [double]$ThresholdMB * 1MB
    $dedicatedThreshBytes = [double]$ThresholdMB * 1.5 * 1MB

    $list = foreach ($g in $byName.Values) {
        $isTarget = (-not $g.Protected) -and (($g.LocalBytes -ge $threshBytes) -or ($g.DedicatedBytes -ge $dedicatedThreshBytes))
        [PSCustomObject]@{
            Name           = $g.Name
            Pids           = @($g.Pids | Sort-Object)
            LocalBytes     = $g.LocalBytes
            DedicatedBytes = $g.DedicatedBytes
            SharedBytes    = $g.SharedBytes
            Protected      = $g.Protected
            IsTarget       = $isTarget
        }
    }

    return @($list | Sort-Object LocalBytes, DedicatedBytes -Descending)
}

Write-Host ''
Write-Host '======================================================================' -ForegroundColor Cyan
Write-Host '  LARP - Limpeza Segura de VRAM' -ForegroundColor Cyan
Write-Host '======================================================================' -ForegroundColor Cyan

$gpu = Get-PrimaryGpuInfo
$before = Get-GpuMemorySnapshot -TotalBytes $gpu.TotalBytes
$ancestors = Get-AncestorPids
$groups = Get-VramProcessGroups -PrimaryLuid $before.Luid -AncestorPids $ancestors -ThresholdMB $ThresholdMB

Write-Host ('  GPU              : {0}' -f $gpu.Name) -ForegroundColor White
if ($gpu.TotalBytes -gt 0) {
    Write-Host ('  VRAM Total       : {0}' -f (Format-MB $gpu.TotalBytes)) -ForegroundColor White
}
Write-Host ('  Limite de alvo   : >= {0} MB local (ou >= {1:N0} MB dedicada)' -f $ThresholdMB, ($ThresholdMB * 1.5)) -ForegroundColor DarkGray
Write-Host ''

Write-Host '--- ANTES DA LIMPEZA -------------------------------------------------' -ForegroundColor Yellow
Write-Host ('  VRAM em uso      : {0} ({1:N1}%)' -f (Format-MB $before.UsedBytes), $before.UsedPercent) -ForegroundColor Yellow
if ($gpu.TotalBytes -gt 0) {
    Write-Host ('  VRAM disponivel  : {0}' -f (Format-MB $before.FreeBytes)) -ForegroundColor Green
}
Write-Host ''

$visible = @($groups | Where-Object { ($_.LocalBytes -ge 5MB) -or ($_.DedicatedBytes -ge 10MB) -or $_.IsTarget })
if ($visible.Count -gt 0) {
    Write-Host ('  {0,-28} {1,5} {2,12} {3,12}  {4}' -f 'Processo', 'PIDs', 'Local (MB)', 'Dedic. (MB)', 'Status') -ForegroundColor Gray
    Write-Host ('  {0,-28} {1,5} {2,12} {3,12}  {4}' -f ('-' * 28), ('-' * 5), ('-' * 12), ('-' * 12), ('-' * 14)) -ForegroundColor DarkGray
    foreach ($g in ($visible | Select-Object -First 20)) {
        $tag = if ($g.Protected) { '[PROTEGIDO]' } elseif ($g.IsTarget) { '[ALVO]' } else { '[BAIXO USO]' }
        $color = if ($g.Protected) { 'DarkGray' } elseif ($g.IsTarget) { 'Yellow' } else { 'Gray' }
        $line = ('  {0,-28} {1,5} {2,12:N1} {3,12:N1}  {4}' -f $g.Name, $g.Pids.Count, ($g.LocalBytes / 1MB), ($g.DedicatedBytes / 1MB), $tag)
        Write-Host $line -ForegroundColor $color
    }
    Write-Host ''
}

$targets = @($groups | Where-Object { $_.IsTarget })
$closedApps = 0
$closedPids = 0
$deniedApps = [System.Collections.Generic.List[string]]::new()

if ($targets.Count -eq 0) {
    Write-Host '  Nenhum processo nao-protegido acima do limite encontrado.' -ForegroundColor Green
} elseif ($DryRun) {
    Write-Host ('  [MODO SIMULACAO] {0} grupo(s) de processos seriam encerrados; nada foi fechado.' -f $targets.Count) -ForegroundColor Cyan
} else {
    Write-Host ('  Encerrando {0} grupo(s) com alto consumo de VRAM...' -f $targets.Count) -ForegroundColor Yellow
    foreach ($t in $targets) {
        $appClosedAny = $false
        $appDenied = $false
        foreach ($targetPid in $t.Pids) {
            try {
                Stop-Process -Id $targetPid -Force -ErrorAction Stop
                $closedPids++
                $appClosedAny = $true
            } catch [System.ComponentModel.Win32Exception] {
                $appDenied = $true
            } catch {
                if ($_.Exception.Message -match 'Access is denied|Acesso negado') {
                    $appDenied = $true
                }
            }
        }
        if ($appClosedAny) {
            $closedApps++
            Write-Host ('    [OK] {0} ({1} PID(s), ~{2:N1} MB local)' -f $t.Name, $t.Pids.Count, ($t.LocalBytes / 1MB)) -ForegroundColor Green
        }
        if ($appDenied -and -not $appClosedAny) {
            [void]$deniedApps.Add($t.Name)
            Write-Host ('    [NEGADO] {0} (requer Administrador)' -f $t.Name) -ForegroundColor DarkYellow
        }
    }

    if ($closedPids -gt 0) {
        Write-Host ''
        Write-Host '  Aguardando o WDDM liberar a memoria da GPU...' -ForegroundColor DarkGray
        Start-Sleep -Milliseconds 2000
    }
}

$after = if ($closedPids -gt 0 -and -not $DryRun) {
    Get-GpuMemorySnapshot -TotalBytes $gpu.TotalBytes -PreferredLuid $before.Luid
} else {
    $before
}

$freedBytes = [Math]::Max(0.0, $before.UsedBytes - $after.UsedBytes)

Write-Host ''
Write-Host '--- DEPOIS DA LIMPEZA ------------------------------------------------' -ForegroundColor Cyan
Write-Host ('  VRAM em uso atual: {0} ({1:N1}%)' -f (Format-MB $after.UsedBytes), $after.UsedPercent) -ForegroundColor White
if ($gpu.TotalBytes -gt 0) {
    Write-Host ('  VRAM disponivel  : {0}' -f (Format-MB $after.FreeBytes)) -ForegroundColor Green
}
Write-Host ('  VRAM liberada    : {0}' -f (Format-MB $freedBytes)) -ForegroundColor Cyan
Write-Host ('  Encerrados       : {0} aplicativo(s) / {1} processo(s)' -f $closedApps, $closedPids) -ForegroundColor White
if ($deniedApps.Count -gt 0) {
    Write-Host ('  Dica: execute como Administrador se quiser encerrar: {0}' -f ($deniedApps -join ', ')) -ForegroundColor DarkYellow
}
Write-Host '======================================================================' -ForegroundColor Cyan

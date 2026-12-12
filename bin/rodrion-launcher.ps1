# Rodrion VI 2.0 - Simple Multilingual Launcher (PT-BR / EN / RU)
# Requires Windows PowerShell 5.1+ (built into Windows 10/11).
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
[Console]::InputEncoding  = [System.Text.Encoding]::UTF8
$Host.UI.RawUI.WindowTitle = 'Rodrion VI 2.0 - Launcher'

$bin  = $PSScriptRoot
$here = Split-Path -Parent $bin
$iniPath      = Join-Path $here 'options.ini'
$gameDirFile  = Join-Path $here 'game-dir.txt'
$langFile     = Join-Path $here 'launcher-lang.txt'

# ---------- Translations (PT-BR / EN / RU) ----------
$T = @{
    pt = @{
        banner_sub   = 'Build 8GB VRAM Estável & Zerável (v1.2.6gb)'
        status_game  = 'Pasta do Jogo'
        not_set      = 'NÃO CONFIGURADA (use opção 3)'
        status_rt    = 'Ray Tracing'
        status_fg    = 'Frame Gen (XeSS)'
        status_sb    = 'Stream Budget'
        status_fps   = 'FPS Cap'
        status_mnk   = 'Mouse 1:1 (Darner)'
        menu_title   = 'MENU PRINCIPAL'
        m1           = 'Jogar — Xbox Series S  (Recomendado para 8 GB VRAM)'
        m2           = 'Jogar — Xbox Series X  (Perfil completo)'
        m3           = 'Configurar Pasta do Jogo (game_scarlett_master.exe)'
        m4           = 'Pré-compilar Shaders (evita travamentos na 1ª abertura)'
        m5           = 'Configurar Opções (RT, Frame Gen, FPS, Stream Budget, Mouse)'
        m6           = 'Guia de Modos (Normal / Vice City / Lite / Custom) e Atalhos'
        m7           = 'Limpar VRAM antes de jogar (clear-vram.cmd)'
        ml           = 'Trocar Idioma (Português / English / Русский)'
        m0           = 'Sair'
        choose       = 'Escolha uma opção'
        press_key    = 'Pressione ENTER para voltar ao menu...'
        cfg_game_ask = 'Digite/cole o caminho da pasta do jogo (com game_scarlett_master.exe) ou pressione ENTER para abrir o seletor'
        cfg_game_ok  = 'Pasta do jogo salva com sucesso:'
        cfg_game_err = 'Erro: game_scarlett_master.exe não encontrado em:'
        need_game    = 'Configure a pasta do jogo primeiro (opção 3)!'
        sh_title     = 'PRÉ-COMPILAÇÃO DE SHADERS'
        sh_desc      = 'Isso traduz todos os shaders do jogo para o cache local (cache\). Na 1ª vez leva alguns minutos; depois disso, o Warm Pipeline Manifest abre o jogo em ~10-15 segundos.'
        sh_confirm   = 'Iniciar pré-compilação agora? (S/N)'
        sh_done      = 'Pré-compilação finalizada!'
        opt_title    = 'CONFIGURAÇÕES RÁPIDAS (options.ini)'
        o1           = 'Alternar Ray Tracing (OFF / ON)  [8 GB VRAM: recomendado OFF no Modo História]'
        o2           = 'Alternar Intel XeSS Frame Gen (2x / OFF para usar FSR/DLSS no F10)'
        o3           = 'Alterar FPS Cap (30 / 40 / 60)'
        o4           = 'Alterar Stream Budget (3500 / 3000 / 2850 / default)'
        o5           = 'Alternar Mouse 1:1 Darner (off / on)'
        o0           = 'Voltar ao menu principal'
        opt_saved    = 'Salvo em options.ini:'
        rt_warn      = 'AVISO: Em placas de 8 GB de VRAM, recomenda-se deixar RT em OFF para jogar o Modo História sem crashes.'
        guide_title  = 'GUIA DE MODOS DE DESEMPENHO (MENU F10) E ATALHOS'
        guide_body   = @"
  MODOS NO MENU F10 (Aba Performance -> Mode):
  --------------------------------------------------------------------
  * Normal     : Mantém suas configurações atuais sem alterar nada.
  * Vice City  : Equilíbrio ideal para o Capítulo 3 / área pesada de
                 Vice City. Mantém stream budget alto, nuvens/céu bonitos
                 e otimiza sombras, água e LODs sem destruir o visual.
  * Lite       : Máximo FPS e menor uso de VRAM. Ajusta stream_budget para
                 3500 MB, reduz tráfego/multidão para 50% e usa os LODs e
                 volumétricos mais leves testados.
  * Custom     : Ativado automaticamente quando você altera qualquer opção
                 manualmente dentro do F10.

  ATALHOS IN-GAME:
  --------------------------------------------------------------------
  * F10        : Abre o menu de configurações (Upscaler FSR/DLSS, Modos,
                 Stream Budget ao vivo, Tráfego/Multidão, Exposição EV).
  * F9         : Mostra/oculta o painel de FPS, frame time, VRAM e
                 stream_budget em tempo real.
  * F6         : Tira captura de tela em PNG (pasta screenshots\).
  * F7         : Alterna câmera em Primeira Pessoa.
  * R / U      : Gatilhos analógicos no teclado (R = LT, U = RT com
                 soltura suave — ótimo para controles sem gatilho analógico).

  DICAS PARA 8 GB DE VRAM (ex: RX 6600 / RTX 3060 8GB / RTX 4060):
  --------------------------------------------------------------------
  1. Deixe Ray Tracing = OFF no Modo História (libera ~800-1000 MB de VRAM).
  2. Use a opção [7] Limpar VRAM antes de abrir o jogo.
  3. XeSS Frame Gen 2x já vem pronto e entrega ~40-50 FPS fluidos.
"@
    }
    en = @{
        banner_sub   = '8GB VRAM Stable & Beatable Build (v1.2.6gb)'
        status_game  = 'Game Folder'
        not_set      = 'NOT CONFIGURED (use option 3)'
        status_rt    = 'Ray Tracing'
        status_fg    = 'Frame Gen (XeSS)'
        status_sb    = 'Stream Budget'
        status_fps   = 'FPS Cap'
        status_mnk   = '1:1 Mouse (Darner)'
        menu_title   = 'MAIN MENU'
        m1           = 'Play — Xbox Series S  (Recommended for 8 GB VRAM)'
        m2           = 'Play — Xbox Series X  (Full console profile)'
        m3           = 'Configure Game Folder (game_scarlett_master.exe)'
        m4           = 'Pre-compile Shaders (prevents first-run stutters)'
        m5           = 'Configure Options (RT, Frame Gen, FPS, Stream Budget, Mouse)'
        m6           = 'Guide: Performance Modes (Normal / Vice City / Lite / Custom) & Hotkeys'
        m7           = 'Clear VRAM before playing (clear-vram.cmd)'
        ml           = 'Change Language (Português / English / Русский)'
        m0           = 'Exit'
        choose       = 'Choose an option'
        press_key    = 'Press ENTER to return to menu...'
        cfg_game_ask = 'Paste the game folder path (with game_scarlett_master.exe) or press ENTER to open folder picker'
        cfg_game_ok  = 'Game folder saved successfully:'
        cfg_game_err = 'Error: game_scarlett_master.exe not found in:'
        need_game    = 'Please configure the game folder first (option 3)!'
        sh_title     = 'SHADER PRE-COMPILATION'
        sh_desc      = 'Translates all game shaders into the local cache (cache\). First run takes a few minutes; after that, the Warm Pipeline Manifest boots the game in ~10-15 seconds.'
        sh_confirm   = 'Start shader pre-compilation now? (Y/N)'
        sh_done      = 'Shader pre-compilation finished!'
        opt_title    = 'QUICK SETTINGS (options.ini)'
        o1           = 'Toggle Ray Tracing (OFF / ON)  [8 GB VRAM: OFF recommended for Story Mode]'
        o2           = 'Toggle Intel XeSS Frame Gen (2x / OFF to use FSR/DLSS in F10)'
        o3           = 'Cycle FPS Cap (30 / 40 / 60)'
        o4           = 'Cycle Stream Budget (3500 / 3000 / 2850 / default)'
        o5           = 'Toggle Darner 1:1 Mouse (off / on)'
        o0           = 'Back to main menu'
        opt_saved    = 'Saved to options.ini:'
        rt_warn      = 'NOTE: On 8 GB VRAM GPUs, keeping Ray Tracing OFF is strongly recommended for Story Mode stability.'
        guide_title  = 'PERFORMANCE MODES (F10 MENU) & IN-GAME CONTROLS'
        guide_body   = @"
  F10 PERFORMANCE MODES (Performance Tab -> Mode):
  --------------------------------------------------------------------
  * Normal     : Keeps your current settings untouched.
  * Vice City  : Best balance for dense Vice City areas. Keeps high
                 stream budget and sky/clouds quality while optimizing
                 shadows, water, and LODs.
  * Lite       : Maximum FPS & lowest VRAM footprint. Sets stream_budget
                 to 3500 MB, lowers Traffic/Crowd density to 50%, and
                 applies the lightest tested LOD/volumetric presets.
  * Custom     : Automatically selected whenever you tweak any setting
                 manually in the F10 menu.

  IN-GAME HOTKEYS:
  --------------------------------------------------------------------
  * F10        : Open Settings Menu (FSR/DLSS Upscaler, Modes, live
                 Stream Budget, Traffic/Crowd sliders, EV Exposure).
  * F9         : Toggle Performance Overlay (FPS, frame time, VRAM,
                 and live stream_budget usage).
  * F6         : Save PNG screenshot into screenshots\.
  * F7         : Toggle First-Person view.
  * R / U      : Analog keyboard triggers (R = LT, U = RT with smooth
                 decay — helpful for gamepads without analog triggers).

  TIPS FOR 8 GB VRAM GPUs (e.g. RX 6600 / RTX 3060 8GB / RTX 4060):
  --------------------------------------------------------------------
  1. Keep Ray Tracing = OFF for Story Mode (saves ~800-1000 MB VRAM).
  2. Run option [7] Clear VRAM before launching the game.
  3. Intel XeSS Frame Gen 2x is pre-bundled for smooth ~40-50 FPS.
"@
    }
    ru = @{
        banner_sub   = 'Стабильная сборка для 8 ГБ VRAM (v1.2.6gb)'
        status_game  = 'Папка с игрой'
        not_set      = 'НЕ НАСТРОЕНА (выберите пункт 3)'
        status_rt    = 'Трассировка лучей (RT)'
        status_fg    = 'Генерация кадров (XeSS)'
        status_sb    = 'Бюджет стриминга'
        status_fps   = 'Лимит FPS'
        status_mnk   = 'Мышь 1:1 (Darner)'
        menu_title   = 'ГЛАВНОЕ МЕНЮ'
        m1           = 'Играть — Xbox Series S  (Рекомендуется для 8 ГБ VRAM)'
        m2           = 'Играть — Xbox Series X  (Полный профиль)'
        m3           = 'Указать папку с игрой (game_scarlett_master.exe)'
        m4           = 'Предкомпиляция шейдеров (убирает фризы при первом запуске)'
        m5           = 'Настройки (RT, Frame Gen, FPS, Stream Budget, Мышь)'
        m6           = 'Справка: режимы (Normal / Vice City / Lite / Custom) и клавиши'
        m7           = 'Очистить VRAM перед запуском (clear-vram.cmd)'
        ml           = 'Сменить язык (Português / English / Русский)'
        m0           = 'Выход'
        choose       = 'Выберите пункт'
        press_key    = 'Нажмите ENTER, чтобы вернуться в меню...'
        cfg_game_ask = 'Вставьте путь к папке с игрой (где game_scarlett_master.exe) или нажмите ENTER для выбора папки'
        cfg_game_ok  = 'Папка с игрой сохранена:'
        cfg_game_err = 'Ошибка: game_scarlett_master.exe не найден в:'
        need_game    = 'Сначала укажите папку с игрой (пункт 3)!'
        sh_title     = 'ПРЕДКОМПИЛЯЦИЯ ШЕЙДЕРОВ'
        sh_desc      = 'Переводит все шейдеры игры в локальный кэш (cache\). Первый запуск займет несколько минут; далее Warm Pipeline Manifest запускает игру за ~10-15 секунд.'
        sh_confirm   = 'Начать предкомпиляцию шейдеров сейчас? (Y/N)'
        sh_done      = 'Предкомпиляция завершена!'
        opt_title    = 'БЫСТРЫЕ НАСТРОЙКИ (options.ini)'
        o1           = 'Переключить Ray Tracing (OFF / ON)  [Для 8 ГБ VRAM рекомендуется OFF]'
        o2           = 'Переключить Intel XeSS Frame Gen (2x / OFF для FSR/DLSS в F10)'
        o3           = 'Изменить лимит FPS (30 / 40 / 60)'
        o4           = 'Изменить Stream Budget (3500 / 3000 / 2850 / default)'
        o5           = 'Переключить мышь 1:1 Darner (off / on)'
        o0           = 'Назад в главное меню'
        opt_saved    = 'Сохранено в options.ini:'
        rt_warn      = 'ВАЖНО: На видеокартах с 8 ГБ VRAM рекомендуется отключить RT (OFF) для стабильного прохождения сюжета.'
        guide_title  = 'РЕЖИМЫ ПРОИЗВОДИТЕЛЬНОСТИ (F10) И ГОРЯЧИЕ КЛАВИШИ'
        guide_body   = @"
  РЕЖИМЫ В МЕНЮ F10 (Вкладка Performance -> Mode):
  --------------------------------------------------------------------
  * Normal     : Оставляет ваши текущие настройки без изменений.
  * Vice City  : Оптимальный баланс для тяжелых районов Vice City.
                 Сохраняет высокий бюджет стриминга и качество неба/облаков,
                 оптимизируя тени, воду и LOD.
  * Lite       : Максимум FPS и минимум VRAM. Ставит stream_budget = 3500 MB,
                 снижает трафик и толпу до 50% и включает самые легкие LOD.
  * Custom     : Включается автоматически при ручном изменении любых
                 настроек в меню F10.

  ГОРЯЧИЕ КЛАВИШИ В ИГРЕ:
  --------------------------------------------------------------------
  * F10        : Меню настроек (FSR/DLSS, Режимы, Stream Budget на лету,
                 Трафик/Толпа, экспозиция EV).
  * F9         : Оверлей производительности (FPS, время кадра, VRAM,
                 использование stream_budget).
  * F6         : Скриншот в PNG (папка screenshots\).
  * F7         : Вид от первого лица.
  * R / U      : Аналоговые триггеры на клавиатуре (R = LT, U = RT с
                 плавным отпусканием).

  СОВЕТЫ ДЛЯ ВИДЕОКАРТ 8 ГБ VRAM (RX 6600 / RTX 3060 8GB / RTX 4060):
  --------------------------------------------------------------------
  1. Держите Ray Tracing = OFF в сюжете (экономит ~800-1000 МБ VRAM).
  2. Используйте пункт [7] Очистить VRAM перед запуском игры.
  3. Intel XeSS Frame Gen 2x уже встроен и дает плавные ~40-50 FPS.
"@
    }
}

function Select-Language {
    Clear-Host
    Write-Host '============================================================' -ForegroundColor Cyan
    Write-Host '                  RODRION VI 2.0 - LAUNCHER                 ' -ForegroundColor Yellow
    Write-Host '============================================================' -ForegroundColor Cyan
    Write-Host ''
    Write-Host '  Select Language / Selecione o Idioma / Выберите язык:' -ForegroundColor White
    Write-Host ''
    Write-Host '    [1] Português (Brasil)' -ForegroundColor Green
    Write-Host '    [2] English' -ForegroundColor Green
    Write-Host '    [3] Русский' -ForegroundColor Green
    Write-Host ''
    $pick = (Read-Host '  > ').Trim()
    $code = switch ($pick) {
        '2' { 'en' }
        '3' { 'ru' }
        default { 'pt' }
    }
    Set-Content -Path $langFile -Value $code -Encoding utf8
    return $code
}

function Get-IniValue([string]$key, [string]$fallback) {
    if (-not (Test-Path $iniPath)) { return $fallback }
    foreach ($line in Get-Content $iniPath) {
        $t = ($line -replace '[;#].*$', '').Trim()
        if ($t -match "^$([regex]::Escape($key))\s*=\s*(.+)$") {
            return $matches[1].Trim()
        }
    }
    return $fallback
}

function Set-IniValue([string]$key, [string]$value) {
    if (-not (Test-Path $iniPath)) {
        "$key = $value" | Set-Content -Path $iniPath -Encoding utf8
        return
    }
    $lines = Get-Content $iniPath
    $found = $false
    $out = foreach ($line in $lines) {
        if ($line -match "^\s*$([regex]::Escape($key))\s*=") {
            $found = $true
            "$key = $value"
        } else {
            $line
        }
    }
    if (-not $found) { $out += "$key = $value" }
    Set-Content -Path $iniPath -Value $out -Encoding utf8
}

function Get-GameDir {
    if (-not (Test-Path $gameDirFile)) { return $null }
    $d = (Get-Content $gameDirFile -TotalCount 1).Trim()
    if ($d -and (Test-Path (Join-Path $d 'game_scarlett_master.exe'))) { return $d }
    return $null
}

function Configure-GameDir($L) {
    Write-Host ''
    Write-Host "  $($L.cfg_game_ask)" -ForegroundColor Cyan
    $inputPath = (Read-Host '  > ').Trim().Trim('"')
    if (-not $inputPath) {
        try {
            Add-Type -AssemblyName System.Windows.Forms
            $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
            $dlg.Description = $L.cfg_game_ask
            if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
                $inputPath = $dlg.SelectedPath
            }
        } catch { }
    }
    if (-not $inputPath) { return }
    if (-not (Test-Path (Join-Path $inputPath 'game_scarlett_master.exe'))) {
        Write-Host "  $($L.cfg_game_err) $inputPath" -ForegroundColor Red
        Read-Host "  $($L.press_key)" | Out-Null
        return
    }
    $resolved = (Resolve-Path $inputPath).Path
    $resolved | Set-Content -Encoding utf8 $gameDirFile
    Write-Host "  $($L.cfg_game_ok) $resolved" -ForegroundColor Green
    Read-Host "  $($L.press_key)" | Out-Null
}

function Run-ShaderCompile($L) {
    $gd = Get-GameDir
    if (-not $gd) {
        Write-Host "  $($L.need_game)" -ForegroundColor Red
        Read-Host "  $($L.press_key)" | Out-Null
        return
    }
    Clear-Host
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host "  $($L.sh_title)" -ForegroundColor Yellow
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host ''
    Write-Host "  $($L.sh_desc)" -ForegroundColor White
    Write-Host ''
    $ans = (Read-Host "  $($L.sh_confirm)").Trim().ToUpperInvariant()
    if ($ans -notin 'S', 'Y', 'YES', 'SIM', 'Д', 'ДА') { return }

    $cacheDir = Join-Path $here 'cache'
    $dataDir  = Join-Path $here 'data'
    New-Item -ItemType Directory -Force $cacheDir, $dataDir | Out-Null
    $env:LARP_CACHE_DIR      = $cacheDir
    $env:LARP_DATA_DIR       = $dataDir
    $env:LARP_SHADER_REPLACE = Join-Path $bin 'shader-replace'
    $env:LARP_RAY_TRACING    = Get-IniValue 'ray_tracing' 'off'
    $wl = Get-IniValue 'wave_lanes' 'default'
    if ($wl -ne 'default') { $env:LARP_HOST_MAX_WAVE = $wl }

    Write-Host ''
    & (Join-Path $bin 'larp.exe') translate $gd
    Write-Host ''
    Write-Host "  $($L.sh_done)" -ForegroundColor Green
    Read-Host "  $($L.press_key)" | Out-Null
}

function Run-OptionsMenu($L) {
    while ($true) {
        $rt  = Get-IniValue 'ray_tracing' 'off'
        $fg  = Get-IniValue 'xess_fg' '2'
        $fps = Get-IniValue 'frame_rate' '30'
        $sb  = Get-IniValue 'stream_budget' '3500'
        $mnk = Get-IniValue 'darner_mouse' 'off'

        Clear-Host
        Write-Host "============================================================" -ForegroundColor Cyan
        Write-Host "  $($L.opt_title)" -ForegroundColor Yellow
        Write-Host "============================================================" -ForegroundColor Cyan
        Write-Host "  $($L.status_rt): $rt | $($L.status_fg): $fg | $($L.status_fps): $fps | $($L.status_sb): $sb | $($L.status_mnk): $mnk" -ForegroundColor Gray
        Write-Host ''
        Write-Host "  [1] $($L.o1)" -ForegroundColor White
        Write-Host "  [2] $($L.o2)" -ForegroundColor White
        Write-Host "  [3] $($L.o3)" -ForegroundColor White
        Write-Host "  [4] $($L.o4)" -ForegroundColor White
        Write-Host "  [5] $($L.o5)" -ForegroundColor White
        Write-Host "  [0] $($L.o0)" -ForegroundColor DarkGray
        Write-Host ''
        $c = (Read-Host "  $($L.choose)").Trim()
        switch ($c) {
            '1' {
                $next = if ($rt -eq 'off') { 'on' } else { 'off' }
                Set-IniValue 'ray_tracing' $next
                Write-Host "  $($L.opt_saved) ray_tracing = $next" -ForegroundColor Green
                if ($next -eq 'on') { Write-Host "  $($L.rt_warn)" -ForegroundColor Yellow }
                Start-Sleep -Milliseconds 1200
            }
            '2' {
                $next = if ($fg -eq 'off') { '2' } else { 'off' }
                Set-IniValue 'xess_fg' $next
                Write-Host "  $($L.opt_saved) xess_fg = $next" -ForegroundColor Green
                Start-Sleep -Milliseconds 900
            }
            '3' {
                $next = switch ($fps) { '30' { '40' } '40' { '60' } default { '30' } }
                Set-IniValue 'frame_rate' $next
                Write-Host "  $($L.opt_saved) frame_rate = $next" -ForegroundColor Green
                Start-Sleep -Milliseconds 900
            }
            '4' {
                $next = switch ($sb) { '3500' { '3000' } '3000' { '2850' } '2850' { 'default' } default { '3500' } }
                Set-IniValue 'stream_budget' $next
                Write-Host "  $($L.opt_saved) stream_budget = $next" -ForegroundColor Green
                Start-Sleep -Milliseconds 900
            }
            '5' {
                $next = if ($mnk -eq 'off') { 'on' } else { 'off' }
                Set-IniValue 'darner_mouse' $next
                Write-Host "  $($L.opt_saved) darner_mouse = $next" -ForegroundColor Green
                Start-Sleep -Milliseconds 900
            }
            '0' { return }
        }
    }
}

# ---------- Main Loop ----------
$lang = if (Test-Path $langFile) { (Get-Content $langFile -TotalCount 1).Trim() } else { $null }
if ($lang -notin 'pt', 'en', 'ru') { $lang = Select-Language }

while ($true) {
    $L   = $T[$lang]
    $gd  = Get-GameDir
    $rt  = Get-IniValue 'ray_tracing' 'off'
    $fg  = Get-IniValue 'xess_fg' '2'
    $sb  = Get-IniValue 'stream_budget' '3500'
    $fps = Get-IniValue 'frame_rate' '30'

    Clear-Host
    Write-Host '============================================================' -ForegroundColor Cyan
    Write-Host '                       RODRION VI 2.0                       ' -ForegroundColor Yellow
    Write-Host "           $($L.banner_sub)" -ForegroundColor Gray
    Write-Host '============================================================' -ForegroundColor Cyan
    Write-Host "  $($L.status_game) : $(if ($gd) { $gd } else { $L.not_set })" -ForegroundColor $(if ($gd) { 'Green' } else { 'Red' })
    Write-Host "  $($L.status_rt)   : $($rt.ToUpper())   |  $($L.status_fg): $fg  |  $($L.status_sb): $sb  |  $($L.status_fps): $fps" -ForegroundColor DarkCyan
    Write-Host '------------------------------------------------------------' -ForegroundColor DarkGray
    Write-Host "  $($L.menu_title)" -ForegroundColor Yellow
    Write-Host ''
    Write-Host "  [1] $($L.m1)" -ForegroundColor Green
    Write-Host "  [2] $($L.m2)" -ForegroundColor White
    Write-Host "  [3] $($L.m3)" -ForegroundColor White
    Write-Host "  [4] $($L.m4)" -ForegroundColor White
    Write-Host "  [5] $($L.m5)" -ForegroundColor White
    Write-Host "  [6] $($L.m6)" -ForegroundColor Cyan
    Write-Host "  [7] $($L.m7)" -ForegroundColor White
    Write-Host "  [L] $($L.ml)" -ForegroundColor DarkYellow
    Write-Host "  [0] $($L.m0)" -ForegroundColor DarkGray
    Write-Host ''
    $choice = (Read-Host "  $($L.choose)").Trim().ToUpperInvariant()

    switch ($choice) {
        '1' {
            if (-not $gd) {
                Write-Host "  $($L.need_game)" -ForegroundColor Red
                Read-Host "  $($L.press_key)" | Out-Null
            } else {
                & (Join-Path $bin 'launch.ps1') -SeriesS
                Read-Host "  $($L.press_key)" | Out-Null
            }
        }
        '2' {
            if (-not $gd) {
                Write-Host "  $($L.need_game)" -ForegroundColor Red
                Read-Host "  $($L.press_key)" | Out-Null
            } else {
                & (Join-Path $bin 'launch.ps1')
                Read-Host "  $($L.press_key)" | Out-Null
            }
        }
        '3' { Configure-GameDir $L }
        '4' { Run-ShaderCompile $L }
        '5' { Run-OptionsMenu $L }
        '6' {
            Clear-Host
            Write-Host '============================================================' -ForegroundColor Cyan
            Write-Host "  $($L.guide_title)" -ForegroundColor Yellow
            Write-Host '============================================================' -ForegroundColor Cyan
            Write-Host $L.guide_body -ForegroundColor White
            Write-Host ''
            Read-Host "  $($L.press_key)" | Out-Null
        }
        '7' {
            & cmd /c (Join-Path $here 'clear-vram.cmd')
            Read-Host "  $($L.press_key)" | Out-Null
        }
        'L' { $lang = Select-Language }
        '0' { break }
    }
    if ($choice -eq '0') { break }
}

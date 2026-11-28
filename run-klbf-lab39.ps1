param(
    [switch]$FrameGen,
    [switch]$SimpleUpscale,
    [switch]$Res720p,
    [int]$DropMips = 2,
    [int]$MaxTexDim = 0,
    [switch]$LowMemory,
    [string]$SkipMovies = "end",
    [int]$CardWindowsMB = 512,
    [int]$WideThreads = 6,
    [switch]$Safe,
    [switch]$SeriesX,
    [switch]$DiagLog,
    [switch]$NoHud,
    [switch]$MouseCamera,
    [double]$MouseSens = 1.0,
    [switch]$MouseInvertY,
    [string]$MouseButtons = "off",
    [switch]$NoUnifiedMemory,
    [switch]$LiteGraphics,
    [switch]$HighGraphics,
    [string]$Keymap = "",
    [string]$ExePath = "",
    [string]$GameExe = "",
    [switch]$DiscordRpc,
    [string]$DiscordAppId = "",
    [switch]$DiscordHideTitle,
    [switch]$CpuGpuBoost
)

$DownloadsDir = Join-Path $env:USERPROFILE "Downloads"
$DataDir = Join-Path $DownloadsDir "victory-data"
$RepoDir = if ($PSScriptRoot) { $PSScriptRoot } else { Join-Path $DownloadsDir "victory-klbf-lab39" }
$GameExe = if ($GameExe -and (Test-Path $GameExe)) { $GameExe } elseif ($env:VICTORY_GAME_EXE -and (Test-Path $env:VICTORY_GAME_EXE)) { $env:VICTORY_GAME_EXE } else { Join-Path $DownloadsDir "GTA6.Xbox.v1.0.2.1-CYBERLEEK\game_scarlett_master.exe" }
$Exe = if ($ExePath -and (Test-Path $ExePath)) { $ExePath } else { Join-Path $RepoDir "target\release\victory.exe" }
$FfxDir = Join-Path $DataDir "ffx-sdk-2.4"
$CacheDir = Join-Path $DataDir "cache-klbf-lab39"
$SkipFile = Join-Path $RepoDir "docs\klbf\skip-amd.txt"
$Console = if ($SeriesX) { "series-x" } else { "series-s" }
$ResTag = if ($Res720p) { "720p" } else { "1080p" }
$HqTag = if ($HighGraphics) { "-hq" } else { "" }
$Tag = if ($SeriesX) { "unificado-sx$HqTag-$ResTag" } elseif ($FrameGen) { "unificado-ss$HqTag-fg-$ResTag" } elseif ($SimpleUpscale) { "unificado-ss-$ResTag" } else { "unificado-ss$HqTag-fsr-$ResTag" }
$LogFile = Join-Path $DataDir "run-$Tag.log"
$HudScript = Join-Path $RepoDir "victory-hud.py"

if (-not (Test-Path $Exe)) {
    Write-Host "Build release nao encontrado em $Exe" -ForegroundColor Red
    exit 1
}

# Limpa variaveis experimentais/perigosas ou que possam causar conflito
foreach ($v in 'VICTORY_BVH_BUILDER','VICTORY_BVH_QUARANTINE','VICTORY_RT','VICTORY_LEVELS_ON_DEMAND','VICTORY_POOL_COMMIT','VICTORY_POOL_COMMIT_MB','VICTORY_UMA_POOL','VICTORY_TILED_POOL','VICTORY_TILED_POOL_MB','VICTORY_KEYMAP','VICTORY_LITE_GFX','VICTORY_TEXTURE_CATCHUP','VICTORY_ROOT_WINDOW_MB','VICTORY_TEXTURE_STAGE_MS','VICTORY_TEXTURE_ADAPTIVE','VICTORY_TEXTURE_ADAPTIVE_STEADY_MS','VICTORY_TEXTURE_ADAPTIVE_LOAD_MS','VICTORY_TEXTURE_ADAPTIVE_THRESHOLD','VICTORY_HEAP_RECORD_FAST','VICTORY_HOST_WAVE','VICTORY_INPLACE','VICTORY_INPLACE_MB','VICTORY_DIRECT_DMA','VICTORY_WINDOW_KB','VICTORY_FFX_DIR','VICTORY_FFX_FG_DIR','VICTORY_FFX_SIMPLE','VICTORY_FRAMEGEN','VICTORY_DISPLAY_MODE','VICTORY_FPS_OVERLAY','VICTORY_CLAMP_WAITS','VICTORY_CARD_FETCH_INFLIGHT','VICTORY_CARD_FETCH_INFLIGHT_MB','VICTORY_CARD_WINDOWS_MB','VICTORY_CARD_WINDOWS_PERCENT','VICTORY_WIDE_THREADS','VICTORY_LATE_WAIT_LISTS','VICTORY_COPY_PLAIN','VICTORY_WRITE_PLAIN','VICTORY_STAGING_POOL','VICTORY_TEXTURE_HEAPS','VICTORY_PLACEMENT_HEAPS','VICTORY_WATCH_4K','VICTORY_RANGED','VICTORY_QUIET_BACK','VICTORY_MEMORY_DECLARE','VICTORY_REFRESH_STAMP','VICTORY_ASK_ONCE_VIEWS','VICTORY_CARD_FLAGGED','VICTORY_ASYNC_SUBMIT','VICTORY_ASYNC_PRESENT','VICTORY_THIN','VICTORY_THIN_THREADS','VICTORY_FAST_CORES','VICTORY_DROP_DXIL','VICTORY_LIST_POOL_MOST','VICTORY_LIST_POOL_MB','VICTORY_LIST_POOL_MAX_OPS','VICTORY_HEAP_PASS_ASYNC','VICTORY_GPU_DETILE','VICTORY_GPU_DETILE_VERIFY','VICTORY_GPU_DETILE_OUT_MB','VICTORY_GPU_DETILE_RAW_MB','VICTORY_GPU_DETILE_TRIM','VICTORY_ALLOCATOR_TRIM','VICTORY_ALLOCATOR_TRIM_S','VICTORY_PRELUDE_POOL','VICTORY_BUDGET_PACK','VICTORY_COMPARE_PIECES','VICTORY_PIPELINE_WAIT_CAP_MS','VICTORY_DYNAMIC_SLOTS','VICTORY_MERGE_DWORDS','VICTORY_HEAP_PASS_FULL','VICTORY_INDIRECT_RAW','VICTORY_TEXTURE_HASH_EVERY','VICTORY_VRAM_IDLE_MS','VICTORY_VRAM_IDLE_BY_ROOM','VICTORY_CARD_ROOM_FOR_TARGETS_MB','VICTORY_DSTORAGE_OWN_HANDLES','VICTORY_D3D12_BACKGROUND','VICTORY_WINDOW_TAILS','VICTORY_EARLY_TEXTURES_MS','VICTORY_BAKE_TEXTURES_MS','VICTORY_CARD_BUFFERS_MIN_KB','VICTORY_TEXTURE_STAGE_MB','VICTORY_PACE','VICTORY_SYNC_NULL_SKIP','VICTORY_COPY_CHANGED','VICTORY_TEXTURE_BATCH','VICTORY_GROUPED_MESH_CLAMP','VICTORY_PIPELINE_GATE_S','VICTORY_PIPELINE_WORKERS','VICTORY_MOUSE_CAMERA','VICTORY_MOUSE_SENS','VICTORY_MOUSE_INVERT_Y','VICTORY_MOUSE_BUTTONS','VICTORY_WIDE_HEAP','VICTORY_WIDE_SYNC','VICTORY_HEAP_SCAN_EVERY','VICTORY_REBAR','VICTORY_ASK_QUIET','VICTORY_UNDER_WRITES_RUNS','VICTORY_PAGE_WRITES','VICTORY_BIND_CACHE','VICTORY_DECLARE_ONCE','VICTORY_GPU_CBV','VICTORY_LAZY_BACK','VICTORY_TEXTURE_MAX_DIM','VICTORY_TEXTURE_MAX_DIM_KEEP_UI','VICTORY_TEXTURE_LRU','VICTORY_TEXTURE_KEEP_PERCENT','VICTORY_SKIP_MOVIES','VICTORY_SECTION_VIEWS','VICTORY_PIPELINES_FIRST','VICTORY_DISCORD','VICTORY_DISCORD_APP_ID','VICTORY_DISCORD_HIDE_TITLE','FLAMINGO_DISCORD','FLAMINGO_DISCORD_APP_ID','FLAMINGO_DISCORD_HIDE_TITLE','VICTORY_BATCH_RANGE_FLUSH','VICTORY_WATCH_READ_FAST','VICTORY_GUARD_ABSENT_FAST','VICTORY_TILED_LOCK_BATCH','VICTORY_COPY_ON_GPU','VICTORY_CARD_SYNC_INLINE','VICTORY_CARD_AWAKE','VICTORY_SYNC_SKIP_TABLED_PAGES','VICTORY_WATCH_UNLOCKED_ASK','VICTORY_COPY_ON_GPU_INFLIGHT','VICTORY_COPY_ON_GPU_SUBMIT','VICTORY_COPY_ON_GPU_SUBMIT_MAX_KB','VICTORY_PORT_JOURNAL','VICTORY_TABLE_MEMO','VICTORY_PORT_CONSTANTS','VICTORY_REFRESH_COALESCE','VICTORY_ROOT_REACH_MS','VICTORY_BAKE_SOURCES_FIRST','VICTORY_BAKE_ROOM_PERCENT','VICTORY_TEXTURE_ROOM_PERCENT','VICTORY_TEXTURE_SHORT','VICTORY_TEXTURE_SHORT_PERCENT','VICTORY_TEXTURE_SHORT_SIDE','VICTORY_HEAP_BUFFER_SLIM','VICTORY_DESC_SYNC_FUSED','VICTORY_QUEUE_MARKS','VICTORY_HEAP_SHADOW_CACHE','VICTORY_DESC_MIRROR_COPIED','VICTORY_INPLACE_FAST_READY','VICTORY_TABLE_SHADOW_CACHE','VICTORY_SAMPLERS_MADE','VICTORY_PLANE_NOW','VICTORY_CLAMP_BATCH_WAITS','VICTORY_WATCH_COALESCE_VIEWS','VICTORY_ASK_QUIET_COALESCE','VICTORY_SYNC_HEAPS_SMART','VICTORY_DESC_SYNC_BUFFER_FAST','VICTORY_READBACK_POOL','VICTORY_CARD_STEPS_INPLACE','VICTORY_PORT_DESCRIPTORS','VICTORY_SYNC_IN_PLACE','VICTORY_TEX_STATIC_BACKOFF','VICTORY_TEX_PASS_TOTAL_BUDGET','VICTORY_UNDER_FUSED','VICTORY_METER_THREAD','VICTORY_SKIP_WC_BACK','VICTORY_SKIP_WC_MIN_KB','VICTORY_MERGE_AVX2','VICTORY_PROCESS_PRIO','VICTORY_PORT_CBV','VICTORY_HEAP_SPREAD','VICTORY_JOIN_BARRIERS','VICTORY_LIBRARY_MAP','VICTORY_RESIDENCY','VICTORY_32GB_TUNE','VICTORY_SHADOW_BUDGET_MB','VICTORY_DSTORAGE_STAGING_MB','VICTORY_AMBIENT','VICTORY_AMBIENT_REFLECT','VICTORY_AMBIENT_AIR','VICTORY_AMBIENT_SETTLE','VICTORY_AMBIENT_SHADE') {
    Remove-Item "Env:$v" -ErrorAction SilentlyContinue
}

$env:VICTORY_CONFIG = Join-Path $RepoDir "victory.toml"
# INFO registra apenas 1 linha de telemetria a cada 5s (custo ~0 FPS) e mostra o tempo exato de cada etapa!
$env:VICTORY_LOG = "info"

# --- Fixes AMD RDNA 2 + KLBF Lab 39 (Agua + Plane 1 Menus/HUD Series S) ---
$env:VICTORY_SHADER_OPT = "0"
# Evita 0xC0000005 no ID3D12PipelineLibrary da AMD ao reabrir host-pipelines.bin mapeado (>3 MB; usa apenas ~3.4 MB de RAM)
$env:VICTORY_LIBRARY_MAP = "0"
if (Test-Path $SkipFile) {
    $env:VICTORY_SKIP_PIPELINES = (Get-Content $SkipFile -Raw).Trim()
} else {
    $env:VICTORY_SKIP_PIPELINES = "39f0e9aeb156a61c"
}

# --- Performance Unificada FPS MAX (rorodev6/shadowdog00 + Trexies + ShakiraRED + myokex + KytyPS5 + KLBF 39) ---
# LATE_WAIT=3 (rorodev6 RX 6700 XT preset): Stage 2 merge sem stall + Stage 3 Present assincrono!
$env:VICTORY_LATE_WAIT = if ($Safe) { "1" } else { "3" }
$env:VICTORY_LATE_WAIT_LISTS = "256"
$env:VICTORY_RELAY = "2"
$env:VICTORY_RELAY_COPY_QUEUE = "0"
$env:VICTORY_INDIRECT_WINDOW = "1"
$env:VICTORY_FOLD_BUFFERS = "1"
$env:VICTORY_WIDE_BACK = "1"
$env:VICTORY_WIDE_REFRESH = "1"
$env:VICTORY_WIDE_MERGE = "1"
$env:VICTORY_WIDE_THREADS = "$WideThreads"
$env:VICTORY_JOIN_COPIES = "1"
$env:VICTORY_TEXTURE_NO_WAIT = "1"
$env:VICTORY_CARD_REHASH_RUNS = "1"
$env:VICTORY_ASK_ONCE = "1"

if (-not $Safe) {
    # rorodev6 / shadowdog00: detile/hash paralelo de texturas em multi-thread + batch seguro de 32 mesh indirects
    $env:VICTORY_TEXTURE_BATCH = "1"
    $env:VICTORY_GROUPED_MESH_CLAMP = "1"
    # Remove ~12.000 stalls globais de UAV/frame nos indirect clamps (Trexies 6b358fe)
    $env:VICTORY_CLAMP_WAITS = "0"
    # Traz dados da VRAM dentro do proprio flight sem nova rodada na fila GPU (~80ms economizados)
    $env:VICTORY_CARD_FETCH_INFLIGHT = "1"
    $env:VICTORY_CARD_FETCH_INFLIGHT_MB = "96"
    # ShakiraRED V1: copias CPU ERMS in-place com VEH fallback + pool de staging buffers
    $env:VICTORY_COPY_PLAIN = "1"
    $env:VICTORY_WRITE_PLAIN = "1"
    $env:VICTORY_STAGING_POOL = "1"
    # RDNA 2 FastComm v2: bindless lock-free + ASK_QUIET (menos GetWriteWatch) + UNDER_WRITES_RUNS + ReBAR auto
    $env:VICTORY_WIDE_HEAP = "1"
    $env:VICTORY_WIDE_SYNC = "1"
    $env:VICTORY_HEAP_SCAN_EVERY = "48"
    $env:VICTORY_ASK_QUIET = "8"
    $env:VICTORY_UNDER_WRITES_RUNS = "65536"
    $env:VICTORY_BIND_CACHE = "1"
    $env:VICTORY_DECLARE_ONCE = "1"
    $env:VICTORY_GPU_CBV = "1"
    # RDNA 2 True Unified Memory (UMA + Tiled Pool) vs Modo Classico AMD (-NoUnifiedMemory)
    $env:VICTORY_POOL_COMMIT = "0"
    $env:VICTORY_UMA_POOL = "0"
    if ($NoUnifiedMemory) {
        $env:VICTORY_TILED_POOL = "0"
        $env:VICTORY_INPLACE = "0"
        $env:VICTORY_DIRECT_DMA = "0"
    } else {
        $env:VICTORY_TILED_POOL = "1"
        $env:VICTORY_TILED_POOL_MB = "2560"
        $env:VICTORY_INPLACE = "2"
        $env:VICTORY_INPLACE_MB = "4608"
        $env:VICTORY_DIRECT_DMA = "1"
    }
    $env:VICTORY_REBAR = "1"
    # Corrige ~9.000 texturas que o DirectStorage sobrescrevia apos o upload e ficavam pretas/velhas!
    $env:VICTORY_PAGE_WRITES = "1"
    # myokex vi-fx3 + Neptune (somente os estaveis/comprovados na RX 6600 + R5 4500):
    # - PLACEMENT_HEAPS=1: cortou texturas de 25-38ms -> 6-12ms (33 heaps, 0 hang)
    # - JOURNAL/GUARDS RwLock + REFRESH_STAMP=1 + CARD_FLAGGED=1 + RANGED=1 + DROP_DXIL=1 + LIST_POOL=2048
    # Desligados por causarem flicker/engasgos na RX 6600 + 6C CPU:
    # - WATCH_4K=1: fragmentava uploads de 64 KiB em micro-copias 4K (dobrou tempo on GPU: 24->51ms)
    # - ASK_ONCE_VIEWS=1: chamava guard()/VirtualProtect em serie na thread principal (picos 145ms)
    # - THIN/ASYNC_SUBMIT/ASYNC_PRESENT: empilhava 2-3 frames (11k draws/frame, 341ms/list, depth race)
    # - COPY_CHANGED: lia staging lento (copies 55->96ms) e pulava reset de buffers UAV (flicker)
    # - INDIRECT_RAW=2: pulava clamp/barreira de ExecuteIndirect (shaders/mesh piscando)
    $env:VICTORY_TEXTURE_HEAPS = "0"
    $env:VICTORY_PLACEMENT_HEAPS = "1"
    $env:VICTORY_RANGED = "1"
    $env:VICTORY_REFRESH_STAMP = "1"
    $env:VICTORY_CARD_FLAGGED = "1"
    $env:VICTORY_DROP_DXIL = "1"
    $env:VICTORY_LIST_POOL_MOST = "512"
    $env:VICTORY_LIST_POOL_MB = "512"
    $env:VICTORY_LIST_POOL_MAX_OPS = "8192"
    # v2.6.0 (Fase 2 + victory-memory-stack + klbf-lab 4c79ac52):
    # - HEAP_PASS_ASYNC=1: desacopla HostList::close() da victory-aside (~45-83ms livres na CPU/GPU)
    # - GPU_DETILE=1 + TRIM=1: move detiling de texturas da CPU para compute shader na RX 6600 (rings 256->64 MB)
    # - ALLOCATOR_TRIM=1 + PRELUDE_POOL=1 + BUDGET_PACK=1 + COMPARE_PIECES=1: corta RAM/commit
    # - PIPELINE_WAIT_CAP_MS=5000: impede PSO travado de comer 500ms todo frame
    $env:VICTORY_HEAP_PASS_ASYNC = "1"
    $env:VICTORY_GPU_DETILE = "1"
    $env:VICTORY_GPU_DETILE_VERIFY = "0"
    $env:VICTORY_GPU_DETILE_OUT_MB = "256"
    $env:VICTORY_GPU_DETILE_RAW_MB = "256"
    $env:VICTORY_GPU_DETILE_TRIM = "1"
    $env:VICTORY_ALLOCATOR_TRIM = "1"
    $env:VICTORY_ALLOCATOR_TRIM_S = "30"
    $env:VICTORY_PRELUDE_POOL = "1"
    $env:VICTORY_BUDGET_PACK = "1"
    $env:VICTORY_COMPARE_PIECES = "1"
    $env:VICTORY_PIPELINE_WAIT_CAP_MS = "5000"
    $env:VICTORY_WATCH_4K = "0"
    $env:VICTORY_ASK_ONCE_VIEWS = "0"
    $env:VICTORY_COPY_CHANGED = "0"
    $env:VICTORY_QUIET_BACK = "0"
    $env:VICTORY_INDIRECT_RAW = "0"
    $env:VICTORY_ASYNC_SUBMIT = "0"
    $env:VICTORY_ASYNC_PRESENT = "0"
    $env:VICTORY_THIN = "0"
    $env:VICTORY_DYNAMIC_SLOTS = "524288"
    $env:VICTORY_MERGE_DWORDS = "1"
    # SECTION_VIEWS=1 manteve view permanente de 6.1 GiB e triplicou MapViewOfFile3 (100ms -> 287-390ms/frame em 16GB RAM)
    $env:VICTORY_SECTION_VIEWS = "0"
    $env:VICTORY_PIPELINES_FIRST = "0"
    # Desligado (RX 6600 8 GB): LRU + ROOM 94% reduziu margem de VRAM sob estresse e causou 1 device removed em FrameGen
    $env:VICTORY_TEXTURE_LRU = "0"
    if ($SkipMovies -and $SkipMovies -ne "0" -and $SkipMovies -ne "off") {
        $env:VICTORY_SKIP_MOVIES = $SkipMovies
    }
} else {
    $env:VICTORY_WIDE_HEAP = "0"
    $env:VICTORY_WIDE_SYNC = "0"
    $env:VICTORY_HEAP_SCAN_EVERY = "16"
    $env:VICTORY_ASK_QUIET = "0"
    $env:VICTORY_UNDER_WRITES_RUNS = "512"
    $env:VICTORY_GPU_CBV = "0"
    $env:VICTORY_POOL_COMMIT = "0"
    $env:VICTORY_UMA_POOL = "0"
    $env:VICTORY_TILED_POOL = "0"
    $env:VICTORY_INPLACE = "0"
    $env:VICTORY_DIRECT_DMA = "0"
    $env:VICTORY_PAGE_WRITES = "1"
    $env:VICTORY_REBAR = "0"
    $env:VICTORY_TEXTURE_BATCH = "0"
    $env:VICTORY_GROUPED_MESH_CLAMP = "0"
    $env:VICTORY_COPY_PLAIN = "0"
    $env:VICTORY_WRITE_PLAIN = "0"
    $env:VICTORY_TEXTURE_HEAPS = "0"
    $env:VICTORY_PLACEMENT_HEAPS = "0"
    $env:VICTORY_WATCH_4K = "0"
    $env:VICTORY_RANGED = "0"
    $env:VICTORY_REFRESH_STAMP = "0"
    $env:VICTORY_ASK_ONCE_VIEWS = "0"
    $env:VICTORY_CARD_FLAGGED = "0"
    $env:VICTORY_COPY_CHANGED = "0"
    $env:VICTORY_QUIET_BACK = "0"
    $env:VICTORY_DROP_DXIL = "0"
    $env:VICTORY_INDIRECT_RAW = "0"
    $env:VICTORY_ASYNC_SUBMIT = "0"
    $env:VICTORY_ASYNC_PRESENT = "0"
    $env:VICTORY_THIN = "0"
    $env:VICTORY_DYNAMIC_SLOTS = "524288"
}

# Se o usuario ja rodou o PreCompilar-Shaders, usa 24 ms + gate curto (8s) para nao travar 4-12s no mundo aberto!
# Limita workers de compilacao AMD a 2 threads em prioridade minima para nao sufocar o Ryzen 5 4500.
$env:VICTORY_PIPELINE_WORKERS = "2"
$PrecompiledMarker = if ($CpuGpuBoost -and -not $Safe) { Join-Path $CacheDir "precompiled-v23-cbv.ok" } else { Join-Path $CacheDir "precompiled.ok" }
if (Test-Path $PrecompiledMarker) {
    # 500 ms evita dropar draws unicos de bake caso algum PSO finalize apos 24 ms (custo 0.0 ms com cache quente)
    $env:VICTORY_PIPELINE_WAIT_MS = "500"
    $env:VICTORY_PIPELINE_GATE_S = "8"
    $env:VICTORY_D3D12_BACKGROUND = "0"
    $CacheStatus = "Cache Pre-Compilado (500ms | Gate 8s | 2 workers | BgOff)"
} else {
    $env:VICTORY_PIPELINE_WAIT_MS = "500"
    $env:VICTORY_PIPELINE_GATE_S = "45"
    $CacheStatus = "Cache Quente/Frio (500ms - rode PreCompilar-Shaders para 24ms)"
}

# --- Gestao de VRAM 8 GB (RX 6600) calibrada para o MUNDO ABERTO ---
$env:VICTORY_CARD_ROOM_FOR_BUFFERS = "1"
# Em 720p Series S, reserva 1800 MB em vez de 3072 MB (4K), mantendo eviction padrao 5s/2.5s/1s intacto!
$env:VICTORY_CARD_ROOM_FOR_TARGETS_MB = if ($SeriesX) { "3072" } else { "1800" }
$env:VICTORY_CARD_BUFFERS_MIN_KB = "256"
# PORT_CONSTANTS tirou o heap de 185 MB da VRAM; 896 MB no Boost evita buffers >=1 MiB cairem para snapshot/compare na CPU
$env:VICTORY_CARD_BUFFERS_MB = if ($CpuGpuBoost -and -not $Safe) { "896" } else { "768" }
# Equilibrio para RX 6600: fatias curtas (24 ms, sem catchup 3x) para frametime estavel sem picos de 300 ms
$env:VICTORY_TEXTURE_STAGE_MB = "512"
$env:VICTORY_TEXTURE_STAGE_MS = "24"
$env:VICTORY_TEXTURE_CATCHUP = "0"
$env:VICTORY_ROOT_WINDOW_MB = "12"

# --- Mouse como Camera (Analogico Direito) + Botoes configuraveis pelo Launcher ---
if ($MouseCamera) {
    $env:VICTORY_MOUSE_CAMERA = "1"
    $env:VICTORY_MOUSE_SENS = ([string]::Format([System.Globalization.CultureInfo]::InvariantCulture, "{0:0.##}", $MouseSens))
    if ($MouseInvertY) { $env:VICTORY_MOUSE_INVERT_Y = "1" }
}
if ($MouseButtons -and $MouseButtons -ne "off") {
    $env:VICTORY_MOUSE_BUTTONS = $MouseButtons
}
if ($Keymap -and $Keymap.Trim().Length -gt 0) {
    $env:VICTORY_KEYMAP = $Keymap.Trim()
}

# --- Discord Rich Presence (portado do Flamingo, opt-in via Launcher) ---
if ($DiscordRpc) {
    $env:VICTORY_DISCORD = "1"
    if ($DiscordAppId -and $DiscordAppId.Trim().Length -gt 0) {
        $env:VICTORY_DISCORD_APP_ID = $DiscordAppId.Trim()
    }
    if ($DiscordHideTitle) {
        $env:VICTORY_DISCORD_HIDE_TITLE = "1"
    }
} else {
    $env:VICTORY_DISCORD = "0"
}

# --- Boost CPU<->GPU v1.6 (opt-in via Launcher; default off para compatibilidade com v1.0.0) ---
if ($CpuGpuBoost -and -not $Safe) {
    $env:VICTORY_BATCH_RANGE_FLUSH = "1"
    $env:VICTORY_WATCH_READ_FAST   = "1"
    $env:VICTORY_GUARD_ABSENT_FAST = "1"
    $env:VICTORY_TILED_LOCK_BATCH  = "1"
    $env:VICTORY_COPY_ON_GPU       = "1"
    $env:VICTORY_CARD_SYNC_INLINE  = "1"
    # Desligado (Scarlett): CARD_AWAKE=1 travava GPU em 97-99% nos menus sem ganho de FPS
    $env:VICTORY_CARD_AWAKE        = "0"
    # Pacote 2 (v1.3.0): pula slots inalterados no heap_buffer_pass + orcamento adaptativo de texturas (24ms load / 8ms jogo)
    $env:VICTORY_HEAP_RECORD_FAST  = "1"
    $env:VICTORY_TEXTURE_ADAPTIVE  = "1"
    # Fase 0 (v2.5.0): VICTORY_SYNC_SKIP_TABLED_PAGES=1 pula ~95.900 slots tabled/frame (~87% do scan de sync_heaps)
    $env:VICTORY_PORT_JOURNAL            = "1"
    $env:VICTORY_WATCH_UNLOCKED_ASK      = "1"
    $env:VICTORY_SYNC_SKIP_TABLED_PAGES  = "1"
    # victory-scarlett (v1.5.0): memoiza entradas de descriptor table e root views na mesma command list (~81% hits)
    $env:VICTORY_TABLE_MEMO              = "1"
    # gleaf-6 (v1.6.0): heap grafico 32-bit de 185 MB in-place + coalesce de Step::Refresh + cache de VirtualQuery em root views
    $env:VICTORY_PORT_CONSTANTS          = "1"
    $env:VICTORY_REFRESH_COALESCE        = "1"
    $env:VICTORY_ROOT_REACH_MS           = "1000"
    # v2.4.0: streaming de texturas corrigido (sem cortar uploads parciais que borravam o jogo)
    if ($HighGraphics) {
        $env:VICTORY_TEXTURE_ADAPTIVE_STEADY_MS = "14"
        $env:VICTORY_TEXTURE_ADAPTIVE_LOAD_MS   = "28"
        $env:VICTORY_TEXTURE_ADAPTIVE_THRESHOLD = "400"
    } else {
        $env:VICTORY_TEXTURE_ADAPTIVE_STEADY_MS = "10"
        $env:VICTORY_TEXTURE_ADAPTIVE_LOAD_MS   = "22"
        $env:VICTORY_TEXTURE_ADAPTIVE_THRESHOLD = "600"
    }
    # Desligado (v1.7.0 estresse): s2s em destino shadowed adicionava Step::Refresh+GpuWrite, dobrando copies (46->95 MB) e copy-back (27->51 ms)
    $env:VICTORY_COPY_ON_GPU_SUBMIT         = "0"
    $env:VICTORY_COPY_ON_GPU_SUBMIT_MAX_KB  = "256"
    # Fase 3: menos lock/work em heap_buffers, desc_sync paralelo em 1 passada e queue marks lock-free
    $env:VICTORY_HEAP_BUFFER_SLIM           = "1"
    $env:VICTORY_DESC_SYNC_FUSED            = "1"
    $env:VICTORY_QUEUE_MARKS                = "1"
    # v1.8.0: micro-cache de Shadow em heap_buffers + mirror com record ja copiado + in-place fast ready (sem esperar relay copy-back)
    $env:VICTORY_HEAP_SHADOW_CACHE          = "1"
    $env:VICTORY_DESC_MIRROR_COPIED         = "1"
    $env:VICTORY_INPLACE_FAST_READY         = "1"
    # v1.9.0: static samplers fora da library + depth planes imediatos; CLAMP_BATCH_WAITS=0 (evita ~250 flushes globais GPU/frame)
    $env:VICTORY_TABLE_SHADOW_CACHE         = "1"
    $env:VICTORY_SAMPLERS_MADE              = "1"
    $env:VICTORY_PLANE_NOW                  = "1"
    $env:VICTORY_CLAMP_BATCH_WAITS          = "0"
    # v2.0.0: watch/guard coalescido, sync_heaps inteligente+lock-free, readback pool e GPU card-steps sem bloat para in-place WHY_READ
    $env:VICTORY_WATCH_COALESCE_VIEWS       = "1"
    $env:VICTORY_ASK_QUIET_COALESCE         = "1"
    $env:VICTORY_SYNC_HEAPS_SMART           = "1"
    $env:VICTORY_DESC_SYNC_BUFFER_FAST      = "1"
    $env:VICTORY_READBACK_POOL              = "1"
    $env:VICTORY_CARD_STEPS_INPLACE         = "1"
    # v2.1.0: Belobug Port #2 (hooks de descritores), AVX2 in-place scan, backoff exponencial de re-hash, under_fused e meter assincrono
    # TEX_PASS_TOTAL_BUDGET=0 (v2.4.0): evita deixar ~3.500 texturas parciais/borradas em cenas densas
    $env:VICTORY_PORT_DESCRIPTORS           = "1"
    $env:VICTORY_SYNC_IN_PLACE              = "1"
    $env:VICTORY_TEX_STATIC_BACKOFF         = "1"
    $env:VICTORY_TEX_PASS_TOTAL_BUDGET      = "0"
    $env:VICTORY_UNDER_FUSED                = "1"
    $env:VICTORY_METER_THREAD               = "1"
    # v2.2.0: pula copy-back GPU->CPU de buffers write-combining (0x400 >= 1 MiB), merge_piece em AVX2 sem clone e prioridade de processo
    $env:VICTORY_SKIP_WC_BACK               = "1"
    $env:VICTORY_MERGE_AVX2                 = "1"
    $env:VICTORY_PROCESS_PRIO               = "1"
    # v2.3.0 / v2.4.0: Port #5 (CBVs raw zero-copy), heap_spread O(N/P) em buckets (0 spikes + 0 custo extra), coalesce de barriers
    $env:VICTORY_PORT_CBV                   = "1"
    $env:VICTORY_HEAP_SPREAD                = "1"
    $env:VICTORY_JOIN_BARRIERS              = "1"
}
# --- v2.4.0 Otimizacoes de RAM/VRAM portadas do Motor 2 (BigCheese / cool_fox) para 16 GB RAM + RX 6600 8 GB ---
# Watermarks com histerese: libera pool SPARE de staging e buffers shadow LRU antigos antes do Windows paginar (ms mais estavel!)
$env:VICTORY_RESIDENCY          = "1"
$env:VICTORY_32GB_TUNE          = "1"
$env:VICTORY_SHADOW_BUDGET_MB   = "1280"
$env:VICTORY_DSTORAGE_STAGING_MB = "64"

# Com ReBAR / SAM ativo na RX 6600: em HighGraphics deixa mais folga de VRAM para texturas sem drop de mips.
$EffectiveCardWin = if ($FrameGen) { 256 } elseif ($HighGraphics) { 384 } else { $CardWindowsMB }
$env:VICTORY_CARD_WINDOWS_MB = "$EffectiveCardWin"
# BigCheese 16 GB tuning: 86% mantem janelas quentes na VRAM antes de despejar para RAM do PC
$env:VICTORY_CARD_WINDOWS_PERCENT = if ($HighGraphics) { "82" } else { "86" }
$EffectiveMaxTexDim = if ($LowMemory) { 512 } elseif ($MaxTexDim -gt 0) { $MaxTexDim } else { 0 }
$env:VICTORY_TEXTURE_MAX_DIM = "$EffectiveMaxTexDim"
$env:VICTORY_TEXTURE_MAX_DIM_KEEP_UI = "1"
$EffectiveDropMips = if ($HighGraphics) { 0 } elseif ($LiteGraphics) { 3 } else { $DropMips }
$env:VICTORY_TEXTURE_DROP_MIPS = "$EffectiveDropMips"
$env:VICTORY_TEXTURE_SHORT = "1"
$env:VICTORY_TEXTURE_SHORT_PERCENT = "97"
# 256px no Alta Qualidade, 128px no padrao, 64px no Modo Grafico Leve
$env:VICTORY_TEXTURE_SHORT_SIDE = if ($HighGraphics) { "256" } elseif ($LiteGraphics) { "64" } else { "128" }
$env:VICTORY_TEXTURE_ROOM_PERCENT = if ($HighGraphics) { "92" } else { "90" }
# Evita despejo hiper-agressivo a cada 1s (4 frames) que causava re-uploads massivos de texturas
$env:VICTORY_TEXTURE_HASH_EVERY = if ($CpuGpuBoost -and -not $Safe) { "64" } else { "32" }
$env:VICTORY_VRAM_IDLE_MS = if ($HighGraphics) { "4000" } else { "3000" }
$env:VICTORY_BAKE_SOURCES_FIRST = "1"
$env:VICTORY_BAKE_ROOM_PERCENT = "96"
# Tempo suficiente para bakes unicos de personagens (pele/rostos/roupas sem preto ou borrado — calibracao BigCheese)
$env:VICTORY_BAKE_TEXTURES_MS = "10000"
$env:VICTORY_EARLY_TEXTURES_MS = "40"
# --- Iluminacao Direcional + Reflexos + Atmosfera (portado do Motor 2 / victory-amd) ---
if ($HighGraphics) {
    $env:VICTORY_AMBIENT = "0.8"
    $env:VICTORY_AMBIENT_REFLECT = "1.5,0.35"
    $env:VICTORY_AMBIENT_AIR = "1.5"
    $env:VICTORY_AMBIENT_SETTLE = "250,3"
} elseif ($LiteGraphics) {
    $env:VICTORY_LITE_GFX = "1"
    $env:VICTORY_AMBIENT = "constant:0.35"
} else {
    $env:VICTORY_AMBIENT = "0.8"
    $env:VICTORY_AMBIENT_REFLECT = "1.5,0.35"
    $env:VICTORY_AMBIENT_SETTLE = "250,3"
}

# --- Resolucao: 720p (menor RAM/VRAM e mais FPS) ou 1080p ---
if ($Res720p) {
    $env:VICTORY_DISPLAY_MODE = "1280x720"
}

# --- Upscaler Series S (Simple = mais estavel/rapido; FSR 2.4 = necessario para FrameGen) ---
if (-not $SeriesX) {
    if ((-not $FrameGen) -and (((-not $HighGraphics) -and $LiteGraphics) -or $SimpleUpscale -or -not (Test-Path (Join-Path $FfxDir "amd_fidelityfx_loader_dx12.dll")))) {
        $env:VICTORY_FFX_SIMPLE = "1"
    } else {
        $env:VICTORY_FFX_DIR = $FfxDir
        if ($FrameGen) {
            $env:VICTORY_FFX_FG_DIR = $FfxDir
            $env:VICTORY_FRAMEGEN = "1"
        }
    }
}

$hudProc = $null
if (-not $NoHud -and (Test-Path $HudScript)) {
    $hudProc = Start-Process -FilePath "pythonw.exe" -ArgumentList "`"$HudScript`"" -PassThru -ErrorAction SilentlyContinue
}

# Prioridade Alta no agendador do Windows para o processo do jogo (herdado pelo victory.exe)
try {
    [System.Diagnostics.Process]::GetCurrentProcess().PriorityClass = [System.Diagnostics.ProcessPriorityClass]::High
} catch {}

Set-Location $RepoDir
$ModeDesc = if ($SeriesX) {
    "Series X ($ResTag)"
} elseif ($FrameGen) {
    "Series S + FSR 2.4 + FrameGen ($ResTag)"
} elseif ($SimpleUpscale) {
    "Series S + Simple ($ResTag)"
} else {
    "Series S + AMD FSR 2.4 ($ResTag)"
}
$PerfTag = if ($Safe) { "SAFE" } else { "FPS-BOOST (ClampWaits=0 + InflightFetch + PlainCopy + CardWin=${EffectiveCardWin}MB + ${WideThreads}T)" }
Write-Host "Iniciando GTA VI UNIFICADO RX 6600 [$ModeDesc | $PerfTag]" -ForegroundColor Green
Write-Host "Agua KLBF 39 | DROP_MIPS=$DropMips | $CacheStatus | Prioridade CPU: ALTA" -ForegroundColor Cyan
$ErrorActionPreference = "Continue"
try {
    & $Exe run --console $Console $GameExe --execute 2> $LogFile
} finally {
    if ($hudProc -and -not $hudProc.HasExited) {
        Stop-Process -Id $hudProc.Id -Force -ErrorAction SilentlyContinue
    }
}

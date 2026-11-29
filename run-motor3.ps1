param(
    [switch]$FrameGen,
    [switch]$SimpleUpscale,
    [switch]$Res720p,
    [int]$DropMips = 2,
    [int]$MaxTexDim = 0,
    [switch]$LowMemory,
    [string]$SkipMovies = "end",
    [int]$CardWindowsMB = 512,
    [int]$WideThreads = 4,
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
$RepoDir = if ($PSScriptRoot) { $PSScriptRoot } else { Join-Path $DownloadsDir "victory-motor3" }
$GameExe = if ($GameExe -and (Test-Path $GameExe)) { $GameExe } elseif ($env:VICTORY_GAME_EXE -and (Test-Path $env:VICTORY_GAME_EXE)) { $env:VICTORY_GAME_EXE } else { Join-Path $DownloadsDir "GTA6.Xbox.v1.0.2.1-CYBERLEEK\game_scarlett_master.exe" }
$Exe = if ($ExePath -and (Test-Path $ExePath)) { $ExePath } else { Join-Path $RepoDir "target\release\victory.exe" }
$FfxDir = Join-Path $DataDir "ffx-sdk-2.4"
$CacheDir = Join-Path $DataDir "cache-klbf-lab39"
$SkipFile = Join-Path $RepoDir "docs\klbf\skip-amd.txt"
$Console = if ($SeriesX) { "series-x" } else { "series-s" }
$ResTag = if ($Res720p) { "720p" } else { "1080p" }
$HqTag = if ($HighGraphics) { "-hq" } else { "" }
$Tag = if ($SeriesX) { "motor3-sx$HqTag-$ResTag" } elseif ($FrameGen) { "motor3-ss$HqTag-fg-$ResTag" } elseif ($SimpleUpscale) { "motor3-ss-$ResTag" } else { "motor3-ss$HqTag-fsr-$ResTag" }
$LogFile = Join-Path $DataDir "run-$Tag.log"
$HudScript = Join-Path $RepoDir "victory-hud.py"

if (-not (Test-Path $Exe)) {
    Write-Host "Build release do Motor 3 nao encontrado em $Exe" -ForegroundColor Red
    exit 1
}

# Limpa variaveis experimentais/perigosas ou que possam causar conflito
foreach ($v in 'VICTORY_MOTOR3','VICTORY_MOTOR3_SLABS_MB','VICTORY_HELPER_PRIORITY','VICTORY_UPSCALER','VICTORY_ALLOC_RETRY','VICTORY_SCRATCH_SPARE_MB','VICTORY_SNAPSHOT_POOL_MB','VICTORY_EXACT_TRIM','VICTORY_WINDOW_IDLE_MS','VICTORY_LIBRARY_IDLE_MS','VICTORY_TILE_IDLE_RELEASE','VICTORY_DSTORAGE_RAM_ACCOUNTING','VICTORY_PLACEMENT_SPARE','VICTORY_TABLED_REREAD','VICTORY_REFLECT_SCREEN','VICTORY_REFLECT_SCREEN_CAP','VICTORY_BIND_FILTER','VICTORY_BVH_BUILDER','VICTORY_BVH_QUARANTINE','VICTORY_RT','VICTORY_LEVELS_ON_DEMAND','VICTORY_POOL_COMMIT','VICTORY_POOL_COMMIT_MB','VICTORY_UMA_POOL','VICTORY_TILED_POOL','VICTORY_TILED_POOL_MB','VICTORY_KEYMAP','VICTORY_LITE_GFX','VICTORY_TEXTURE_CATCHUP','VICTORY_ROOT_WINDOW_MB','VICTORY_TEXTURE_STAGE_MS','VICTORY_TEXTURE_ADAPTIVE','VICTORY_TEXTURE_ADAPTIVE_STEADY_MS','VICTORY_TEXTURE_ADAPTIVE_LOAD_MS','VICTORY_TEXTURE_ADAPTIVE_THRESHOLD','VICTORY_HEAP_RECORD_FAST','VICTORY_HOST_WAVE','VICTORY_INPLACE','VICTORY_INPLACE_MB','VICTORY_DIRECT_DMA','VICTORY_WINDOW_KB','VICTORY_FFX_DIR','VICTORY_FFX_FG_DIR','VICTORY_FFX_SIMPLE','VICTORY_FRAMEGEN','VICTORY_DISPLAY_MODE','VICTORY_FPS_OVERLAY','VICTORY_CLAMP_WAITS','VICTORY_CARD_FETCH_INFLIGHT','VICTORY_CARD_FETCH_INFLIGHT_MB','VICTORY_CARD_WINDOWS_MB','VICTORY_CARD_WINDOWS_PERCENT','VICTORY_WIDE_THREADS','VICTORY_LATE_WAIT_LISTS','VICTORY_COPY_PLAIN','VICTORY_WRITE_PLAIN','VICTORY_STAGING_POOL','VICTORY_TEXTURE_HEAPS','VICTORY_PLACEMENT_HEAPS','VICTORY_WATCH_4K','VICTORY_RANGED','VICTORY_QUIET_BACK','VICTORY_MEMORY_DECLARE','VICTORY_REFRESH_STAMP','VICTORY_ASK_ONCE_VIEWS','VICTORY_CARD_FLAGGED','VICTORY_ASYNC_SUBMIT','VICTORY_ASYNC_PRESENT','VICTORY_THIN','VICTORY_THIN_THREADS','VICTORY_FAST_CORES','VICTORY_DROP_DXIL','VICTORY_LIST_POOL_MOST','VICTORY_LIST_POOL_MB','VICTORY_LIST_POOL_MAX_OPS','VICTORY_HEAP_PASS_ASYNC','VICTORY_GPU_DETILE','VICTORY_GPU_DETILE_VERIFY','VICTORY_GPU_DETILE_OUT_MB','VICTORY_GPU_DETILE_RAW_MB','VICTORY_GPU_DETILE_TRIM','VICTORY_ALLOCATOR_TRIM','VICTORY_ALLOCATOR_TRIM_S','VICTORY_PRELUDE_POOL','VICTORY_BUDGET_PACK','VICTORY_COMPARE_PIECES','VICTORY_PIPELINE_WAIT_CAP_MS','VICTORY_DYNAMIC_SLOTS','VICTORY_MERGE_DWORDS','VICTORY_HEAP_PASS_FULL','VICTORY_INDIRECT_RAW','VICTORY_TEXTURE_HASH_EVERY','VICTORY_VRAM_IDLE_MS','VICTORY_VRAM_IDLE_BY_ROOM','VICTORY_CARD_ROOM_FOR_TARGETS_MB','VICTORY_DSTORAGE_OWN_HANDLES','VICTORY_D3D12_BACKGROUND','VICTORY_WINDOW_TAILS','VICTORY_EARLY_TEXTURES_MS','VICTORY_BAKE_TEXTURES_MS','VICTORY_CARD_BUFFERS_MIN_KB','VICTORY_TEXTURE_STAGE_MB','VICTORY_PACE','VICTORY_SYNC_NULL_SKIP','VICTORY_COPY_CHANGED','VICTORY_TEXTURE_BATCH','VICTORY_GROUPED_MESH_CLAMP','VICTORY_PIPELINE_GATE_S','VICTORY_PIPELINE_WORKERS','VICTORY_MOUSE_CAMERA','VICTORY_MOUSE_SENS','VICTORY_MOUSE_INVERT_Y','VICTORY_MOUSE_BUTTONS','VICTORY_WIDE_HEAP','VICTORY_WIDE_SYNC','VICTORY_HEAP_SCAN_EVERY','VICTORY_REBAR','VICTORY_ASK_QUIET','VICTORY_UNDER_WRITES_RUNS','VICTORY_PAGE_WRITES','VICTORY_BIND_CACHE','VICTORY_DECLARE_ONCE','VICTORY_GPU_CBV','VICTORY_LAZY_BACK','VICTORY_TEXTURE_MAX_DIM','VICTORY_TEXTURE_MAX_DIM_KEEP_UI','VICTORY_TEXTURE_LRU','VICTORY_TEXTURE_KEEP_PERCENT','VICTORY_SKIP_MOVIES','VICTORY_SECTION_VIEWS','VICTORY_PIPELINES_FIRST','VICTORY_DISCORD','VICTORY_DISCORD_APP_ID','VICTORY_DISCORD_HIDE_TITLE','FLAMINGO_DISCORD','FLAMINGO_DISCORD_APP_ID','FLAMINGO_DISCORD_HIDE_TITLE','VICTORY_BATCH_RANGE_FLUSH','VICTORY_WATCH_READ_FAST','VICTORY_GUARD_ABSENT_FAST','VICTORY_TILED_LOCK_BATCH','VICTORY_COPY_ON_GPU','VICTORY_CARD_SYNC_INLINE','VICTORY_CARD_AWAKE','VICTORY_SYNC_SKIP_TABLED_PAGES','VICTORY_WATCH_UNLOCKED_ASK','VICTORY_COPY_ON_GPU_INFLIGHT','VICTORY_COPY_ON_GPU_SUBMIT','VICTORY_COPY_ON_GPU_SUBMIT_MAX_KB','VICTORY_PORT_JOURNAL','VICTORY_TABLE_MEMO','VICTORY_PORT_CONSTANTS','VICTORY_REFRESH_COALESCE','VICTORY_ROOT_REACH_MS','VICTORY_BAKE_SOURCES_FIRST','VICTORY_BAKE_ROOM_PERCENT','VICTORY_TEXTURE_ROOM_PERCENT','VICTORY_TEXTURE_SHORT','VICTORY_TEXTURE_SHORT_PERCENT','VICTORY_TEXTURE_SHORT_SIDE','VICTORY_HEAP_BUFFER_SLIM','VICTORY_DESC_SYNC_FUSED','VICTORY_QUEUE_MARKS','VICTORY_HEAP_SHADOW_CACHE','VICTORY_DESC_MIRROR_COPIED','VICTORY_INPLACE_FAST_READY','VICTORY_TABLE_SHADOW_CACHE','VICTORY_SAMPLERS_MADE','VICTORY_PLANE_NOW','VICTORY_CLAMP_BATCH_WAITS','VICTORY_WATCH_COALESCE_VIEWS','VICTORY_ASK_QUIET_COALESCE','VICTORY_SYNC_HEAPS_SMART','VICTORY_DESC_SYNC_BUFFER_FAST','VICTORY_READBACK_POOL','VICTORY_CARD_STEPS_INPLACE','VICTORY_PORT_DESCRIPTORS','VICTORY_SYNC_IN_PLACE','VICTORY_TEX_STATIC_BACKOFF','VICTORY_TEX_PASS_TOTAL_BUDGET','VICTORY_UNDER_FUSED','VICTORY_METER_THREAD','VICTORY_SKIP_WC_BACK','VICTORY_SKIP_WC_MIN_KB','VICTORY_MERGE_AVX2','VICTORY_PROCESS_PRIO','VICTORY_PORT_CBV','VICTORY_HEAP_SPREAD','VICTORY_JOIN_BARRIERS','VICTORY_LIBRARY_MAP','VICTORY_RESIDENCY','VICTORY_32GB_TUNE','VICTORY_SHADOW_BUDGET_MB','VICTORY_DSTORAGE_STAGING_MB','VICTORY_AMBIENT','VICTORY_AMBIENT_REFLECT','VICTORY_AMBIENT_AIR','VICTORY_AMBIENT_SETTLE','VICTORY_AMBIENT_SHADE') {
    Remove-Item "Env:$v" -ErrorAction SilentlyContinue
}

$env:VICTORY_CONFIG = Join-Path $RepoDir "victory.toml"
$env:VICTORY_LOG = "info"

# --- Motor 3 (v1.0) Zero-Copy MemoryFabric ---
# Diretorio Radix 2-niveis 64 KiB O(1) lock-free + Slabs nativos D3D12 COHERENT_L0 de 64 MiB
# Zero Shadow::refresh e zero heap_buffer_pass para buffers zero-copy
$env:VICTORY_MOTOR3 = if ($Safe) { "0" } else { "1" }
$env:VICTORY_MOTOR3_SLABS_MB = "512"

# --- Fixes AMD RDNA 2 + Cache de 27.131 PSOs compartilhado ---
$env:VICTORY_SHADER_OPT = "0"
$env:VICTORY_LIBRARY_MAP = "0"
if (Test-Path $SkipFile) {
    $env:VICTORY_SKIP_PIPELINES = (Get-Content $SkipFile -Raw).Trim()
} else {
    $env:VICTORY_SKIP_PIPELINES = "39f0e9aeb156a61c"
}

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
    $env:VICTORY_TEXTURE_BATCH = "1"
    $env:VICTORY_GROUPED_MESH_CLAMP = "1"
    $env:VICTORY_CLAMP_WAITS = "0"
    $env:VICTORY_CARD_FETCH_INFLIGHT = "1"
    $env:VICTORY_CARD_FETCH_INFLIGHT_MB = "96"
    $env:VICTORY_COPY_PLAIN = "1"
    $env:VICTORY_WRITE_PLAIN = "1"
    $env:VICTORY_STAGING_POOL = "1"
    $env:VICTORY_WIDE_HEAP = "1"
    $env:VICTORY_WIDE_SYNC = "1"
    $env:VICTORY_HEAP_SCAN_EVERY = "48"
    $env:VICTORY_ASK_QUIET = "8"
    $env:VICTORY_UNDER_WRITES_RUNS = "65536"
    $env:VICTORY_BIND_CACHE = "1"
    $env:VICTORY_BIND_FILTER = "0"
    $env:VICTORY_DECLARE_ONCE = "1"
    $env:VICTORY_GPU_CBV = "1"
    # Rodrion-VI v2.4.0: POOL_COMMIT=0 restaura Port 1 (185 MB in-place) + Port 5 (100% in-place CBVs)
    # e elimina 100% do crash 0x887A0006 na cutscene em 8 GB VRAM.
    # HELPER_PRIORITY=0 + PROCESS_PRIO=0 + WideThreads=4: zero CPU starvation em Ryzen 6-core!
    $env:VICTORY_POOL_COMMIT = "0"
    $env:VICTORY_HELPER_PRIORITY = "0"
    $env:VICTORY_UMA_POOL = "0"
    if ($NoUnifiedMemory) {
        $env:VICTORY_TILED_POOL = "0"
        $env:VICTORY_INPLACE = "0"
        $env:VICTORY_DIRECT_DMA = "0"
    } else {
        $env:VICTORY_TILED_POOL = "1"
        $env:VICTORY_TILED_POOL_MB = "2048"
        $env:VICTORY_INPLACE = "2"
        $env:VICTORY_INPLACE_MB = "2560"
        $env:VICTORY_DIRECT_DMA = "1"
    }
    $env:VICTORY_REBAR = "1"
    $env:VICTORY_PAGE_WRITES = "1"
    $env:VICTORY_TEXTURE_HEAPS = "0"
    $env:VICTORY_PLACEMENT_HEAPS = "1"
    $env:VICTORY_RANGED = "1"
    $env:VICTORY_REFRESH_STAMP = "1"
    $env:VICTORY_CARD_FLAGGED = "1"
    $env:VICTORY_DROP_DXIL = "1"
    $env:VICTORY_LIST_POOL_MOST = "256"
    $env:VICTORY_LIST_POOL_MB = "256"
    $env:VICTORY_LIST_POOL_MAX_OPS = "8192"
    # Motor 3 + GPU Detile calibrado para 8 GB VRAM (128 MB elimina os 169 warnings de detile ring!)
    $env:VICTORY_HEAP_PASS_ASYNC = "1"
    $env:VICTORY_GPU_DETILE = "1"
    $env:VICTORY_GPU_DETILE_VERIFY = "0"
    $env:VICTORY_GPU_DETILE_OUT_MB = "128"
    $env:VICTORY_GPU_DETILE_RAW_MB = "128"
    $env:VICTORY_GPU_DETILE_TRIM = "1"
    $env:VICTORY_ALLOCATOR_TRIM = "1"
    $env:VICTORY_ALLOCATOR_TRIM_S = "15"
    $env:VICTORY_PRELUDE_POOL = "1"
    $env:VICTORY_BUDGET_PACK = "1"
    $env:VICTORY_COMPARE_PIECES = "1"
    $env:VICTORY_PIPELINE_WAIT_CAP_MS = "5000"
    $env:VICTORY_WATCH_4K = "0"
    $env:VICTORY_ASK_ONCE_VIEWS = "0"
    $env:VICTORY_COPY_CHANGED = "0"
    $env:VICTORY_QUIET_BACK = "0"
    $env:VICTORY_INDIRECT_RAW = "0"
    # Rodrion-VI v2.7.0: THIN/ASYNC_SUBMIT/ASYNC_PRESENT DESATIVADOS!
    # Em v2.6.0 esses flags causaram 16 memory-waits perdidos, empilhamento de 1.157 listas
    # e 53.045 slots de textura na fila (tudo piscando + texturas quebradas + 5.8 FPS).
    $env:VICTORY_ASYNC_SUBMIT = "0"
    $env:VICTORY_ASYNC_PRESENT = "0"
    $env:VICTORY_THIN = "0"
    $env:VICTORY_DYNAMIC_SLOTS = "524288"
    $env:VICTORY_MERGE_DWORDS = "1"
    $env:VICTORY_SECTION_VIEWS = "0"
    $env:VICTORY_PIPELINES_FIRST = "0"
    # v2.7.1: LRU real de VRAM. Quando a placa passa do limite, as texturas ociosas mais
    # antigas saem primeiro (as usadas no frame atual, como cabelo/rosto, nunca saem).
    # Corrige os 17.000+ "card has no room for new ones" (texturas de perto/cabelo faltando).
    $env:VICTORY_TEXTURE_LRU = "1"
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

$env:VICTORY_PIPELINE_WORKERS = "2"
$PrecompiledMarker = if ($CpuGpuBoost -and -not $Safe) { Join-Path $CacheDir "precompiled-v23-cbv.ok" } else { Join-Path $CacheDir "precompiled.ok" }
if (Test-Path $PrecompiledMarker) {
    $env:VICTORY_PIPELINE_WAIT_MS = "500"
    $env:VICTORY_PIPELINE_GATE_S = "8"
    $env:VICTORY_D3D12_BACKGROUND = "0"
    $CacheStatus = "Cache Pre-Compilado (27k PSOs | Gate 8s | 2 workers)"
} else {
    $env:VICTORY_PIPELINE_WAIT_MS = "500"
    $env:VICTORY_PIPELINE_GATE_S = "45"
    $CacheStatus = "Cache Quente/Frio (500ms)"
}

# --- Gestao de VRAM 8 GB (RX 6600) ---
# v2.7.2: margem extra (~700-900 MB) para render targets/UAVs em sessoes >30 min
# (previne 0x887A0006 em "no unordered-access buffer" mantendo 0 recusas de textura via LRU).
$env:VICTORY_CARD_ROOM_FOR_BUFFERS = "1"
$env:VICTORY_CARD_ROOM_FOR_TARGETS_MB = if ($SeriesX) { "3072" } else { "2048" }
$env:VICTORY_CARD_BUFFERS_MIN_KB = "256"
$env:VICTORY_CARD_BUFFERS_MB = if ($CpuGpuBoost -and -not $Safe) { "896" } else { "768" }
$env:VICTORY_TEXTURE_STAGE_MB = "512"
$env:VICTORY_TEXTURE_STAGE_MS = "24"
$env:VICTORY_TEXTURE_CATCHUP = "0"
$env:VICTORY_ROOT_WINDOW_MB = "12"
$env:VICTORY_PLACEMENT_SPARE = "1"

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

if ($CpuGpuBoost -and -not $Safe) {
    $env:VICTORY_BATCH_RANGE_FLUSH = "1"
    $env:VICTORY_WATCH_READ_FAST   = "1"
    $env:VICTORY_GUARD_ABSENT_FAST = "1"
    $env:VICTORY_TILED_LOCK_BATCH  = "1"
    $env:VICTORY_COPY_ON_GPU       = "1"
    $env:VICTORY_CARD_SYNC_INLINE  = "1"
    $env:VICTORY_CARD_AWAKE        = "0"
    $env:VICTORY_HEAP_RECORD_FAST  = "1"
    $env:VICTORY_TEXTURE_ADAPTIVE  = "1"
    $env:VICTORY_PORT_JOURNAL            = "1"
    $env:VICTORY_WATCH_UNLOCKED_ASK      = "1"
    $env:VICTORY_SYNC_SKIP_TABLED_PAGES  = "1"
    $env:VICTORY_TABLE_MEMO              = "1"
    $env:VICTORY_PORT_CONSTANTS          = "1"
    $env:VICTORY_REFRESH_COALESCE        = "1"
    $env:VICTORY_ROOT_REACH_MS           = "1000"
    if ($HighGraphics) {
        $env:VICTORY_TEXTURE_ADAPTIVE_STEADY_MS = "14"
        $env:VICTORY_TEXTURE_ADAPTIVE_LOAD_MS   = "24"
        $env:VICTORY_TEXTURE_ADAPTIVE_THRESHOLD = "400"
    } else {
        $env:VICTORY_TEXTURE_ADAPTIVE_STEADY_MS = "10"
        $env:VICTORY_TEXTURE_ADAPTIVE_LOAD_MS   = "20"
        $env:VICTORY_TEXTURE_ADAPTIVE_THRESHOLD = "600"
    }
    $env:VICTORY_COPY_ON_GPU_SUBMIT         = "0"
    $env:VICTORY_COPY_ON_GPU_SUBMIT_MAX_KB  = "256"
    $env:VICTORY_HEAP_BUFFER_SLIM           = "1"
    $env:VICTORY_DESC_SYNC_FUSED            = "1"
    $env:VICTORY_QUEUE_MARKS                = "1"
    $env:VICTORY_HEAP_SHADOW_CACHE          = "1"
    $env:VICTORY_DESC_MIRROR_COPIED         = "1"
    $env:VICTORY_INPLACE_FAST_READY         = "1"
    $env:VICTORY_TABLE_SHADOW_CACHE         = "1"
    $env:VICTORY_SAMPLERS_MADE              = "1"
    $env:VICTORY_PLANE_NOW                  = "1"
    $env:VICTORY_CLAMP_BATCH_WAITS          = "0"
    $env:VICTORY_WATCH_COALESCE_VIEWS       = "1"
    $env:VICTORY_ASK_QUIET_COALESCE         = "1"
    $env:VICTORY_SYNC_HEAPS_SMART           = "1"
    $env:VICTORY_DESC_SYNC_BUFFER_FAST      = "1"
    $env:VICTORY_READBACK_POOL              = "1"
    $env:VICTORY_CARD_STEPS_INPLACE         = "1"
    $env:VICTORY_PORT_DESCRIPTORS           = "1"
    $env:VICTORY_SYNC_IN_PLACE              = "1"
    # v2.7.1: desligado. Pulava a re-verificacao periodica de texturas "estaticas" e deixava
    # passar mudancas que nenhum guard viu (texturas/iluminacao desatualizadas). Custo: ~18 hashes/frame.
    $env:VICTORY_TEX_STATIC_BACKOFF         = "0"
    $env:VICTORY_TEX_PASS_TOTAL_BUDGET      = "0"
    $env:VICTORY_UNDER_FUSED                = "1"
    $env:VICTORY_METER_THREAD               = "1"
    # Rodrion-VI v2.7.0: SKIP_WC_BACK=0 corrige DEFINITIVAMENTE o cabelo do Jason,
    # agua e iluminacao (inclusive apos pausar/despausar): SKIP_WC_BACK=1 pulava
    # 15.5 MB/frame de copy-back sem excluir do Shadow::refresh, sobrescrevendo
    # buffers de cabelo/iluminacao na GPU com zeros da RAM.
    $env:VICTORY_SKIP_WC_BACK               = "0"
    $env:VICTORY_MERGE_AVX2                 = "1"
    $env:VICTORY_PROCESS_PRIO               = "0"
    $env:VICTORY_PORT_CBV                   = "1"
    $env:VICTORY_HEAP_SPREAD                = "1"
    $env:VICTORY_JOIN_BARRIERS              = "1"
}

$env:VICTORY_RESIDENCY               = "1"
$env:VICTORY_32GB_TUNE               = "1"
$env:VICTORY_SHADOW_BUDGET_MB        = "768"
$env:VICTORY_DSTORAGE_STAGING_MB     = "64"
# Rodrion-VI v2.7.2: Stack completa Memory Light (16 GB RAM + anti-flicker + OOM retry)
$env:VICTORY_ALLOC_RETRY             = "1"
$env:VICTORY_SCRATCH_SPARE_MB        = "64"
$env:VICTORY_SNAPSHOT_POOL_MB        = "128"
$env:VICTORY_EXACT_TRIM              = "1"
$env:VICTORY_WINDOW_IDLE_MS          = "4000"
$env:VICTORY_LIBRARY_IDLE_MS         = "6000"
$env:VICTORY_TILE_IDLE_RELEASE       = "1"
$env:VICTORY_DSTORAGE_RAM_ACCOUNTING = "1"
$env:VICTORY_TABLED_REREAD           = "1"

$EffectiveCardWin = if ($FrameGen) { 256 } elseif ($HighGraphics) { 384 } else { $CardWindowsMB }
$env:VICTORY_CARD_WINDOWS_MB = "$EffectiveCardWin"
$env:VICTORY_CARD_WINDOWS_PERCENT = if ($HighGraphics) { "80" } else { "84" }
$EffectiveMaxTexDim = if ($LowMemory) { 512 } elseif ($MaxTexDim -gt 0) { $MaxTexDim } else { 0 }
$env:VICTORY_TEXTURE_MAX_DIM = "$EffectiveMaxTexDim"
$env:VICTORY_TEXTURE_MAX_DIM_KEEP_UI = "1"
$EffectiveDropMips = if ($HighGraphics) { 0 } elseif ($LiteGraphics) { 3 } else { $DropMips }
$env:VICTORY_TEXTURE_DROP_MIPS = "$EffectiveDropMips"
$env:VICTORY_TEXTURE_SHORT = "1"
$env:VICTORY_TEXTURE_SHORT_PERCENT = "97"
$env:VICTORY_TEXTURE_SHORT_SIDE = if ($HighGraphics) { "512" } elseif ($LiteGraphics) { "256" } else { "512" }
$env:VICTORY_TEXTURE_ROOM_PERCENT = if ($HighGraphics) { "88" } else { "86" }
$env:VICTORY_TEXTURE_KEEP_PERCENT = "80"
$env:VICTORY_TEXTURE_HASH_EVERY = "32"
# v2.7.1: CAUSA RAIZ do "no room for new ones". VRAM_IDLE_MS e um PISO: com 30000 nenhuma
# textura ociosa podia sair da VRAM antes de 30 s, mesmo com a placa lotada, e as texturas
# novas (de perto, cabelo) eram recusadas. Sem a variavel o runtime escala sozinho:
# 5 s normal, 2,5 s acima de 75% e 1 s acima de 85% do orcamento da RX 6600.
Remove-Item Env:VICTORY_VRAM_IDLE_MS -ErrorAction SilentlyContinue
$env:VICTORY_BAKE_SOURCES_FIRST = "1"
$env:VICTORY_BAKE_ROOM_PERCENT = "91"
$env:VICTORY_BAKE_TEXTURES_MS = "10000"
$env:VICTORY_EARLY_TEXTURES_MS = "40"

if ($HighGraphics) {
    $env:VICTORY_AMBIENT = "0.8"
    $env:VICTORY_AMBIENT_REFLECT = "1.5,0.35"
    $env:VICTORY_REFLECT_SCREEN = "1"
    $env:VICTORY_REFLECT_SCREEN_CAP = "0.5"
    $env:VICTORY_AMBIENT_AIR = "1.5"
    $env:VICTORY_AMBIENT_SETTLE = "250,3"
} elseif ($LiteGraphics) {
    $env:VICTORY_LITE_GFX = "1"
    $env:VICTORY_AMBIENT = "constant:0.35"
    $env:VICTORY_REFLECT_SCREEN = "0"
} else {
    $env:VICTORY_AMBIENT = "0.8"
    $env:VICTORY_AMBIENT_REFLECT = "1.5,0.35"
    $env:VICTORY_REFLECT_SCREEN = "1"
    $env:VICTORY_REFLECT_SCREEN_CAP = "0.5"
    $env:VICTORY_AMBIENT_SETTLE = "250,3"
}

if ($Res720p) {
    $env:VICTORY_DISPLAY_MODE = "1280x720"
}

if (-not $SeriesX) {
    if ($FrameGen) {
        $env:VICTORY_UPSCALER = "7"
        $env:VICTORY_FFX_DIR = $FfxDir
        $env:VICTORY_FFX_FG_DIR = $FfxDir
        $env:VICTORY_FRAMEGEN = "1"
    } elseif (((-not $HighGraphics) -and $LiteGraphics) -or $SimpleUpscale) {
        $env:VICTORY_FFX_SIMPLE = "1"
    } else {
        # Rodrion-VI v2.7.0 (VIctory-6700XT / VIctory-Sh1t-GPU-NVIDIA):
        # Renderer 6 (VICTORY_UPSCALER=6) ativa o upscaler temporal nativo do proprio GTA VI
        # (CS_TAA2_Resolve, ~5 ms) no lugar dos 11 passes do FidelityFX FSR (~105 ms), sem
        # ghosting/flicker do FFX e sem carregar DLLs externas de FSR.
        $env:VICTORY_UPSCALER = "6"
        # v2.7.1 (FIX TELA BRANCA): o FSR de PC fica sempre disponivel como rede de seguranca.
        # Se o patch do Renderer 6 nao for aplicado (exe antigo / build diferente), o jogo
        # escolhe o FSR e cai no nosso FSR de PC em vez da DLL de FSR do console (tela branca).
        # Com o patch aplicado o jogo nunca chama o FSR e a DLL nem e carregada (lazy).
        if (Test-Path (Join-Path $FfxDir "amd_fidelityfx_loader_dx12.dll")) {
            $env:VICTORY_FFX_DIR = $FfxDir
        } else {
            $env:VICTORY_FFX_SIMPLE = "1"
        }
    }
}

$hudProc = $null
if (-not $NoHud -and (Test-Path $HudScript)) {
    $hudProc = Start-Process -FilePath "pythonw.exe" -ArgumentList "`"$HudScript`"" -PassThru -ErrorAction SilentlyContinue
}

# Prioridade Normal no processo e helpers (sem estrangular GTA VI / DirectStorage / AMD DX12 em 6-core).
try {
    [System.Diagnostics.Process]::GetCurrentProcess().PriorityClass = [System.Diagnostics.ProcessPriorityClass]::Normal
} catch {}

Set-Location $RepoDir
$ModeDesc = if ($SeriesX) {
    "Series X ($ResTag)"
} elseif ($FrameGen) {
    "Series S + FSR 2.4 + FrameGen ($ResTag)"
} elseif ($SimpleUpscale) {
    "Series S + Simple ($ResTag)"
} else {
    "Series S + Renderer 6 TAA ($ResTag)"
}
Write-Host "Iniciando GTA VI RODRION-VI v2.7.2 ZERO-COPY [$ModeDesc | MemoryStack+Retry | VRAM-LRU | WhiteScreenFix | TexBackGuard]" -ForegroundColor Cyan
Write-Host "Cache: $CacheStatus | Log: $LogFile" -ForegroundColor Green
$ErrorActionPreference = "Continue"
try {
    & $Exe run --console $Console $GameExe --execute 2> $LogFile
} finally {
    if ($hudProc -and -not $hudProc.HasExited) {
        Stop-Process -Id $hudProc.Id -Force -ErrorAction SilentlyContinue
    }
}

//! Write-combining & GPU-read-only title memory left on the card
//! (`VICTORY_SKIP_WC_BACK=1`, default off).
//!
//! - Memory the title reserves write-combined (console protection bit `0x400`) is memory its CPU
//!   writes and does not read back: what shaders write into card buffers of `>= VICTORY_SKIP_WC_MIN_KB`
//!   (`1024` KiB by default) stays on the card instead of being fetched and merged back to CPU RAM
//!   every frame.
//! - (Rodrion-VI v2.4.0, GDKX Section 4): Memory reserved with `PAGE_GRAPHICS_READONLY` (`0x1000`)
//!   is hardware-guaranteed to never be written by the GPU on Xbox Series, so GPU->CPU readback
//!   snapshots, card hash/compare passes, and copy-backs can always be skipped safely regardless of
//!   buffer size.

use std::collections::BTreeMap;
use std::sync::RwLock;
use std::sync::atomic::{AtomicU64, Ordering};

/// Console protection bit for write-combining (`PAGE_WRITECOMBINE`).
const PAGE_WRITECOMBINE_BIT: u32 = 0x0400;
/// Console protection bit for GPU read-only (`PAGE_GRAPHICS_READONLY`, GDKX Section 4).
const PAGE_GRAPHICS_READONLY_BIT: u32 = 0x1000;

static WC: RwLock<BTreeMap<usize, usize>> = RwLock::new(BTreeMap::new());
static GPU_RO: RwLock<BTreeMap<usize, usize>> = RwLock::new(BTreeMap::new());
static SKIPPED: [AtomicU64; 2] = [const { AtomicU64::new(0) }; 2];
static SKIPPED_FRAME: [AtomicU64; 2] = [const { AtomicU64::new(0) }; 2];
static RO_SKIPPED_FRAME: [AtomicU64; 2] = [const { AtomicU64::new(0) }; 2];

/// `VICTORY_SKIP_WC_BACK=1` (default off): keep shader writes to write-combining (`0x400`)
/// buffers `>= VICTORY_SKIP_WC_MIN_KB` on the GPU instead of fetching/merging back to CPU RAM.
pub(crate) fn skip_wc_back() -> bool {
    static ON: std::sync::OnceLock<bool> = std::sync::OnceLock::new();
    *ON.get_or_init(|| {
        let on = std::env::var_os("VICTORY_SKIP_WC_BACK").is_some_and(|v| v == "1");
        if on {
            tracing::info!(
                "write-combining title memory >= {} KiB (+ PAGE_GRAPHICS_READONLY) stays on the card (VICTORY_SKIP_WC_BACK=1)",
                min_bytes() >> 10
            );
        }
        on
    })
}

fn min_bytes() -> u64 {
    static MIN: std::sync::OnceLock<u64> = std::sync::OnceLock::new();
    *MIN.get_or_init(|| {
        std::env::var("VICTORY_SKIP_WC_MIN_KB")
            .ok()
            .and_then(|v| v.trim().parse::<u64>().ok())
            .unwrap_or(1024)
            .saturating_mul(1024)
    })
}

/// Records `[at, at + len)` when reserved with console write-combining (`0x400`)
/// or GPU-read-only (`0x1000`, GDKX Section 4) protection bits.
pub fn title_memory_reserved(at: usize, len: usize, protect: u32) {
    if at == 0 || len == 0 || !skip_wc_back() {
        return;
    }
    if protect & PAGE_WRITECOMBINE_BIT != 0 {
        WC.write().unwrap_or_else(|e| e.into_inner()).insert(at, len);
    }
    if protect & PAGE_GRAPHICS_READONLY_BIT != 0 {
        GPU_RO.write().unwrap_or_else(|e| e.into_inner()).insert(at, len);
    }
}

/// Removes any tracked write-combining or GPU-read-only reservation starting at `at`.
pub fn title_memory_freed(at: usize) {
    if at == 0 || !skip_wc_back() {
        return;
    }
    WC.write().unwrap_or_else(|e| e.into_inner()).remove(&at);
    GPU_RO.write().unwrap_or_else(|e| e.into_inner()).remove(&at);
}

fn in_wc(map: &BTreeMap<usize, usize>, (from, to): (usize, usize)) -> bool {
    map.range(..=from)
        .next_back()
        .is_some_and(|(&base, &len)| base.checked_add(len).is_some_and(|end| to <= end))
}

fn is_gpu_ro_range(declared: (usize, usize)) -> bool {
    if declared.0 >= declared.1 {
        return false;
    }
    in_wc(&GPU_RO.read().unwrap_or_else(|e| e.into_inner()), declared)
}

/// Lock-free-reader check used by `card_before` (Rodrion-VI) to avoid recording
/// useless GPU hash/compare compute passes and global UAV barriers on
/// `PAGE_GRAPHICS_READONLY` (`0x1000`) or write-combining (`0x400`) VRAM buffers.
pub(crate) fn is_wc_range(buffer_len: u64, declared: (usize, usize)) -> bool {
    if !skip_wc_back() || declared.0 >= declared.1 {
        return false;
    }
    if is_gpu_ro_range(declared) {
        return true;
    }
    if buffer_len < min_bytes() {
        return false;
    }
    in_wc(&WC.read().unwrap_or_else(|e| e.into_inner()), declared)
}

/// True when `declared` lies inside a `PAGE_GRAPHICS_READONLY` reservation (any size)
/// or inside a write-combining reservation with `buffer_len >= min_bytes()`.
pub(crate) fn skip_back(buffer_len: u64, declared: (usize, usize), bytes: u64) -> bool {
    if !skip_wc_back() || declared.0 >= declared.1 {
        return false;
    }
    if is_gpu_ro_range(declared) {
        RO_SKIPPED_FRAME[0].fetch_add(1, Ordering::Relaxed);
        RO_SKIPPED_FRAME[1].fetch_add(bytes, Ordering::Relaxed);
        return true;
    }
    if buffer_len < min_bytes() {
        return false;
    }
    let wc = in_wc(&WC.read().unwrap_or_else(|e| e.into_inner()), declared);
    if wc {
        let n = SKIPPED[0].fetch_add(1, Ordering::Relaxed) + 1;
        let b = SKIPPED[1].fetch_add(bytes, Ordering::Relaxed) + bytes;
        SKIPPED_FRAME[0].fetch_add(1, Ordering::Relaxed);
        SKIPPED_FRAME[1].fetch_add(bytes, Ordering::Relaxed);
        if n.is_power_of_two() && n >= 64 {
            tracing::info!(
                "VICTORY_SKIP_WC_BACK: {n} pieces ({} MB) of write-combining memory left on the card so far",
                b >> 20
            );
        }
    }
    wc
}

pub(crate) fn line(frames: f64) {
    if !skip_wc_back() {
        return;
    }
    let pieces = SKIPPED_FRAME[0].swap(0, Ordering::Relaxed) as f64 / frames;
    let bytes = SKIPPED_FRAME[1].swap(0, Ordering::Relaxed) as f64 / frames;
    let ro_pieces = RO_SKIPPED_FRAME[0].swap(0, Ordering::Relaxed) as f64 / frames;
    let ro_bytes = RO_SKIPPED_FRAME[1].swap(0, Ordering::Relaxed) as f64 / frames;
    if pieces > 0.0 || ro_pieces > 0.0 {
        tracing::info!(
            "write-combining/GPU-RO copy-back skipped (VICTORY_SKIP_WC_BACK=1) per frame: WC {pieces:.1} pieces ({:.2} MB), GPU-RO {ro_pieces:.1} pieces ({:.2} MB)",
            bytes / (1024.0 * 1024.0),
            ro_bytes / (1024.0 * 1024.0),
        );
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn wcskip_defaults_off_and_tracks_wc_reservations() {
        if std::env::var_os("VICTORY_SKIP_WC_BACK").is_none() {
            assert!(!skip_wc_back());
        }
        let map = BTreeMap::from([(0x1000, 0x1000), (0x4000, 0x2000)]);
        assert!(in_wc(&map, (0x1000, 0x2000)));
        assert!(in_wc(&map, (0x4800, 0x5000)));
        assert!(!in_wc(&map, (0x1800, 0x2800)));
        assert!(!in_wc(&map, (0x800, 0x1800)));
        assert!(!in_wc(&map, (0x3000, 0x3800)));
    }

    #[test]
    fn gpu_ro_bit_constants_match_gdkx() {
        assert_eq!(PAGE_WRITECOMBINE_BIT, 0x0400);
        assert_eq!(PAGE_GRAPHICS_READONLY_BIT, 0x1000);
    }
}

//! Host-memory admission for speculative texture work and reusable upload storage.
//!
//! Ported from `VIctory-BigCheese` / `codec-d/cool_fox`:
//! - On hosts with `<= 32 GiB` physical RAM (or `VICTORY_32GB_TUNE=1`), monitors
//!   available physical RAM and commit once per second with hysteresis and
//!   triggers zero-thrash reclamation (`trim_needed` -> `shadow::evict_unused()`,
//!   `tight_ram` -> tighter shadow budget + `texture::trim_spare_staging()`).
//! - With `VICTORY_RESIDENCY=1`, additionally caps speculative texture prefetch
//!   under memory pressure (64 MiB/frame, 16 MiB/frame under critical commit)
//!   and pauses texture uploads for 500 ms after an `E_OUTOFMEMORY` error.

use std::sync::OnceLock;
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use windows_sys::Win32::System::SystemInformation::{GlobalMemoryStatusEx, MEMORYSTATUSEX};

const MIB: u64 = 1 << 20;
const GIB: u64 = 1 << 30;

/// `VICTORY_RESIDENCY=1`: active RAM/commit admission budgets (off by default;
/// 32 GiB trim/tight watermarks run automatically on <= 32 GiB hosts unless
/// `VICTORY_32GB_TUNE=0`).
pub(crate) fn on() -> bool {
    static ON: OnceLock<bool> = OnceLock::new();
    *ON.get_or_init(|| std::env::var_os("VICTORY_RESIDENCY").is_some_and(|v| v == "1"))
}

static PRESSURED: AtomicBool = AtomicBool::new(false);
static TRIM_NEEDED: AtomicBool = AtomicBool::new(false);
static TIGHT_RAM: AtomicBool = AtomicBool::new(false);
static ALLOC_REFUSED: AtomicBool = AtomicBool::new(false);
static HEADROOM: AtomicU64 = AtomicU64::new(u64::MAX);

fn memory_status() -> Option<MEMORYSTATUSEX> {
    // SAFETY: the API initializes the fields of a correctly sized structure.
    let mut status: MEMORYSTATUSEX = unsafe { std::mem::zeroed() };
    status.dwLength = std::mem::size_of::<MEMORYSTATUSEX>() as u32;
    // SAFETY: a valid sized `MEMORYSTATUSEX`.
    (unsafe { GlobalMemoryStatusEx(&mut status) } != 0).then_some(status)
}

static NEXT_COMMIT_SAMPLE: AtomicU64 = AtomicU64::new(0);
static AVAILABLE_COMMIT: AtomicU64 = AtomicU64::new(u64::MAX);
static RETRY_UPLOAD_AT: AtomicU64 = AtomicU64::new(0);

/// Records a system RAM allocation failure (called from `alloc_retry` without
/// allocating or locking), pausing speculative uploads for 500 ms and waking sweep.
pub(crate) fn allocation_refused() {
    ALLOC_REFUSED.store(true, Ordering::Release);
    RETRY_UPLOAD_AT.fetch_max(crate::host::now_ms().saturating_add(500), Ordering::Relaxed);
}

/// Returns and clears whether a system allocation was recently refused.
pub(crate) fn take_allocation_refused() -> bool {
    ALLOC_REFUSED.swap(false, Ordering::AcqRel)
}

/// Records an `E_OUTOFMEMORY` allocation failure, pausing speculative texture
/// uploads for 500 ms so the system can reclaim memory instead of thrashing.
#[allow(dead_code)]
pub(crate) fn allocation_error(error: &windows::core::Error) {
    if error.code() == windows::Win32::Foundation::E_OUTOFMEMORY {
        RETRY_UPLOAD_AT.fetch_max(crate::host::now_ms().saturating_add(500), Ordering::Relaxed);
    }
}

pub(crate) fn upload_refused() -> bool {
    crate::host::now_ms() < RETRY_UPLOAD_AT.load(Ordering::Relaxed)
}

fn sample_commit(now: u64) -> u64 {
    let next = NEXT_COMMIT_SAMPLE.load(Ordering::Relaxed);
    if now >= next
        && NEXT_COMMIT_SAMPLE
            .compare_exchange(next, now.saturating_add(32), Ordering::Relaxed, Ordering::Relaxed)
            .is_ok()
        && let Some(status) = memory_status()
    {
        AVAILABLE_COMMIT.store(status.ullAvailPageFile, Ordering::Relaxed);
    }
    AVAILABLE_COMMIT.load(Ordering::Relaxed)
}

fn has_upload_reserve(commit: u64, bake: bool) -> bool {
    commit >= if bake { 256 * MIB } else { 512 * MIB }
}

/// Whether the texture pass should run now without risking OOM / heavy paging.
pub(crate) fn admit_texture_pass(bake: bool) -> bool {
    let now = crate::host::now_ms();
    if now < RETRY_UPLOAD_AT.load(Ordering::Relaxed) {
        return false;
    }
    if !on() {
        return true;
    }
    has_upload_reserve(sample_commit(now), bake)
}

/// Whether this host has `<= 32 GiB` physical RAM (or `VICTORY_32GB_TUNE=1`),
/// independent of `VICTORY_RESIDENCY=1`.
pub(crate) fn is_32gb_host() -> bool {
    static IS_32GB: OnceLock<bool> = OnceLock::new();
    *IS_32GB.get_or_init(|| match std::env::var("VICTORY_32GB_TUNE").as_deref() {
        Ok("0") => false,
        Ok("1") => true,
        _ => memory_status().is_some_and(|s| s.ullTotalPhys <= 32 * GIB),
    })
}

pub(crate) fn limited_host_ram() -> bool {
    static LIMITED: OnceLock<bool> = OnceLock::new();
    *LIMITED.get_or_init(|| {
        on() && (std::env::var_os("VICTORY_RESIDENCY_LIMITED").is_some_and(|v| v == "1")
            || memory_status().is_some_and(|s| s.ullTotalPhys <= 32 * GIB))
    })
}

fn next_trim(was: bool, physical: u64, commit: u64) -> bool {
    if was {
        physical < 7 * GIB || commit < 10 * GIB
    } else {
        physical < 5 * GIB || commit < 8 * GIB
    }
}

fn next_tight(was: bool, physical: u64, commit: u64) -> bool {
    if was {
        physical < 4 * GIB || commit < 6 * GIB
    } else {
        physical < 2560 * MIB || commit < 4 * GIB
    }
}

fn next_pressure(was: bool, physical: u64, commit: u64) -> bool {
    if was {
        physical < 5 * GIB || commit < 6 * GIB
    } else {
        physical <= 3 * GIB || commit <= 4 * GIB
    }
}

/// Called once per second from `host::sweep()`.
pub(crate) fn refresh() {
    let tune_32 = is_32gb_host();
    if !on() && !tune_32 {
        return;
    }
    let Some(status) = memory_status() else { return };
    let (physical, commit) = (status.ullAvailPhys, status.ullAvailPageFile);
    if tune_32 {
        let was_trim = trim_needed();
        let trim = next_trim(was_trim, physical, commit);
        if trim != was_trim {
            TRIM_NEEDED.store(trim, Ordering::Relaxed);
            if trim {
                tracing::info!(
                    physical_free_mib = physical >> 20,
                    available_commit_mib = commit >> 20,
                    buffer_mirror_span_mib = crate::shadow::live_span_bytes() >> 20,
                    texture_staging_mib = crate::texture::live_staging_bytes() >> 20,
                    "residency: 32 GiB host trim watermark reached: reclaiming cold shadows"
                );
            }
        }
        let was_tight = tight_ram();
        let tight = next_tight(was_tight, physical, commit);
        if tight != was_tight {
            TIGHT_RAM.store(tight, Ordering::Relaxed);
            if tight {
                tracing::warn!(
                    physical_free_mib = physical >> 20,
                    available_commit_mib = commit >> 20,
                    buffer_mirror_span_mib = crate::shadow::live_span_bytes() >> 20,
                    texture_staging_mib = crate::texture::live_staging_bytes() >> 20,
                    "residency: tight-RAM watermark reached: dropping spare staging pool and trimming shadows"
                );
            } else {
                tracing::info!(
                    physical_free_mib = physical >> 20,
                    available_commit_mib = commit >> 20,
                    "residency: tight-RAM watermark cleared"
                );
            }
        }
    }
    if !on() {
        return;
    }
    HEADROOM.store(physical.min(commit), Ordering::Relaxed);
    let was = pressured();
    let pressure = next_pressure(was, physical, commit);
    if pressure != was {
        PRESSURED.store(pressure, Ordering::Relaxed);
        if pressure {
            tracing::warn!(
                frame = crate::frame::current(),
                physical_free_mib = physical >> 20,
                available_commit_mib = commit >> 20,
                buffer_mirror_span_mib = crate::shadow::live_span_bytes() >> 20,
                texture_staging_mib = crate::texture::live_staging_bytes() >> 20,
                "residency: host memory pressure: limiting texture prefetch and spare pools"
            );
        } else {
            tracing::info!(
                physical_free_mib = physical >> 20,
                available_commit_mib = commit >> 20,
                "residency: host memory pressure cleared"
            );
        }
    }
}

pub(crate) fn trim_needed() -> bool {
    TRIM_NEEDED.load(Ordering::Relaxed)
}

pub(crate) fn tight_ram() -> bool {
    TIGHT_RAM.load(Ordering::Relaxed)
}

pub(crate) fn headroom() -> Option<u64> {
    let bytes = HEADROOM.load(Ordering::Relaxed);
    (bytes != u64::MAX).then_some(bytes)
}

pub(crate) fn pressured() -> bool {
    PRESSURED.load(Ordering::Relaxed)
}

pub(crate) fn critical_commit() -> bool {
    if !on() {
        return false;
    }
    let now = crate::host::now_ms();
    now < RETRY_UPLOAD_AT.load(Ordering::Relaxed) || sample_commit(now) < 1536 * MIB
}

/// Soft per-frame texture prefetch byte cap under memory pressure.
pub(crate) fn prefetch_limit(bytes: u64, pressure: bool, critical: bool, limited: bool, staging: u64) -> u64 {
    if critical {
        bytes.min(16 << 20)
    } else if pressure || (limited && staging >= GIB) {
        bytes.min(64 << 20)
    } else {
        bytes
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn bake_and_lookahead_reserves() {
        assert!(!has_upload_reserve(128 * MIB, true));
        assert!(has_upload_reserve(256 * MIB, true));
        assert!(!has_upload_reserve(256 * MIB, false));
        assert!(has_upload_reserve(512 * MIB, false));
    }

    #[test]
    fn hysteresis_watermarks() {
        assert!(next_trim(false, 4 * GIB, 12 * GIB));
        assert!(!next_trim(false, 5 * GIB, 8 * GIB));
        assert!(next_trim(true, 6 * GIB, 12 * GIB));
        assert!(!next_trim(true, 7 * GIB, 10 * GIB));

        assert!(next_tight(false, 2 * GIB, 10 * GIB));
        assert!(!next_tight(false, 3 * GIB, 5 * GIB));
        assert!(next_tight(true, 3 * GIB, 8 * GIB));
        assert!(!next_tight(true, 4 * GIB, 6 * GIB));

        assert!(next_pressure(false, 3 * GIB, 16 * GIB));
        assert!(next_pressure(true, 4 * GIB, 7 * GIB));
        assert!(!next_pressure(true, 5 * GIB, 6 * GIB));
    }

    #[test]
    fn prefetch_caps_under_pressure() {
        assert_eq!(prefetch_limit(512 << 20, false, false, true, GIB), 64 << 20);
        assert_eq!(prefetch_limit(512 << 20, false, false, true, GIB - 1), 512 << 20);
        assert_eq!(prefetch_limit(512 << 20, true, false, false, 0), 64 << 20);
        assert_eq!(prefetch_limit(512 << 20, true, true, false, 0), 16 << 20);
    }
}

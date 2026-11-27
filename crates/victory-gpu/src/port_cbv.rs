//! Renderer port #5: read the title's constant buffers as raw bytes in place
//! (`VICTORY_PORT_CBV=1`, default off).
//!
//! Xbox constant buffers are 16-byte aligned, whereas D3D12 CBVs require
//! 256-byte alignment, forcing ~8,000–30,000 unaligned CBV copies per frame
//! (`gpu_cbv_copy` / `fill_scratch`). When enabled, translated shaders read
//! root CBVs as root SRVs (`ROOT_CBV_SPACE`, 4-byte aligned) and table CBVs as
//! raw buffer SRVs (`DXGI_FORMAT_R32_TYPELESS` + `D3D12_BUFFER_SRV_FLAG_RAW`,
//! 16-byte aligned), pointing directly at title memory in place or its shadow
//! buffer with zero per-draw alignment copies.

use std::sync::atomic::{AtomicU64, Ordering::Relaxed};

/// Whether renderer port #5 is on: shaders (`victory_shader::emit::constants_raw`)
/// and host CBV binding follow the same switch (`VICTORY_PORT_CBV=1`).
#[inline]
pub(crate) fn on() -> bool {
    victory_shader::emit::constants_raw()
}

/// Whether a raw buffer SRV can start at byte `offset` inside a host buffer:
/// D3D12 raw buffer views start on 16 bytes (matching Xbox CBV alignment).
#[inline]
pub(crate) fn raw_ok(offset: u64) -> bool {
    offset.is_multiple_of(16)
}

/// Per-window telemetry:
/// `[0]` table CBVs served zero-copy from in-place memory,
/// `[1]` bytes of `[0]`,
/// `[2]` table CBVs served zero-copy from shadow buffers (no `gpu_cbv_copy`),
/// `[3]` bytes of `[2]`,
/// `[4]` table CBVs falling back to scratch upload raw SRV.
static STATS: [AtomicU64; 5] = [const { AtomicU64::new(0) }; 5];

#[inline]
pub(crate) fn in_place(size: u32) {
    STATS[0].fetch_add(1, Relaxed);
    STATS[1].fetch_add(u64::from(size), Relaxed);
}

#[inline]
pub(crate) fn shadowed(size: u32) {
    STATS[2].fetch_add(1, Relaxed);
    STATS[3].fetch_add(u64::from(size), Relaxed);
}

#[inline]
pub(crate) fn scratch_fallback() {
    STATS[4].fetch_add(1, Relaxed);
}

/// Emits one summary line for the frame-rate meter.
pub(crate) fn log(frames: f64) {
    if !on() {
        return;
    }
    let denom = frames.max(1e-9);
    let s: [f64; 5] = std::array::from_fn(|i| STATS[i].swap(0, Relaxed) as f64 / denom);
    tracing::info!(
        "renderer port 5 (VICTORY_PORT_CBV=1) per frame: {:.0} in-place raw CBVs ({:.1} KiB, 0 copy), \
         {:.0} shadowed raw CBVs ({:.1} KiB, 0 align copy), {:.0} scratch fallback raw CBVs",
        s[0],
        s[1] / 1024.0,
        s[2],
        s[3] / 1024.0,
        s[4],
    );
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn port_cbv_defaults_off_and_checks_16_byte_alignment() {
        assert!(!on());
        assert!(raw_ok(0));
        assert!(raw_ok(16));
        assert!(raw_ok(0x3500_0010));
        assert!(raw_ok(0x3500_0100));
        assert!(!raw_ok(4));
        assert!(!raw_ok(8));
        assert!(!raw_ok(0x3500_0008));
    }
}

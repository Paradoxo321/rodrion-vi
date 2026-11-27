//! Wrapper around a host `ID3D12GraphicsCommandList` that coalesces consecutive
//! `ResourceBarrier` calls into one driver call (`VICTORY_JOIN_BARRIERS=1`,
//! default off; adapted from `Slaktarn700/SlaktarnVI`).
//!
//! State transitions and barriers recorded through [`Rec::barriers`] are held
//! in order until either the same resource transitions again or any other
//! command accesses the underlying list through [`Deref`], guaranteeing exact
//! program-order execution with far fewer D3D12 `ResourceBarrier` calls.

use std::sync::Mutex;
use std::sync::atomic::{AtomicBool, AtomicU32, AtomicU64, Ordering::Relaxed};

use windows::Win32::Graphics::Direct3D12::*;

/// Whether consecutive `ResourceBarrier` calls are coalesced
/// (`VICTORY_JOIN_BARRIERS=1`, default off).
#[inline]
pub(crate) fn on() -> bool {
    static ON: std::sync::OnceLock<bool> = std::sync::OnceLock::new();
    *ON.get_or_init(|| std::env::var_os("VICTORY_JOIN_BARRIERS").is_some_and(|v| v == "1"))
}

/// Borrowed barrier descriptions waiting to be flushed to the open list.
struct Held(Vec<D3D12_RESOURCE_BARRIER>);

// SAFETY: borrowed COM interface pointers to free-threaded D3D12 resources kept
// alive by the command list's state tables until submission completes.
unsafe impl Send for Held {}

/// Telemetry since the last meter snapshot: `[asked_calls, flushed_calls]`.
static STATS: [AtomicU64; 2] = [const { AtomicU64::new(0) }; 2];

pub(crate) struct Rec {
    list: ID3D12GraphicsCommandList,
    any: AtomicBool,
    ops: AtomicU32,
    held: Mutex<Held>,
}

impl Rec {
    pub(crate) fn new(list: ID3D12GraphicsCommandList) -> Self {
        Self {
            list,
            any: AtomicBool::new(false),
            ops: AtomicU32::new(0),
            held: Mutex::new(Held(Vec::new())),
        }
    }

    #[inline]
    pub(crate) fn ops(&self) -> u32 {
        self.ops.load(Relaxed)
    }

    #[inline]
    pub(crate) fn take_ops(&self) -> u32 {
        self.ops.swap(0, Relaxed)
    }

    /// Records `barriers` immediately when disabled, or buffers them to coalesce
    /// with adjacent barriers when `VICTORY_JOIN_BARRIERS=1`.
    ///
    /// # Safety
    /// Same requirements as `ID3D12GraphicsCommandList::ResourceBarrier`: an
    /// open list and live resources for the duration until flush/close.
    pub(crate) unsafe fn barriers(&self, barriers: &[D3D12_RESOURCE_BARRIER]) {
        if barriers.is_empty() {
            return;
        }
        if !on() {
            if self.any.load(Relaxed) {
                self.flush();
            }
            // SAFETY: caller's contract.
            unsafe { self.list.ResourceBarrier(barriers) };
            return;
        }
        let mut held = self.held.lock().unwrap_or_else(|e| e.into_inner());
        // Never coalesce two transitions of the same resource in one call.
        if barriers
            .iter()
            .filter_map(named)
            .any(|r| held.0.iter().filter_map(named).any(|h| h == r))
        {
            // SAFETY: barriers were queued in order on this open list.
            unsafe { self.list.ResourceBarrier(&held.0) };
            held.0.clear();
            STATS[1].fetch_add(1, Relaxed);
        }
        // SAFETY: plain bitwise copy of D3D12_RESOURCE_BARRIER (ManuallyDrop
        // borrowed COM pointers; nothing is released when cleared).
        held.0
            .extend(barriers.iter().map(|b| unsafe { std::ptr::read(b) }));
        STATS[0].fetch_add(1, Relaxed);
        self.any.store(true, Relaxed);
    }

    /// Flushes any held barriers to the underlying list in one call.
    #[inline]
    pub(crate) fn flush(&self) {
        let mut held = self.held.lock().unwrap_or_else(|e| e.into_inner());
        self.any.store(false, Relaxed);
        if held.0.is_empty() {
            return;
        }
        // SAFETY: barriers were queued in order on this open list.
        unsafe { self.list.ResourceBarrier(&held.0) };
        held.0.clear();
        STATS[1].fetch_add(1, Relaxed);
    }

    /// Discards any held barriers without flushing (only safe on list reset).
    pub(crate) fn clear_held(&self) {
        let mut held = self.held.lock().unwrap_or_else(|e| e.into_inner());
        self.any.store(false, Relaxed);
        held.0.clear();
    }
}

/// Interface pointer of the resource named by a transition or aliasing barrier.
fn named(b: &D3D12_RESOURCE_BARRIER) -> Option<usize> {
    // SAFETY: union variant matches `b.Type`; borrowed pointer read only.
    unsafe {
        let p: Option<&ID3D12Resource> = match b.Type {
            D3D12_RESOURCE_BARRIER_TYPE_TRANSITION => b.Anonymous.Transition.pResource.as_ref(),
            D3D12_RESOURCE_BARRIER_TYPE_ALIASING => b.Anonymous.Aliasing.pResourceAfter.as_ref(),
            _ => None,
        };
        p.map(|r| windows::core::Interface::as_raw(r) as usize)
    }
}

impl std::ops::Deref for Rec {
    type Target = ID3D12GraphicsCommandList;

    /// Returns the underlying list, flushing any buffered barriers first.
    #[inline]
    fn deref(&self) -> &ID3D12GraphicsCommandList {
        self.ops.fetch_add(1, Relaxed);
        if self.any.load(Relaxed) {
            self.flush();
        }
        &self.list
    }
}

/// Emits one summary line for the frame-rate meter.
pub(crate) fn line(frames: f64) {
    let denom = frames.max(1e-9);
    let asked = STATS[0].swap(0, Relaxed) as f64 / denom;
    let made = STATS[1].swap(0, Relaxed) as f64 / denom;
    if asked > 0.0 {
        tracing::info!(
            "barrier calls per frame (VICTORY_JOIN_BARRIERS=1): {asked:.0} asked for, {made:.0} made of them"
        );
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn join_barriers_defaults_off() {
        assert!(!on());
    }
}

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
        coalesce_barriers(&mut held.0, barriers, |batch| {
            if !batch.is_empty() {
                // SAFETY: barriers were queued in order on this open list.
                unsafe { self.list.ResourceBarrier(batch) };
                batch.clear();
                STATS[1].fetch_add(1, Relaxed);
            }
        });
        STATS[0].fetch_add(1, Relaxed);
        if !held.0.is_empty() {
            self.any.store(true, Relaxed);
        }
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

/// Port from ECHOZwei/TRIDENT (65424aa6): deduplicates consecutive global/per-resource
/// UAV barriers, drops no-op transitions (`StateBefore == StateAfter`), and collapses
/// chained same-resource transitions (`A->B` + `B->C` => `A->C`, or drops if `A == C`)
/// before flushing on conflict.
fn coalesce_barriers(
    held: &mut Vec<D3D12_RESOURCE_BARRIER>,
    incoming: &[D3D12_RESOURCE_BARRIER],
    mut flush: impl FnMut(&mut Vec<D3D12_RESOURCE_BARRIER>),
) {
    for b in incoming {
        // SAFETY: union variant matches `b.Type`; borrowed COM pointers only.
        match b.Type {
            D3D12_RESOURCE_BARRIER_TYPE_UAV => {
                let target = unsafe {
                    b.Anonymous
                        .UAV
                        .pResource
                        .as_ref()
                        .map(|r| windows::core::Interface::as_raw(r) as usize)
                };
                // A global UAV barrier in `held` already covers all UAV barriers;
                // an identical per-resource UAV barrier is also redundant with no draws between.
                let redundant = held.iter().any(|h| {
                    h.Type == D3D12_RESOURCE_BARRIER_TYPE_UAV && {
                        let ht = unsafe {
                            h.Anonymous
                                .UAV
                                .pResource
                                .as_ref()
                                .map(|r| windows::core::Interface::as_raw(r) as usize)
                        };
                        ht.is_none() || ht == target
                    }
                });
                if redundant {
                    continue;
                }
                if target.is_none() {
                    // Incoming global UAV subsumes any earlier per-resource UAV barriers in `held`.
                    held.retain(|h| h.Type != D3D12_RESOURCE_BARRIER_TYPE_UAV);
                }
                held.push(unsafe { std::ptr::read(b) });
            }
            D3D12_RESOURCE_BARRIER_TYPE_TRANSITION => {
                let (res, sub, before, after) = unsafe {
                    let t = &b.Anonymous.Transition;
                    let r = t
                        .pResource
                        .as_ref()
                        .map(|r| windows::core::Interface::as_raw(r) as usize);
                    (r, t.Subresource, t.StateBefore, t.StateAfter)
                };
                if before == after {
                    continue;
                }
                if let Some(r) = res {
                    // Check for an existing barrier touching the same resource in `held`.
                    let conflict = held.iter().rposition(|h| named(h) == Some(r));
                    if let Some(idx) = conflict {
                        if held[idx].Type == D3D12_RESOURCE_BARRIER_TYPE_TRANSITION {
                            let (h_sub, h_before, h_after) = unsafe {
                                let t = &held[idx].Anonymous.Transition;
                                (t.Subresource, t.StateBefore, t.StateAfter)
                            };
                            if h_sub == sub && h_after == before {
                                if h_before == after {
                                    // A -> B -> A with no commands in between: cancel completely.
                                    held.remove(idx);
                                } else {
                                    // Collapse A -> B + B -> C into A -> C in place.
                                    unsafe {
                                        (*held[idx].Anonymous.Transition).StateAfter = after;
                                    }
                                }
                                continue;
                            }
                        }
                        flush(held);
                    }
                }
                held.push(unsafe { std::ptr::read(b) });
            }
            _ => {
                if let Some(r) = named(b)
                    && held.iter().any(|h| named(h) == Some(r))
                {
                    flush(held);
                }
                held.push(unsafe { std::ptr::read(b) });
            }
        }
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

    #[test]
    fn coalesce_dedups_global_uavs_and_drops_noops() {
        let uav = D3D12_RESOURCE_BARRIER {
            Type: D3D12_RESOURCE_BARRIER_TYPE_UAV,
            ..Default::default()
        };
        let mut held = Vec::new();
        let mut flushes = 0usize;
        coalesce_barriers(&mut held, &[uav.clone(), uav.clone(), uav], |b| {
            flushes += 1;
            b.clear();
        });
        assert_eq!(flushes, 0);
        assert_eq!(held.len(), 1, "consecutive global UAV barriers collapse to one");

        let noop = D3D12_RESOURCE_BARRIER {
            Type: D3D12_RESOURCE_BARRIER_TYPE_TRANSITION,
            Flags: D3D12_RESOURCE_BARRIER_FLAG_NONE,
            Anonymous: D3D12_RESOURCE_BARRIER_0 {
                Transition: std::mem::ManuallyDrop::new(D3D12_RESOURCE_TRANSITION_BARRIER {
                    pResource: std::mem::ManuallyDrop::new(None),
                    Subresource: D3D12_RESOURCE_BARRIER_ALL_SUBRESOURCES,
                    StateBefore: D3D12_RESOURCE_STATE_PIXEL_SHADER_RESOURCE,
                    StateAfter: D3D12_RESOURCE_STATE_PIXEL_SHADER_RESOURCE,
                }),
            },
        };
        coalesce_barriers(&mut held, &[noop], |b| {
            flushes += 1;
            b.clear();
        });
        assert_eq!(held.len(), 1, "no-op transition dropped");
    }
}

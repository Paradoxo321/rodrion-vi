//! Allocations the system refuses are retried briefly before aborting.
//!
//! Ported from `PastiiJay/klbf-lab` (`90c5967d`, originally `VIctory-BigCheese`).
//! On 16 GB RAM hosts, `host::sweep()` runs once per second to release spare
//! snapshot/staging/shadow buffers. Without retry, Rust aborts on the first
//! `NULL` allocation even if memory is freed milliseconds later.
//!
//! A refusal triggers `residency::allocation_refused()` (halting speculative
//! texture uploads and waking aggressive trim in `sweep`) and retries every
//! 25 ms up to 4 s (`160` attempts). Disabled with `VICTORY_ALLOC_RETRY=0`.

use std::alloc::{GlobalAlloc, Layout, System};
use std::sync::atomic::{AtomicU8, Ordering};

const TRIES: u32 = 160;
const WAIT_MS: u64 = 25;

/// 0 = unknown, 1 = on, 2 = off. Read without allocating inside the allocator.
static STATE: AtomicU8 = AtomicU8::new(0);

fn on() -> bool {
    match STATE.load(Ordering::Relaxed) {
        1 => true,
        2 => false,
        _ => {
            let off = env_is_zero();
            STATE.store(if off { 2 } else { 1 }, Ordering::Relaxed);
            !off
        }
    }
}

/// Checks `VICTORY_ALLOC_RETRY=0` via Win32 `GetEnvironmentVariableW` on a
/// stack buffer (`std::env` allocates and must not be called here).
fn env_is_zero() -> bool {
    #[link(name = "kernel32")]
    unsafe extern "system" {
        fn GetEnvironmentVariableW(name: *const u16, buffer: *mut u16, size: u32) -> u32;
    }
    const NAME: [u16; 20] = {
        let bytes = *b"VICTORY_ALLOC_RETRY\0";
        let mut wide = [0u16; 20];
        let mut i = 0;
        while i < 20 {
            wide[i] = bytes[i] as u16;
            i += 1;
        }
        wide
    };
    let mut value = [0u16; 8];
    // SAFETY: NUL-terminated static UTF-16 name and stack buffer of exact length.
    let n = unsafe { GetEnvironmentVariableW(NAME.as_ptr(), value.as_mut_ptr(), value.len() as u32) };
    n == 1 && value[0] == u16::from(b'0')
}

#[inline(never)]
#[cold]
fn retry(mut again: impl FnMut() -> *mut u8) -> *mut u8 {
    if !on() {
        return std::ptr::null_mut();
    }
    crate::residency::allocation_refused();
    ask_again(&mut again)
}

fn ask_again(again: &mut impl FnMut() -> *mut u8) -> *mut u8 {
    for _ in 0..TRIES {
        std::thread::sleep(std::time::Duration::from_millis(WAIT_MS));
        let at = again();
        if !at.is_null() {
            return at;
        }
    }
    std::ptr::null_mut()
}

#[cfg_attr(feature = "diagnostics", allow(dead_code))]
pub(crate) struct Retrying;

// SAFETY: delegates directly to `System` allocator and retries on OOM null
// using the exact caller layout without changing alignment or size invariants.
unsafe impl GlobalAlloc for Retrying {
    unsafe fn alloc(&self, layout: Layout) -> *mut u8 {
        // SAFETY: forwarded from caller.
        let at = unsafe { System.alloc(layout) };
        if at.is_null() {
            retry(|| unsafe { System.alloc(layout) })
        } else {
            at
        }
    }

    unsafe fn alloc_zeroed(&self, layout: Layout) -> *mut u8 {
        // SAFETY: forwarded from caller.
        let at = unsafe { System.alloc_zeroed(layout) };
        if at.is_null() {
            retry(|| unsafe { System.alloc_zeroed(layout) })
        } else {
            at
        }
    }

    unsafe fn dealloc(&self, at: *mut u8, layout: Layout) {
        // SAFETY: forwarded from caller.
        unsafe { System.dealloc(at, layout) };
    }

    unsafe fn realloc(&self, at: *mut u8, layout: Layout, size: usize) -> *mut u8 {
        // SAFETY: forwarded from caller; failed `realloc` leaves `at` intact.
        let moved = unsafe { System.realloc(at, layout, size) };
        if moved.is_null() {
            retry(|| unsafe { System.realloc(at, layout, size) })
        } else {
            moved
        }
    }
}

#[cfg(not(feature = "diagnostics"))]
#[global_allocator]
static HEAP: Retrying = Retrying;

#[cfg(test)]
mod tests {
    #[test]
    fn refused_then_given() {
        let mut block = 0u8;
        let mut asked = 0;
        let at = super::ask_again(&mut || {
            asked += 1;
            if asked < 3 {
                std::ptr::null_mut()
            } else {
                &raw mut block
            }
        });
        assert_eq!(at, &raw mut block);
        assert_eq!(asked, 3);
    }
}

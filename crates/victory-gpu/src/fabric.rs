//! Motor 3 (`v1.0`) — Zero-Copy `MemoryFabric` (`VICTORY_MOTOR3=1`, off by default).
//!
//! Replaces per-frame shadow copying, `GetWriteWatch` polling, CPU snapshots,
//! and `BTreeMap` lookups for fabric-backed allocations with:
//! 1. A lock-free 2-level 64 KiB radix [`PageDirectory`] (`O(1)` lookup, ~2 ns,
//!    covering 4 TiB of 48-bit virtual address space).
//! 2. Native 64 MiB D3D12 [`Slab`] pools (`CUSTOM WRITE_BACK L0` with
//!    `ALLOW_UNORDERED_ACCESS`) handed directly to `xmem` allocations so CPU
//!    and GPU share the exact same bytes with zero copies, zero `Shadow::refresh`,
//!    and zero `VirtualFree` page-pinning hazards.
//! 3. Fast O(1) registration for existing `in_place` shadows so all zero-copy
//!    regions bypass `BUFFERS` (`RwLock<BTreeMap>`).

use std::collections::BTreeMap;
use std::sync::atomic::{AtomicPtr, AtomicU32, AtomicU64, Ordering};
use std::sync::{Arc, Mutex, OnceLock, RwLock, Weak};

use crate::shadow::Shadow;

/// 64 KiB page granularity matching Xbox Series & Windows allocation granularity.
pub(crate) const PAGE_SHIFT: u32 = 16;
pub(crate) const PAGE_SIZE: usize = 1 << PAGE_SHIFT;

/// 64 MiB native D3D12 slab size.
const SLAB_BYTES: usize = 64 << 20;

/// 2-level radix directory: 16,384 L1 entries × 4,096 L2 entries × 64 KiB = 4 TiB.
const L2_BITS: u32 = 12;
const L2_LEN: usize = 1 << L2_BITS;
const L2_MASK: usize = L2_LEN - 1;
const L1_LEN: usize = 16_384;

/// Whether Motor 3's Zero-Copy `MemoryFabric` is active (`VICTORY_MOTOR3=1`).
#[inline]
pub fn on() -> bool {
    static ON: OnceLock<bool> = OnceLock::new();
    *ON.get_or_init(|| std::env::var_os("VICTORY_MOTOR3").is_some_and(|v| v == "1"))
}

/// Maximum total bytes of D3D12 slabs `MemoryFabric` may hold (`VICTORY_MOTOR3_SLABS_MB`,
/// default `1024` MiB on 16 GB hosts).
fn slab_budget_bytes() -> usize {
    static BUDGET: OnceLock<usize> = OnceLock::new();
    *BUDGET.get_or_init(|| {
        std::env::var("VICTORY_MOTOR3_SLABS_MB")
            .ok()
            .and_then(|v| v.trim().parse::<usize>().ok())
            .unwrap_or(1024)
            .clamp(64, 8192)
            << 20
    })
}

/// Telemetry counters:
/// `[0]` O(1) lookups hit, `[1]` refreshes eliminated (0 copy), `[2]` slabs created,
/// `[3]` live slab allocs, `[4]` slab bytes allocated, `[5]` slab frees,
/// `[6]` descriptor slots mirrored inline (bypassed `heap_buffer_pass`),
/// `[7]` write-combining GPU card compare passes skipped.
pub(crate) static STATS: [AtomicU64; 8] = [const { AtomicU64::new(0) }; 8];

struct L2Table {
    entries: [AtomicU32; L2_LEN],
}

impl L2Table {
    fn new_boxed() -> *mut Self {
        // Heap-allocated directly as zeroed memory to avoid stack overflow (16 KiB).
        let layout = std::alloc::Layout::new::<Self>();
        // SAFETY: `AtomicU32::new(0)` is all-zero bits.
        let ptr = unsafe { std::alloc::alloc_zeroed(layout).cast::<Self>() };
        assert!(!ptr.is_null(), "OOM allocating MemoryFabric L2 page table");
        ptr
    }
}

/// Lock-free 2-level 64 KiB page directory mapping `GuestVA -> entry_id` (`0` = empty).
struct PageDirectory {
    l1: Box<[AtomicPtr<L2Table>; L1_LEN]>,
}

// SAFETY: `L2Table` pointers are leaked for process lifetime and only accessed via atomics.
unsafe impl Send for PageDirectory {}
unsafe impl Sync for PageDirectory {}

impl PageDirectory {
    fn new() -> Self {
        let vec: Vec<AtomicPtr<L2Table>> = (0..L1_LEN)
            .map(|_| AtomicPtr::new(std::ptr::null_mut()))
            .collect();
        let boxed: Box<[AtomicPtr<L2Table>; L1_LEN]> = vec
            .into_boxed_slice()
            .try_into()
            .ok()
            .expect("L1_LEN exact match");
        Self { l1: boxed }
    }

    #[inline]
    fn split(addr: u64) -> Option<(usize, usize)> {
        let page = (addr >> PAGE_SHIFT) as usize;
        let l1 = page >> L2_BITS;
        if l1 >= L1_LEN {
            return None;
        }
        Some((l1, page & L2_MASK))
    }

    #[inline]
    fn get(&self, addr: u64) -> u32 {
        let Some((l1, l2)) = Self::split(addr) else {
            return 0;
        };
        let ptr = self.l1[l1].load(Ordering::Acquire);
        if ptr.is_null() {
            return 0;
        }
        // SAFETY: `ptr` lives for the process lifetime once published with Release.
        unsafe { (*ptr).entries[l2].load(Ordering::Acquire) }
    }

    fn get_or_alloc_l2(&self, l1: usize) -> *mut L2Table {
        let cur = self.l1[l1].load(Ordering::Acquire);
        if !cur.is_null() {
            return cur;
        }
        let fresh = L2Table::new_boxed();
        match self.l1[l1].compare_exchange(
            std::ptr::null_mut(),
            fresh,
            Ordering::AcqRel,
            Ordering::Acquire,
        ) {
            Ok(_) => fresh,
            Err(existing) => {
                // SAFETY: `fresh` was never published.
                unsafe {
                    std::alloc::dealloc(fresh.cast(), std::alloc::Layout::new::<L2Table>());
                }
                existing
            }
        }
    }

    fn map_range(&self, start: u64, len: u64, id: u32) {
        if len == 0 {
            return;
        }
        let first_page = start >> PAGE_SHIFT;
        let last_page = start.saturating_add(len).saturating_sub(1) >> PAGE_SHIFT;
        for page in first_page..=last_page {
            let l1 = (page as usize) >> L2_BITS;
            if l1 >= L1_LEN {
                break;
            }
            let l2 = (page as usize) & L2_MASK;
            let tbl = self.get_or_alloc_l2(l1);
            // SAFETY: `tbl` is valid and leaked for process lifetime.
            unsafe { (*tbl).entries[l2].store(id, Ordering::Release) };
        }
    }

    fn unmap_range(&self, start: u64, len: u64, expected_id: u32) {
        if len == 0 {
            return;
        }
        let first_page = start >> PAGE_SHIFT;
        let last_page = start.saturating_add(len).saturating_sub(1) >> PAGE_SHIFT;
        for page in first_page..=last_page {
            let l1 = (page as usize) >> L2_BITS;
            if l1 >= L1_LEN {
                break;
            }
            let ptr = self.l1[l1].load(Ordering::Acquire);
            if ptr.is_null() {
                continue;
            }
            let l2 = (page as usize) & L2_MASK;
            // SAFETY: `ptr` is valid for process lifetime.
            let _ = unsafe {
                (*ptr).entries[l2].compare_exchange(
                    expected_id,
                    0,
                    Ordering::AcqRel,
                    Ordering::Relaxed,
                )
            };
        }
    }
    fn clear_range(&self, start: u64, len: u64) {
        if len == 0 {
            return;
        }
        let first_page = start >> PAGE_SHIFT;
        let last_page = start.saturating_add(len).saturating_sub(1) >> PAGE_SHIFT;
        for page in first_page..=last_page {
            let l1 = (page as usize) >> L2_BITS;
            if l1 >= L1_LEN {
                break;
            }
            let ptr = self.l1[l1].load(Ordering::Acquire);
            if ptr.is_null() {
                continue;
            }
            let l2 = (page as usize) & L2_MASK;
            // SAFETY: `ptr` is valid for process lifetime.
            unsafe { (*ptr).entries[l2].store(0, Ordering::Release) };
        }
    }
}

struct Registered {
    start: u64,
    end: u64,
    shadow: Weak<Shadow>,
}

static DIR: OnceLock<PageDirectory> = OnceLock::new();
static TABLE: RwLock<Vec<Option<Registered>>> = RwLock::new(Vec::new());
static FREE_IDS: Mutex<Vec<u32>> = Mutex::new(Vec::new());

fn dir() -> &'static PageDirectory {
    DIR.get_or_init(PageDirectory::new)
}

/// Registers a zero-copy `Shadow` covering `[start, start + len)` into the O(1)
/// [`PageDirectory`] and returns its slot id (`0` if outside 4 TiB).
pub(crate) fn register_shadow(start: u64, len: u64, shadow: &Arc<Shadow>) -> u32 {
    if !on() || len == 0 {
        return 0;
    }
    let Some(end) = start.checked_add(len) else {
        return 0;
    };
    let id = {
        let mut table = TABLE.write().unwrap_or_else(|e| e.into_inner());
        if table.is_empty() {
            // Slot 0 is reserved for "unmapped".
            table.push(None);
        }
        let entry = Registered {
            start,
            end,
            shadow: Arc::downgrade(shadow),
        };
        if let Some(reused) = FREE_IDS.lock().unwrap_or_else(|e| e.into_inner()).pop() {
            table[reused as usize] = Some(entry);
            reused
        } else {
            let id = table.len() as u32;
            table.push(Some(entry));
            id
        }
    };
    dir().map_range(start, len, id);
    id
}

/// Unregisters a previously registered zero-copy region.
pub(crate) fn unregister_shadow(start: u64, len: u64, id: u32) {
    if id == 0 {
        return;
    }
    dir().unmap_range(start, len, id);
    let mut table = TABLE.write().unwrap_or_else(|e| e.into_inner());
    if let Some(slot) = table.get_mut(id as usize) {
        *slot = None;
        FREE_IDS.lock().unwrap_or_else(|e| e.into_inner()).push(id);
    }
}

/// Immediately clears any zero-copy `PageDirectory` mapping covering
/// `[start, start + len)` so a newly created non-zero-copy `Shadow` (`card`,
/// `tiled`, or regular host copy) never gets shadowed by a stale RAM window.
pub(crate) fn evict_range(start: u64, len: u64) {
    if !on() || len == 0 {
        return;
    }
    dir().clear_range(start, len);
}

/// 100% lock-free O(1) membership test (~1.5 ns, zero `RwLock`, zero `Arc::clone`):
/// returns `true` iff `[address, address + len)` lies inside a single registered
/// zero-copy `MemoryFabric` / `in_place` region.
#[inline]
pub(crate) fn contains(address: u64, len: u64) -> bool {
    if !on() || len == 0 {
        return false;
    }
    let pd = dir();
    let id = pd.get(address);
    if id == 0 {
        return false;
    }
    let Some(last) = address.checked_add(len - 1) else {
        return false;
    };
    let first_page = address >> PAGE_SHIFT;
    let last_page = last >> PAGE_SHIFT;
    if first_page == last_page {
        return true;
    }
    if pd.get(last) != id {
        return false;
    }
    let mut page = first_page + 1;
    while page < last_page {
        if pd.get(page << PAGE_SHIFT) != id {
            return false;
        }
        page += 1;
    }
    true
}

/// O(1) lock-free lookup for a zero-copy `Shadow` covering `[address, address + len)`.
#[inline]
pub(crate) fn find(address: u64, len: u64) -> Option<Arc<Shadow>> {
    if !on() {
        return None;
    }
    let id = dir().get(address);
    if id == 0 {
        return None;
    }
    let end = address.checked_add(len.max(1))?;
    let table = TABLE.read().unwrap_or_else(|e| e.into_inner());
    let reg = table.get(id as usize)?.as_ref()?;
    if address >= reg.start && end <= reg.end {
        if let Some(shadow) = reg.shadow.upgrade() {
            STATS[0].fetch_add(1, Ordering::Relaxed);
            return Some(shadow);
        }
    }
    None
}

/// Coalescing free-list sub-allocator inside a single 64 MiB D3D12 slab.
struct SlabArena {
    base: usize,
    size: usize,
    /// Free intervals `offset -> len`, coalesced on free.
    free: BTreeMap<usize, usize>,
    /// Live allocations `ptr -> (offset, len)`.
    live: BTreeMap<usize, (usize, usize)>,
    /// Keeps the zero-copy `Shadow` (and its underlying `ID3D12Resource`) alive.
    _shadow: Arc<Shadow>,
    _reg_id: u32,
}

impl SlabArena {
    fn new(base: usize, size: usize, shadow: Arc<Shadow>, reg_id: u32) -> Self {
        let mut free = BTreeMap::new();
        free.insert(0, size);
        Self {
            base,
            size,
            free,
            live: BTreeMap::new(),
            _shadow: shadow,
            _reg_id: reg_id,
        }
    }

    fn alloc(&mut self, bytes: usize) -> Option<usize> {
        let aligned = bytes.next_multiple_of(PAGE_SIZE);
        let (&off, &avail) = self.free.iter().find(|&(_, &l)| l >= aligned)?;
        self.free.remove(&off);
        if avail > aligned {
            self.free.insert(off + aligned, avail - aligned);
        }
        let ptr = self.base + off;
        self.live.insert(ptr, (off, aligned));
        Some(ptr)
    }

    fn free(&mut self, ptr: usize) -> Option<usize> {
        let (mut off, mut len) = self.live.remove(&ptr)?;
        let freed = len;
        if let Some((&prev_off, &prev_len)) = self.free.range(..off).next_back()
            && prev_off + prev_len == off
        {
            self.free.remove(&prev_off);
            off = prev_off;
            len += prev_len;
        }
        let end = off + len;
        if let Some(&next_len) = self.free.get(&end) {
            self.free.remove(&end);
            len += next_len;
        }
        self.free.insert(off, len);
        Some(freed)
    }
}

#[derive(Default)]
struct SlabPool {
    slabs: Vec<SlabArena>,
    total_bytes: usize,
}

static POOL: Mutex<SlabPool> = Mutex::new(SlabPool {
    slabs: Vec::new(),
    total_bytes: 0,
});

/// Allocates `size` bytes from a Zero-Copy D3D12 `COHERENT_L0` slab so CPU and
/// GPU share the exact same bytes without `Shadow` copies or `GetWriteWatch`.
/// Returns null if `VICTORY_MOTOR3=1` is off, the host D3D12 device is not yet
/// initialized, or the slab budget is reached (caller falls back to `VirtualAlloc`).
pub fn alloc(size: usize) -> *mut u8 {
    if !on() || size == 0 || size > SLAB_BYTES / 2 {
        return std::ptr::null_mut();
    }
    let aligned = size.next_multiple_of(PAGE_SIZE);
    let mut pool = POOL.lock().unwrap_or_else(|e| e.into_inner());
    for slab in &mut pool.slabs {
        if let Some(ptr) = slab.alloc(aligned) {
            STATS[3].fetch_add(1, Ordering::Relaxed);
            STATS[4].fetch_add(aligned as u64, Ordering::Relaxed);
            return ptr as *mut u8;
        }
    }
    if pool.total_bytes + SLAB_BYTES > slab_budget_bytes() {
        return std::ptr::null_mut();
    }
    let Some(host) = crate::host::host() else {
        return std::ptr::null_mut();
    };
    let Some((buffer, data)) = host.shared_buffer(SLAB_BYTES as u64) else {
        return std::ptr::null_mut();
    };
    crate::host::name(&buffer, || format!("motor3 fabric slab #{:#x}", data as usize));
    // SAFETY: live D3D12 resource.
    let gpu = unsafe { windows::Win32::Graphics::Direct3D12::ID3D12Resource::GetGPUVirtualAddress(&buffer) };
    let base = data as usize;
    let shadow = Arc::new(Shadow::fabric_slab(buffer, data, gpu, base as u64, SLAB_BYTES as u64));
    let reg_id = register_shadow(base as u64, SLAB_BYTES as u64, &shadow);
    if reg_id == 0 {
        return std::ptr::null_mut();
    }
    let mut slab = SlabArena::new(base, SLAB_BYTES, shadow, reg_id);
    let ptr = slab.alloc(aligned);
    pool.total_bytes += SLAB_BYTES;
    pool.slabs.push(slab);
    STATS[2].fetch_add(1, Ordering::Relaxed);
    if let Some(p) = ptr {
        STATS[3].fetch_add(1, Ordering::Relaxed);
        STATS[4].fetch_add(aligned as u64, Ordering::Relaxed);
        return p as *mut u8;
    }
    std::ptr::null_mut()
}

/// Frees a pointer allocated by [`alloc`]. Returns `true` if owned by `MemoryFabric`.
pub fn free(ptr: *mut u8) -> bool {
    if !on() || ptr.is_null() {
        return false;
    }
    let addr = ptr as usize;
    let mut pool = POOL.lock().unwrap_or_else(|e| e.into_inner());
    for slab in &mut pool.slabs {
        if addr >= slab.base && addr < slab.base + slab.size {
            if let Some(freed) = slab.free(addr) {
                STATS[3].fetch_sub(1, Ordering::Relaxed);
                STATS[4].fetch_sub(freed as u64, Ordering::Relaxed);
                STATS[5].fetch_add(1, Ordering::Relaxed);
                return true;
            }
        }
    }
    false
}

/// Emits one summary line for the frame-rate meter.
pub(crate) fn line(frames: f64) {
    if !on() {
        return;
    }
    let f = frames.max(1.0);
    let lookups = STATS[0].swap(0, Ordering::Relaxed) as f64 / f;
    let skipped = STATS[1].swap(0, Ordering::Relaxed) as f64 / f;
    let inline_mirrors = STATS[6].swap(0, Ordering::Relaxed) as f64 / f;
    let wc_card_skipped = STATS[7].swap(0, Ordering::Relaxed) as f64 / f;
    let slabs = STATS[2].load(Ordering::Relaxed);
    let live = STATS[3].load(Ordering::Relaxed);
    let live_mb = STATS[4].load(Ordering::Relaxed) >> 20;
    if slabs > 0 || lookups > 0.0 || skipped > 0.0 || inline_mirrors > 0.0 {
        tracing::info!(
            "Rodrion-VI zero-copy fabric (VICTORY_MOTOR3=1): {slabs} slabs ({} MB), {live} allocs ({live_mb} MB); per frame: {lookups:.0} O(1) lookups, {inline_mirrors:.0} inline mirrors (0 heap_buf), {skipped:.0} refreshes skipped, {wc_card_skipped:.0} card compares skipped",
            slabs * (SLAB_BYTES as u64 >> 20),
        );
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn page_directory_maps_and_unmaps_across_l2_boundaries() {
        let pd = PageDirectory::new();
        // Straddle a 256 MiB L2 boundary (`0x0FFF_0000` -> `0x1002_0000`).
        let start = 0x0FFF_0000u64;
        let len = 3 * PAGE_SIZE as u64;
        assert_eq!(pd.get(start), 0);
        pd.map_range(start, len, 42);
        assert_eq!(pd.get(start), 42);
        assert_eq!(pd.get(start + PAGE_SIZE as u64), 42);
        assert_eq!(pd.get(start + 2 * PAGE_SIZE as u64 + 1234), 42);
        assert_eq!(pd.get(start + len), 0);

        // Unmapping with wrong expected_id leaves it intact.
        pd.unmap_range(start, len, 99);
        assert_eq!(pd.get(start), 42);

        // Unmapping with matching id clears every page.
        pd.unmap_range(start, len, 42);
        assert_eq!(pd.get(start), 0);
        assert_eq!(pd.get(start + PAGE_SIZE as u64), 0);
        assert_eq!(pd.get(start + 2 * PAGE_SIZE as u64), 0);
    }

    #[test]
    fn page_directory_verifies_contiguous_id_across_multi_page_spans() {
        let pd = PageDirectory::new();
        let a = 0x2000_0000u64;
        let b = a + 3 * PAGE_SIZE as u64;
        pd.map_range(a, 2 * PAGE_SIZE as u64, 7);
        pd.map_range(b, PAGE_SIZE as u64, 8);
        // Helper closure matching `contains()` interior-page check.
        let check = |addr: u64, len: u64| -> bool {
            let id = pd.get(addr);
            if id == 0 {
                return false;
            }
            let first = addr >> PAGE_SHIFT;
            let last = (addr + len - 1) >> PAGE_SHIFT;
            (first..=last).all(|p| pd.get(p << PAGE_SHIFT) == id)
        };
        assert!(check(a, 2 * PAGE_SIZE as u64));
        assert!(!check(a, 3 * PAGE_SIZE as u64)); // Middle gap page is 0
        pd.map_range(a + 2 * PAGE_SIZE as u64, PAGE_SIZE as u64, 9);
        assert!(!check(a, 4 * PAGE_SIZE as u64)); // Different id (9/8 vs 7)
    }

    #[test]
    fn page_directory_evict_range_clears_only_overlapping_pages() {
        let pd = PageDirectory::new();
        let base = 0x3000_0000u64;
        pd.map_range(base, 4 * PAGE_SIZE as u64, 15);
        pd.clear_range(base + PAGE_SIZE as u64, 2 * PAGE_SIZE as u64);
        assert_eq!(pd.get(base), 15);
        assert_eq!(pd.get(base + PAGE_SIZE as u64), 0);
        assert_eq!(pd.get(base + 2 * PAGE_SIZE as u64), 0);
        assert_eq!(pd.get(base + 3 * PAGE_SIZE as u64), 15);
    }
}

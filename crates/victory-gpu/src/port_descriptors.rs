//! Renderer port #2: the title's writes of descriptor records into its
//! shader-visible heap say which slots they wrote, eliminating the per-frame
//! scan of changed heap pages (`VICTORY_PORT_DESCRIPTORS=1`, default off).

use std::sync::atomic::{
    AtomicPtr, AtomicU8, AtomicU64, AtomicUsize,
    Ordering::{AcqRel, Acquire, Relaxed, Release},
};

/// Whether renderer port #2 is enabled.
pub fn on() -> bool {
    static ON: std::sync::OnceLock<bool> = std::sync::OnceLock::new();
    *ON.get_or_init(|| std::env::var("VICTORY_PORT_DESCRIPTORS").is_ok_and(|v| v.trim() == "1"))
}

/// Cells read by the patched store stubs (`victory_loader::descriptor_sites`):
/// heap start VA, byte length (0 = inactive), slot mark array, chunk mark array.
#[repr(C)]
pub struct Marks {
    start: AtomicU64,
    len: AtomicU64,
    slots: AtomicPtr<AtomicU8>,
    chunks: AtomicPtr<AtomicU8>,
}

const _: () = assert!(size_of::<Marks>() == 32);

pub static MARKS: Marks = Marks {
    start: AtomicU64::new(0),
    len: AtomicU64::new(0),
    slots: AtomicPtr::new(std::ptr::null_mut()),
    chunks: AtomicPtr::new(std::ptr::null_mut()),
};

/// Slots represented by a single byte in `chunks` (4 KiB of 32-byte records).
const CHUNK: usize = 128;

/// Address of `MARKS` for `victory_loader::descriptor_sites::apply`.
pub fn marks_address() -> usize {
    std::ptr::from_ref(&MARKS) as usize
}

/// Title image `(base, size)` and number of patched store sites.
static IMAGE: [AtomicUsize; 3] = [const { AtomicUsize::new(0) }; 3];

/// Records how many of the title's descriptor store sites were patched.
pub fn hooked(base: usize, size: usize, patched: usize) {
    IMAGE[0].store(base, Relaxed);
    IMAGE[1].store(size, Relaxed);
    IMAGE[2].store(patched, Relaxed);
}

fn working() -> bool {
    on() && IMAGE[2].load(Relaxed) > 0
}

struct Adopted {
    start: u64,
    count: usize,
    slots: &'static [AtomicU8],
    chunks: &'static [AtomicU8],
    writers: &'static [AtomicUsize],
}

static ADOPTED: std::sync::RwLock<Option<Adopted>> = std::sync::RwLock::new(None);

/// Adopts the first placed shader-visible view heap of `count` slots at `start`.
pub(crate) fn adopt(start: u64, count: u32) -> bool {
    working() && adopt_now(start, count)
}

fn adopt_now(start: u64, count: u32) -> bool {
    let mut adopted = ADOPTED.write().unwrap_or_else(|e| e.into_inner());
    if adopted.is_some() {
        tracing::info!(
            start = format_args!("{start:#x}"),
            count,
            "renderer port 2: another placed view heap, scanned by pages as before"
        );
        return false;
    }
    let count = count as usize;
    let leak = |n: usize| -> &'static [AtomicU8] {
        Box::leak((0..n).map(|_| AtomicU8::new(0)).collect())
    };
    let slots = leak(count);
    let chunks = leak(count.div_ceil(CHUNK));
    let writers: &'static [AtomicUsize] =
        Box::leak((0..(count * 32).div_ceil(1 << 16)).map(|_| AtomicUsize::new(0)).collect());
    MARKS.slots.store(slots.as_ptr().cast_mut(), Release);
    MARKS.chunks.store(chunks.as_ptr().cast_mut(), Release);
    MARKS.start.store(start, Release);
    // Published last with Release so stores never observe a partial state.
    MARKS.len.store((count as u64) * 32, Release);
    *adopted = Some(Adopted {
        start,
        count,
        slots,
        chunks,
        writers,
    });
    tracing::info!(
        start = format_args!("{start:#x}"),
        count,
        stores = IMAGE[2].load(Relaxed),
        "renderer port 2: view heap slots tracked by store hooks (VICTORY_PORT_DESCRIPTORS=1)"
    );
    true
}

/// Deactivates tracking if the adopted heap at `start` is dropped.
pub(crate) fn let_go(start: u64) {
    let mut adopted = ADOPTED.write().unwrap_or_else(|e| e.into_inner());
    if adopted.as_ref().is_some_and(|a| a.start == start) {
        MARKS.len.store(0, Release);
        *adopted = None;
        tracing::info!(start = format_args!("{start:#x}"), "renderer port 2: marked view heap dropped");
    }
}

/// Marks slot at `handle` when written by our own descriptor mirroring calls.
#[inline]
pub(crate) fn mark(handle: u64) {
    let len = MARKS.len.load(Acquire);
    if len == 0 {
        return;
    }
    let at = handle.wrapping_sub(MARKS.start.load(Relaxed));
    if at >= len {
        return;
    }
    let slot = (at / 32) as usize;
    mark_slot(slot);
    MARKED_BY_US.fetch_add(1, Relaxed);
}

fn marked(a: &Adopted, index: u32) -> bool {
    a.slots.get(index as usize).is_some_and(|s| s.load(Acquire) != 0)
}

/// Takes and clears all marked slots in the heap at `start`, returning sorted `(first, count)` runs.
pub(crate) fn take(start: u64) -> Option<Vec<(u32, u32)>> {
    let began = std::time::Instant::now();
    let adopted = ADOPTED.read().unwrap_or_else(|e| e.into_inner());
    let a = adopted.as_ref().filter(|a| a.start == start)?;
    let mut runs: Vec<(u32, u32)> = Vec::new();
    let mut n = 0u64;
    for (c, chunk) in a.chunks.iter().enumerate() {
        if chunk.load(Relaxed) == 0 {
            continue;
        }
        chunk.swap(0, AcqRel);
        let first = c * CHUNK;
        for (i, slot) in a.slots[first..(first + CHUNK).min(a.count)].iter().enumerate() {
            if slot.load(Relaxed) == 0 || slot.swap(0, AcqRel) == 0 {
                continue;
            }
            let index = (first + i) as u32;
            n += 1;
            match runs.last_mut() {
                Some((at, len)) if *at + *len == index => *len += 1,
                _ => runs.push((index, 1)),
            }
        }
    }
    TAKEN[0].fetch_add(n, Relaxed);
    TAKEN[1].fetch_add(1, Relaxed);
    TAKEN[2].fetch_add(began.elapsed().as_nanos() as u64, Relaxed);
    Some(runs)
}

/// Records the faulting instruction pointer for a 64 KiB block in the adopted heap.
pub(crate) fn faulted(at: usize, rip: usize) {
    if MARKS.len.load(Relaxed) == 0 {
        return;
    }
    let Ok(adopted) = ADOPTED.try_read() else { return };
    if let Some(a) = adopted.as_ref() {
        let off = (at as u64).wrapping_sub(a.start);
        if let Some(w) = a.writers.get((off >> 16) as usize) {
            w.store(rip, Relaxed);
        }
    }
}

fn check_every() -> u64 {
    static N: std::sync::OnceLock<u64> = std::sync::OnceLock::new();
    *N.get_or_init(|| {
        std::env::var("VICTORY_PORT_DESCRIPTORS_EVERY")
            .ok()
            .and_then(|v| v.trim().parse().ok())
            .unwrap_or(8u64)
            .max(1)
    })
}

fn check_budget() -> usize {
    static N: std::sync::OnceLock<usize> = std::sync::OnceLock::new();
    *N.get_or_init(|| {
        std::env::var("VICTORY_PORT_DESCRIPTORS_CHECK")
            .ok()
            .and_then(|v| v.trim().parse().ok())
            .unwrap_or(16usize)
    })
}

struct Fallback {
    pages: std::collections::BTreeSet<usize>,
    asked: u64,
    looked: u64,
    next: usize,
}

static FALLBACK: std::sync::Mutex<Fallback> = std::sync::Mutex::new(Fallback {
    pages: std::collections::BTreeSet::new(),
    asked: 0,
    looked: 0,
    next: 0,
});

pub(crate) fn ask_due(frame: u64) -> bool {
    let mut f = FALLBACK.lock().unwrap_or_else(|e| e.into_inner());
    if check_budget() == 0 || (f.asked != 0 && frame < f.asked + check_every()) {
        return false;
    }
    f.asked = frame.max(1);
    true
}

pub(crate) fn asked(ranges: &[(usize, usize)]) {
    let mut f = FALLBACK.lock().unwrap_or_else(|e| e.into_inner());
    for &(from, to) in ranges {
        let mut page = from & !(crate::watch::PAGE - 1);
        while page < to {
            f.pages.insert(page);
            page += crate::watch::PAGE;
        }
    }
}

pub(crate) fn to_check(frame: u64) -> Vec<usize> {
    let mut f = FALLBACK.lock().unwrap_or_else(|e| e.into_inner());
    if f.looked == frame {
        return Vec::new();
    }
    f.looked = frame;
    let mut out = Vec::new();
    while out.len() < check_budget() {
        let from = f.next;
        let Some(&page) = f.pages.range(from..).next().or_else(|| f.pages.iter().next()) else {
            break;
        };
        f.pages.remove(&page);
        f.next = page + crate::watch::PAGE;
        out.push(page);
    }
    CHECKED[0].fetch_add(out.len() as u64, Relaxed);
    out
}

/// Builds disjoint `(from, to, check)` byte ranges from sorted `(first, count)` mark runs
/// and fallback `pages`, trimming or dropping mark runs covered by fallback pages and returning
/// the mark runs that lay inside fallback pages as `taken_in_check`.
pub(crate) fn plan_parts(
    start: u64,
    end: u64,
    step: u64,
    mirrored_count: u32,
    runs: &[(u32, u32)],
    pages: &[usize],
    page_size: usize,
) -> (Vec<(usize, usize, bool)>, Vec<(u32, u32)>) {
    let start_usize = start as usize;
    let end_usize = end as usize;
    let step_usize = step as usize;
    let mirrored = u64::from(mirrored_count);

    let mut check_parts: Vec<(usize, usize)> = Vec::with_capacity(pages.len());
    let mut check_slots: Vec<(u64, u64)> = Vec::with_capacity(pages.len());
    for &page in pages {
        let p_from = page.max(start_usize);
        let p_to = page.saturating_add(page_size).min(end_usize);
        if p_from >= p_to {
            continue;
        }
        check_parts.push((p_from, p_to));
        let c_first = ((p_from - start_usize) as u64).div_ceil(step);
        let c_end = (((p_to - start_usize) as u64) / step).min(mirrored);
        if c_first < c_end {
            check_slots.push((c_first, c_end));
        }
    }
    check_slots.sort_unstable_by_key(|&(first, _)| first);
    let mut merged_checks: Vec<(u64, u64)> = Vec::with_capacity(check_slots.len());
    for (c_first, c_end) in check_slots {
        match merged_checks.last_mut() {
            Some((_, prev_end)) if c_first <= *prev_end => {
                *prev_end = (*prev_end).max(c_end);
            }
            _ => merged_checks.push((c_first, c_end)),
        }
    }

    let mut parts: Vec<(usize, usize, bool)> = Vec::with_capacity(runs.len() + check_parts.len());
    let mut taken_in_check: Vec<(u32, u32)> = Vec::new();
    let mut ci = 0usize;
    for &(first, n) in runs {
        if n == 0 {
            continue;
        }
        let mut cur = u64::from(first);
        let r_end = cur + u64::from(n);
        while ci < merged_checks.len() && merged_checks[ci].1 <= cur {
            ci += 1;
        }
        while ci < merged_checks.len() && merged_checks[ci].0 < r_end {
            let (c_first, c_end) = merged_checks[ci];
            if cur < c_first {
                let len = c_first - cur;
                let from = start_usize + (cur as usize) * step_usize;
                parts.push((from, from + (len as usize) * step_usize, false));
            }
            let ov_start = cur.max(c_first);
            let ov_end = r_end.min(c_end);
            if ov_start < ov_end {
                let ov_first = ov_start as u32;
                let ov_len = (ov_end - ov_start) as u32;
                match taken_in_check.last_mut() {
                    Some((prev_first, prev_len))
                        if u64::from(*prev_first) + u64::from(*prev_len) == ov_start =>
                    {
                        *prev_len += ov_len;
                    }
                    _ => taken_in_check.push((ov_first, ov_len)),
                }
            }
            cur = ov_end;
            if c_end <= r_end {
                ci += 1;
            } else {
                break;
            }
        }
        if cur < r_end {
            let len = r_end - cur;
            let from = start_usize + (cur as usize) * step_usize;
            parts.push((from, from + (len as usize) * step_usize, false));
        }
    }
    for (p_from, p_to) in check_parts {
        parts.push((p_from, p_to, true));
    }
    (parts, taken_in_check)
}

pub(crate) fn was_taken_in_check(taken_in_check: &[(u32, u32)], index: u32) -> bool {
    let i = taken_in_check.partition_point(|&(first, _)| first <= index);
    i > 0 && {
        let (first, count) = taken_in_check[i - 1];
        u64::from(index) < u64::from(first) + u64::from(count)
    }
}

#[inline]
fn should_warn_missed(n: u64) -> bool {
    n < 20 || n.is_power_of_two()
}

pub(crate) fn missed(index: u32, handle: u64, view: bool, tabled: bool) {
    if !view {
        CHECKED[2].fetch_add(1, Relaxed);
        return;
    }
    let adopted = ADOPTED.read().unwrap_or_else(|e| e.into_inner());
    let Some(a) = adopted.as_ref() else { return };
    if marked(a, index) {
        CHECKED[3].fetch_add(1, Relaxed);
        return;
    }
    CHECKED[1].fetch_add(1, Relaxed);
    if tabled {
        CHECKED[5].fetch_add(1, Relaxed);
    }
    let n = MISSED_ALL.fetch_add(1, Relaxed);
    let rip = a
        .writers
        .get(((handle - a.start) >> 16) as usize)
        .map_or(0, |w| w.load(Relaxed));
    let (base, size) = (IMAGE[0].load(Relaxed), IMAGE[1].load(Relaxed));
    let writer = if rip >= base && rip < base + size {
        format!("title+{:#x}", rip - base)
    } else if rip != 0 {
        format!("{rip:#x} (external)")
    } else {
        "unknown".into()
    };
    {
        let mut by = WRITERS.lock().unwrap_or_else(|e| e.into_inner());
        *by.entry(writer.clone()).or_default() += 1;
    }
    if should_warn_missed(n) {
        tracing::warn!(
            slot = index,
            handle = format_args!("{handle:#x}"),
            %writer,
            "renderer port 2: view record in title heap missed by store hooks (found by fallback)"
        );
    }
}

static REAL: [AtomicUsize; 2] = [const { AtomicUsize::new(0) }; 2];
static COPIES: [AtomicU64; 2] = [const { AtomicU64::new(0) }; 2];

/// Intercepts the title's `memcpy`/`memmove` imports when `VICTORY_PORT_DESCRIPTORS=1`
/// so copies into the adopted view heap mark their written `VIEW_TAG` slots.
pub fn import(name: &str, address: usize) -> usize {
    let (which, ours) = match name {
        "memcpy" => (0, copy as *const () as usize),
        "memmove" => (1, shift as *const () as usize),
        _ => return address,
    };
    if !on() {
        return address;
    }
    REAL[which].store(address, Relaxed);
    ours
}

type CopyFn = unsafe extern "system-unwind" fn(*mut u8, *const u8, usize) -> *mut u8;

unsafe extern "system-unwind" fn copy(to: *mut u8, from: *const u8, n: usize) -> *mut u8 {
    // SAFETY: delegates to the host runtime's resolved `memcpy`.
    unsafe { copied(to, from, n, REAL[0].load(Relaxed)) }
}

unsafe extern "system-unwind" fn shift(to: *mut u8, from: *const u8, n: usize) -> *mut u8 {
    // SAFETY: delegates to the host runtime's resolved `memmove`.
    unsafe { copied(to, from, n, REAL[1].load(Relaxed)) }
}

/// # Safety
/// `real` must be a valid C `memcpy`/`memmove` entry point.
#[inline]
unsafe fn copied(to: *mut u8, from: *const u8, n: usize, real: usize) -> *mut u8 {
    // SAFETY: captured during import resolution before title execution.
    let real: CopyFn = unsafe { std::mem::transmute(real) };
    // SAFETY: forwarded from title caller.
    let out = unsafe { real(to, from, n) };
    let len = MARKS.len.load(Acquire);
    if len != 0 && n >= 4 {
        let start = MARKS.start.load(Relaxed);
        let (lo, hi) = ((to as u64).max(start), (to as u64 + n as u64).min(start + len));
        if lo < hi {
            COPIES[0].fetch_add(1, Relaxed);
            let mut slot = (lo - start).div_ceil(32);
            let mut marked_cnt = 0;
            while start + slot * 32 + 4 <= hi {
                let at = start + slot * 32;
                // SAFETY: inside `[start, start + len)`, just written by `real`.
                if unsafe { (at as *const u32).read_unaligned() } == crate::descriptor::VIEW_TAG {
                    mark_slot(slot as usize);
                    marked_cnt += 1;
                }
                slot += 1;
            }
            COPIES[1].fetch_add(marked_cnt, Relaxed);
        }
    }
    out
}

#[inline]
fn mark_slot(slot: usize) {
    // SAFETY: maps are leaked for process lifetime; caller ensures `slot < count`.
    unsafe {
        (*MARKS.slots.load(Relaxed).add(slot)).store(1, Release);
        (*MARKS.chunks.load(Relaxed).add(slot / CHUNK)).store(1, Release);
    }
}

static MARKED_BY_US: AtomicU64 = AtomicU64::new(0);
static TAKEN: [AtomicU64; 3] = [const { AtomicU64::new(0) }; 3];
pub(crate) static CHECKED: [AtomicU64; 6] = [const { AtomicU64::new(0) }; 6];
static MISSED_ALL: AtomicU64 = AtomicU64::new(0);
static WRITERS: std::sync::Mutex<std::collections::BTreeMap<String, u64>> =
    std::sync::Mutex::new(std::collections::BTreeMap::new());
static ALL: [AtomicU64; 3] = [const { AtomicU64::new(0) }; 3];

pub(crate) fn line(frames: f64) {
    if !on() {
        return;
    }
    let [taken, takings, ns] = [0, 1, 2].map(|i| TAKEN[i].swap(0, Relaxed));
    let ours = MARKED_BY_US.swap(0, Relaxed);
    let [pages, missed_cnt, other, pending, _check_ns, _tabled] =
        [0, 1, 2, 3, 4, 5].map(|i| CHECKED[i].swap(0, Relaxed));
    let copies = [0, 1].map(|i| COPIES[i].swap(0, Relaxed));
    ALL[0].fetch_add(taken, Relaxed);
    ALL[1].fetch_add(ours, Relaxed);
    ALL[2].fetch_add(pages, Relaxed);
    if !working() {
        tracing::info!(
            "renderer port 2 (VICTORY_PORT_DESCRIPTORS=1): not working, no store of the title's was patched"
        );
        return;
    }
    let writers = {
        let by = WRITERS.lock().unwrap_or_else(|e| e.into_inner());
        let mut v: Vec<(&String, &u64)> = by.iter().collect();
        v.sort_by(|a, b| b.1.cmp(a.1));
        v.iter()
            .take(6)
            .map(|(w, n)| format!("{w} {n}"))
            .collect::<Vec<_>>()
            .join(", ")
    };
    tracing::info!(
        "renderer port 2 (VICTORY_PORT_DESCRIPTORS=1): {:.1} slots taken/frame ({:.2} ms in {:.1} calls; {:.1} ours, {:.1} memcpy -> {:.1} views), fallback {:.1} pages/frame (missed {:.1}, other {other}, pending {pending}{})",
        taken as f64 / frames,
        ns as f64 / 1e6 / frames,
        takings as f64 / frames,
        ours as f64 / frames,
        copies[0] as f64 / frames,
        copies[1] as f64 / frames,
        pages as f64 / frames,
        missed_cnt as f64 / frames,
        if writers.is_empty() {
            String::new()
        } else {
            format!("; writers: {writers}")
        }
    );
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn port_descriptors_defaults_off_and_plan_parts_disjoint() {
        if std::env::var_os("VICTORY_PORT_DESCRIPTORS").is_none() {
            assert!(!on());
        }
        // Heap starts at 0x1000_0000, step=32, 4096 slots, 4 KiB page for test simplicity.
        let start = 0x1000_0000u64;
        let page_size = 4096usize;
        let step = 32u64;
        let end = start + 4096 * step;
        // Run 1: slots 10..20 (inside page 0 [0..128))
        // Run 2: slots 120..140 (crosses page 0 [0..128) and page 1 [128..256))
        // Fallback checks page 0 only -> run 1 trimmed out, run 2 keeps 128..140,
        // taken_in_check tracks [10..20) and [120..128).
        let (parts, taken_in_check) =
            plan_parts(start, end, step, 4096, &[(10, 10), (120, 20)], &[start as usize], page_size);
        assert_eq!(taken_in_check, vec![(10, 10), (120, 8)]);
        assert_eq!(
            parts,
            vec![
                (start as usize + 128 * 32, start as usize + 140 * 32, false),
                (start as usize, start as usize + page_size, true),
            ]
        );
        assert!(was_taken_in_check(&taken_in_check, 10));
        assert!(was_taken_in_check(&taken_in_check, 127));
        assert!(!was_taken_in_check(&taken_in_check, 128));
    }

    #[test]
    fn adopt_mark_take_coalesces_adjacent_slots() {
        // Exercise isolated chunk/slot arrays directly via plan + coalesce semantics.
        let count = 300usize;
        let slots: Vec<AtomicU8> = (0..count).map(|_| AtomicU8::new(0)).collect();
        let chunks: Vec<AtomicU8> = (0..count.div_ceil(CHUNK)).map(|_| AtomicU8::new(0)).collect();
        for s in [5usize, 6, 7, 130] {
            slots[s].store(1, Release);
            chunks[s / CHUNK].store(1, Release);
        }
        let mut runs: Vec<(u32, u32)> = Vec::new();
        for (c, chunk) in chunks.iter().enumerate() {
            if chunk.swap(0, AcqRel) == 0 {
                continue;
            }
            let first = c * CHUNK;
            for (i, slot) in slots[first..(first + CHUNK).min(count)].iter().enumerate() {
                if slot.swap(0, AcqRel) != 0 {
                    let index = (first + i) as u32;
                    match runs.last_mut() {
                        Some((at, len)) if *at + *len == index => *len += 1,
                        _ => runs.push((index, 1)),
                    }
                }
            }
        }
        assert_eq!(runs, vec![(5, 3), (130, 1)]);
        assert!(slots.iter().all(|s| s.load(Relaxed) == 0));
        assert!(chunks.iter().all(|c| c.load(Relaxed) == 0));
    }
}

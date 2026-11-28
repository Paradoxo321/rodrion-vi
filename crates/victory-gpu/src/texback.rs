//! Textures shaders write that the title's own code then reads on the CPU.
//! On the console the CPU and the GPU share memory, so what a compute pass
//! stores into a texture is in title memory for the CPU to read. Here it stays
//! in the texture's host copy. The title's ocean is one: its wave passes write
//! a 256x256 height map (R32_FLOAT) and a displacement map (R32G32_FLOAT), and
//! its CPU code samples both, which is what boats float on; it read memory
//! nothing had written (run rw1, `VICTORY_READ_WATCH=1`: about 30 places in
//! the title read those two kinds), and boats sank.
//!
//! For textures of the kinds in `VICTORY_TEXTURE_BACK` (comma-separated
//! `<width>x<height>f<format>`; `0` for none; by default the kinds the read
//! watch found the title reading), a list in which shaders write one copies it
//! into a read-back buffer of ours when it closes, and once the list has run
//! the texels are tiled into the texture's title memory in the console's
//! layout, as the console's GPU would have left them.
//!
//! shortcut: by kind, not by texture: textures of those kinds the title never
//! reads are copied back too (about a megabyte per such list). The copy shows
//! what the list's last write left; a title read in between sees the frame
//! before, as it would before the console's GPU has run.

use std::collections::HashMap;
use std::sync::{Mutex, OnceLock};
use std::sync::atomic::{AtomicU64, Ordering};

use windows::Win32::Graphics::Direct3D12::*;

use crate::object::This;

/// The kinds copied back: (width, height, format).
fn kinds() -> &'static [(u64, u32, u32)] {
    static KINDS: OnceLock<Vec<(u64, u32, u32)>> = OnceLock::new();
    KINDS.get_or_init(|| {
        const DEFAULT: &str = "256x256f41,256x256f16,64x64f16,128x128f36";
        let list = std::env::var("VICTORY_TEXTURE_BACK").unwrap_or_else(|_| DEFAULT.to_owned());
        let kinds: Vec<(u64, u32, u32)> = list
            .split(',')
            .filter_map(|k| {
                let (size, format) = k.trim().split_once('f')?;
                let (w, h) = size.split_once('x')?;
                Some((w.parse().ok()?, h.parse().ok()?, format.parse().ok()?))
            })
            .collect();
        if !kinds.is_empty() {
            tracing::info!(?kinds, "textures of these kinds that shaders write are copied back into title memory (VICTORY_TEXTURE_BACK)");
        }
        kinds
    })
}

/// Whether title texture `resource` is of a kind copied back.
pub(crate) fn wanted(resource: This) -> bool {
    let kinds = kinds();
    !kinds.is_empty()
        && crate::resource::texture_kind(resource).is_some_and(|k| kinds.contains(&k))
}

/// A texture's copy into a read-back buffer, recorded into a list, and where
/// its texels go once the list has run.
pub(crate) struct Back {
    buffer: ID3D12Resource,
    capacity: u64,
    footprints: Vec<D3D12_PLACED_SUBRESOURCE_FOOTPRINT>,
    rows: Vec<u32>,
    mips: u32,
    layout: victory_formats::texture::Layout,
    /// The texture's title memory and its layout's bytes.
    at: usize,
    size: usize,
    /// Snapshot of `[at, at + size)` taken when the readback was recorded.
    /// Before landing, we check that title memory is still either `before` or
    /// our own previous landing — preventing stale readbacks from clobbering
    /// reallocated title heap records (e.g. `0xc0000005 at title+0x4e9b54a`).
    before: Vec<u8>,
}

impl Back {
    pub(crate) fn into_buffer(self) -> (u64, ID3D12Resource) {
        (self.capacity, self.buffer)
    }
}

/// Maximum number of landed texture addresses remembered for the untouched check.
const LANDED_CAP: usize = 256;

/// Last bytes we landed at each title address, so repeated ocean readbacks to
/// the same address recognize our own previous writes.
static LANDED: Mutex<Option<HashMap<usize, Vec<u8>>>> = Mutex::new(None);

/// Readbacks skipped because the title modified or reused the target memory
/// between recording and landing.
static SKIPPED: AtomicU64 = AtomicU64::new(0);

/// Returns `true` if every 8-byte word (and trailing bytes) of `current` still
/// matches either `before` (title memory when recorded) or `ours` (our own
/// previous landing at the same address). If the title reallocated that memory
/// and wrote anything else, returns `false` so we never overwrite live title data.
fn untouched(current: &[u8], before: &[u8], ours: Option<&[u8]>) -> bool {
    if current.len() != before.len() {
        return false;
    }
    let ours = ours.filter(|o| o.len() == current.len());
    let mut i = 0usize;
    let n = current.len();
    while i + 8 <= n {
        let cur = &current[i..i + 8];
        if cur != &before[i..i + 8] && ours.is_none_or(|o| cur != &o[i..i + 8]) {
            return false;
        }
        i += 8;
    }
    while i < n {
        if current[i] != before[i] && ours.is_none_or(|o| current[i] != o[i]) {
            return false;
        }
        i += 1;
    }
    true
}

/// Records into `list` the copy of `texture` (title resource `resource`'s
/// host copy, in the copy-source state) into a read-back buffer.
pub(crate) fn record(list: &ID3D12GraphicsCommandList, resource: This, texture: &ID3D12Resource) -> Option<Back> {
    let host = crate::host::host()?;
    let (layout, at, size) = crate::resource::title_texture(resource)?;
    let mut before = vec![0u8; size];
    if !crate::host::read_into(at as *const u8, &mut before) {
        return None;
    }
    // SAFETY: a live texture.
    let desc = unsafe { texture.GetDesc() };
    let mips = u32::from(desc.MipLevels.max(1));
    let subresources = mips * u32::from(desc.DepthOrArraySize.max(1));
    let n = subresources as usize;
    let mut footprints = vec![D3D12_PLACED_SUBRESOURCE_FOOTPRINT::default(); n];
    let mut rows = vec![0u32; n];
    let mut total = 0u64;
    // SAFETY: out arrays of `n` entries.
    unsafe {
        host.device.GetCopyableFootprints(
            &desc,
            0,
            subresources,
            0,
            Some(footprints.as_mut_ptr()),
            Some(rows.as_mut_ptr()),
            None,
            Some(&mut total),
        )
    };
    let (capacity, buffer) = host.acquire_readback(total)?;
    for (i, footprint) in footprints.iter().enumerate() {
        let to = D3D12_TEXTURE_COPY_LOCATION {
            // SAFETY: a borrowed pointer the location never releases.
            pResource: unsafe { std::mem::transmute_copy(&buffer) },
            Type: D3D12_TEXTURE_COPY_TYPE_PLACED_FOOTPRINT,
            Anonymous: D3D12_TEXTURE_COPY_LOCATION_0 { PlacedFootprint: *footprint },
        };
        let from = D3D12_TEXTURE_COPY_LOCATION {
            // SAFETY: as above.
            pResource: unsafe { std::mem::transmute_copy(texture) },
            Type: D3D12_TEXTURE_COPY_TYPE_SUBRESOURCE_INDEX,
            Anonymous: D3D12_TEXTURE_COPY_LOCATION_0 { SubresourceIndex: i as u32 },
        };
        // SAFETY: an open list; the texture is in the copy-source state.
        unsafe { list.CopyTextureRegion(&to, 0, 0, 0, &from, None) };
    }
    if COPIED.fetch_add(1, Ordering::Relaxed) == 0 {
        tracing::info!(width = desc.Width, height = desc.Height, format = desc.Format.0, swizzle = layout.desc.swizzle.0, at = format_args!("{at:#x}"), "a texture shaders wrote is copied back into title memory, the first (VICTORY_TEXTURE_BACK)");
    }
    Some(Back { buffer, capacity, footprints, rows, mips, layout, at, size, before })
}

/// Textures copied back since the start.
pub(crate) static COPIED: AtomicU64 = AtomicU64::new(0);

/// Once the list that recorded `back` has run: its texels, tiled into the
/// title's layout, into the texture's title memory.
pub(crate) fn land(back: &Back) {
    let mut tiled = vec![0u8; back.size];
    // Read current title memory safely; if unmapped/freed since record, skip!
    if !crate::host::read_into(back.at as *const u8, &mut tiled) {
        let skipped = SKIPPED.fetch_add(1, Ordering::Relaxed) + 1;
        if skipped.is_power_of_two() {
            tracing::warn!(
                at = format_args!("{:#x}", back.at),
                size = back.size,
                skipped,
                "texback: skipped landing because title memory is no longer readable"
            );
        }
        return;
    }
    {
        let guard = LANDED.lock().unwrap_or_else(|e| e.into_inner());
        let ours = guard.as_ref().and_then(|m| m.get(&back.at)).map(Vec::as_slice);
        if !untouched(&tiled, &back.before, ours) {
            let skipped = SKIPPED.fetch_add(1, Ordering::Relaxed) + 1;
            if skipped.is_power_of_two() {
                tracing::warn!(
                    at = format_args!("{:#x}", back.at),
                    size = back.size,
                    skipped,
                    "texback: skipped landing because title modified/reused memory since record"
                );
            }
            return;
        }
    }
    let mut data = std::ptr::null_mut();
    // SAFETY: our read-back buffer, written by the list that has run.
    unsafe {
        if back.buffer.Map(0, None, Some(&mut data)).is_err() || data.is_null() {
            return;
        }
    }
    for (i, (footprint, &rows)) in back.footprints.iter().zip(&back.rows).enumerate() {
        let (mip, slice) = (i as u32 % back.mips, i as u32 / back.mips);
        let f = footprint.Footprint;
        let pitch = f.RowPitch as usize;
        let len = pitch * rows as usize * f.Depth as usize;
        // SAFETY: the subresource's part of the mapped buffer.
        let linear = unsafe { std::slice::from_raw_parts(data.cast::<u8>().add(footprint.Offset as usize), len) };
        if let Err(e) = back.layout.tile(&mut tiled, mip, slice, linear, pitch, pitch * rows as usize) {
            static ONCE: std::sync::Once = std::sync::Once::new();
            ONCE.call_once(|| tracing::warn!(?e, mip, slice, swizzle = back.layout.desc.swizzle.0, "a texture copied back could not be tiled"));
            // SAFETY: mapped above.
            unsafe { back.buffer.Unmap(0, None) };
            return;
        }
    }
    // SAFETY: mapped above.
    unsafe { back.buffer.Unmap(0, None) };
    crate::host::copy_mapped(back.at as *mut u8, tiled.as_ptr(), back.size, true);
    let mut guard = LANDED.lock().unwrap_or_else(|e| e.into_inner());
    let map = guard.get_or_insert_with(HashMap::new);
    if map.len() >= LANDED_CAP && !map.contains_key(&back.at) {
        map.clear();
    }
    map.insert(back.at, tiled);
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn untouched_accepts_before_or_ours_and_rejects_title_reuse() {
        let before = vec![0u8; 32];
        let mut ours = vec![0u8; 32];
        ours[8..16].copy_from_slice(&0x1122_3344_5566_7788u64.to_le_bytes());

        // Unchanged from before -> ok
        assert!(untouched(&before, &before, None));
        // Matches our previous landing -> ok
        assert!(untouched(&ours, &before, Some(&ours)));
        // Mix of before + ours words -> ok
        let mut mix = before.clone();
        mix[8..16].copy_from_slice(&ours[8..16]);
        assert!(untouched(&mix, &before, Some(&ours)));

        // Title reallocated and wrote a pointer/fence record -> REJECT!
        let mut reused = before.clone();
        reused[16..24].copy_from_slice(&0xDEAD_BEEF_CAFE_BABEu64.to_le_bytes());
        assert!(!untouched(&reused, &before, Some(&ours)));
    }
}

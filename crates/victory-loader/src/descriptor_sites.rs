//! Renderer port #2 (`VICTORY_PORT_DESCRIPTORS=1`, consumed by `victory_gpu::port_descriptors`):
//! patches the title's six `vmovups` descriptor record store sites in `game_scarlett_master.exe`
//! (`1.0.2.1`) to set byte marks for the written slot and its 128-slot chunk.

/// Length in bytes of the `Marks` control struct (`start`, `len`, `slots`, `chunks`).
pub const MARKS_LEN: usize = 32;
const STUBS_LEN: usize = 64 << 10;

fn jump(at: usize, to: usize) -> Option<[u8; 5]> {
    let rel = i32::try_from(to as i64 - (at as i64 + 5)).ok()?;
    let [a, b, c, d] = rel.to_le_bytes();
    Some([0xe9, a, b, c, d])
}

fn near(at: usize) -> Option<usize> {
    use windows_sys::Win32::System::Memory::{
        MEM_COMMIT, MEM_RESERVE, PAGE_EXECUTE_READWRITE, VirtualAlloc,
    };
    let at = at & !0xffff;
    (0x10_0000..0x7000_0000)
        .step_by(0x10_0000)
        .flat_map(|d| [at.checked_sub(d), at.checked_add(d)])
        .flatten()
        .find_map(|place| {
            // SAFETY: probes free virtual memory near `at` for RWX stub allocation.
            let got = unsafe {
                VirtualAlloc(
                    place as *const _,
                    STUBS_LEN,
                    MEM_COMMIT | MEM_RESERVE,
                    PAGE_EXECUTE_READWRITE,
                )
            } as usize;
            (got != 0).then_some(got)
        })
}

/// Byte-checked descriptor store site in the title image.
pub struct Site {
    pub window: usize,
    pub store: usize,
    pub len: usize,
    pub bytes: &'static [u8],
}

/// The six record stores of the table fillers (`game_scarlett_master.exe` 1.0.2.1, image offsets).
pub const SITES: [Site; 6] = [
    // +0x4d9efd0, loop 1: [rcx+rsi]
    Site {
        window: 0x4d9f04f,
        store: 10,
        len: 5,
        bytes: &[
            0x81, 0xe1, 0xe0, 0x7f, 0x00, 0x00, 0xc5, 0xfc, 0x10, 0x00, 0xc5, 0xfc, 0x11, 0x04,
            0x31, 0x0f, 0xb6, 0x47, 0x0b, 0x39, 0xc5,
        ],
    },
    // loop 2: [rcx+rsi]
    Site {
        window: 0x4d9f10d,
        store: 10,
        len: 5,
        bytes: &[
            0x81, 0xe1, 0xe0, 0x7f, 0x00, 0x00, 0xc5, 0xfc, 0x10, 0x00, 0xc5, 0xfc, 0x11, 0x04,
            0x31, 0x0f, 0xb6, 0x47, 0x0f, 0x41, 0x39, 0xc5,
        ],
    },
    // loop 3: [r9+rsi]
    Site {
        window: 0x4d9f19c,
        store: 12,
        len: 6,
        bytes: &[
            0x41, 0x81, 0xe1, 0xe0, 0x7f, 0x00, 0x00, 0xc4, 0xc1, 0x7c, 0x10, 0x02, 0xc4, 0xc1,
            0x7c, 0x11, 0x04, 0x31, 0x44, 0x0f, 0xb6, 0x4f, 0x0d, 0x44, 0x39, 0xc8,
        ],
    },
    // +0x4eec8e0, loop 1: [r9+r8]
    Site {
        window: 0x4eec95d,
        store: 11,
        len: 6,
        bytes: &[
            0x41, 0x81, 0xe1, 0xe0, 0x7f, 0x00, 0x00, 0xc5, 0xfc, 0x10, 0x00, 0xc4, 0x81, 0x7c,
            0x11, 0x04, 0x01, 0x0f, 0xb6, 0x42, 0x0b, 0x39, 0xc5,
        ],
    },
    // loop 2: [rdi+r8]
    Site {
        window: 0x4eeca08,
        store: 10,
        len: 6,
        bytes: &[
            0x81, 0xe7, 0xe0, 0x7f, 0x00, 0x00, 0xc5, 0xfc, 0x10, 0x06, 0xc4, 0xa1, 0x7c, 0x11,
            0x04, 0x07, 0x0f, 0xb6, 0x72, 0x0d, 0x39, 0xf0,
        ],
    },
    // loop 3: [r10+r8]
    Site {
        window: 0x4eeca82,
        store: 11,
        len: 6,
        bytes: &[
            0x41, 0x81, 0xe2, 0xe0, 0x7f, 0x00, 0x00, 0xc5, 0xfc, 0x10, 0x00, 0xc4, 0x81, 0x7c,
            0x11, 0x04, 0x02, 0x0f, 0xb6, 0x42, 0x0f, 0x41, 0x39, 0xc6,
        ],
    },
];

/// Emits `lea rax, [base+index]` matching `vmovups [base+index], ymm0`.
fn lea_of(store: &[u8]) -> Option<[u8; 4]> {
    let (x, b, op_at) = match *store.first()? {
        0xc5 => (false, false, 2),
        0xc4 => {
            let p = *store.get(1)?;
            if p & 0x1f != 1 {
                return None;
            }
            (p & 0x40 == 0, p & 0x20 == 0, 3)
        }
        _ => return None,
    };
    let (op, modrm, sib) = (*store.get(op_at)?, *store.get(op_at + 1)?, *store.get(op_at + 2)?);
    if op != 0x11 || modrm != 0x04 || store.len() != op_at + 3 {
        return None;
    }
    if sib & 7 == 5 || (sib & 7 == 4 && !b) || (sib >> 3 & 7 == 4 && !x) {
        return None;
    }
    Some([0x48 | u8::from(x) << 1 | u8::from(b), 0x8d, 0x04, sib])
}

fn stub(store: &[u8], at: usize, to: usize, marks: usize) -> Option<Vec<u8>> {
    let lea = lea_of(store)?;
    let mut out = store.to_vec();
    out.push(0x50); // push rax
    out.extend(lea); // lea rax, [base+index]
    out.extend([0x52, 0x51]); // push rdx ; push rcx
    out.extend([0x48, 0xba]); // mov rdx, marks
    out.extend((marks as u64).to_le_bytes());
    out.extend([0x48, 0x2b, 0x02]); // sub rax, [rdx]
    out.extend([0x48, 0x3b, 0x42, 0x08]); // cmp rax, [rdx+8]
    out.extend([0x73, 0x18]); // jae past the marks
    out.extend([0x48, 0xc1, 0xe8, 0x05]); // shr rax, 5: slot index
    out.extend([0x48, 0x8b, 0x4a, 0x10]); // mov rcx, [rdx+16]
    out.extend([0xc6, 0x04, 0x01, 0x01]); // mov byte [rcx+rax], 1
    out.extend([0x48, 0xc1, 0xe8, 0x07]); // shr rax, 7: chunk index
    out.extend([0x48, 0x8b, 0x4a, 0x18]); // mov rcx, [rdx+24]
    out.extend([0xc6, 0x04, 0x01, 0x01]); // mov byte [rcx+rax], 1
    out.extend([0x59, 0x5a, 0x58]); // pop rcx ; pop rdx ; pop rax
    let back = jump(to + out.len(), at + store.len())?;
    out.extend(back);
    Some(out)
}

/// Result of attempting to patch one descriptor store site.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Hooked {
    Done,
    Differs,
    Failed(&'static str),
}

/// Hooks `sites` in the mapped image `[base, base + size)`, reading `Marks` at `marks`.
///
/// # Safety
/// The image must remain mapped and quiescent (no title thread running) while patching,
/// and `marks` must stay valid for the image's lifetime.
pub unsafe fn apply(base: usize, size: usize, marks: usize, sites: &[Site]) -> Vec<Hooked> {
    use windows_sys::Win32::System::Diagnostics::Debug::FlushInstructionCache;
    use windows_sys::Win32::System::Memory::{PAGE_EXECUTE_READWRITE, VirtualProtect};
    use windows_sys::Win32::System::Threading::GetCurrentProcess;
    let mut room: Option<(usize, usize)> = None;
    let mut out = Vec::with_capacity(sites.len());
    for site in sites {
        let done = (|| {
            if site.window.checked_add(site.bytes.len()).is_none_or(|end| end > size)
                || site.store + site.len > site.bytes.len()
            {
                return Hooked::Failed("outside the image");
            }
            let window = base + site.window;
            // SAFETY: range inside `[base, base + size)` checked above.
            let there = unsafe { std::slice::from_raw_parts(window as *const u8, site.bytes.len()) };
            if there != site.bytes {
                return Hooked::Differs;
            }
            let at = window + site.store;
            if room.is_none() {
                room = near(at).map(|place| (place, 0));
            }
            let Some((place, used)) = room.as_mut() else {
                return Hooked::Failed("no room for code near the title's");
            };
            let to = *place + *used;
            let store = &site.bytes[site.store..site.store + site.len];
            let (Some(body), Some(jmp)) = (stub(store, at, to, marks), jump(at, to)) else {
                return Hooked::Failed("not a store of the expected form, or out of reach");
            };
            if *used + body.len() > STUBS_LEN {
                return Hooked::Failed("no room for code near the title's");
            }
            let mut old = 0;
            // SAFETY: `to` is our own RWX stub buffer; `at` is inside quiescent title code.
            unsafe {
                std::ptr::copy_nonoverlapping(body.as_ptr(), to as *mut u8, body.len());
                if VirtualProtect(at as *const _, site.len, PAGE_EXECUTE_READWRITE, &mut old) == 0 {
                    return Hooked::Failed("Windows would not make it writable");
                }
                std::ptr::write_bytes(at as *mut u8, 0x90, site.len);
                std::ptr::copy_nonoverlapping(jmp.as_ptr(), at as *mut u8, jmp.len());
                VirtualProtect(at as *const _, site.len, old, &mut old);
                FlushInstructionCache(GetCurrentProcess(), at as *const _, site.len);
            }
            *used += body.len().next_multiple_of(16);
            Hooked::Done
        })();
        let offset = format_args!("{:#x}", site.window + site.store);
        match done {
            Hooked::Done => tracing::info!(
                site = %offset,
                "renderer port 2: descriptor store patched (VICTORY_PORT_DESCRIPTORS=1)"
            ),
            Hooked::Differs => tracing::warn!(
                site = %offset,
                "renderer port 2: not patched, title bytes differ (different build?)"
            ),
            Hooked::Failed(why) => tracing::warn!(site = %offset, why, "renderer port 2: not patched"),
        }
        out.push(done);
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_sites_lea_their_stores_address() {
        let leas: Vec<[u8; 4]> = SITES
            .iter()
            .map(|s| lea_of(&s.bytes[s.store..s.store + s.len]).unwrap())
            .collect();
        assert_eq!(leas[0], [0x48, 0x8d, 0x04, 0x31]);
        assert_eq!(leas[1], [0x48, 0x8d, 0x04, 0x31]);
        assert_eq!(leas[2], [0x49, 0x8d, 0x04, 0x31]);
        assert_eq!(leas[3], [0x4b, 0x8d, 0x04, 0x01]);
        assert_eq!(leas[4], [0x4a, 0x8d, 0x04, 0x07]);
        assert_eq!(leas[5], [0x4b, 0x8d, 0x04, 0x02]);
        for s in &SITES {
            let after = &s.bytes[s.store + s.len..];
            let movzx = if after[0] == 0x0f { 0 } else { 1 };
            assert_eq!(&after[movzx..movzx + 2], &[0x0f, 0xb6]);
            assert_eq!(after[after.len() - 2], 0x39, "cmp");
        }
        assert!(lea_of(&[0xc5, 0xfc, 0x11, 0x44, 0x31, 0x08]).is_none());
        assert!(lea_of(&[0xc5, 0xfc, 0x11, 0x04, 0x24]).is_none());
        assert!(lea_of(&[0xc5, 0xfc, 0x10, 0x04, 0x31]).is_none());
    }

    #[repr(C)]
    struct Marks {
        start: u64,
        len: u64,
        slots: *mut u8,
        chunks: *mut u8,
    }

    #[test]
    fn hooked_stores_mark_slots_and_preserve_registers() {
        use windows_sys::Win32::System::Memory::{
            MEM_COMMIT, MEM_RESERVE, PAGE_EXECUTE_READWRITE, VirtualAlloc,
        };
        let mov = |to: u8, from: u8| {
            [
                0x48 | (from >> 3) << 2 | (to >> 3),
                0x89,
                0xc0 | (from & 7) << 3 | (to & 7),
            ]
        };
        for site in &SITES {
            let store = &site.bytes[site.store..site.store + site.len];
            let lea = lea_of(store).unwrap();
            let base = lea[3] & 7 | (lea[0] & 1) << 3;
            let index = lea[3] >> 3 & 7 | (lea[0] & 2) << 2;
            let load_at = site.store - if site.bytes[site.store - 5] == 0xc4 { 5 } else { 4 };
            let load = &site.bytes[load_at..site.store];
            let load_reg = if load[0] == 0xc4 { load[4] & 7 | 8 } else { load[3] & 7 };
            let mut code: Vec<u8> = vec![0x56, 0x57, 0x53]; // push rsi ; push rdi ; push rbx
            code.extend(mov(11, 1)); // r11 = offset
            code.extend(mov(3, 2)); // rbx = table
            code.extend(mov(6, 8)); // rsi = record
            for scratch in [7, 10, 2] {
                code.extend(mov(scratch, 9));
            }
            let rex = usize::from(site.bytes[0] == 0x41);
            let offset = site.bytes[rex + 1] & 7 | if rex == 1 { 8 } else { 0 };
            assert!(offset == base || offset == index);
            let table = if offset == base { index } else { base };
            code.extend(mov(load_reg, 6));
            code.extend(mov(table, 3));
            code.extend(mov(offset, 11));
            let at = code.len();
            code.extend(site.bytes);
            code.extend(lea);
            code.extend([0x5b, 0x5f, 0x5e]); // pop rbx ; pop rdi ; pop rsi
            code.extend([0xc5, 0xf8, 0x77, 0xc3]); // vzeroupper ; ret
            type F = unsafe extern "system" fn(u64, *mut u8, *const u8, *mut u8) -> u64;
            // SAFETY: fresh executable scratch pages for unit testing the generated stubs.
            unsafe {
                let place = VirtualAlloc(
                    std::ptr::null(),
                    0x10000,
                    MEM_COMMIT | MEM_RESERVE,
                    PAGE_EXECUTE_READWRITE,
                ) as usize;
                assert_ne!(place, 0);
                let (plain, hooked) = (place + 0x100 - at, place + 0x1100 - at);
                std::ptr::copy_nonoverlapping(code.as_ptr(), plain as *mut u8, code.len());
                std::ptr::copy_nonoverlapping(code.as_ptr(), hooked as *mut u8, code.len());
                let heap = VirtualAlloc(
                    std::ptr::null(),
                    0x10000,
                    MEM_COMMIT | MEM_RESERVE,
                    PAGE_EXECUTE_READWRITE,
                ) as *mut u8;
                let scratch = [0u8; 64];
                let (mut slots, mut chunks) =
                    (vec![0u8; 0x8000 / 32], vec![0u8; 0x8000 / 32 / 128]);
                let marks = Box::new(Marks {
                    start: heap as u64 + 0x2000,
                    len: 0x8000,
                    slots: slots.as_mut_ptr(),
                    chunks: chunks.as_mut_ptr(),
                });
                let mine = [Site {
                    window: 0x1100,
                    ..*site
                }];
                assert_eq!(apply(place, 0x10000, &raw const *marks as usize, &mine), [Hooked::Done]);
                assert_eq!(*((place + 0x1100 + site.store) as *const u8), 0xe9);
                let (plain, hooked): (F, F) =
                    (std::mem::transmute::<usize, F>(plain), std::mem::transmute::<usize, F>(hooked));
                let record: [u8; 32] = std::array::from_fn(|k| k as u8 ^ 0x5a);
                let table = heap.add(0x2000 + 0x40 * 32);
                let first = plain(
                    0x60 | 0x8000_0000,
                    table.add(0x4000),
                    record.as_ptr(),
                    scratch.as_ptr().cast_mut(),
                );
                let second = hooked(
                    0x60 | 0x8000_0000,
                    table,
                    record.as_ptr(),
                    scratch.as_ptr().cast_mut(),
                );
                assert_eq!(first.wrapping_sub(0x4000), second);
                assert_eq!(std::slice::from_raw_parts(table.add(0x60), 32), &record);
                assert_eq!(std::slice::from_raw_parts(table.add(0x4060), 32), &record);
                let slot = 0x40 + 3;
                assert_eq!(slots[slot], 1);
                assert_eq!(slots.iter().filter(|&&b| b != 0).count(), 1);
                assert_eq!(chunks[slot / 128], 1);
                slots.fill(0);
                chunks.fill(0);
                let below = heap.add(0x1000);
                hooked(0x20, below, record.as_ptr(), scratch.as_ptr().cast_mut());
                assert_eq!(std::slice::from_raw_parts(below.add(0x20), 32), &record);
                assert!(slots.iter().chain(&chunks).all(|&b| b == 0));
                drop(marks);
            }
        }
    }

    #[test]
    fn other_bytes_are_left_alone() {
        use windows_sys::Win32::System::Memory::{
            MEM_COMMIT, MEM_RESERVE, PAGE_EXECUTE_READWRITE, VirtualAlloc,
        };
        // SAFETY: fresh executable scratch page.
        unsafe {
            let place = VirtualAlloc(
                std::ptr::null(),
                0x10000,
                MEM_COMMIT | MEM_RESERVE,
                PAGE_EXECUTE_READWRITE,
            ) as *mut u8;
            let mut bytes = SITES[0].bytes.to_vec();
            bytes[3] = 0x7e;
            std::ptr::copy_nonoverlapping(bytes.as_ptr(), place.add(0x100), bytes.len());
            let mine = [Site {
                window: 0x100,
                ..SITES[0]
            }];
            assert_eq!(apply(place as usize, 0x10000, 0, &mine), [Hooked::Differs]);
            assert_eq!(
                std::slice::from_raw_parts(place.add(0x100), bytes.len()),
                &bytes[..]
            );
            let outside = [Site {
                window: 0xfff0,
                ..SITES[0]
            }];
            assert!(matches!(apply(place as usize, 0x10000, 0, &outside)[..], [Hooked::Failed(_)]));
        }
    }
}

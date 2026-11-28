//! Runtime upscaler picker override (`VICTORY_UPSCALER`).
//!
//! On GTA VI `game_scarlett_master.exe` v1.0.2.1, the function at `title+0x7E93F0`
//! selects the upscaler:
//! - `6`: Rockstar's native built-in temporal upscaler (`CS_TAA2_Resolve`, Renderer 6)
//! - `7`: AMD FidelityFX Super Resolution (11-pass FSR, default on Series S)
//!
//! Switching Series S to Renderer 6 (`VICTORY_UPSCALER=6`) eliminates the heavy
//! 11-pass FidelityFX overhead and its temporal ghosting/flicker while keeping
//! full Series S render scale and visual quality (proven across both AMD RDNA 2
//! and NVIDIA builds).
//!
//! Safety: before writing a single byte at the default 1.0.2.1 RVA, all 62 bytes
//! of the picker function are verified byte-for-byte against `PICKER`. If the
//! executable differs, nothing is patched.

use windows_sys::Win32::System::Diagnostics::Debug::FlushInstructionCache;
use windows_sys::Win32::System::Memory::{PAGE_EXECUTE_READWRITE, VirtualProtect};
use windows_sys::Win32::System::Threading::GetCurrentProcess;

/// Default upscaler picker RVA in `game_scarlett_master.exe` v1.0.2.1.
pub const PICKER_RVA: usize = 0x007E_93F0;

/// Exact 62-byte body of the 1.0.2.1 upscaler picker at `PICKER_RVA`.
///
/// Ends with:
/// - `+49`: `b8 06 00 00 00` (`mov eax, 6`)
/// - `+54`: `0f 45 c1`       (`cmovne eax, ecx`, choosing `7` on Series S)
/// - `+57`: `48 83 c4 28 c3` (`add rsp, 0x28; ret`)
pub const PICKER: [u8; 62] = [
    0x48, 0x83, 0xec, 0x28, 0x80, 0x3d, 0x6d, 0xf0, 0x3a, 0x07, 0x00, 0x75, 0x09, 0x83, 0x3d,
    0x68, 0xf0, 0x3a, 0x07, 0x00, 0x74, 0x28, 0xe8, 0x35, 0xbd, 0x88, 0xff, 0x8a, 0x0d, 0x5b,
    0xf0, 0x3a, 0x07, 0x80, 0xe1, 0x40, 0x80, 0xf9, 0x01, 0xb9, 0x07, 0x00, 0x00, 0x00, 0x83,
    0xd9, 0x00, 0x84, 0xc0, 0xb8, 0x06, 0x00, 0x00, 0x00, 0x0f, 0x45, 0xc1, 0x48, 0x83, 0xc4,
    0x28, 0xc3,
];

/// Parsed `VICTORY_UPSCALER` request.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Request {
    pub rva: usize,
    pub kind: u32,
    /// Require the exact 62-byte `PICKER` signature before patching.
    pub verify_picker: bool,
}

/// Parses `VICTORY_UPSCALER`.
///
/// Accepted forms:
/// - `"6"` / `"native"` / `"taa"` -> `(PICKER_RVA, 6, verify_picker = true)`
/// - `"7"` / `"fsr"` / `"ffx"`    -> `(PICKER_RVA, 7, verify_picker = true)`
/// - `"<hex rva>,<kind>"`         -> `(rva, kind, verify_picker = rva == PICKER_RVA)`
/// - `"0"` / `""` / `"off"`       -> `None` (no patch)
pub fn parse_spec(raw: &str) -> Option<Request> {
    let s = raw.trim();
    if s.is_empty() || s.eq_ignore_ascii_case("0") || s.eq_ignore_ascii_case("off") {
        return None;
    }
    if s.eq_ignore_ascii_case("native") || s.eq_ignore_ascii_case("taa") || s == "6" {
        return Some(Request {
            rva: PICKER_RVA,
            kind: 6,
            verify_picker: true,
        });
    }
    if s.eq_ignore_ascii_case("fsr") || s.eq_ignore_ascii_case("ffx") || s == "7" {
        return Some(Request {
            rva: PICKER_RVA,
            kind: 7,
            verify_picker: true,
        });
    }
    if let Some((rva_s, kind_s)) = s.split_once(',') {
        let rva = usize::from_str_radix(rva_s.trim().trim_start_matches("0x"), 16).ok()?;
        let kind = kind_s.trim().parse::<u32>().ok()?;
        return Some(Request {
            rva,
            kind,
            verify_picker: rva == PICKER_RVA,
        });
    }
    // Small decimal kind (1..=15) targets the default verified picker.
    if let Ok(kind) = s.parse::<u32>()
        && (1..=15).contains(&kind)
    {
        return Some(Request {
            rva: PICKER_RVA,
            kind,
            verify_picker: true,
        });
    }
    None
}

/// Builds the 6-byte `mov eax, kind; ret` stub.
pub fn stub_bytes(kind: u32) -> [u8; 6] {
    let mut stub = [0xB8, 0, 0, 0, 0, 0xC3];
    stub[1..5].copy_from_slice(&kind.to_le_bytes());
    stub
}

/// Applies `VICTORY_UPSCALER` if set in the environment.
///
/// # Safety
/// `base..base+image_size` must be the mapped title executable and no title
/// threads may have started executing yet.
pub unsafe fn apply(base: usize, image_size: usize) -> bool {
    let Ok(raw) = std::env::var("VICTORY_UPSCALER") else {
        return false;
    };
    let Some(req) = parse_spec(&raw) else {
        if !raw.trim().is_empty() && raw.trim() != "0" && !raw.trim().eq_ignore_ascii_case("off") {
            tracing::warn!(spec = %raw, "VICTORY_UPSCALER: unrecognised value (expected 6, 7, native, fsr, or <hex rva>,<kind>)");
        }
        return false;
    };
    let span = if req.verify_picker { PICKER.len() } else { 6 };
    if req.rva.checked_add(span).is_none_or(|end| end > image_size) {
        tracing::warn!(rva = format_args!("{:#x}", req.rva), image_size, "VICTORY_UPSCALER: RVA outside image");
        return false;
    }
    let at = (base + req.rva) as *mut u8;
    if req.verify_picker {
        // SAFETY: `req.rva + PICKER.len() <= image_size`, readable mapped image.
        let current = unsafe { std::slice::from_raw_parts(at as *const u8, PICKER.len()) };
        if current != PICKER {
            tracing::warn!(
                rva = format_args!("{:#x}", req.rva),
                "VICTORY_UPSCALER: picker bytes did not match 1.0.2.1 signature; skipping patch"
            );
            return false;
        }
    }
    let stub = stub_bytes(req.kind);
    let mut old = 0u32;
    // SAFETY: mapped image memory, no title thread running yet.
    unsafe {
        if VirtualProtect(at.cast(), stub.len(), PAGE_EXECUTE_READWRITE, &mut old) == 0 {
            tracing::warn!(rva = format_args!("{:#x}", req.rva), "VICTORY_UPSCALER: VirtualProtect failed");
            return false;
        }
        at.copy_from_nonoverlapping(stub.as_ptr(), stub.len());
        let mut _ignored = 0u32;
        VirtualProtect(at.cast(), stub.len(), old, &mut _ignored);
        FlushInstructionCache(GetCurrentProcess(), at.cast(), stub.len());
    }
    let label = match req.kind {
        6 => "native temporal Renderer 6 (CS_TAA2_Resolve)",
        7 => "AMD FidelityFX Super Resolution",
        _ => "custom",
    };
    tracing::info!(
        rva = format_args!("{:#x}", req.rva),
        kind = req.kind,
        verified = req.verify_picker,
        "upscaler picker patched (VICTORY_UPSCALER): returns {} ({label})",
        req.kind
    );
    eprintln!(
        "VIctory: upscaler picker at title+{:#x} returns {} ({label})",
        req.rva, req.kind
    );
    true
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parse_spec_variants() {
        assert_eq!(parse_spec(""), None);
        assert_eq!(parse_spec("0"), None);
        assert_eq!(parse_spec("off"), None);
        assert_eq!(
            parse_spec("6"),
            Some(Request { rva: PICKER_RVA, kind: 6, verify_picker: true })
        );
        assert_eq!(
            parse_spec("native"),
            Some(Request { rva: PICKER_RVA, kind: 6, verify_picker: true })
        );
        assert_eq!(
            parse_spec("7"),
            Some(Request { rva: PICKER_RVA, kind: 7, verify_picker: true })
        );
        assert_eq!(
            parse_spec("7E93F0,6"),
            Some(Request { rva: PICKER_RVA, kind: 6, verify_picker: true })
        );
        assert_eq!(
            parse_spec("0x1234,6"),
            Some(Request { rva: 0x1234, kind: 6, verify_picker: false })
        );
    }

    #[test]
    fn picker_bytes_layout() {
        assert_eq!(PICKER.len(), 62);
        // mov eax, 6
        assert_eq!(&PICKER[49..54], &[0xb8, 0x06, 0x00, 0x00, 0x00]);
        // cmovne eax, ecx
        assert_eq!(&PICKER[54..57], &[0x0f, 0x45, 0xc1]);
        // add rsp, 0x28; ret
        assert_eq!(&PICKER[57..62], &[0x48, 0x83, 0xc4, 0x28, 0xc3]);
    }

    #[test]
    fn stub_bytes_encodes_mov_eax_ret() {
        assert_eq!(stub_bytes(6), [0xB8, 6, 0, 0, 0, 0xC3]);
        assert_eq!(stub_bytes(7), [0xB8, 7, 0, 0, 0, 0xC3]);
    }
}

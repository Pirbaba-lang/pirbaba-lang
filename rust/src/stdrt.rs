//! Shared std runtime model for the AST interpreter and the IR
//! interpreter: simulated raw memory (runtime cells, allocator,
//! load/store, atomics), the environment overlay, Unicode 15.0.0
//! classification/case (tables in `unicode_data.rs`, decoded from
//! the product `std/unicode.prr`), and WebSocket handshake/frame
//! helpers. The C backend (`codegen_c.rs`) mirrors these semantics
//! with real pointers; differential tests keep the two honest.
//!
//! Raw-memory model: one byte arena. Addresses are fake but stable
//! within a run: runtime cells live at the arena base
//! (`runtime_cell(i)` = base + i*8, i < 8192), the heap bump
//! allocator grows the arena after the cells. `std_alloc` /
//! `std_free` replicate the observable policy of `std/alloc.prr`:
//! 16-byte header `[rounded size, magic]` before the returned
//! pointer, exact-size bins (LIFO) for the 16 bin sizes, a
//! best-fit free list (scan bounded at 32, fit within 2x+64) for
//! other sizes, zeroed memory on every path, `std_free` returns 0
//! (including null) or -1 for double-free/foreign pointers.
//! Stated limits vs the product allocator: freed memory is never
//! returned to the OS (large blocks stay in the free list, so
//! shrink/regrow address identity holds by reuse), and
//! `std_extend` only succeeds in place when the rounded size fits
//! the existing block (otherwise 0, the documented fallback path).
//! Out-of-arena loads/stores trap instead of faulting: the
//! interpreters never dereference a host pointer.

use crate::unicode_data;

pub const ARENA_BASE: i64 = 0x1000_0000;
const CELL_COUNT: i64 = 8192;
const CELL_BYTES: usize = (CELL_COUNT as usize) * 8;
const ALLOC_MAGIC: i64 = 5_785_245_640_850_293_041;
/// Exact-size allocator bins from `std/alloc.prr` (`alloc_bin`).
const ALLOC_BINS: [i64; 16] = [
    16, 32, 48, 64, 96, 128, 192, 256, 384, 512, 768, 1024, 2048, 4096, 8192, 16384,
];

fn alloc_bin(rounded: i64) -> Option<usize> {
    ALLOC_BINS.iter().position(|&sz| sz == rounded)
}

pub struct RawMem {
    arena: Vec<u8>,
    heap_top: usize,
    bins: [Vec<i64>; 16],
    free_list: Vec<i64>,
}

impl Default for RawMem {
    fn default() -> Self {
        Self::new()
    }
}

impl RawMem {
    pub fn new() -> Self {
        RawMem {
            arena: vec![0; CELL_BYTES],
            heap_top: CELL_BYTES,
            bins: Default::default(),
            free_list: Vec::new(),
        }
    }

    pub fn runtime_cell(&self, index: i64) -> Result<i64, String> {
        if !(0..CELL_COUNT).contains(&index) {
            return Err(format!("runtime_cell({index}) out of range trap"));
        }
        Ok(ARENA_BASE + index * 8)
    }

    fn offset(&self, addr: i64, len: usize) -> Result<usize, String> {
        let off = addr
            .checked_sub(ARENA_BASE)
            .filter(|&o| o >= 0)
            .ok_or_else(|| format!("raw memory access at {addr} outside the arena trap"))?;
        let off = usize::try_from(off)
            .map_err(|_| format!("raw memory access at {addr} outside the arena trap"))?;
        if off
            .checked_add(len)
            .is_none_or(|end| end > self.arena.len())
        {
            return Err(format!(
                "raw memory access at {addr} outside the arena trap"
            ));
        }
        Ok(off)
    }

    pub fn load_bytes(&self, addr: i64, len: usize) -> Result<Vec<u8>, String> {
        let off = self.offset(addr, len)?;
        Ok(self.arena[off..off + len].to_vec())
    }

    pub fn store_bytes(&mut self, addr: i64, bytes: &[u8]) -> Result<(), String> {
        let off = self.offset(addr, bytes.len())?;
        self.arena[off..off + bytes.len()].copy_from_slice(bytes);
        Ok(())
    }

    /// `load8(ptr, byte_offset)` — unsigned byte.
    pub fn load8(&self, ptr: i64, byte_off: i64) -> Result<i64, String> {
        let addr = ptr
            .checked_add(byte_off)
            .ok_or_else(|| "load8 address overflow trap".to_string())?;
        Ok(self.load_bytes(addr, 1)?[0] as i64)
    }

    pub fn store8(&mut self, ptr: i64, byte_off: i64, value: i64) -> Result<i64, String> {
        let addr = ptr
            .checked_add(byte_off)
            .ok_or_else(|| "store8 address overflow trap".to_string())?;
        self.store_bytes(addr, &[value as u8])?;
        Ok(value)
    }

    /// `load64(ptr, word_index)` — index counts 8-byte words, so
    /// `load64(p, -1)` reads the allocator magic, `-2` the size.
    pub fn load64(&self, ptr: i64, word_index: i64) -> Result<i64, String> {
        let addr = word_index
            .checked_mul(8)
            .and_then(|o| ptr.checked_add(o))
            .ok_or_else(|| "load64 address overflow trap".to_string())?;
        let bytes = self.load_bytes(addr, 8)?;
        Ok(i64::from_le_bytes(bytes.try_into().unwrap()))
    }

    pub fn store64(&mut self, ptr: i64, word_index: i64, value: i64) -> Result<i64, String> {
        let addr = word_index
            .checked_mul(8)
            .and_then(|o| ptr.checked_add(o))
            .ok_or_else(|| "store64 address overflow trap".to_string())?;
        self.store_bytes(addr, &value.to_le_bytes())?;
        Ok(value)
    }

    /// `load64_byte(ptr, byte_offset)` — unaligned 8-byte load.
    pub fn load64_byte(&self, ptr: i64, byte_off: i64) -> Result<i64, String> {
        let addr = ptr
            .checked_add(byte_off)
            .ok_or_else(|| "load64_byte address overflow trap".to_string())?;
        let bytes = self.load_bytes(addr, 8)?;
        Ok(i64::from_le_bytes(bytes.try_into().unwrap()))
    }

    pub fn store64_byte(&mut self, ptr: i64, byte_off: i64, value: i64) -> Result<i64, String> {
        let addr = ptr
            .checked_add(byte_off)
            .ok_or_else(|| "store64_byte address overflow trap".to_string())?;
        self.store_bytes(addr, &value.to_le_bytes())?;
        Ok(value)
    }

    fn header(&self, ptr: i64) -> Option<(i64, i64)> {
        let size = self.load64(ptr, -2).ok()?;
        let magic = self.load64(ptr, -1).ok()?;
        Some((size, magic))
    }

    pub fn std_alloc(&mut self, bytes: i64) -> i64 {
        if bytes <= 0 || bytes > (1i64 << 62) {
            return 0;
        }
        let mut rounded = (bytes + 15) / 16 * 16;
        if rounded < 16 {
            rounded = 16;
        }
        let mut out = 0i64;
        if let Some(bin) = alloc_bin(rounded) {
            if let Some(p) = self.bins[bin].pop() {
                out = p;
            }
        }
        if out == 0 {
            // Best-fit free list, scan bounded at 32 (alloc.prr).
            let mut best: Option<(usize, i64, i64)> = None;
            for (i, &cur) in self.free_list.iter().take(32).enumerate() {
                let sz = self.load64(cur, -2).unwrap_or(0);
                if sz >= rounded && sz <= rounded * 2 + 64 {
                    if best.is_none_or(|(_, _, best_size)| sz < best_size) {
                        best = Some((i, cur, sz));
                    }
                    if sz == rounded {
                        break;
                    }
                }
            }
            if let Some((i, cur, _)) = best {
                self.free_list.remove(i);
                out = cur;
            }
        }
        if out == 0 {
            // Bump-allocate a fresh block with its 16-byte header.
            let total = 16usize + rounded as usize;
            if self.heap_top + total > self.arena.len() {
                self.arena.resize(self.heap_top + total, 0);
            }
            let base = self.heap_top;
            self.heap_top += total;
            out = ARENA_BASE + (base as i64) + 16;
            let _ = self.store64(out, -2, rounded);
        }
        let _ = self.store64(out, -1, ALLOC_MAGIC);
        // Zeroed on every path (alloc.prr CL45 contract).
        let off = (out - ARENA_BASE) as usize;
        self.arena[off..off + rounded as usize].fill(0);
        out
    }

    pub fn std_free(&mut self, ptr: i64) -> i64 {
        if ptr == 0 {
            return 0;
        }
        let Some((sz, magic)) = self.header(ptr) else {
            return -1;
        };
        if magic != ALLOC_MAGIC || sz < 16 || sz % 16 != 0 {
            return -1;
        }
        let _ = self.store64(ptr, -1, 0);
        match alloc_bin(sz) {
            Some(bin) => self.bins[bin].push(ptr),
            None => self.free_list.insert(0, ptr),
        }
        0
    }

    pub fn std_extend(&mut self, ptr: i64, oldbytes: i64, newbytes: i64) -> i64 {
        if ptr == 0 {
            return 0;
        }
        if newbytes <= oldbytes {
            return ptr;
        }
        if newbytes > (1i64 << 62) {
            return 0;
        }
        let rounded = (newbytes + 15) / 16 * 16;
        match self.header(ptr) {
            Some((sz, magic)) if magic == ALLOC_MAGIC && rounded <= sz => ptr,
            _ => 0,
        }
    }

    /// `str_ptr(s)`: copy the bytes into a fresh allocation
    /// (NUL-terminated) and return its address. The copy is leaked
    /// for the run; stores through it do not write back into the
    /// Pirbaba string (stated limit, mirrored in the C backend
    /// where the string buffer itself is addressed).
    pub fn str_ptr(&mut self, bytes: &[u8]) -> i64 {
        let ptr = self.std_alloc(bytes.len() as i64 + 1);
        if ptr != 0 {
            let _ = self.store_bytes(ptr, bytes);
        }
        ptr
    }

    pub fn memcpy(&mut self, dst: i64, src: i64, n: i64) -> Result<i64, String> {
        if n < 0 {
            return Err("memcpy negative length trap".to_string());
        }
        let bytes = self.load_bytes(src, n as usize)?;
        self.store_bytes(dst, &bytes)?;
        Ok(dst)
    }

    // Atomics: single-threaded interpreters, so each is the plain
    // load/store/RMW with the product's return convention
    // (old value; cas returns the previous value).
    pub fn atomic_load(&self, ptr: i64, word_index: i64) -> Result<i64, String> {
        self.load64(ptr, word_index)
    }
    pub fn atomic_store(&mut self, ptr: i64, word_index: i64, v: i64) -> Result<i64, String> {
        let old = self.load64(ptr, word_index)?;
        self.store64(ptr, word_index, v)?;
        Ok(old)
    }
    pub fn atomic_add(&mut self, ptr: i64, word_index: i64, d: i64) -> Result<i64, String> {
        let old = self.load64(ptr, word_index)?;
        self.store64(ptr, word_index, old.wrapping_add(d))?;
        Ok(old)
    }
    pub fn atomic_cas(
        &mut self,
        ptr: i64,
        word_index: i64,
        expected: i64,
        desired: i64,
    ) -> Result<i64, String> {
        let old = self.load64(ptr, word_index)?;
        if old == expected {
            self.store64(ptr, word_index, desired)?;
        }
        Ok(old)
    }
    pub fn atomic_swap(&mut self, ptr: i64, word_index: i64, v: i64) -> Result<i64, String> {
        self.atomic_store(ptr, word_index, v)
    }
}

/// Environment model: snapshot of the host environment at run
/// start plus the overlay maintained by env_set/env_remove
/// (name -> value, None = removed tombstone). Overlay wins over
/// the base; `env_overlay_state` reports 0 untouched / 1 set /
/// 2 removed; generation increments on every env_set and on an
/// env_remove that removed a present variable (env.prr contract,
/// measured by env_public). The C backend uses the real environ
/// plus the same overlay bookkeeping.
pub struct EnvModel {
    base: Vec<(String, Vec<u8>)>,
    overlay: Vec<(String, Option<Vec<u8>>)>,
    pub generation: i64,
}

impl Default for EnvModel {
    fn default() -> Self {
        Self::new()
    }
}

impl EnvModel {
    pub fn new() -> Self {
        let base = std::env::vars_os()
            .map(|(k, v)| {
                (
                    k.to_string_lossy().into_owned(),
                    v.to_string_lossy().into_owned().into_bytes(),
                )
            })
            .collect();
        EnvModel {
            base,
            overlay: Vec::new(),
            generation: 0,
        }
    }

    pub fn lookup(&self, name: &str) -> Option<Vec<u8>> {
        if let Some((_, v)) = self.overlay.iter().find(|(n, _)| n == name) {
            return v.clone();
        }
        self.base
            .iter()
            .find(|(n, _)| n == name)
            .map(|(_, v)| v.clone())
    }

    pub fn set(&mut self, name: String, value: Vec<u8>) -> bool {
        if name.is_empty() || name.contains('=') || name.contains('\0') {
            return false;
        }
        match self.overlay.iter_mut().find(|(n, _)| *n == name) {
            Some((_, slot)) => *slot = Some(value),
            None => self.overlay.push((name, Some(value))),
        }
        self.generation += 1;
        true
    }

    pub fn remove(&mut self, name: &str) -> bool {
        let was_present = self.lookup(name).is_some();
        match self.overlay.iter_mut().find(|(n, _)| n == name) {
            Some((_, slot)) => *slot = None,
            None => self.overlay.push((name.to_string(), None)),
        }
        if was_present {
            self.generation += 1;
        }
        was_present
    }

    pub fn count(&self) -> i64 {
        let mut n = self.base.len() as i64;
        for (name, value) in &self.overlay {
            let in_base = self.base.iter().any(|(b, _)| b == name);
            match (in_base, value) {
                (false, Some(_)) => n += 1,
                (true, None) => n -= 1,
                _ => {}
            }
        }
        n
    }

    /// All `NAME=value` entries, sorted (env_vars contract).
    pub fn vars(&self) -> Vec<Vec<u8>> {
        let mut entries: Vec<Vec<u8>> = Vec::new();
        for (name, value) in &self.base {
            if self.overlay.iter().any(|(n, _)| n == name) {
                continue;
            }
            let mut e = name.clone().into_bytes();
            e.push(b'=');
            e.extend_from_slice(value);
            entries.push(e);
        }
        for (name, value) in &self.overlay {
            if let Some(value) = value {
                let mut e = name.clone().into_bytes();
                e.push(b'=');
                e.extend_from_slice(value);
                entries.push(e);
            }
        }
        entries.sort();
        entries
    }

    pub fn overlay_state(&self, name: &str) -> i64 {
        match self.overlay.iter().find(|(n, _)| n == name) {
            Some((_, Some(_))) => 1,
            Some((_, None)) => 2,
            None => 0,
        }
    }
}

// ---- Unicode 15.0.0 (std/unicode.prr semantics) ----

pub fn unicode_valid(cp: i64) -> bool {
    (0..=0x10_FFFF).contains(&cp) && !(0xD800..=0xDFFF).contains(&cp)
}

fn in_ranges(ranges: &[(u32, u32)], cp: i64) -> bool {
    if !unicode_valid(cp) {
        return false;
    }
    let cp = cp as u32;
    ranges
        .binary_search_by(|&(start, end)| {
            if cp < start {
                std::cmp::Ordering::Greater
            } else if cp > end {
                std::cmp::Ordering::Less
            } else {
                std::cmp::Ordering::Equal
            }
        })
        .is_ok()
}

fn case_map(ranges: &[(u32, u32, i32)], cp: i64) -> i64 {
    if !unicode_valid(cp) {
        return cp;
    }
    let c = cp as u32;
    match ranges.binary_search_by(|&(start, end, _)| {
        if c < start {
            std::cmp::Ordering::Greater
        } else if c > end {
            std::cmp::Ordering::Less
        } else {
            std::cmp::Ordering::Equal
        }
    }) {
        Ok(i) => cp + ranges[i].2 as i64,
        Err(_) => cp,
    }
}

pub fn unicode_is_alpha(cp: i64) -> bool {
    in_ranges(unicode_data::ALPHA, cp)
}
pub fn unicode_is_digit(cp: i64) -> bool {
    in_ranges(unicode_data::DIGIT, cp)
}
pub fn unicode_is_upper(cp: i64) -> bool {
    in_ranges(unicode_data::UPPER, cp)
}
pub fn unicode_is_lower(cp: i64) -> bool {
    in_ranges(unicode_data::LOWER, cp)
}
pub fn unicode_is_mark(cp: i64) -> bool {
    in_ranges(unicode_data::MARK, cp)
}
pub fn unicode_is_space(cp: i64) -> bool {
    in_ranges(unicode_data::SPACE, cp)
}
pub fn unicode_is_alnum(cp: i64) -> bool {
    unicode_is_alpha(cp) || unicode_is_digit(cp)
}
pub fn unicode_is_word(cp: i64) -> bool {
    cp == 95 || unicode_is_alpha(cp) || unicode_is_digit(cp) || unicode_is_mark(cp)
}
pub fn unicode_to_lower(cp: i64) -> i64 {
    case_map(unicode_data::CASE_LOWER, cp)
}
pub fn unicode_to_upper(cp: i64) -> i64 {
    case_map(unicode_data::CASE_UPPER, cp)
}
pub fn unicode_utf8_len(cp: i64) -> i64 {
    if !unicode_valid(cp) {
        0
    } else if cp < 128 {
        1
    } else if cp < 2048 {
        2
    } else if cp < 65536 {
        3
    } else {
        4
    }
}


/// RT2 display width of one codepoint (std/unicode.prr
/// `char_width` semantics): Wide/Fullwidth 2, marks/format/
/// controls/invalid 0, else 1.
pub fn char_width(cp: i64) -> i64 {
    if !unicode_valid(cp) || cp < 32 || (127..160).contains(&cp) {
        return 0;
    }
    if (8203..=8207).contains(&cp)
        || (8234..=8238).contains(&cp)
        || (8288..=8292).contains(&cp)
        || (8294..=8297).contains(&cp)
        || cp == 65279
        || (65024..=65039).contains(&cp)
        || (917760..=917999).contains(&cp)
        || (4448..=4607).contains(&cp)
        || unicode_is_mark(cp)
    {
        return 0;
    }
    if in_ranges(unicode_data::WIDE, cp) {
        return 2;
    }
    1
}

fn is_extend(cp: i64) -> bool {
    unicode_is_mark(cp)
        || cp == 8204
        || cp == 8205
        || (65024..=65039).contains(&cp)
        || (917760..=917999).contains(&cp)
        || (917536..=917631).contains(&cp)
        || (127995..=127999).contains(&cp)
        || (4448..=4607).contains(&cp)
}

fn is_virama(cp: i64) -> bool {
    matches!(
        cp,
        2509 | 2381 | 2765 | 3021 | 3149 | 3405 | 3530 | 6097 | 6099 | 6981 | 43403 | 43456
    )
}

fn is_ri(cp: i64) -> bool {
    (127462..=127487).contains(&cp)
}

/// RT2 grapheme cluster end offset (UAX #29 subset, same rules
/// as std/unicode.prr `grapheme_next`); -1 at end/invalid start.
pub fn grapheme_next(bytes: &[u8], start: i64) -> i64 {
    if start < 0 || start as usize >= bytes.len() {
        return -1;
    }
    let start = start as usize;
    let (cp0, adv0) = utf8_decode_at(bytes, start);
    let mut i = start + adv0;
    if cp0 == 13 {
        if i < bytes.len() {
            let (cp1, adv1) = utf8_decode_at(bytes, i);
            if cp1 == 10 {
                return (i + adv1) as i64;
            }
        }
        return i as i64;
    }
    if is_ri(cp0) {
        if i < bytes.len() {
            let (cp1, adv1) = utf8_decode_at(bytes, i);
            if is_ri(cp1) {
                i += adv1;
            }
        }
        return i as i64;
    }
    let mut prev = cp0;
    while i < bytes.len() {
        let (cp, adv) = utf8_decode_at(bytes, i);
        let join = is_extend(cp)
            || prev == 8205
            || (is_virama(prev) && unicode_is_alpha(cp));
        if !join {
            break;
        }
        i += adv;
        prev = cp;
    }
    i as i64
}

pub fn grapheme_count(bytes: &[u8]) -> i64 {
    let mut count = 0;
    let mut i = 0i64;
    while (i as usize) < bytes.len() {
        let nxt = grapheme_next(bytes, i);
        if nxt <= i {
            break;
        }
        count += 1;
        i = nxt;
    }
    count
}

pub fn grapheme_width(bytes: &[u8], start: i64) -> i64 {
    let end = grapheme_next(bytes, start);
    if end < 0 {
        return 0;
    }
    let mut w = 0;
    let mut has_zwj = false;
    let mut has_emoji = false;
    let mut i = start as usize;
    while i < end as usize {
        let (cp, adv) = utf8_decode_at(bytes, i);
        w = w.max(char_width(cp));
        if cp == 8205 {
            has_zwj = true;
        }
        if cp >= 127744 {
            has_emoji = true;
        }
        if is_ri(cp) {
            w = 2;
        }
        i += adv;
    }
    if has_zwj && has_emoji {
        return 2;
    }
    w
}

pub fn str_width(bytes: &[u8]) -> i64 {
    let mut total = 0;
    let mut i = 0i64;
    while (i as usize) < bytes.len() {
        total += grapheme_width(bytes, i);
        let nxt = grapheme_next(bytes, i);
        if nxt <= i {
            break;
        }
        i = nxt;
    }
    total
}

/// RT3 key reader for the interpreters: stdin only, blocking.
/// Same codes as std/env.prr `terminal_read_key`. A bare Escape
/// blocks waiting for the next byte (no poll without unsafe;
/// the compiled std reader times out after 25ms instead).
pub fn read_key_stdin() -> i64 {
    use std::io::Read;
    let mut stdin = std::io::stdin().lock();
    let read1 = |stdin: &mut std::io::StdinLock<'_>| -> Option<u8> {
        let mut b = [0u8; 1];
        match stdin.read(&mut b) {
            Ok(1) => Some(b[0]),
            _ => None,
        }
    };
    let b = match read1(&mut stdin) {
        Some(b) => b as i64,
        None => return -2,
    };
    if b < 128 {
        if b != 27 {
            return b;
        }
        let b2 = match read1(&mut stdin) {
            Some(b) => b as i64,
            None => return 27,
        };
        if b2 == 91 {
            let mut param: i64 = 0;
            loop {
                let c = match read1(&mut stdin) {
                    Some(c) => c as i64,
                    None => return 27,
                };
                if (48..=57).contains(&c) {
                    param = param * 10 + c - 48;
                }
                if (64..=126).contains(&c) {
                    return match c {
                        65 => 1000001,
                        66 => 1000002,
                        67 => 1000003,
                        68 => 1000004,
                        72 => 1000005,
                        70 => 1000006,
                        90 => 1000011,
                        126 => match param {
                            2 => 1000009,
                            3 => 1000010,
                            5 => 1000007,
                            6 => 1000008,
                            7 => 1000005,
                            8 => 1000006,
                            11 => 1000101,
                            12 => 1000102,
                            13 => 1000103,
                            14 => 1000104,
                            15 => 1000105,
                            17 => 1000106,
                            18 => 1000107,
                            19 => 1000108,
                            20 => 1000109,
                            21 => 1000110,
                            23 => 1000111,
                            24 => 1000112,
                            _ => 27,
                        },
                        _ => 27,
                    };
                }
            }
        }
        if b2 == 79 {
            let b3 = match read1(&mut stdin) {
                Some(c) => c as i64,
                None => return 27,
            };
            return match b3 {
                80 => 1000101,
                81 => 1000102,
                82 => 1000103,
                83 => 1000104,
                65 => 1000001,
                66 => 1000002,
                67 => 1000003,
                68 => 1000004,
                72 => 1000005,
                70 => 1000006,
                _ => 27,
            };
        }
        if b2 < 128 {
            return 2000000 + b2;
        }
        return 2000000 + read_utf8_rest(&mut stdin, b2);
    }
    read_utf8_rest(&mut stdin, b)
}

fn read_utf8_rest(stdin: &mut std::io::StdinLock<'_>, b0: i64) -> i64 {
    use std::io::Read;
    let (need, mut cp) = if b0 >= 240 {
        (3, b0 % 8)
    } else if b0 >= 224 {
        (2, b0 % 16)
    } else if b0 >= 192 {
        (1, b0 % 32)
    } else {
        return 65533;
    };
    for _ in 0..need {
        let mut b = [0u8; 1];
        match stdin.read(&mut b) {
            Ok(1) if (128..192).contains(&(b[0] as i64)) => {
                cp = cp * 64 + (b[0] as i64) % 64;
            }
            _ => return 65533,
        }
    }
    cp
}

/// Decode one UTF-8 codepoint at `i`; invalid byte = U+FFFD,
/// advance 1 (string.prr `utf8_decode_at` semantics).
pub fn utf8_decode_at(bytes: &[u8], i: usize) -> (i64, usize) {
    let b0 = bytes[i] as i64;
    if b0 < 128 {
        return (b0, 1);
    }
    let (mut cp, len) = if b0 >= 240 {
        (b0 - 240, 4)
    } else if b0 >= 224 {
        (b0 - 224, 3)
    } else if b0 >= 192 {
        (b0 - 192, 2)
    } else {
        return (0xFFFD, 1);
    };
    if i + len > bytes.len() {
        return (0xFFFD, 1);
    }
    for k in 1..len {
        let b = bytes[i + k] as i64;
        if !(128..192).contains(&b) {
            return (0xFFFD, 1);
        }
        cp = cp * 64 + (b - 128);
    }
    if !unicode_valid(cp) || unicode_utf8_len(cp) as usize != len {
        return (0xFFFD, 1);
    }
    (cp, len)
}

pub fn push_utf8(out: &mut Vec<u8>, cp: i64) {
    let mut buf = [0u8; 4];
    if let Some(c) = u32::try_from(cp).ok().and_then(char::from_u32) {
        out.extend_from_slice(c.encode_utf8(&mut buf).as_bytes());
    } else {
        out.extend_from_slice("\u{fffd}".as_bytes());
    }
}

/// string_lowercase/string_uppercase core: dst cleared, then the
/// simple case mapping applied per codepoint.
pub fn case_convert(src: &[u8], upper: bool) -> Vec<u8> {
    let mut out = Vec::new();
    let mut i = 0;
    while i < src.len() {
        let (cp, adv) = utf8_decode_at(src, i);
        let mapped = if upper {
            unicode_to_upper(cp)
        } else {
            unicode_to_lower(cp)
        };
        push_utf8(&mut out, mapped);
        i += adv;
    }
    out
}

pub fn utf8_valid(bytes: &[u8]) -> bool {
    let mut i = 0;
    while i < bytes.len() {
        let (cp, adv) = utf8_decode_at(bytes, i);
        if cp == 0xFFFD && bytes[i] >= 128 {
            // A genuine U+FFFD encodes as EF BF BD (adv 3); the
            // decoder only yields FFFD with adv 1 for invalid input
            // unless the input really is the replacement char.
            if !(adv == 3 && bytes[i] == 0xEF) {
                return false;
            }
        }
        i += adv;
    }
    true
}

pub fn char_count(bytes: &[u8]) -> i64 {
    let mut n = 0;
    let mut i = 0;
    while i < bytes.len() {
        i += utf8_decode_at(bytes, i).1;
        n += 1;
    }
    n
}

pub fn char_at(bytes: &[u8], index: i64) -> Option<i64> {
    if index < 0 {
        return None;
    }
    let mut i = 0;
    let mut n = 0;
    while i < bytes.len() {
        let (cp, adv) = utf8_decode_at(bytes, i);
        if n == index {
            return Some(cp);
        }
        i += adv;
        n += 1;
    }
    None
}

// ---- SHA-1 + base64 (WebSocket accept key, RFC 6455) ----

pub fn sha1(data: &[u8]) -> [u8; 20] {
    let mut h: [u32; 5] = [0x67452301, 0xEFCDAB89, 0x98BADCFE, 0x10325476, 0xC3D2E1F0];
    let bit_len = (data.len() as u64) * 8;
    let mut msg = data.to_vec();
    msg.push(0x80);
    while msg.len() % 64 != 56 {
        msg.push(0);
    }
    msg.extend_from_slice(&bit_len.to_be_bytes());
    for chunk in msg.as_chunks::<64>().0 {
        let mut w = [0u32; 80];
        for i in 0..16 {
            w[i] = u32::from_be_bytes(chunk[i * 4..i * 4 + 4].try_into().unwrap());
        }
        for i in 16..80 {
            w[i] = (w[i - 3] ^ w[i - 8] ^ w[i - 14] ^ w[i - 16]).rotate_left(1);
        }
        let (mut a, mut b, mut c, mut d, mut e) = (h[0], h[1], h[2], h[3], h[4]);
        for (i, &wi) in w.iter().enumerate() {
            let (f, k) = match i {
                0..=19 => ((b & c) | ((!b) & d), 0x5A827999u32),
                20..=39 => (b ^ c ^ d, 0x6ED9EBA1),
                40..=59 => ((b & c) | (b & d) | (c & d), 0x8F1BBCDC),
                _ => (b ^ c ^ d, 0xCA62C1D6),
            };
            let tmp = a
                .rotate_left(5)
                .wrapping_add(f)
                .wrapping_add(e)
                .wrapping_add(k)
                .wrapping_add(wi);
            e = d;
            d = c;
            c = b.rotate_left(30);
            b = a;
            a = tmp;
        }
        h[0] = h[0].wrapping_add(a);
        h[1] = h[1].wrapping_add(b);
        h[2] = h[2].wrapping_add(c);
        h[3] = h[3].wrapping_add(d);
        h[4] = h[4].wrapping_add(e);
    }
    let mut out = [0u8; 20];
    for (i, v) in h.iter().enumerate() {
        out[i * 4..i * 4 + 4].copy_from_slice(&v.to_be_bytes());
    }
    out
}

pub fn base64_encode(data: &[u8]) -> Vec<u8> {
    const TABLE: &[u8] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    let mut out = Vec::new();
    for chunk in data.chunks(3) {
        let b = [
            chunk[0] as u32,
            *chunk.get(1).unwrap_or(&0) as u32,
            *chunk.get(2).unwrap_or(&0) as u32,
        ];
        let n = (b[0] << 16) | (b[1] << 8) | b[2];
        out.push(TABLE[(n >> 18) as usize & 63]);
        out.push(TABLE[(n >> 12) as usize & 63]);
        out.push(if chunk.len() > 1 {
            TABLE[(n >> 6) as usize & 63]
        } else {
            b'='
        });
        out.push(if chunk.len() > 2 {
            TABLE[n as usize & 63]
        } else {
            b'='
        });
    }
    out
}

/// RFC 6455 `Sec-WebSocket-Accept` for a client key.
pub fn ws_accept_key(key: &[u8]) -> Vec<u8> {
    let mut data = key.to_vec();
    data.extend_from_slice(b"258EAFA5-E914-47DA-95CA-C5AB0DC85B11");
    base64_encode(&sha1(&data))
}

/// Masked client frame (FIN set): opcode, length tiers
/// 125/126/127, 4-byte mask, masked payload (websocket.prr
/// `ws_encode_frame`). Mask shorter than 4 bytes is rejected by
/// the caller-visible wrapper returning false.
pub fn ws_encode_frame(opcode: i64, payload: &[u8], mask: &[u8]) -> Option<Vec<u8>> {
    if mask.len() < 4 || !(0..16).contains(&opcode) {
        return None;
    }
    let mut out = vec![0x80 | opcode as u8];
    let len = payload.len();
    if len < 126 {
        out.push(0x80 | len as u8);
    } else if len <= 0xFFFF {
        out.push(0x80 | 126);
        out.extend_from_slice(&(len as u16).to_be_bytes());
    } else {
        out.push(0x80 | 127);
        out.extend_from_slice(&(len as u64).to_be_bytes());
    }
    out.extend_from_slice(&mask[..4]);
    for (i, &b) in payload.iter().enumerate() {
        out.push(b ^ mask[i % 4]);
    }
    Some(out)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn alloc_bins_lifo_and_double_free() {
        let mut m = RawMem::new();
        let a = m.std_alloc(64);
        let b = m.std_alloc(128);
        let c = m.std_alloc(64);
        assert!(a != 0 && b != 0 && c != 0 && a != c);
        m.store64(a, 0, 111).unwrap();
        m.store64(c, 0, 333).unwrap();
        assert_eq!(m.std_free(a), 0);
        assert_eq!(m.std_free(b), 0);
        assert_eq!(m.std_free(c), 0);
        assert_eq!(m.std_free(c), -1);
        assert_eq!(m.std_alloc(64), c);
        assert_eq!(m.load64(c, 0).unwrap(), 0);
        assert_eq!(m.std_alloc(64), a);
        assert_eq!(m.std_alloc(128), b);
        assert_eq!(m.std_free(0), 0);
        assert_eq!(m.std_free(12345), -1);
    }

    #[test]
    fn runtime_cells_and_atomics() {
        let mut m = RawMem::new();
        let cell = m.runtime_cell(7).unwrap();
        assert_eq!(m.atomic_store(cell, 2, 99).unwrap(), 0);
        assert_eq!(m.atomic_load(cell, 2).unwrap(), 99);
        assert_eq!(m.atomic_add(cell, 2, 1).unwrap(), 99);
        assert_eq!(m.atomic_cas(cell, 2, 100, 5).unwrap(), 100);
        assert_eq!(m.atomic_load(cell, 2).unwrap(), 5);
        assert!(m.runtime_cell(99999).is_err());
        assert!(m.load8(0, 0).is_err());
    }

    #[test]
    fn unicode_exhaustive_counts() {
        let (mut na, mut nd, mut nm) = (0i64, 0i64, 0i64);
        for cp in 0..=0x10_FFFF {
            if unicode_is_alpha(cp) {
                na += 1;
            }
            if unicode_is_digit(cp) {
                nd += 1;
            }
            if unicode_is_mark(cp) {
                nm += 1;
            }
        }
        assert_eq!((na, nd, nm), (136104, 680, 2450));
        assert_eq!(unicode_to_lower(0x130), 0x130);
        assert_eq!(unicode_to_upper(0xDF), 0xDF);
        assert_eq!(unicode_to_lower(931), 963);
        assert_eq!(unicode_to_upper(962), 931);
        assert!(!unicode_is_space(8203));
        assert!(unicode_is_space(12288));
    }

    #[test]
    fn ws_accept_rfc6455_example() {
        assert_eq!(
            ws_accept_key(b"dGhlIHNhbXBsZSBub25jZQ=="),
            b"s3pPLMBiTxaQ9kYGzzhZRbK+xOo=".to_vec()
        );
        let frame = ws_encode_frame(1, b"Hi", &[1, 2, 3, 4]).unwrap();
        assert_eq!(frame, vec![129, 130, 1, 2, 3, 4, 73, 107]);
    }

    #[test]
    fn env_overlay_contract() {
        let mut env = EnvModel {
            base: vec![("PATH".to_string(), b"/bin".to_vec())],
            overlay: Vec::new(),
            generation: 0,
        };
        assert_eq!(env.count(), 1);
        assert!(env.set("X".to_string(), b"1".to_vec()));
        assert_eq!(env.count(), 2);
        assert_eq!(env.overlay_state("X"), 1);
        assert!(env.remove("X"));
        assert_eq!(env.overlay_state("X"), 2);
        assert_eq!(env.count(), 1);
        assert_eq!(env.generation, 2);
        assert!(!env.remove("X"));
        assert_eq!(env.generation, 2);
        assert!(env.lookup("PATH").is_some());
    }
}

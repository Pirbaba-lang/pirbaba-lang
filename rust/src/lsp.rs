//! Language Server Protocol core over stdio (JSON-RPC 2.0).
//!
//! Zero external dependencies: JSON parsing/serialisation and
//! `Content-Length` framing are implemented here. Diagnostics come
//! from the real checker pipeline (`crate::check_source`); hover,
//! completion and document symbols read the real parser output
//! (`crate::parser::parse_source`, no std splicing, so symbols are
//! only the ones written in the open document).
//!
//! Supported: `initialize`, `initialized`, `shutdown`, `exit`,
//! `textDocument/didOpen`, `didChange` (full sync; ranged changes
//! are also applied), `didClose`, `didSave`,
//! `textDocument/publishDiagnostics` (server notification),
//! `textDocument/hover`, `textDocument/completion`,
//! `textDocument/documentSymbol`. Positions are UTF-16 code units
//! per the LSP default; lexer columns are character based, so
//! conversion happens at this boundary (Bangla text included).
//!
//! Not yet wired into the CLI: `main.rs` is outside this seat, so
//! `pirbaba lsp` still needs a one-line dispatch to
//! [`run_stdio`]. See `rust/docs/LSP.md`.

use std::collections::HashMap;
use std::io::{self, BufRead, Write};

use crate::ast::{FnDecl, Program};
use crate::lexer::{self, Tok};

// ---------------------------------------------------------------- JSON

/// Minimal JSON value. Numbers keep their raw spelling so request
/// ids echo back byte-identically (int, float or string ids).
#[derive(Debug, Clone, PartialEq)]
pub enum Json {
    Null,
    Bool(bool),
    Num(String),
    Str(String),
    Arr(Vec<Json>),
    Obj(Vec<(String, Json)>),
}

impl Json {
    pub fn get(&self, key: &str) -> Option<&Json> {
        match self {
            Json::Obj(pairs) => pairs.iter().find(|(k, _)| k == key).map(|(_, v)| v),
            _ => None,
        }
    }

    pub fn as_str(&self) -> Option<&str> {
        match self {
            Json::Str(s) => Some(s),
            _ => None,
        }
    }

    pub fn as_arr(&self) -> Option<&[Json]> {
        match self {
            Json::Arr(a) => Some(a),
            _ => None,
        }
    }

    pub fn as_u64(&self) -> Option<u64> {
        match self {
            Json::Num(raw) => raw.parse::<u64>().ok().or_else(|| {
                raw.parse::<f64>()
                    .ok()
                    .filter(|v| *v >= 0.0)
                    .map(|v| v as u64)
            }),
            _ => None,
        }
    }

    pub fn num(v: u64) -> Json {
        Json::Num(v.to_string())
    }

    pub fn str(s: impl Into<String>) -> Json {
        Json::Str(s.into())
    }

    pub fn obj(pairs: Vec<(&str, Json)>) -> Json {
        Json::Obj(pairs.into_iter().map(|(k, v)| (k.to_string(), v)).collect())
    }

    pub fn to_string_compact(&self) -> String {
        let mut out = String::new();
        self.write(&mut out);
        out
    }

    fn write(&self, out: &mut String) {
        match self {
            Json::Null => out.push_str("null"),
            Json::Bool(true) => out.push_str("true"),
            Json::Bool(false) => out.push_str("false"),
            Json::Num(raw) => out.push_str(raw),
            Json::Str(s) => write_json_string(s, out),
            Json::Arr(items) => {
                out.push('[');
                for (i, item) in items.iter().enumerate() {
                    if i > 0 {
                        out.push(',');
                    }
                    item.write(out);
                }
                out.push(']');
            }
            Json::Obj(pairs) => {
                out.push('{');
                for (i, (k, v)) in pairs.iter().enumerate() {
                    if i > 0 {
                        out.push(',');
                    }
                    write_json_string(k, out);
                    out.push(':');
                    v.write(out);
                }
                out.push('}');
            }
        }
    }
}

fn write_json_string(s: &str, out: &mut String) {
    out.push('"');
    for c in s.chars() {
        match c {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            '\u{08}' => out.push_str("\\b"),
            '\u{0c}' => out.push_str("\\f"),
            c if (c as u32) < 0x20 => {
                out.push_str(&format!("\\u{:04x}", c as u32));
            }
            c => out.push(c),
        }
    }
    out.push('"');
}

/// Parse one JSON document. Depth is capped so hostile input cannot
/// overflow the stack.
pub fn parse_json(src: &str) -> Result<Json, String> {
    let chars: Vec<char> = src.chars().collect();
    let mut p = JsonParser { chars, pos: 0 };
    p.skip_ws();
    let value = p.value(0)?;
    p.skip_ws();
    if p.pos != p.chars.len() {
        return Err(format!("trailing characters at {}", p.pos));
    }
    Ok(value)
}

struct JsonParser {
    chars: Vec<char>,
    pos: usize,
}

impl JsonParser {
    fn peek(&self) -> Option<char> {
        self.chars.get(self.pos).copied()
    }

    fn skip_ws(&mut self) {
        while matches!(self.peek(), Some(' ' | '\t' | '\n' | '\r')) {
            self.pos += 1;
        }
    }

    fn expect(&mut self, want: char) -> Result<(), String> {
        if self.peek() == Some(want) {
            self.pos += 1;
            Ok(())
        } else {
            Err(format!("expected {want:?} at {}", self.pos))
        }
    }

    fn literal(&mut self, word: &str, value: Json) -> Result<Json, String> {
        for c in word.chars() {
            self.expect(c)?;
        }
        Ok(value)
    }

    fn value(&mut self, depth: usize) -> Result<Json, String> {
        if depth > 128 {
            return Err("JSON nesting too deep".to_string());
        }
        match self.peek() {
            Some('{') => {
                self.pos += 1;
                let mut pairs = Vec::new();
                self.skip_ws();
                if self.peek() == Some('}') {
                    self.pos += 1;
                    return Ok(Json::Obj(pairs));
                }
                loop {
                    self.skip_ws();
                    let key = match self.value(depth + 1)? {
                        Json::Str(s) => s,
                        _ => return Err(format!("object key must be string at {}", self.pos)),
                    };
                    self.skip_ws();
                    self.expect(':')?;
                    self.skip_ws();
                    let val = self.value(depth + 1)?;
                    pairs.push((key, val));
                    self.skip_ws();
                    match self.peek() {
                        Some(',') => self.pos += 1,
                        Some('}') => {
                            self.pos += 1;
                            return Ok(Json::Obj(pairs));
                        }
                        _ => return Err(format!("expected , or }} at {}", self.pos)),
                    }
                }
            }
            Some('[') => {
                self.pos += 1;
                let mut items = Vec::new();
                self.skip_ws();
                if self.peek() == Some(']') {
                    self.pos += 1;
                    return Ok(Json::Arr(items));
                }
                loop {
                    self.skip_ws();
                    items.push(self.value(depth + 1)?);
                    self.skip_ws();
                    match self.peek() {
                        Some(',') => self.pos += 1,
                        Some(']') => {
                            self.pos += 1;
                            return Ok(Json::Arr(items));
                        }
                        _ => return Err(format!("expected , or ] at {}", self.pos)),
                    }
                }
            }
            Some('"') => Ok(Json::Str(self.string()?)),
            Some('t') => self.literal("true", Json::Bool(true)),
            Some('f') => self.literal("false", Json::Bool(false)),
            Some('n') => self.literal("null", Json::Null),
            Some(c) if c == '-' || c.is_ascii_digit() => self.number(),
            _ => Err(format!("unexpected character at {}", self.pos)),
        }
    }

    fn number(&mut self) -> Result<Json, String> {
        let start = self.pos;
        if self.peek() == Some('-') {
            self.pos += 1;
        }
        while matches!(self.peek(), Some(c) if c.is_ascii_digit()) {
            self.pos += 1;
        }
        if self.peek() == Some('.') {
            self.pos += 1;
            while matches!(self.peek(), Some(c) if c.is_ascii_digit()) {
                self.pos += 1;
            }
        }
        if matches!(self.peek(), Some('e' | 'E')) {
            self.pos += 1;
            if matches!(self.peek(), Some('+' | '-')) {
                self.pos += 1;
            }
            while matches!(self.peek(), Some(c) if c.is_ascii_digit()) {
                self.pos += 1;
            }
        }
        let raw: String = self.chars[start..self.pos].iter().collect();
        if raw.is_empty() || raw == "-" || raw.parse::<f64>().is_err() {
            return Err(format!("invalid number at {start}"));
        }
        Ok(Json::Num(raw))
    }

    fn hex4(&mut self) -> Result<u32, String> {
        let mut v: u32 = 0;
        for _ in 0..4 {
            let c = self.peek().ok_or("truncated \\u escape")?;
            let d = c.to_digit(16).ok_or("bad \\u escape")?;
            v = v * 16 + d;
            self.pos += 1;
        }
        Ok(v)
    }

    fn string(&mut self) -> Result<String, String> {
        self.expect('"')?;
        let mut out = String::new();
        loop {
            let c = self.peek().ok_or("unterminated string")?;
            self.pos += 1;
            match c {
                '"' => return Ok(out),
                '\\' => {
                    let e = self.peek().ok_or("unterminated escape")?;
                    self.pos += 1;
                    match e {
                        '"' => out.push('"'),
                        '\\' => out.push('\\'),
                        '/' => out.push('/'),
                        'b' => out.push('\u{08}'),
                        'f' => out.push('\u{0c}'),
                        'n' => out.push('\n'),
                        'r' => out.push('\r'),
                        't' => out.push('\t'),
                        'u' => {
                            let hi = self.hex4()?;
                            if (0xd800..0xdc00).contains(&hi)
                                && self.peek() == Some('\\')
                                && self.chars.get(self.pos + 1) == Some(&'u')
                            {
                                self.pos += 2;
                                let lo = self.hex4()?;
                                if (0xdc00..0xe000).contains(&lo) {
                                    let cp = 0x10000 + ((hi - 0xd800) << 10) + (lo - 0xdc00);
                                    out.push(char::from_u32(cp).unwrap_or('\u{fffd}'));
                                } else {
                                    out.push('\u{fffd}');
                                    out.push(char::from_u32(lo).unwrap_or('\u{fffd}'));
                                }
                            } else {
                                out.push(char::from_u32(hi).unwrap_or('\u{fffd}'));
                            }
                        }
                        _ => return Err(format!("bad escape \\{e}")),
                    }
                }
                c => out.push(c),
            }
        }
    }
}

// ------------------------------------------------------- trilingual table

/// One trilingual vocabulary entry: English = Banglish = Bangla,
/// mirroring `lexer::canonical`. Kinds: "keyword", "type", "builtin".
pub struct Word {
    pub en: &'static str,
    pub banglish: &'static str,
    pub bangla: &'static str,
    pub kind: &'static str,
    pub doc: &'static str,
}

const fn w(
    en: &'static str,
    banglish: &'static str,
    bangla: &'static str,
    kind: &'static str,
    doc: &'static str,
) -> Word {
    Word {
        en,
        banglish,
        bangla,
        kind,
        doc,
    }
}

/// The editor vocabulary. Every spelling here must canonicalise to
/// `en` in `lexer::canonical` (a unit test pins that), so hover and
/// completion can never drift from the language itself.
pub const WORDS: &[Word] = &[
    w("fn", "kaj", "কাজ", "keyword", "Function declaration."),
    w("let", "dhoro", "ধরো", "keyword", "Immutable binding."),
    w(
        "mut",
        "bodlano",
        "বদলানো",
        "keyword",
        "Mutable binding or reference.",
    ),
    w(
        "return",
        "ferot",
        "ফেরত",
        "keyword",
        "Return a value from the function.",
    ),
    w("if", "jodi", "যদি", "keyword", "Conditional branch."),
    w("else", "nahole", "নাহলে", "keyword", "Alternative branch."),
    w(
        "while",
        "jotokkhon",
        "যতক্ষণ",
        "keyword",
        "Loop while the condition holds.",
    ),
    w(
        "for",
        "jonno",
        "জন্য",
        "keyword",
        "Iterate over a range or collection.",
    ),
    w(
        "in",
        "bhitore",
        "ভিতরে",
        "keyword",
        "Iterator source in a for loop.",
    ),
    w("loop", "ghurni", "ঘূর্ণি", "keyword", "Unconditional loop."),
    w(
        "break",
        "thamo",
        "থামো",
        "keyword",
        "Leave the innermost loop.",
    ),
    w(
        "continue",
        "choluk",
        "চলুক",
        "keyword",
        "Skip to the next loop iteration.",
    ),
    w("match", "milao", "মেলাও", "keyword", "Pattern matching."),
    w(
        "struct",
        "kathamo",
        "কাঠামো",
        "keyword",
        "Struct declaration.",
    ),
    w("enum", "talika", "তালিকা", "keyword", "Enum declaration."),
    w("trait", "gun", "গুণ", "keyword", "Trait declaration."),
    w(
        "impl",
        "bastobayon",
        "বাস্তবায়ন",
        "keyword",
        "Implementation block.",
    ),
    w("self", "ami", "আমি", "keyword", "The receiver value."),
    w("Self", "nije", "নিজে", "keyword", "The implementing type."),
    w("main", "mul", "মূল", "keyword", "Program entry point name."),
    w("true", "sotto", "সত্য", "keyword", "Boolean true."),
    w("false", "mittha", "মিথ্যা", "keyword", "Boolean false."),
    w(
        "const",
        "sthir",
        "স্থির",
        "keyword",
        "Compile-time constant.",
    ),
    w("static", "sthayi", "স্থায়ী", "keyword", "Static item."),
    w("type", "prokar", "প্রকার", "keyword", "Type alias."),
    w(
        "use",
        "byabohar",
        "ব্যবহার",
        "keyword",
        "Import a module path.",
    ),
    w(
        "mod",
        "module",
        "মডিউল",
        "keyword",
        "Module declaration or import.",
    ),
    w("pub", "prokashyo", "প্রকাশ্য", "keyword", "Public visibility."),
    w("priv", "gopon", "গোপন", "keyword", "Private visibility."),
    w(
        "priv_pkg",
        "package_gopon",
        "প্যাকেজ_গোপন",
        "keyword",
        "Package-private field visibility.",
    ),
    w(
        "defer",
        "sheshe_koro",
        "শেষে_করো",
        "keyword",
        "Run at scope exit.",
    ),
    w(
        "async",
        "ekshathe",
        "একসাথে",
        "keyword",
        "Asynchronous function.",
    ),
    w("await", "opekkha", "অপেক্ষা", "keyword", "Await a future."),
    w(
        "dyn",
        "choloman",
        "চলমান",
        "keyword",
        "Dynamic dispatch type.",
    ),
    w("inline", "shorashori", "সরাসরি", "keyword", "Inline hint."),
    w(
        "decl",
        "ghoshona",
        "ঘোষণা",
        "keyword",
        "Foreign declaration.",
    ),
    w("extern", "bahir", "বাহির", "keyword", "External linkage."),
    w(
        "where",
        "jekhane",
        "যেখানে",
        "keyword",
        "Where clause bounds.",
    ),
    w("as", "hisebe", "হিসেবে", "keyword", "Cast or alias."),
    w("move", "sorano", "সরানো", "keyword", "Move capture."),
    w("macro", "makro", "ম্যাক্রো", "keyword", "Macro declaration."),
    w("derive", "udbhuto", "উদ্ভূত", "keyword", "Derive attribute."),
    w(
        "unsafe",
        "onirapod",
        "অনিরাপদ",
        "keyword",
        "Raw-pointer region; the checker still applies.",
    ),
    w("i64", "songkhya", "সংখ্যা", "type", "Signed 64-bit integer."),
    w("i8", "songkhya8", "সংখ্যা৮", "type", "Signed 8-bit integer."),
    w(
        "i16",
        "songkhya16",
        "সংখ্যা১৬",
        "type",
        "Signed 16-bit integer.",
    ),
    w(
        "i32",
        "songkhya32",
        "সংখ্যা৩২",
        "type",
        "Signed 32-bit integer.",
    ),
    w(
        "u8",
        "osongkhya8",
        "অসংখ্যা৮",
        "type",
        "Unsigned 8-bit integer.",
    ),
    w(
        "u16",
        "osongkhya16",
        "অসংখ্যা১৬",
        "type",
        "Unsigned 16-bit integer.",
    ),
    w(
        "u32",
        "osongkhya32",
        "অসংখ্যা৩২",
        "type",
        "Unsigned 32-bit integer.",
    ),
    w(
        "u64",
        "osongkhya64",
        "অসংখ্যা৬৪",
        "type",
        "Unsigned 64-bit integer.",
    ),
    w(
        "usize",
        "akarsongkhya",
        "আকারসংখ্যা",
        "type",
        "Pointer-sized unsigned integer.",
    ),
    w(
        "isize",
        "chinhoakarsongkhya",
        "চিহ্নআকারসংখ্যা",
        "type",
        "Pointer-sized signed integer.",
    ),
    w("f64", "doshomik64", "দশমিক৬৪", "type", "64-bit float."),
    w("f32", "doshomik32", "দশমিক৩২", "type", "32-bit float."),
    w("bool", "bul", "বুল", "type", "Boolean."),
    w("char", "akkhor", "অক্ষর", "type", "One Unicode scalar."),
    w("str", "lekha", "লেখা", "type", "Borrowed string slice."),
    w("String", "nijlekha", "নিজলেখা", "type", "Owned string."),
    w("Vec", "vektor", "ভেক্টর", "type", "Growable vector."),
    w("Map", "manchitro", "মানচিত্র", "type", "Key-value map."),
    w("Box", "baksho", "বাক্স", "type", "Heap box."),
    w("Cell", "ghor", "ঘর", "type", "Interior-mutability cell."),
    w(
        "Option",
        "bikolpo",
        "বিকল্প",
        "type",
        "Optional value: Some or None.",
    ),
    w("Some", "kichu", "কিছু", "builtin", "Option with a value."),
    w("None", "nei", "নেই", "builtin", "Option without a value."),
    w("Result", "folafol", "ফলাফল", "type", "Result: Ok or Err."),
    w("Ok", "thik", "ঠিক", "builtin", "Successful result."),
    w("Err", "bhul", "ভুল", "builtin", "Failed result."),
    w(
        "len",
        "doirgho",
        "দৈর্ঘ্য",
        "builtin",
        "Length of a string, slice or vector.",
    ),
    w(
        "panic",
        "panik",
        "প্যানিক",
        "builtin",
        "Abort with a message.",
    ),
    w(
        "drop",
        "fele_dao",
        "ফেলে_দাও",
        "builtin",
        "Drop a value explicitly.",
    ),
    w("Future", "Bhabishyat", "ভবিষ্যৎ", "type", "Async future."),
    w("Task", "KajDol", "কাজদল", "type", "Spawned async task."),
];

fn lookup_word(word: &str) -> Option<&'static Word> {
    WORDS
        .iter()
        .find(|e| e.en == word || e.banglish == word || e.bangla == word)
}

// ------------------------------------------------------------- positions

fn line_text(text: &str, line: usize) -> &str {
    text.lines().nth(line).unwrap_or("")
}

/// LSP `character` (UTF-16 units) -> char index within the line.
fn utf16_to_char_idx(line: &str, utf16_col: usize) -> usize {
    let mut units = 0usize;
    for (i, c) in line.chars().enumerate() {
        if units >= utf16_col {
            return i;
        }
        units += c.len_utf16();
    }
    line.chars().count()
}

/// Char index within the line -> LSP `character` (UTF-16 units).
fn char_idx_to_utf16(line: &str, char_idx: usize) -> usize {
    line.chars().take(char_idx).map(|c| c.len_utf16()).sum()
}

fn is_word_char(c: char) -> bool {
    c.is_ascii_alphanumeric() || c == '_' || (c as u32) >= 128
}

/// Word under (line, utf16_col), with its LSP range. `None` when the
/// cursor is not on a word character (a cursor directly after a
/// word still counts, matching editor hover behaviour).
fn word_at(text: &str, line: usize, utf16_col: usize) -> Option<(String, Json)> {
    let line_str = line_text(text, line);
    let chars: Vec<char> = line_str.chars().collect();
    let mut idx = utf16_to_char_idx(line_str, utf16_col);
    if idx >= chars.len() || !is_word_char(chars[idx]) {
        if idx == 0 || idx > chars.len() || !is_word_char(chars[idx - 1]) {
            return None;
        }
        idx -= 1;
    }
    let mut start = idx;
    while start > 0 && is_word_char(chars[start - 1]) {
        start -= 1;
    }
    let mut end = idx + 1;
    while end < chars.len() && is_word_char(chars[end]) {
        end += 1;
    }
    let word: String = chars[start..end].iter().collect();
    let range = range_json(
        line,
        char_idx_to_utf16(line_str, start),
        line,
        char_idx_to_utf16(line_str, end),
    );
    Some((word, range))
}

fn position_json(line: usize, character: usize) -> Json {
    Json::obj(vec![
        ("line", Json::num(line as u64)),
        ("character", Json::num(character as u64)),
    ])
}

fn range_json(sl: usize, sc: usize, el: usize, ec: usize) -> Json {
    Json::obj(vec![
        ("start", position_json(sl, sc)),
        ("end", position_json(el, ec)),
    ])
}

/// Byte offset of an LSP position, for applying ranged edits.
fn offset_of(text: &str, line: usize, utf16_col: usize) -> usize {
    let mut offset = 0usize;
    for (i, l) in text.split_inclusive('\n').enumerate() {
        if i == line {
            let trimmed = l.trim_end_matches(['\n', '\r']);
            let char_idx = utf16_to_char_idx(trimmed, utf16_col);
            let byte_idx: usize = trimmed.chars().take(char_idx).map(|c| c.len_utf8()).sum();
            return offset + byte_idx;
        }
        offset += l.len();
    }
    text.len()
}

// ------------------------------------------------------------ diagnostics

/// Position (0-based line, char index) of the first token matching
/// the first backticked name in a diagnostic message, if any.
fn named_token_pos(text: &str, msg: &str) -> Option<(usize, usize)> {
    let start = msg.find('`')? + 1;
    let end = msg[start..].find('`')? + start;
    let name = &msg[start..end];
    if name.is_empty() || !name.chars().all(is_word_char) {
        return None;
    }
    let toks = lexer::lex(text).ok()?;
    toks.iter().find_map(|tok| match &tok.tok {
        Tok::Ident(id) if id == name || tok.raw == name => {
            Some((tok.line.saturating_sub(1), tok.col.saturating_sub(1)))
        }
        _ => None,
    })
}

/// Diagnostics for one document from the real checker pipeline.
pub fn diagnostics_for(text: &str) -> Vec<Json> {
    match crate::check_source(text) {
        Ok(_) => Vec::new(),
        Err(diags) => diags
            .iter()
            .map(|d| {
                // Checker diagnostics carry the enclosing fn line
                // and column 1; when the message names a backticked
                // identifier, point at that token in the document
                // instead of the line start.
                let (line, char_idx) = if d.col <= 1 {
                    named_token_pos(text, &d.msg)
                        .unwrap_or((d.line.saturating_sub(1), d.col.saturating_sub(1)))
                } else {
                    (d.line.saturating_sub(1), d.col.saturating_sub(1))
                };
                let line_str = line_text(text, line);
                let start = char_idx_to_utf16(line_str, char_idx);
                // Underline the word at the error site when there
                // is one, else a single character.
                let width = word_at(text, line, start)
                    .map(|(word, _)| word.chars().map(|c| c.len_utf16()).sum::<usize>())
                    .unwrap_or(1)
                    .max(1);
                Json::obj(vec![
                    ("range", range_json(line, start, line, start + width)),
                    ("severity", Json::num(1)), // Error
                    ("source", Json::str("pirbaba")),
                    ("message", Json::str(d.msg.clone())),
                ])
            })
            .collect(),
    }
}

fn publish_diagnostics(uri: &str, text: &str) -> Json {
    Json::obj(vec![
        ("jsonrpc", Json::str("2.0")),
        ("method", Json::str("textDocument/publishDiagnostics")),
        (
            "params",
            Json::obj(vec![
                ("uri", Json::str(uri)),
                ("diagnostics", Json::Arr(diagnostics_for(text))),
            ]),
        ),
    ])
}

// ------------------------------------------------- hover/completion/symbols

fn fn_signature(f: &FnDecl) -> String {
    let params: Vec<String> = f
        .params
        .iter()
        .map(|p| {
            if p.is_self {
                match p.self_ref {
                    Some(true) => "&mut self".to_string(),
                    Some(false) => "&self".to_string(),
                    None => "self".to_string(),
                }
            } else {
                format!(
                    "{}{}: {}",
                    if p.mutable { "mut " } else { "" },
                    p.name,
                    p.ty.name()
                )
            }
        })
        .collect();
    let generics = if f.generics.is_empty() {
        String::new()
    } else {
        format!("<{}>", f.generics.join(", "))
    };
    format!(
        "fn {}{}({}) -> {}",
        f.name,
        generics,
        params.join(", "),
        f.ret.name()
    )
}

/// Hover markdown for a word: trilingual vocabulary first, then a
/// declaration written in this document (fn/struct/enum/trait/
/// const/alias, matched on the canonical name so `mul` hovers as
/// `main`).
fn hover_markdown(text: &str, word: &str) -> Option<String> {
    if let Some(e) = lookup_word(word) {
        return Some(format!(
            "**{}** — {} ({})\n\nEnglish: `{}` · Banglish: `{}` · Bangla: `{}`",
            word, e.doc, e.kind, e.en, e.banglish, e.bangla
        ));
    }
    let canonical = lexer::canonical(word).unwrap_or(word);
    let prog = crate::parser::parse_source(text).ok()?;
    for f in &prog.fns {
        if f.name == canonical {
            return Some(format!("```pirbaba\n{}\n```", fn_signature(f)));
        }
    }
    for s in &prog.structs {
        if s.name == canonical {
            let fields: Vec<String> = s
                .fields
                .iter()
                .map(|(n, t, _)| format!("{n}: {}", t.name()))
                .collect();
            return Some(format!(
                "```pirbaba\nstruct {} {{ {} }}\n```",
                s.name,
                fields.join(", ")
            ));
        }
    }
    for e in &prog.enums {
        if e.name == canonical {
            let variants: Vec<&str> = e.variants.iter().map(|(n, _)| n.as_str()).collect();
            return Some(format!(
                "```pirbaba\nenum {} {{ {} }}\n```",
                e.name,
                variants.join(", ")
            ));
        }
    }
    for t in &prog.traits {
        if t.name == canonical {
            return Some(format!(
                "```pirbaba\ntrait {} ({} methods)\n```",
                t.name,
                t.methods.len()
            ));
        }
    }
    for (name, ty, _) in &prog.consts {
        if name == canonical {
            return Some(format!("```pirbaba\nconst {name}: {}\n```", ty.name()));
        }
    }
    for (name, ty) in &prog.aliases {
        if name == canonical {
            return Some(format!("```pirbaba\ntype {name} = {}\n```", ty.name()));
        }
    }
    None
}

fn completion_items(text: &str) -> Vec<Json> {
    let mut items = Vec::new();
    // CompletionItemKind: Keyword=14, TypeParameter=25, Value=12.
    for e in WORDS {
        let kind = match e.kind {
            "keyword" => 14,
            "type" => 25,
            _ => 12,
        };
        for label in [e.en, e.banglish, e.bangla] {
            items.push(Json::obj(vec![
                ("label", Json::str(label)),
                ("kind", Json::num(kind)),
                (
                    "detail",
                    Json::str(format!(
                        "{} = {} = {} ({})",
                        e.en, e.banglish, e.bangla, e.kind
                    )),
                ),
                ("documentation", Json::str(e.doc)),
            ]));
        }
    }
    // Declarations from this document. CompletionItemKind:
    // Function=3, Struct=22, Enum=13, Interface=11, Constant=21.
    if let Ok(prog) = crate::parser::parse_source(text) {
        for f in &prog.fns {
            items.push(Json::obj(vec![
                ("label", Json::str(f.name.clone())),
                ("kind", Json::num(3)),
                ("detail", Json::str(fn_signature(f))),
            ]));
        }
        for s in &prog.structs {
            items.push(Json::obj(vec![
                ("label", Json::str(s.name.clone())),
                ("kind", Json::num(22)),
                ("detail", Json::str(format!("struct {}", s.name))),
            ]));
        }
        for e in &prog.enums {
            items.push(Json::obj(vec![
                ("label", Json::str(e.name.clone())),
                ("kind", Json::num(13)),
                ("detail", Json::str(format!("enum {}", e.name))),
            ]));
        }
        for t in &prog.traits {
            items.push(Json::obj(vec![
                ("label", Json::str(t.name.clone())),
                ("kind", Json::num(11)),
                ("detail", Json::str(format!("trait {}", t.name))),
            ]));
        }
        for (name, ty, _) in &prog.consts {
            items.push(Json::obj(vec![
                ("label", Json::str(name.clone())),
                ("kind", Json::num(21)),
                ("detail", Json::str(format!("const {name}: {}", ty.name()))),
            ]));
        }
    }
    items
}

/// Locate a declaration name token: first identifier token whose
/// canonical form is `name` and whose previous identifier token is
/// the declaration keyword (`fn`, `struct`, ...). Falls back to the
/// first token with that name, then to the document start. Returns
/// the LSP range of the name as written (raw spelling).
fn decl_range(text: &str, keyword: &str, name: &str) -> Json {
    let fallback = range_json(0, 0, 0, 0);
    let toks = match lexer::lex(text) {
        Ok(t) => t,
        Err(_) => return fallback,
    };
    let mut first_match: Option<Json> = None;
    let mut prev_ident: Option<&str> = None;
    for tok in &toks {
        if let Tok::Ident(id) = &tok.tok {
            if id == name {
                let line = tok.line.saturating_sub(1);
                let line_str = line_text(text, line);
                let start = char_idx_to_utf16(line_str, tok.col.saturating_sub(1));
                let width: usize = tok.raw.chars().map(|c| c.len_utf16()).sum();
                let range = range_json(line, start, line, start + width.max(1));
                if prev_ident == Some(keyword) {
                    return range;
                }
                if first_match.is_none() {
                    first_match = Some(range);
                }
            }
            prev_ident = Some(id.as_str());
        }
    }
    first_match.unwrap_or(fallback)
}

fn symbol(name: &str, detail: String, kind: u64, range: Json, children: Vec<Json>) -> Json {
    let mut pairs = vec![
        ("name", Json::str(name)),
        ("detail", Json::str(detail)),
        ("kind", Json::num(kind)),
        ("range", range.clone()),
        ("selectionRange", range),
    ];
    if !children.is_empty() {
        pairs.push(("children", Json::Arr(children)));
    }
    Json::obj(pairs)
}

/// Hierarchical DocumentSymbol list. SymbolKind: Function=12,
/// Struct=23, Enum=10, Interface=11, Constant=14, Method=6,
/// Field=8, EnumMember=22, Variable=13 (type alias).
fn document_symbols(text: &str) -> Vec<Json> {
    let prog: Program = match crate::parser::parse_source(text) {
        Ok(p) => p,
        Err(_) => return Vec::new(),
    };
    let mut out = Vec::new();
    for f in &prog.fns {
        out.push(symbol(
            &f.name,
            fn_signature(f),
            12,
            decl_range(text, "fn", &f.name),
            Vec::new(),
        ));
    }
    for s in &prog.structs {
        let children = s
            .fields
            .iter()
            .map(|(n, t, _)| symbol(n, t.name(), 8, decl_range(text, "", n), Vec::new()))
            .collect();
        out.push(symbol(
            &s.name,
            format!("struct {}", s.name),
            23,
            decl_range(text, "struct", &s.name),
            children,
        ));
    }
    for e in &prog.enums {
        let children = e
            .variants
            .iter()
            .map(|(n, payload)| {
                let detail = match payload {
                    Some(t) => format!("{}({})", n, t.name()),
                    None => n.clone(),
                };
                symbol(n, detail, 22, decl_range(text, "", n), Vec::new())
            })
            .collect();
        out.push(symbol(
            &e.name,
            format!("enum {}", e.name),
            10,
            decl_range(text, "enum", &e.name),
            children,
        ));
    }
    for t in &prog.traits {
        let children = t
            .methods
            .iter()
            .map(|m| {
                symbol(
                    &m.name,
                    fn_signature(m),
                    6,
                    decl_range(text, "fn", &m.name),
                    Vec::new(),
                )
            })
            .collect();
        out.push(symbol(
            &t.name,
            format!("trait {}", t.name),
            11,
            decl_range(text, "trait", &t.name),
            children,
        ));
    }
    for imp in &prog.impls {
        let children = imp
            .methods
            .iter()
            .map(|m| {
                symbol(
                    &m.name,
                    fn_signature(m),
                    6,
                    decl_range(text, "fn", &m.name),
                    Vec::new(),
                )
            })
            .collect();
        let detail = match &imp.trait_name {
            Some(t) => format!("impl {t} for {}", imp.type_name),
            None => format!("impl {}", imp.type_name),
        };
        out.push(symbol(
            &imp.type_name,
            detail,
            23,
            decl_range(text, "impl", &imp.type_name),
            children,
        ));
    }
    for (name, ty, _) in &prog.consts {
        out.push(symbol(
            name,
            format!("const {name}: {}", ty.name()),
            14,
            decl_range(text, "const", name),
            Vec::new(),
        ));
    }
    for (name, ty) in &prog.aliases {
        out.push(symbol(
            name,
            format!("type {name} = {}", ty.name()),
            13,
            decl_range(text, "type", name),
            Vec::new(),
        ));
    }
    out
}

// ---------------------------------------------------------------- server

/// LSP server state. Feed it one JSON-RPC message at a time with
/// [`Server::handle_message`]; it returns the messages to send back
/// (responses and `publishDiagnostics` notifications), each as one
/// compact JSON string without framing.
#[derive(Default)]
pub struct Server {
    docs: HashMap<String, String>,
    initialized: bool,
    shutdown: bool,
    exit_code: Option<i32>,
}

impl Server {
    pub fn new() -> Server {
        Server::default()
    }

    /// Set once an `exit` notification arrives: 0 after a proper
    /// `shutdown`, 1 otherwise (LSP specification).
    pub fn exit_code(&self) -> Option<i32> {
        self.exit_code
    }

    pub fn handle_message(&mut self, raw: &str) -> Vec<String> {
        let msg = match parse_json(raw) {
            Ok(m) => m,
            Err(e) => {
                return vec![error_response(
                    Json::Null,
                    -32700,
                    &format!("parse error: {e}"),
                )];
            }
        };
        let method = msg.get("method").and_then(|m| m.as_str()).unwrap_or("");
        let id = msg.get("id").cloned();
        let params = msg.get("params").cloned().unwrap_or(Json::Null);

        // Responses to server->client requests: this core sends
        // none, so anything without a method is ignored.
        if method.is_empty() {
            return Vec::new();
        }
        if method == "exit" {
            self.exit_code = Some(if self.shutdown { 0 } else { 1 });
            return Vec::new();
        }
        if !self.initialized && method != "initialize" {
            return match id {
                Some(id) => vec![error_response(id, -32002, "server not initialized")],
                None => Vec::new(),
            };
        }
        if self.shutdown {
            return match id {
                Some(id) => vec![error_response(id, -32600, "server is shutting down")],
                None => Vec::new(),
            };
        }

        match method {
            "initialize" => {
                self.initialized = true;
                respond(id, initialize_result())
            }
            "initialized" | "$/cancelRequest" | "$/setTrace" => Vec::new(),
            "shutdown" => {
                self.shutdown = true;
                respond(id, Json::Null)
            }
            "textDocument/didOpen" => {
                let doc = params.get("textDocument");
                let uri = doc
                    .and_then(|d| d.get("uri"))
                    .and_then(|u| u.as_str())
                    .unwrap_or("")
                    .to_string();
                let text = doc
                    .and_then(|d| d.get("text"))
                    .and_then(|t| t.as_str())
                    .unwrap_or("")
                    .to_string();
                let note = publish_diagnostics(&uri, &text);
                self.docs.insert(uri, text);
                vec![note.to_string_compact()]
            }
            "textDocument/didChange" => {
                let uri = doc_uri(&params);
                let mut text = self.docs.get(&uri).cloned().unwrap_or_default();
                if let Some(changes) = params.get("contentChanges").and_then(|c| c.as_arr()) {
                    for change in changes {
                        let new_text = change.get("text").and_then(|t| t.as_str()).unwrap_or("");
                        match change.get("range") {
                            Some(range) => {
                                let (sl, sc) = pos_of(range.get("start"));
                                let (el, ec) = pos_of(range.get("end"));
                                let start = offset_of(&text, sl, sc);
                                let end = offset_of(&text, el, ec).max(start);
                                text.replace_range(start..end, new_text);
                            }
                            None => text = new_text.to_string(),
                        }
                    }
                }
                let note = publish_diagnostics(&uri, &text);
                self.docs.insert(uri, text);
                vec![note.to_string_compact()]
            }
            "textDocument/didClose" => {
                let uri = doc_uri(&params);
                self.docs.remove(&uri);
                // Clear diagnostics for the closed document.
                let note = Json::obj(vec![
                    ("jsonrpc", Json::str("2.0")),
                    ("method", Json::str("textDocument/publishDiagnostics")),
                    (
                        "params",
                        Json::obj(vec![
                            ("uri", Json::str(uri)),
                            ("diagnostics", Json::Arr(Vec::new())),
                        ]),
                    ),
                ]);
                vec![note.to_string_compact()]
            }
            "textDocument/didSave" => {
                let uri = doc_uri(&params);
                if let Some(text) = params.get("text").and_then(|t| t.as_str()) {
                    self.docs.insert(uri.clone(), text.to_string());
                }
                match self.docs.get(&uri) {
                    Some(text) => vec![publish_diagnostics(&uri, text).to_string_compact()],
                    None => Vec::new(),
                }
            }
            "textDocument/hover" => {
                let uri = doc_uri(&params);
                let (line, col) = pos_of(params.get("position"));
                let result = self.docs.get(&uri).and_then(|text| {
                    let (word, range) = word_at(text, line, col)?;
                    let markdown = hover_markdown(text, &word)?;
                    Some(Json::obj(vec![
                        (
                            "contents",
                            Json::obj(vec![
                                ("kind", Json::str("markdown")),
                                ("value", Json::str(markdown)),
                            ]),
                        ),
                        ("range", range),
                    ]))
                });
                respond(id, result.unwrap_or(Json::Null))
            }
            "textDocument/completion" => {
                let uri = doc_uri(&params);
                let text = self.docs.get(&uri).cloned().unwrap_or_default();
                respond(
                    id,
                    Json::obj(vec![
                        ("isIncomplete", Json::Bool(false)),
                        ("items", Json::Arr(completion_items(&text))),
                    ]),
                )
            }
            "textDocument/documentSymbol" => {
                let uri = doc_uri(&params);
                let text = self.docs.get(&uri).cloned().unwrap_or_default();
                respond(id, Json::Arr(document_symbols(&text)))
            }
            _ => match id {
                Some(id) => vec![error_response(
                    id,
                    -32601,
                    &format!("method not found: {method}"),
                )],
                None => Vec::new(),
            },
        }
    }
}

fn doc_uri(params: &Json) -> String {
    params
        .get("textDocument")
        .and_then(|d| d.get("uri"))
        .and_then(|u| u.as_str())
        .unwrap_or("")
        .to_string()
}

fn pos_of(pos: Option<&Json>) -> (usize, usize) {
    let line = pos
        .and_then(|p| p.get("line"))
        .and_then(|v| v.as_u64())
        .unwrap_or(0) as usize;
    let character = pos
        .and_then(|p| p.get("character"))
        .and_then(|v| v.as_u64())
        .unwrap_or(0) as usize;
    (line, character)
}

fn respond(id: Option<Json>, result: Json) -> Vec<String> {
    match id {
        Some(id) => vec![Json::obj(vec![
            ("jsonrpc", Json::str("2.0")),
            ("id", id),
            ("result", result),
        ])
        .to_string_compact()],
        None => Vec::new(),
    }
}

fn error_response(id: Json, code: i64, message: &str) -> String {
    Json::obj(vec![
        ("jsonrpc", Json::str("2.0")),
        ("id", id),
        (
            "error",
            Json::obj(vec![
                ("code", Json::Num(code.to_string())),
                ("message", Json::str(message)),
            ]),
        ),
    ])
    .to_string_compact()
}

fn initialize_result() -> Json {
    Json::obj(vec![
        (
            "capabilities",
            Json::obj(vec![
                // 1 = Full document sync.
                ("textDocumentSync", Json::num(1)),
                ("hoverProvider", Json::Bool(true)),
                (
                    "completionProvider",
                    Json::obj(vec![("resolveProvider", Json::Bool(false))]),
                ),
                ("documentSymbolProvider", Json::Bool(true)),
            ]),
        ),
        (
            "serverInfo",
            Json::obj(vec![
                ("name", Json::str("pirbaba-lsp")),
                ("version", Json::str(env!("CARGO_PKG_VERSION"))),
            ]),
        ),
    ])
}

// ---------------------------------------------------------------- framing

/// Read one `Content-Length` framed message. `Ok(None)` on clean
/// EOF before a header.
pub fn read_message<R: BufRead>(reader: &mut R) -> io::Result<Option<String>> {
    let mut content_length: Option<usize> = None;
    loop {
        let mut line = String::new();
        let n = reader.read_line(&mut line)?;
        if n == 0 {
            return Ok(None);
        }
        let trimmed = line.trim_end_matches(['\r', '\n']);
        if trimmed.is_empty() {
            break;
        }
        if let Some((name, value)) = trimmed.split_once(':') {
            if name.trim().eq_ignore_ascii_case("content-length") {
                content_length = value.trim().parse::<usize>().ok();
            }
        }
    }
    let len = match content_length {
        Some(len) => len,
        None => {
            return Err(io::Error::new(
                io::ErrorKind::InvalidData,
                "missing Content-Length header",
            ))
        }
    };
    let mut buf = vec![0u8; len];
    reader.read_exact(&mut buf)?;
    Ok(Some(String::from_utf8_lossy(&buf).into_owned()))
}

/// Write one framed message and flush.
pub fn write_message<W: Write>(writer: &mut W, message: &str) -> io::Result<()> {
    write!(writer, "Content-Length: {}\r\n\r\n", message.len())?;
    writer.write_all(message.as_bytes())?;
    writer.flush()
}

/// Serve until `exit` or EOF. Returns the process exit code.
pub fn serve<R: BufRead, W: Write>(reader: &mut R, writer: &mut W) -> io::Result<i32> {
    let mut server = Server::new();
    while let Some(message) = read_message(reader)? {
        for out in server.handle_message(&message) {
            write_message(writer, &out)?;
        }
        if let Some(code) = server.exit_code() {
            return Ok(code);
        }
    }
    Ok(server.exit_code().unwrap_or(1))
}

/// Entry point for a future `pirbaba lsp` dispatch in `main.rs`.
pub fn run_stdio() -> io::Result<i32> {
    let stdin = io::stdin();
    let stdout = io::stdout();
    let mut reader = io::BufReader::new(stdin.lock());
    let mut writer = io::BufWriter::new(stdout.lock());
    serve(&mut reader, &mut writer)
}

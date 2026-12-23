//! Lexer for Pirbaba source text.
//!
//! Identifiers may be ASCII or any codepoint >= 128 (Bangla script).
//! Trilingual keywords are normalised to their English spelling so the
//! parser/checker/interpreter work on one canonical form; the original
//! spelling is kept in `raw` for diagnostics.

#[derive(Debug, Clone, PartialEq)]
pub enum Tok {
    Ident(String),
    Int(i64),
    Float(f64),
    Str(Vec<u8>),
    Char(char),
    Sym(String),
    Eof,
}

#[derive(Debug, Clone)]
pub struct Token {
    pub tok: Tok,
    pub raw: String,
    pub line: usize,
    pub col: usize,
}

#[derive(Debug, Clone)]
pub struct Diag {
    pub line: usize,
    pub col: usize,
    pub msg: String,
}

impl Diag {
    pub fn new(line: usize, col: usize, msg: impl Into<String>) -> Self {
        Diag {
            line,
            col,
            msg: msg.into(),
        }
    }
}

impl std::fmt::Display for Diag {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "error at {}:{}: {}", self.line, self.col, self.msg)
    }
}

/// Map a trilingual keyword/type/builtin spelling to canonical English.
/// Returns None for ordinary identifiers.
pub fn canonical(word: &str) -> Option<&'static str> {
    Some(match word {
        // keywords: English = Banglish = Bangla
        "fn" | "kaj" | "কাজ" => "fn",
        "let" | "dhoro" | "ধরো" => "let",
        "return" | "ferot" | "ফেরত" => "return",
        "if" | "jodi" | "যদি" => "if",
        "else" | "nahole" | "নাহলে" => "else",
        "while" | "jotokkhon" | "যতক্ষণ" => "while",
        "for" | "jonno" | "জন্য" => "for",
        "true" | "sotto" | "সত্য" => "true",
        "false" | "mittha" | "মিথ্যা" => "false",
        "mut" | "bodlano" | "বদলানো" => "mut",
        "main" | "mul" | "মূল" => "main",
        "struct" | "kathamo" | "কাঠামো" => "struct",
        "enum" | "talika" | "তালিকা" => "enum",
        "match" | "milao" | "মেলাও" => "match",
        "trait" | "gun" | "গুণ" => "trait",
        "impl" | "bastobayon" | "বাস্তবায়ন" => "impl",
        "self" | "ami" | "আমি" => "self",
        "Self" | "nije" | "নিজে" => "Self",
        "unsafe" | "onirapod" | "অনিরাপদ" => "unsafe",
        "defer" | "sheshe_koro" | "শেষে_করো" => "defer",
        "mod" | "module" | "মডিউল" => "mod",
        "use" | "byabohar" | "ব্যবহার" => "use",
        "priv" | "gopon" | "গোপন" => "priv",
        "priv_pkg" | "package_gopon" | "প্যাকেজ_গোপন" => "priv_pkg",
        "type" | "prokar" | "প্রকার" => "type",
        "const" | "sthir" | "স্থির" => "const",
        "static" | "sthayi" | "স্থায়ী" => "static",
        "inline" | "shorashori" | "সরাসরি" => "inline",
        "dyn" | "choloman" | "চলমান" => "dyn",
        "decl" | "ghoshona" | "ঘোষণা" => "decl",
        "len" | "doirgho" | "দৈর্ঘ্য" => "len",
        "break" | "thamo" | "থামো" => "break",
        "continue" | "choluk" | "চলুক" => "continue",
        "async" | "ekshathe" | "একসাথে" => "async",
        "await" | "opekkha" | "অপেক্ষা" => "await",
        "pub" | "prokashyo" | "প্রকাশ্য" => "pub",
        "macro" | "makro" | "ম্যাক্রো" => "macro",
        "macro_rules" | "makro_niom" | "ম্যাক্রো_নিয়ম" => "macro_rules",
        "derive" | "udbhuto" | "উদ্ভূত" => "derive",
        "as" | "hisebe" | "হিসেবে" => "as",
        "loop" | "ghurni" | "ঘূর্ণি" => "loop",
        "move" | "sorano" | "সরানো" => "move",
        "extern" | "bahir" | "বাহির" => "extern",
        "where" | "jekhane" | "যেখানে" => "where",
        "in" | "bhitore" | "ভিতরে" => "in",
        // scalar / builtin types
        "i64" | "songkhya" | "সংখ্যা" => "i64",
        "i8" | "songkhya8" | "সংখ্যা৮" => "i8",
        "i16" | "songkhya16" | "সংখ্যা১৬" => "i16",
        "i32" | "songkhya32" | "সংখ্যা৩২" => "i32",
        "u8" | "osongkhya8" | "অসংখ্যা৮" => "u8",
        "u16" | "osongkhya16" | "অসংখ্যা১৬" => "u16",
        "u32" | "osongkhya32" | "অসংখ্যা৩২" => "u32",
        "u64" | "osongkhya64" | "অসংখ্যা৬৪" => "u64",
        "usize" | "akarsongkhya" | "আকারসংখ্যা" => "usize",
        "isize" | "chinhoakarsongkhya" | "চিহ্নআকারসংখ্যা" => "isize",
        "f64" | "doshomik64" | "দশমিক৬৪" => "f64",
        "f32" | "doshomik32" | "দশমিক৩২" => "f32",
        "bool" | "bul" | "বুল" => "bool",
        "char" | "akkhor" | "অক্ষর" => "char",
        // LC7 c_char is an i8 alias (signed on x86-64 Linux)
        "c_char" | "c_akkhor" | "সি_অক্ষর" => "i8",
        // LC3/LC4/LC9 builtin spellings
        "link_name" | "linko_nam" | "লিংক_নাম" => "link_name",
        "size_of" | "prokar_akar" | "প্রকার_আকার" => "size_of",
        "offset_of" | "field_sorano" | "ফিল্ড_সরানো" => "offset_of",
        "symbol_addr" | "chinho_thikana" | "চিহ্ন_ঠিকানা" => "symbol_addr",
        "str" | "lekha" | "লেখা" => "str",
        "String" | "nijlekha" | "নিজলেখা" => "String",
        "Vec" | "vektor" | "ভেক্টর" => "Vec",
        "Map" | "manchitro" | "মানচিত্র" => "Map",
        "Box" | "baksho" | "বাক্স" => "Box",
        "Cell" | "ghor" | "ঘর" => "Cell",
        "Option" | "bikolpo" | "বিকল্প" => "Option",
        "Some" | "kichu" | "কিছু" => "Some",
        "None" | "nei" | "নেই" => "None",
        "Result" | "folafol" | "ফলাফল" => "Result",
        "Ok" | "thik" | "ঠিক" => "Ok",
        "Err" | "bhul" | "ভুল" => "Err",
        "Clone" | "Klon" | "ক্লোন" => "Clone",
        "Drop" | "FeleDao" | "ফেলেদাও" => "Drop",
        "drop" | "fele_dao" | "ফেলে_দাও" => "drop",
        "PartialEq" | "AngshikSoman" | "আংশিকসমান" => "PartialEq",
        "Debug" | "Dibag" | "ডিবাগ" => "Debug",
        "panic" | "panik" | "প্যানিক" => "panic",
        // cfg surface (LANGUAGE.md section 1 table / 8b)
        "cfg" | "shorto" | "শর্ত" => "cfg",
        "not" | "na" | "না" => "not",
        "all" | "shob" | "সব" => "all",
        "any" | "jekono" | "যেকোনো" => "any",
        "target_os" | "lokkho_os" | "লক্ষ্য_ওএস" => "target_os",
        "target_arch" | "lokkho_sthapotto" | "লক্ষ্য_স্থাপত্য" => {
            "target_arch"
        }
        "target_family" | "lokkho_poribar" | "লক্ষ্য_পরিবার" => {
            "target_family"
        }
        "debug_assertions" | "truti_jachai" | "ত্রুটি_যাচাই" => {
            "debug_assertions"
        }
        "test" | "porikkha" | "পরীক্ষা" => "test",
        "feature" | "baisishtya" | "বৈশিষ্ট্য" => "feature",
        // async surface (LANGUAGE.md section 8a table)
        "Future" | "Bhabishyat" | "ভবিষ্যৎ" => "Future",
        "Task" | "KajDol" | "কাজদল" => "Task",
        "block_on" | "chaliye_dao" | "চালিয়ে_দাও" => "block_on",
        "spawn_task" | "dol_chalu" | "দল_চালু" => "spawn_task",
        "ready_task" | "prostut" | "প্রস্তুত" => "ready_task",
        "sleep_task" | "ghumo" | "ঘুমো" => "sleep_task",
        "yield_task" | "chharo" | "ছাড়ো" => "yield_task",
        "cancel_task" | "kaj_batil" | "কাজ_বাতিল" => "cancel_task",
        "select2" | "bachai2" | "বাছাই২" => "select2",
        "select3" | "bachai3" | "বাছাই৩" => "select3",
        "select4" | "bachai4" | "বাছাই৪" => "select4",
        "forget" | "bhule_jao" | "ভুলে_যাও" => "forget",
        "cast" | "rupantor" | "রূপান্তর" => "cast",
        // modelled std struct types (std/thread.prr, vec.prr,
        // fs.prr, process.prr, websocket.prr): one canonical
        // English name so checker/interpreter/IR/C agree.
        "Thread" | "suta" | "সুতা" => "Thread",
        "Mutex" | "tala" | "তালা" => "Mutex",
        "Atomic" | "paromanu" | "পরমাণু" => "Atomic",
        "Channel" | "channel" | "চ্যানেল" => "Channel",
        "RangeIter" | "porisor_punorabritti" | "পরিসর_পুনরাবৃত্তি" => {
            "RangeIter"
        }
        "VecIter" | "vektor_punorabritti" | "ভেক্টর_পুনরাবৃত্তি" => {
            "VecIter"
        }
        "FileInfo" | "failtottho" | "ফাইলতথ্য" => "FileInfo",
        "DirReader" | "dirpathok" | "ডিরপাঠক" => "DirReader",
        "FileReader" | "failpathok" | "ফাইলপাঠক" => "FileReader",
        "FileMap" | "failmanchitro" | "ফাইলমানচিত্র" => "FileMap",
        "Child" | "shontan" | "সন্তান" => "Child",
        "WsClient" | "websocket_klayent" | "ওয়েবসকেট_ক্লায়েন্ট" => {
            "WsClient"
        }
        // modelled std struct field names (same sources)
        "niyotron" | "নিয়ন্ত্রণ" => "ctl",
        "thikana" | "ঠিকানা" => "ptr",
        "dhoron" | "ধরন" => "mode",
        "akar" | "আকার" => "size",
        "bodolsomoy" | "বদলসময়" => "mtime",
        "inode" | "ইনোড" => "ino",
        "jontro" | "যন্ত্র" => "dev",
        "probeshsomoy" | "প্রবেশসময়" => "atime",
        "obosthabodolsomoy" | "অবস্থাবদলসময়" => "ctime",
        "obostha" | "অবস্থা" => "state",
        "aut_fd" => "out_fd",
        "bortoman" | "বর্তমান" => "cur",
        "shesh" | "শেষ" => "end",
        _ => return None,
    })
}

/// Hard-reserved canonical words: never usable as a binding name.
/// `len`/`doirgho`/`দৈর্ঘ্য` is deliberately absent: LANGUAGE.md
/// (R23) reserves it only as a field name; as a variable/parameter
/// name it is ordinary (the product std uses it), and the parser
/// rejects it in field position specifically.
pub fn is_reserved(word: &str) -> bool {
    matches!(
        word,
        "let"
            | "return"
            | "if"
            | "else"
            | "while"
            | "match"
            | "struct"
            | "impl"
            | "for"
            | "unsafe"
            | "const"
            | "static"
            | "pub"
            | "priv"
            | "priv_pkg"
            | "async"
            | "break"
            | "continue"
            | "true"
            | "false"
            | "i64"
            | "i8"
            | "i16"
            | "i32"
            | "u8"
            | "u16"
            | "u32"
            | "u64"
            | "usize"
            | "isize"
            | "bool"
            | "f64"
            | "f32"
            | "char"
            | "Option"
            | "Result"
            | "Self"
            | "self"
            | "panic"
            // hard-reserved async names (LANGUAGE.md R23)
            | "Future"
            | "Task"
            | "block_on"
            | "spawn_task"
            | "select2"
            | "select3"
            | "select4"
    )
}

fn digit_value(c: char) -> Option<u32> {
    if c.is_ascii_digit() {
        Some(c as u32 - '0' as u32)
    } else if ('০'..='৯').contains(&c) {
        Some(c as u32 - '০' as u32)
    } else {
        None
    }
}

fn is_ident_start(c: char) -> bool {
    c.is_ascii_alphabetic() || c == '_' || (c as u32) >= 128
}

fn is_ident_cont(c: char) -> bool {
    c.is_ascii_alphanumeric() || c == '_' || (c as u32) >= 128
}

pub fn lex(src: &str) -> Result<Vec<Token>, Diag> {
    let chars: Vec<char> = src.chars().collect();
    let mut toks = Vec::new();
    let mut i = 0usize;
    let mut line = 1usize;
    let mut col = 1usize;
    let adv = |i: &mut usize, line: &mut usize, col: &mut usize| {
        if *i < chars.len() {
            if chars[*i] == '\n' {
                *line += 1;
                *col = 1;
            } else {
                *col += 1;
            }
            *i += 1;
        }
    };
    while i < chars.len() {
        let c = chars[i];
        let (tl, tc) = (line, col);
        if c.is_whitespace() {
            adv(&mut i, &mut line, &mut col);
            continue;
        }
        // comments
        if c == '/' && i + 1 < chars.len() && chars[i + 1] == '/' {
            while i < chars.len() && chars[i] != '\n' {
                adv(&mut i, &mut line, &mut col);
            }
            continue;
        }
        if c == '/' && i + 1 < chars.len() && chars[i + 1] == '*' {
            let mut depth = 0usize;
            while i < chars.len() {
                if chars[i] == '/' && i + 1 < chars.len() && chars[i + 1] == '*' {
                    depth += 1;
                    adv(&mut i, &mut line, &mut col);
                    adv(&mut i, &mut line, &mut col);
                } else if chars[i] == '*' && i + 1 < chars.len() && chars[i + 1] == '/' {
                    depth -= 1;
                    adv(&mut i, &mut line, &mut col);
                    adv(&mut i, &mut line, &mut col);
                    if depth == 0 {
                        break;
                    }
                } else {
                    adv(&mut i, &mut line, &mut col);
                }
            }
            if depth != 0 {
                return Err(Diag::new(tl, tc, "unterminated block comment"));
            }
            continue;
        }
        // identifiers / keywords
        if is_ident_start(c) && digit_value(c).is_none() {
            let start = i;
            while i < chars.len() && is_ident_cont(chars[i]) {
                adv(&mut i, &mut line, &mut col);
            }
            let raw: String = chars[start..i].iter().collect();
            let name = canonical(&raw)
                .map(|s| s.to_string())
                .unwrap_or_else(|| raw.clone());
            toks.push(Token {
                tok: Tok::Ident(name),
                raw,
                line: tl,
                col: tc,
            });
            continue;
        }
        // numbers (ASCII / Bangla / mixed digits)
        if digit_value(c).is_some() {
            let start = i;
            // LC19 radix literals: 0x/0b/0o (Bangla zero + digits
            // too), `_` separators after the first digit, value
            // modulo 2^64, >64 bits is out of range.
            if digit_value(c) == Some(0)
                && i + 1 < chars.len()
                && matches!(chars[i + 1], 'x' | 'X' | 'b' | 'B' | 'o' | 'O')
            {
                let radix: u64 = match chars[i + 1] {
                    'x' | 'X' => 16,
                    'b' | 'B' => 2,
                    _ => 8,
                };
                adv(&mut i, &mut line, &mut col);
                adv(&mut i, &mut line, &mut col);
                let mut v: u128 = 0;
                let mut ndig = 0usize;
                while i < chars.len() {
                    let d = if let Some(d) = digit_value(chars[i]) {
                        Some(d)
                    } else if chars[i].is_ascii_alphabetic() {
                        Some(chars[i].to_ascii_lowercase() as u32 - 'a' as u32 + 10)
                    } else {
                        None
                    };
                    match d {
                        Some(d) if (d as u64) < radix => {
                            v = v * radix as u128 + d as u128;
                            if v > u64::MAX as u128 {
                                return Err(Diag::new(
                                    tl,
                                    tc,
                                    "integer literal out of range",
                                ));
                            }
                            ndig += 1;
                            adv(&mut i, &mut line, &mut col);
                        }
                        Some(_) => {
                            return Err(Diag::new(tl, tc, "invalid digit in literal"));
                        }
                        None => {
                            if chars[i] == '_' && ndig > 0 {
                                adv(&mut i, &mut line, &mut col);
                            } else {
                                break;
                            }
                        }
                    }
                }
                if ndig == 0 {
                    return Err(Diag::new(tl, tc, "invalid digit in literal"));
                }
                let raw: String = chars[start..i].iter().collect();
                toks.push(Token {
                    tok: Tok::Int(v as u64 as i64),
                    raw,
                    line: tl,
                    col: tc,
                });
                continue;
            }
            let mut text = String::new();
            while i < chars.len() {
                if let Some(d) = digit_value(chars[i]) {
                    text.push(char::from_digit(d, 10).unwrap_or('0'));
                    adv(&mut i, &mut line, &mut col);
                } else if chars[i] == '_' {
                    adv(&mut i, &mut line, &mut col);
                } else {
                    break;
                }
            }
            let mut is_float = false;
            // fraction: '.' followed by digit (not '..' range, not field)
            if i < chars.len()
                && chars[i] == '.'
                && i + 1 < chars.len()
                && digit_value(chars[i + 1]).is_some()
            {
                is_float = true;
                text.push('.');
                adv(&mut i, &mut line, &mut col);
                while i < chars.len() {
                    if let Some(d) = digit_value(chars[i]) {
                        text.push(char::from_digit(d, 10).unwrap_or('0'));
                        adv(&mut i, &mut line, &mut col);
                    } else {
                        break;
                    }
                }
            }
            if i < chars.len() && (chars[i] == 'e' || chars[i] == 'E') {
                let mut j = i + 1;
                if j < chars.len() && (chars[j] == '+' || chars[j] == '-') {
                    j += 1;
                }
                if j < chars.len() && digit_value(chars[j]).is_some() {
                    is_float = true;
                    text.push('e');
                    adv(&mut i, &mut line, &mut col);
                    if i < chars.len() && (chars[i] == '+' || chars[i] == '-') {
                        text.push(chars[i]);
                        adv(&mut i, &mut line, &mut col);
                    }
                    while i < chars.len() {
                        if let Some(d) = digit_value(chars[i]) {
                            text.push(char::from_digit(d, 10).unwrap_or('0'));
                            adv(&mut i, &mut line, &mut col);
                        } else {
                            break;
                        }
                    }
                }
            }
            let raw: String = chars[start..i].iter().collect();
            if is_float {
                let v: f64 = text
                    .parse()
                    .map_err(|_| Diag::new(tl, tc, "invalid float literal"))?;
                toks.push(Token {
                    tok: Tok::Float(v),
                    raw,
                    line: tl,
                    col: tc,
                });
            } else {
                // i64 range; u64-max literals wrap to the same bits.
                let v: i128 = text
                    .parse()
                    .map_err(|_| Diag::new(tl, tc, "integer literal out of range"))?;
                if v > u64::MAX as i128 {
                    return Err(Diag::new(tl, tc, "integer literal out of range"));
                }
                toks.push(Token {
                    tok: Tok::Int(v as u64 as i64),
                    raw,
                    line: tl,
                    col: tc,
                });
            }
            continue;
        }
        // string literal
        if c == '"' {
            adv(&mut i, &mut line, &mut col);
            let mut s: Vec<u8> = Vec::new();
            loop {
                if i >= chars.len() {
                    return Err(Diag::new(tl, tc, "unterminated string literal"));
                }
                let ch = chars[i];
                if ch == '"' {
                    adv(&mut i, &mut line, &mut col);
                    break;
                }
                if ch == '\\' {
                    adv(&mut i, &mut line, &mut col);
                    if i >= chars.len() {
                        return Err(Diag::new(tl, tc, "unterminated escape"));
                    }
                    let e = chars[i];
                    adv(&mut i, &mut line, &mut col);
                    match e {
                        'n' => s.push(b'\n'),
                        't' => s.push(b'\t'),
                        'r' => s.push(b'\r'),
                        '0' => s.push(0),
                        '\\' => s.push(b'\\'),
                        '"' => s.push(b'"'),
                        '\'' => s.push(b'\''),
                        'e' => s.push(0x1b),
                        'x' => {
                            let mut v = 0u32;
                            for _ in 0..2 {
                                if i >= chars.len() {
                                    return Err(Diag::new(tl, tc, "bad \\x escape"));
                                }
                                let d = chars[i]
                                    .to_digit(16)
                                    .ok_or_else(|| Diag::new(tl, tc, "bad \\x escape"))?;
                                v = v * 16 + d;
                                adv(&mut i, &mut line, &mut col);
                            }
                            // \xHH is a raw byte (byte-string semantics).
                            s.push(v as u8);
                        }
                        'u' => {
                            if i >= chars.len() || chars[i] != '{' {
                                return Err(Diag::new(tl, tc, "bad \\u escape"));
                            }
                            adv(&mut i, &mut line, &mut col);
                            let mut v = 0u32;
                            let mut any = false;
                            while i < chars.len() && chars[i] != '}' {
                                let d = chars[i]
                                    .to_digit(16)
                                    .ok_or_else(|| Diag::new(tl, tc, "bad \\u escape"))?;
                                v = v.saturating_mul(16).saturating_add(d);
                                any = true;
                                adv(&mut i, &mut line, &mut col);
                            }
                            if i >= chars.len() || !any {
                                return Err(Diag::new(tl, tc, "bad \\u escape"));
                            }
                            adv(&mut i, &mut line, &mut col);
                            let ch = char::from_u32(v)
                                .ok_or_else(|| Diag::new(tl, tc, "invalid unicode scalar"))?;
                            let mut buf = [0u8; 4];
                            s.extend_from_slice(ch.encode_utf8(&mut buf).as_bytes());
                        }
                        other => {
                            return Err(Diag::new(tl, tc, format!("unknown escape \\{other}")));
                        }
                    }
                } else {
                    let mut buf = [0u8; 4];
                    s.extend_from_slice(ch.encode_utf8(&mut buf).as_bytes());
                    adv(&mut i, &mut line, &mut col);
                }
            }
            toks.push(Token {
                raw: String::from_utf8_lossy(&s).into_owned(),
                tok: Tok::Str(s),
                line: tl,
                col: tc,
            });
            continue;
        }
        // char literal vs lifetime
        if c == '\'' {
            // lifetime: 'a not followed by closing quote pattern
            let is_lifetime = i + 1 < chars.len()
                && is_ident_start(chars[i + 1])
                && !(i + 2 < chars.len() && chars[i + 2] == '\'');
            if is_lifetime {
                let start = i;
                adv(&mut i, &mut line, &mut col);
                while i < chars.len() && is_ident_cont(chars[i]) {
                    adv(&mut i, &mut line, &mut col);
                }
                let raw: String = chars[start..i].iter().collect();
                toks.push(Token {
                    tok: Tok::Sym(raw.clone()),
                    raw,
                    line: tl,
                    col: tc,
                });
                continue;
            }
            adv(&mut i, &mut line, &mut col);
            if i >= chars.len() {
                return Err(Diag::new(tl, tc, "unterminated char literal"));
            }
            let ch = if chars[i] == '\\' {
                adv(&mut i, &mut line, &mut col);
                if i >= chars.len() {
                    return Err(Diag::new(tl, tc, "unterminated char escape"));
                }
                let e = chars[i];
                adv(&mut i, &mut line, &mut col);
                match e {
                    'n' => '\n',
                    't' => '\t',
                    'r' => '\r',
                    '0' => '\0',
                    '\\' => '\\',
                    '\'' => '\'',
                    '"' => '"',
                    'e' => '\u{1b}',
                    'x' => {
                        let mut v = 0u32;
                        for _ in 0..2 {
                            if i >= chars.len() {
                                return Err(Diag::new(tl, tc, "bad \\x escape"));
                            }
                            let d = chars[i]
                                .to_digit(16)
                                .ok_or_else(|| Diag::new(tl, tc, "bad \\x escape"))?;
                            v = v * 16 + d;
                            adv(&mut i, &mut line, &mut col);
                        }
                        char::from_u32(v)
                            .ok_or_else(|| Diag::new(tl, tc, "invalid unicode scalar"))?
                    }
                    'u' => {
                        if i >= chars.len() || chars[i] != '{' {
                            return Err(Diag::new(tl, tc, "bad \\u escape"));
                        }
                        adv(&mut i, &mut line, &mut col);
                        let mut v = 0u32;
                        let mut any = false;
                        while i < chars.len() && chars[i] != '}' {
                            let d = chars[i]
                                .to_digit(16)
                                .ok_or_else(|| Diag::new(tl, tc, "bad \\u escape"))?;
                            v = v.saturating_mul(16).saturating_add(d);
                            any = true;
                            adv(&mut i, &mut line, &mut col);
                        }
                        if i >= chars.len() || !any {
                            return Err(Diag::new(tl, tc, "bad \\u escape"));
                        }
                        adv(&mut i, &mut line, &mut col);
                        char::from_u32(v)
                            .ok_or_else(|| Diag::new(tl, tc, "invalid unicode scalar"))?
                    }
                    other => {
                        return Err(Diag::new(tl, tc, format!("unknown escape \\{other}")));
                    }
                }
            } else {
                let ch = chars[i];
                adv(&mut i, &mut line, &mut col);
                ch
            };
            if i >= chars.len() || chars[i] != '\'' {
                return Err(Diag::new(tl, tc, "char literal must be one scalar"));
            }
            adv(&mut i, &mut line, &mut col);
            toks.push(Token {
                tok: Tok::Char(ch),
                raw: ch.to_string(),
                line: tl,
                col: tc,
            });
            continue;
        }
        // symbols, longest first
        let rest: String = chars[i..usize::min(i + 3, chars.len())].iter().collect();
        let mut matched: Option<&str> = None;
        for sym in [
            "..=", "...", "::", "->", "=>", "==", "!=", "<=", ">=", "&&", "||", "<<", ">>", "+=",
            "-=", "*=", "/=", "%=", "..",
        ] {
            if rest.starts_with(sym) {
                matched = Some(sym);
                break;
            }
        }
        if let Some(sym) = matched {
            for _ in 0..sym.len() {
                adv(&mut i, &mut line, &mut col);
            }
            toks.push(Token {
                tok: Tok::Sym(sym.to_string()),
                raw: sym.to_string(),
                line: tl,
                col: tc,
            });
            continue;
        }
        if "(){}[],;:.<>=+-*/%&|^!#?@$".contains(c) {
            adv(&mut i, &mut line, &mut col);
            toks.push(Token {
                tok: Tok::Sym(c.to_string()),
                raw: c.to_string(),
                line: tl,
                col: tc,
            });
            continue;
        }
        return Err(Diag::new(tl, tc, format!("unexpected character {c:?}")));
    }
    toks.push(Token {
        tok: Tok::Eof,
        raw: String::new(),
        line,
        col,
    });
    Ok(toks)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn trilingual_keywords_normalise() {
        let toks = lex("kaj mul() { dhoro x = sotto; } কাজ মূল() { ধরো y = সত্য; }").unwrap();
        let names: Vec<String> = toks
            .iter()
            .filter_map(|t| match &t.tok {
                Tok::Ident(s) => Some(s.clone()),
                _ => None,
            })
            .collect();
        assert_eq!(
            names,
            vec!["fn", "main", "let", "x", "true", "fn", "main", "let", "y", "true"]
        );
    }

    #[test]
    fn bangla_digits() {
        let toks = lex("৪২ 4২").unwrap();
        assert!(matches!(toks[0].tok, Tok::Int(42)));
        assert!(matches!(toks[1].tok, Tok::Int(42)));
    }

    #[test]
    fn bad_input_is_diag_not_panic() {
        assert!(lex("\"unterminated").is_err());
        assert!(lex("/* open").is_err());
        assert!(lex("\"\\q\"").is_err());
    }
}

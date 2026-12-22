//! LSP protocol tests: drive `pirbaba::lsp::Server` message by
//! message (no subprocess, no external crates) plus one framed
//! stdio round-trip through `serve`.

use pirbaba::lsp::{parse_json, serve, Json, Server, WORDS};
use std::io::Cursor;

fn init(server: &mut Server) -> String {
    let out = server.handle_message(
        r#"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"capabilities":{}}}"#,
    );
    assert_eq!(out.len(), 1);
    let out2 = server.handle_message(r#"{"jsonrpc":"2.0","method":"initialized","params":{}}"#);
    assert!(out2.is_empty());
    out.into_iter().next().unwrap()
}

fn open(server: &mut Server, uri: &str, text: &str) -> String {
    let msg = Json::obj(vec![
        ("jsonrpc", Json::str("2.0")),
        ("method", Json::str("textDocument/didOpen")),
        (
            "params",
            Json::obj(vec![(
                "textDocument",
                Json::obj(vec![
                    ("uri", Json::str(uri)),
                    ("languageId", Json::str("pirbaba")),
                    ("version", Json::num(1)),
                    ("text", Json::str(text)),
                ]),
            )]),
        ),
    ]);
    let out = server.handle_message(&msg.to_string_compact());
    assert_eq!(out.len(), 1, "didOpen must publish diagnostics");
    out.into_iter().next().unwrap()
}

fn request(server: &mut Server, id: u64, method: &str, params: Json) -> Json {
    let msg = Json::obj(vec![
        ("jsonrpc", Json::str("2.0")),
        ("id", Json::num(id)),
        ("method", Json::str(method)),
        ("params", params),
    ]);
    let out = server.handle_message(&msg.to_string_compact());
    assert_eq!(out.len(), 1, "{method} must answer exactly once");
    parse_json(&out[0]).unwrap()
}

fn pos_params(uri: &str, line: u64, character: u64) -> Json {
    Json::obj(vec![
        ("textDocument", Json::obj(vec![("uri", Json::str(uri))])),
        (
            "position",
            Json::obj(vec![
                ("line", Json::num(line)),
                ("character", Json::num(character)),
            ]),
        ),
    ])
}

#[test]
fn initialize_advertises_capabilities() {
    let mut server = Server::new();
    let reply = parse_json(&init(&mut server)).unwrap();
    assert_eq!(reply.get("id"), Some(&Json::num(1)));
    let caps = reply
        .get("result")
        .and_then(|r| r.get("capabilities"))
        .unwrap();
    assert_eq!(caps.get("textDocumentSync"), Some(&Json::num(1)));
    assert_eq!(caps.get("hoverProvider"), Some(&Json::Bool(true)));
    assert_eq!(caps.get("documentSymbolProvider"), Some(&Json::Bool(true)));
    assert!(caps.get("completionProvider").is_some());
    let name = reply
        .get("result")
        .and_then(|r| r.get("serverInfo"))
        .and_then(|s| s.get("name"))
        .and_then(|n| n.as_str());
    assert_eq!(name, Some("pirbaba-lsp"));
}

#[test]
fn request_before_initialize_is_rejected() {
    let mut server = Server::new();
    let out = server
        .handle_message(r#"{"jsonrpc":"2.0","id":7,"method":"textDocument/hover","params":{}}"#);
    assert_eq!(out.len(), 1);
    assert!(out[0].contains("-32002"), "got {}", out[0]);
    assert!(out[0].contains("\"id\":7"), "got {}", out[0]);
}

#[test]
fn shutdown_then_exit_code_zero_exit_without_shutdown_one() {
    let mut server = Server::new();
    init(&mut server);
    let out = server.handle_message(r#"{"jsonrpc":"2.0","id":9,"method":"shutdown"}"#);
    assert_eq!(out.len(), 1);
    assert!(out[0].contains("\"result\":null"), "got {}", out[0]);
    // Requests after shutdown are invalid.
    let out = server
        .handle_message(r#"{"jsonrpc":"2.0","id":10,"method":"textDocument/hover","params":{}}"#);
    assert!(out[0].contains("-32600"), "got {}", out[0]);
    server.handle_message(r#"{"jsonrpc":"2.0","method":"exit"}"#);
    assert_eq!(server.exit_code(), Some(0));

    let mut server = Server::new();
    init(&mut server);
    server.handle_message(r#"{"jsonrpc":"2.0","method":"exit"}"#);
    assert_eq!(server.exit_code(), Some(1));
}

#[test]
fn unknown_method_and_parse_error() {
    let mut server = Server::new();
    init(&mut server);
    let out = server
        .handle_message(r#"{"jsonrpc":"2.0","id":"abc","method":"workspace/symbol","params":{}}"#);
    assert!(out[0].contains("-32601"), "got {}", out[0]);
    assert!(
        out[0].contains("\"id\":\"abc\""),
        "string id echoed: {}",
        out[0]
    );
    let out = server.handle_message("{not json");
    assert!(out[0].contains("-32700"), "got {}", out[0]);
    assert!(out[0].contains("\"id\":null"), "got {}", out[0]);
    // Unknown notification is ignored, not an error.
    let out = server.handle_message(r#"{"jsonrpc":"2.0","method":"$/setTrace","params":{}}"#);
    assert!(out.is_empty());
}

#[test]
fn diagnostics_clean_program_and_real_checker_error() {
    let mut server = Server::new();
    init(&mut server);
    let note = open(
        &mut server,
        "file:///ok.prr",
        "fn main() -> i64 { return 42; }\n",
    );
    let note = parse_json(&note).unwrap();
    assert_eq!(
        note.get("method").and_then(|m| m.as_str()),
        Some("textDocument/publishDiagnostics")
    );
    let diags = note
        .get("params")
        .and_then(|p| p.get("diagnostics"))
        .and_then(|d| d.as_arr())
        .unwrap();
    assert!(diags.is_empty(), "clean program: {diags:?}");

    // Unknown variable: the real checker must report it, positioned.
    let note = open(
        &mut server,
        "file:///bad.prr",
        "fn main() -> i64 {\n  return nosuchvar;\n}\n",
    );
    let note = parse_json(&note).unwrap();
    let diags = note
        .get("params")
        .and_then(|p| p.get("diagnostics"))
        .and_then(|d| d.as_arr())
        .unwrap();
    assert!(!diags.is_empty(), "checker error expected");
    let first = &diags[0];
    assert_eq!(first.get("severity"), Some(&Json::num(1)));
    assert_eq!(
        first.get("source").and_then(|s| s.as_str()),
        Some("pirbaba")
    );
    let start = first.get("range").and_then(|r| r.get("start")).unwrap();
    assert_eq!(start.get("line"), Some(&Json::num(1)));
    // "  return nosuchvar;" — the name token starts at character 9,
    // located from the checker's backticked message.
    assert_eq!(start.get("character"), Some(&Json::num(9)));
    assert!(first
        .get("message")
        .and_then(|m| m.as_str())
        .is_some_and(|m| !m.is_empty()));
}

#[test]
fn did_change_full_and_ranged_then_did_close_clears() {
    let mut server = Server::new();
    init(&mut server);
    let uri = "file:///edit.prr";
    open(&mut server, uri, "fn main() -> i64 { return 42; }\n");

    // Full-sync change to a broken program.
    let change = Json::obj(vec![
        ("jsonrpc", Json::str("2.0")),
        ("method", Json::str("textDocument/didChange")),
        (
            "params",
            Json::obj(vec![
                ("textDocument", Json::obj(vec![("uri", Json::str(uri))])),
                (
                    "contentChanges",
                    Json::Arr(vec![Json::obj(vec![(
                        "text",
                        Json::str("fn main() -> i64 { return nosuchvar; }\n"),
                    )])]),
                ),
            ]),
        ),
    ]);
    let out = server.handle_message(&change.to_string_compact());
    assert!(out[0].contains("diagnostics"), "got {}", out[0]);
    assert!(!out[0].contains("\"diagnostics\":[]"), "got {}", out[0]);

    // Ranged change repairing the identifier: "nosuchvar" sits at
    // line 0, characters 26..35.
    let change = Json::obj(vec![
        ("jsonrpc", Json::str("2.0")),
        ("method", Json::str("textDocument/didChange")),
        (
            "params",
            Json::obj(vec![
                ("textDocument", Json::obj(vec![("uri", Json::str(uri))])),
                (
                    "contentChanges",
                    Json::Arr(vec![Json::obj(vec![
                        (
                            "range",
                            Json::obj(vec![
                                (
                                    "start",
                                    Json::obj(vec![
                                        ("line", Json::num(0)),
                                        ("character", Json::num(26)),
                                    ]),
                                ),
                                (
                                    "end",
                                    Json::obj(vec![
                                        ("line", Json::num(0)),
                                        ("character", Json::num(35)),
                                    ]),
                                ),
                            ]),
                        ),
                        ("text", Json::str("42")),
                    ])]),
                ),
            ]),
        ),
    ]);
    let out = server.handle_message(&change.to_string_compact());
    assert!(out[0].contains("\"diagnostics\":[]"), "got {}", out[0]);

    // didClose clears diagnostics.
    let close = Json::obj(vec![
        ("jsonrpc", Json::str("2.0")),
        ("method", Json::str("textDocument/didClose")),
        (
            "params",
            Json::obj(vec![(
                "textDocument",
                Json::obj(vec![("uri", Json::str(uri))]),
            )]),
        ),
    ]);
    let out = server.handle_message(&close.to_string_compact());
    assert_eq!(out.len(), 1);
    assert!(out[0].contains("\"diagnostics\":[]"), "got {}", out[0]);
}

#[test]
fn hover_trilingual_keyword_type_and_user_fn() {
    let mut server = Server::new();
    init(&mut server);
    let uri = "file:///hover.prr";
    let src =
        "kaj jog(a: songkhya) -> songkhya { ferot a; }\nkaj mul() -> songkhya { ferot jog(1); }\n";
    open(&mut server, uri, src);

    // On "kaj" (Banglish fn).
    let reply = request(&mut server, 2, "textDocument/hover", pos_params(uri, 0, 1));
    let value = reply
        .get("result")
        .and_then(|r| r.get("contents"))
        .and_then(|c| c.get("value"))
        .and_then(|v| v.as_str())
        .unwrap();
    assert!(value.contains("kaj"), "{value}");
    assert!(value.contains("কাজ"), "bangla spelling: {value}");
    assert!(value.contains("`fn`"), "english spelling: {value}");

    // On "songkhya" (Banglish i64), characters 11..19.
    let reply = request(&mut server, 3, "textDocument/hover", pos_params(uri, 0, 12));
    let value = reply
        .get("result")
        .and_then(|r| r.get("contents"))
        .and_then(|c| c.get("value"))
        .and_then(|v| v.as_str())
        .unwrap();
    assert!(value.contains("i64"), "{value}");
    assert!(value.contains("সংখ্যা"), "{value}");

    // On user function call "jog" line 1, characters 29..32.
    let reply = request(&mut server, 4, "textDocument/hover", pos_params(uri, 1, 30));
    let value = reply
        .get("result")
        .and_then(|r| r.get("contents"))
        .and_then(|c| c.get("value"))
        .and_then(|v| v.as_str())
        .unwrap();
    assert!(value.contains("fn jog"), "{value}");

    // Off a word: null result, not an error.
    let reply = request(&mut server, 5, "textDocument/hover", pos_params(uri, 0, 9));
    assert_eq!(reply.get("result"), Some(&Json::Null));
}

#[test]
fn hover_bangla_word() {
    let mut server = Server::new();
    init(&mut server);
    let uri = "file:///bangla.prr";
    open(&mut server, uri, "কাজ মূল() -> সংখ্যা { ফেরত 42; }\n");
    // First word কাজ: 3 chars, UTF-16 units equal chars (BMP).
    let reply = request(&mut server, 2, "textDocument/hover", pos_params(uri, 0, 1));
    let value = reply
        .get("result")
        .and_then(|r| r.get("contents"))
        .and_then(|c| c.get("value"))
        .and_then(|v| v.as_str())
        .unwrap();
    assert!(value.contains("kaj"), "{value}");
    assert!(value.contains("Function declaration"), "{value}");
}

#[test]
fn completion_has_all_three_spellings_and_document_symbols() {
    let mut server = Server::new();
    init(&mut server);
    let uri = "file:///comp.prr";
    open(
        &mut server,
        uri,
        "fn jog(a: i64) -> i64 { return a; }\nfn main() -> i64 { return jog(1); }\n",
    );
    let reply = request(
        &mut server,
        2,
        "textDocument/completion",
        pos_params(uri, 1, 0),
    );
    let items = reply
        .get("result")
        .and_then(|r| r.get("items"))
        .and_then(|i| i.as_arr())
        .unwrap();
    let labels: Vec<&str> = items
        .iter()
        .filter_map(|i| i.get("label").and_then(|l| l.as_str()))
        .collect();
    for want in ["fn", "kaj", "কাজ", "i64", "songkhya", "সংখ্যা", "jog", "main"] {
        assert!(labels.contains(&want), "missing completion {want}");
    }
    assert_eq!(
        reply.get("result").and_then(|r| r.get("isIncomplete")),
        Some(&Json::Bool(false))
    );
}

#[test]
fn document_symbols_hierarchical() {
    let mut server = Server::new();
    init(&mut server);
    let uri = "file:///sym.prr";
    let src = "struct Point { x: i64, y: i64 }\nenum Shape { Dot, Square(i64) }\nfn area(p: Point) -> i64 { return p.x; }\nfn main() -> i64 { return 42; }\n";
    open(&mut server, uri, src);
    let reply = request(
        &mut server,
        2,
        "textDocument/documentSymbol",
        Json::obj(vec![(
            "textDocument",
            Json::obj(vec![("uri", Json::str(uri))]),
        )]),
    );
    let symbols = reply.get("result").and_then(|r| r.as_arr()).unwrap();
    let names: Vec<&str> = symbols
        .iter()
        .filter_map(|s| s.get("name").and_then(|n| n.as_str()))
        .collect();
    assert_eq!(names, vec!["area", "main", "Point", "Shape"]);
    let point = symbols
        .iter()
        .find(|s| s.get("name").and_then(|n| n.as_str()) == Some("Point"))
        .unwrap();
    assert_eq!(point.get("kind"), Some(&Json::num(23))); // Struct
    let fields: Vec<&str> = point
        .get("children")
        .and_then(|c| c.as_arr())
        .unwrap()
        .iter()
        .filter_map(|s| s.get("name").and_then(|n| n.as_str()))
        .collect();
    assert_eq!(fields, vec!["x", "y"]);
    // Point name token: line 0, "struct " is 7 chars.
    let start = point
        .get("selectionRange")
        .and_then(|r| r.get("start"))
        .unwrap();
    assert_eq!(start.get("line"), Some(&Json::num(0)));
    assert_eq!(start.get("character"), Some(&Json::num(7)));
    let shape = symbols
        .iter()
        .find(|s| s.get("name").and_then(|n| n.as_str()) == Some("Shape"))
        .unwrap();
    let variants: Vec<&str> = shape
        .get("children")
        .and_then(|c| c.as_arr())
        .unwrap()
        .iter()
        .filter_map(|s| s.get("name").and_then(|n| n.as_str()))
        .collect();
    assert_eq!(variants, vec!["Dot", "Square"]);
}

#[test]
fn vocabulary_matches_lexer_canonical() {
    // Hover/completion spellings must never drift from the lexer.
    for word in WORDS {
        for spelling in [word.en, word.banglish, word.bangla] {
            assert_eq!(
                pirbaba::lexer::canonical(spelling),
                Some(word.en),
                "{spelling} must canonicalise to {}",
                word.en
            );
        }
    }
}

#[test]
fn json_roundtrip_escapes_and_surrogates() {
    let parsed = parse_json(r#"{"a":"x\nকাজ😀","b":[1,-2.5e3,true,null]}"#).unwrap();
    assert_eq!(parsed.get("a").and_then(|v| v.as_str()), Some("x\nকাজ😀"));
    let again = parse_json(&parsed.to_string_compact()).unwrap();
    assert_eq!(parsed, again);
    assert!(parse_json("{").is_err());
    assert!(parse_json("[1,]").is_err());
}

#[test]
fn framed_stdio_roundtrip() {
    let mut input = Vec::new();
    for msg in [
        r#"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}"#,
        r#"{"jsonrpc":"2.0","method":"initialized","params":{}}"#,
        r#"{"jsonrpc":"2.0","id":2,"method":"shutdown"}"#,
        r#"{"jsonrpc":"2.0","method":"exit"}"#,
    ] {
        input.extend_from_slice(format!("Content-Length: {}\r\n\r\n", msg.len()).as_bytes());
        input.extend_from_slice(msg.as_bytes());
    }
    let mut reader = Cursor::new(input);
    let mut output: Vec<u8> = Vec::new();
    let code = serve(&mut reader, &mut output).unwrap();
    assert_eq!(code, 0);
    let text = String::from_utf8(output).unwrap();
    assert!(text.contains("Content-Length:"), "{text}");
    assert!(text.contains("pirbaba-lsp"), "{text}");
    assert!(text.contains("\"result\":null"), "{text}");
}

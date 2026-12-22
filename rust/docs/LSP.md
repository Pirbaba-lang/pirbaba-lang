# Pirbaba LSP server core

`rust/src/lsp.rs` is a Language Server Protocol server over stdio
(JSON-RPC 2.0, `Content-Length` framing), with zero external
dependencies: JSON parsing/serialisation and framing are
implemented in the module itself. No `unsafe`, no LLVM, no Python.

## Status / wiring

The server core is complete and protocol-tested
(`rust/tests/lsp.rs`), but it is **not yet dispatched from the
CLI**: `rust/src/main.rs` was outside this seat's file ownership.
Wiring is one match arm in `main.rs`:

```rust
"lsp" | "language-server" => {
    std::process::exit(pirbaba::lsp::run_stdio().unwrap_or(1));
}
```

(trilingual spellings `bhasha-server` / `ভাষা-সার্ভার` already exist
in the completions table.) Until that lands, editors cannot launch
it as `pirbaba lsp`; the library entry points are
`pirbaba::lsp::run_stdio()`, `serve(reader, writer)` and the
message-level `Server::handle_message`.

This is the first slice of MIGRATION.md gate 6 ("LSP + editor
support"). The gate also needs the VS Code extension checked
against the Rust binary in a real editor; that recorded check is
still owed and is not claimed here.

## Supported methods

| Method | Behaviour |
| --- | --- |
| `initialize` | Returns capabilities + `serverInfo` (`pirbaba-lsp`) |
| `initialized` | Accepted, no reply |
| `shutdown` | `result: null`; later requests get `-32600` |
| `exit` | Exit code 0 after `shutdown`, 1 without (per spec) |
| `textDocument/didOpen` | Stores text, publishes diagnostics |
| `textDocument/didChange` | Full sync (`textDocumentSync: 1`); ranged changes are also applied |
| `textDocument/didClose` | Drops the document, clears its diagnostics |
| `textDocument/didSave` | Re-publishes diagnostics (uses saved text when sent) |
| `textDocument/publishDiagnostics` | Server notification after open/change/save |
| `textDocument/hover` | Trilingual keyword/type docs; user fn/struct/enum/trait/const/alias signatures |
| `textDocument/completion` | All three spellings of every keyword/type/builtin + declarations in the document |
| `textDocument/documentSymbol` | Hierarchical symbols: fn, struct (+fields), enum (+variants), trait (+methods), impl (+methods), const, type alias |

Protocol errors: parse error `-32700`, request before
`initialize` `-32002`, unknown method `-32601`, request after
`shutdown` `-32600`. Unknown notifications are ignored. Request
ids (number or string) echo back byte-identically.

## How it maps to the compiler

- **Diagnostics** come from the real pipeline,
  `crate::check_source` (module splicing + checker), not a
  re-implementation. Lexer/parser/checker `Diag` line/column
  (1-based, character based) are converted to LSP positions
  (0-based, UTF-16 code units), and the word at the error site is
  underlined when there is one. Checker diagnostics carry only
  the enclosing fn line and column 1, so when the message names a
  backticked identifier the range is pointed at that token in the
  document. Severity is always Error (1), source `pirbaba`.
- **Hover / completion / symbols** read `parser::parse_source`
  output for the open document only (no std splicing), so std
  declarations never pollute the outline. Declaration ranges are
  located by scanning lexer tokens for the name after its
  declaration keyword, so the raw spelling as written (`mul`,
  `মূল`) is what gets ranged, while the symbol name is canonical
  (`main`).
- **Trilingual vocabulary** is a table in `lsp.rs` mirroring
  `lexer::canonical`; a test pins every spelling in the table to
  canonicalise to its English form, so editor docs cannot drift
  from the language. Hover shows all three spellings; completion
  offers all three spellings of every entry.

## Limits (honest list)

- Not wired into the CLI yet (see above); no VS Code extension
  check recorded.
- Diagnostics use `check_source` with no file context: `use std`
  splices, but imports of sibling files cannot resolve from an
  unsaved buffer, so multi-file projects may show import
  diagnostics that a file-based `pirbaba check` would not.
- Full-document sync only is advertised (ranged edits are applied
  if a client sends them anyway).
- Hover covers vocabulary and top-level declarations in the same
  document; no local-variable types, no cross-file definitions,
  no go-to-definition / references / rename / formatting yet.
- Completion is the static vocabulary plus document declarations;
  no member completion after `.`, no snippets.
- Symbol ranges cover the declaration name only, not the whole
  body (the AST carries no end positions yet).
- One document set per process; no workspace/configuration
  handling, no `$/cancelRequest` bookkeeping (requests are
  answered synchronously).

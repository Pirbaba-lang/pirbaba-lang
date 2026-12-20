# Pirbaba VSCode extension / পিরবাবা এক্সটেনশন

Syntax highlighting (EN/Bangla/Banglish keywords), snippets, and an
LSP client (diagnostics / hover / completion, trilingual) talking to
`pirbaba lsp` (= `pirbaba bhasha-server` = `pirbaba ভাষা-সার্ভার`).

Install (dev): copy/symlink this folder to `~/.vscode/extensions/pirbaba-0.11.0`,
set `pirbaba.serverPath` if the binary is not on PATH, reload VSCode,
open a `.prr` file.

Honest limits: no marketplace package yet, completion is the trilingual
keyword/type table (no scope-aware symbols), hover covers keywords/types
plus a generic symbol note, diagnostics show the compiler's first error
(trilingual EN/BN/Banglish message).

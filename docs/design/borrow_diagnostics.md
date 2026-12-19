# 39 — Borrow Error Diagnostics (Trilingual) — v2

| Field | Value |
|---|---|
| Worker | 39/100, v2 restart |
| Slice | Borrow-checker error diagnostics: span / caret / explanation / suggestion |
| Locales | English (`en`) = Bangla script (`bn`) = Banglish / Roman Bangla (`banglish`), 1:1:1 |
| Status | **SPEC ONLY — UNIMPLEMENTED** |
| Verified | **Nothing.** No compiler, borrow checker, diagnostic renderer, catalog, or test in this slice exists yet. No number in this document is a measurement. |

> Honesty rule for this slice: every code sample, message, threshold, and file
> path below is a *proposal to be built and then measured*, not a description
> of existing behaviour. Do not quote any of it as working until the
> acceptance tests in §11 pass on a real build.

---

## 1. Goal

When Pirbaba rejects a program for an ownership/borrow reason, the user must
be able to answer four questions from the diagnostic alone, in whichever of
the three languages they read best:

1. **Where** exactly is the problem? (primary span + caret)
2. **What** rule was broken, in one plain sentence? (title)
3. **Why** — where did the value move / get borrowed / die? (secondary spans
   with labels: the origin chain)
4. **How do I fix it?** (a concrete suggestion, with replacement code when
   the fix is mechanically safe)

The quality bar is `rustc`: stable error codes, primary + secondary labels,
notes, and applicability-graded suggestions. The readability bar is higher
than `rustc` for beginners: the first explanation sentence must be plain
language a 10-year-old can follow ("you already gave this away, so you can't
use it again"), with the technical term ("use after move") second, not first.

### 1.1 Non-goals (v2)

- No new borrow rules. This slice only *reports* violations of rules owned by
  the ownership/borrow slices; if a rule does not exist yet, its diagnostic
  is specified here but stays dormant.
- No IDE/LSP protocol work beyond emitting structured JSON (§6.3) that a
  future LSP can consume.
- No machine-translation at runtime. All three locales are authored catalog
  entries, reviewed like code.
- No suggestion that introduces `unsafe`, a raw pointer, a leak, or a silent
  semantic change (see §7.3).

---

## 2. Provisional syntax used in examples

The repo is empty; final keyword spellings are **not yet ruled by the user**.
Examples use the following *illustrative* spellings so the diagnostics have
something concrete to point at. If the keyword slice rules differently, only
the source snippets change — codes, spans, and message structure do not.

| Concept | English | Bangla | Banglish |
|---|---|---|---|
| bind | `let` | `ধরো` | `dhoro` |
| mutable | `mut` | `বদলযোগ্য` | `bodoljoggo` |
| function | `fn` | `কাজ` | `kaj` |
| return | `return` | `ফেরত` | `ferot` |
| print builtin | `print` | `ছাপাও` | `chhapao` |
| shared borrow | `&x` | `&x` | `&x` |
| exclusive borrow | `&mut x` | `&বদলযোগ্য x` | `&bodoljoggo x` |
| string type | `String` | `লেখা` | `Lekha` |

Rules that hold regardless of spelling:

- Source locale and diagnostic locale are **independent**. Bangla source may
  be diagnosed in English and vice versa. Identifiers, literals, and file
  paths are always echoed verbatim, never translated or transliterated.
- `&` / `&mut` sigils are locale-invariant in this proposal (open question
  Q1, §13).

---

## 3. Principles

1. **Structured first, rendered second.** The borrow checker emits a
   `Diagnostic` value (§5), never a formatted string. Rendering to
   `en`/`bn`/`banglish`, colour, JSON, or an IDE is a pure function of that
   value. This is what makes 1:1:1 parity testable.
2. **One code, three renderings, identical facts.** Locale changes words
   only. Code, spans, labels' targets, note count, and suggestion must be
   byte-for-byte equivalent in information across locales (§10, parity test).
3. **Show the origin chain.** A borrow error without "moved here / borrowed
   here / owner dies here" is a riddle. Every diagnostic in the catalog
   (§4) declares which origin spans it must carry; missing origin = bug.
4. **Smallest true span.** Primary span = the smallest expression that
   violates the rule (usually the identifier or the borrow expression), not
   the whole statement, never the whole function.
5. **Plain first, technical second.** Title = plain sentence. Note 1 =
   technical name + rule. `pirbaba --explain E0301` (§6.4) gives the long
   form with a minimal wrong/right pair.
6. **Suggestions are graded, never bluffed** (§7). A fix the compiler cannot
   prove safe is labelled as a guess or withheld.
7. **No cascade spam.** One root cause → one primary diagnostic. Dependent
   errors are suppressed or demoted to notes (§8).
8. **Zero runtime cost.** Diagnostics exist only at compile time; a program
   that compiles carries no borrow-diagnostic code, strings, or metadata
   unless the user explicitly asks for debug info.

---

## 4. Diagnostic catalog

Codes are stable forever once shipped; a retired code is never reused.
`E03xx` is reserved for ownership/borrow. Titles below are the *plain*
first line; each entry also owns note/help templates (§5.2).

| Code | English title | Bangla title | Banglish title |
|---|---|---|---|
| `E0301` | `{name}` was already given away (moved), so it can't be used here | `{name}` আগেই দিয়ে দেওয়া হয়েছে (move), তাই এখানে আর ব্যবহার করা যাবে না | `{name}` agei diye deowa hoyeche (move), tai ekhane ar bebohar kora jabe na |
| `E0302` | `{name}` is borrowed for reading, so it can't also be borrowed for changing | `{name}` পড়ার জন্য ধার দেওয়া আছে, তাই একই সময়ে বদলানোর জন্য ধার দেওয়া যাবে না | `{name}` porar jonno dhar deowa ache, tai eki somoye bodlanor jonno dhar deowa jabe na |
| `E0303` | `{name}` is borrowed for changing, so it can't also be borrowed for reading | `{name}` বদলানোর জন্য ধার দেওয়া আছে, তাই একই সময়ে পড়ার জন্য ধার দেওয়া যাবে না | `{name}` bodlanor jonno dhar deowa ache, tai eki somoye porar jonno dhar deowa jabe na |
| `E0304` | `{name}` is already borrowed for changing; only one changer is allowed at a time | `{name}` ইতিমধ্যে বদলানোর জন্য ধার দেওয়া আছে; এক সময়ে একজনই বদলাতে পারবে | `{name}` itimodhye bodlanor jonno dhar deowa ache; ek somoye ekjoni bodlate parbe |
| `E0305` | can't change `{name}` through a read-only borrow | শুধু-পড়ার ধারের ভেতর দিয়ে `{name}` বদলানো যাবে না | shudhu-porar dharer bhetor diye `{name}` bodlano jabe na |
| `E0306` | can't give away `{name}` because it is only borrowed, not owned here | `{name}` দিয়ে দেওয়া যাবে না, কারণ এখানে এটি শুধু ধার করা, নিজের নয় | `{name}` diye deowa jabe na, karon ekhane eti shudhu dhar kora, nijer noy |
| `E0307` | this borrow would outlive `{name}`, which is destroyed at the end of its scope | এই ধারটি `{name}`-এর চেয়ে বেশি দিন বাঁচবে, কিন্তু `{name}` তার এলাকার শেষে মুছে যাবে | ei dharti `{name}`-er cheye beshi din bachbe, kintu `{name}` tar elakar sheshe muche jabe |
| `E0308` | can't borrow a temporary value that is destroyed right away | ক্ষণস্থায়ী মান ধার করা যাবে না, কারণ এটি সঙ্গে সঙ্গে মুছে যায় | khonosthayi man dhar kora jabe na, karon eti songe songe muche jay |
| `E0309` | `{name}` can't be changed while it is borrowed | ধার দেওয়া থাকা অবস্থায় `{name}` বদলানো যাবে না | dhar deowa thaka obosthay `{name}` bodlano jabe na |
| `E0310` | `{name}` is given away inside the loop, so the next round would have nothing | `{name}` লুপের ভেতরে দিয়ে দেওয়া হচ্ছে, তাই পরের বারে আর কিছু থাকবে না | `{name}` loop-er bhetore diye deowa hocche, tai porer bare ar kichu thakbe na |
| `E0311` | part of `{name}` was already given away, so the whole can't be used | `{name}`-এর এক অংশ আগেই দিয়ে দেওয়া হয়েছে, তাই পুরোটা ব্যবহার করা যাবে না | `{name}`-er ek ongsho agei diye deowa hoyeche, tai purota bebohar kora jabe na |
| `E0312` | can't borrow `{name}` again here while the earlier borrow is still in use | আগের ধারটি এখনো ব্যবহার হচ্ছে, তাই এখানে `{name}` আবার ধার করা যাবে না | ager dharti ekhono bebohar hocche, tai ekhane `{name}` abar dhar kora jabe na |

Notes on the catalog:

- `{name}`, `{type}`, `{line}` etc. are the only interpolation points.
  Placeholder sets must match exactly across the three locales (parity test,
  §10). No locale may add or drop a fact.
- The English technical term (`move`, `borrow`) is kept in parentheses in
  `bn`/`banglish` titles so learners can search documentation; the plain
  sentence carries the meaning without it.
- Future codes (`E0313+`: closure capture conflicts, borrow across `await`,
  disjoint-field false positives) are **not** specified here and must not be
  invented by an implementer; they need their own slice once those language
  features exist.

---

## 5. Design

### 5.1 Data model (proposed)

```text
Diagnostic {
  code:        E03xx
  severity:    error            // borrow violations are always errors in v2
  primary:     Span             // smallest violating expression
  labels:      [ { span, kind: Primary|Origin|Death|Use, args } ]
  notes:       [ { template_key, args } ]
  suggestions: [ Suggestion ]   // §7, may be empty, never fabricated
}
Span {
  file_id, byte_start, byte_end,        // authoritative
  line, col_grapheme,                   // derived, for display only
}
Suggestion {
  message_key, args,
  replacements: [ { span, replacement_text } ],
  applicability: MachineApplicable | MaybeIncorrect | HasPlaceholders
}
```

- Byte offsets are authoritative; line/column are derived at render time.
  Column counts **grapheme clusters**, not bytes and not Unicode scalar
  values — Bangla conjuncts and vowel signs (e.g. `ক্ষ`, `কি`) must not
  shift carets. This is the single easiest place to ship a broken Bangla
  diagnostic, so it gets dedicated tests (§10).
- The checker attaches origin spans while it still knows them (move site,
  borrow site, last use, scope end). The renderer never re-derives facts.

### 5.2 Message catalog (proposed)

One file per locale, same keys, e.g. `diag/en.toml`, `diag/bn.toml`,
`diag/banglish.toml`:

```toml
[E0301]
title = "`{name}` was already given away (moved), so it can't be used here"
label_primary = "used here after being given away"
label_origin  = "`{name}` was given away here"
note_rule     = "after a move, the old name no longer owns the value"
help_clone    = "if you need both, make a copy before giving it away"
help_borrow   = "or lend it with `&{name}` instead of giving it away"
```

A build-time check fails if key sets or placeholder sets differ across the
three files. Untranslated = build failure, never English fallback at
runtime (fallback would silently break 1:1:1).

### 5.3 Pipeline

```text
source ──▶ lexer (byte spans) ──▶ parser ──▶ HIR + borrow checker
                                                    │ emits Diagnostic values
                                                    ▼
                              dedup / cascade suppression (§8)
                                                    │
                    ┌───────────────┬───────────────┼───────────────┐
                    ▼               ▼               ▼               ▼
                 render en      render bn    render banglish   render JSON
```

Rendering is locale-pure: same `Diagnostic`, three texts, one JSON.

---

## 6. Rendering format

### 6.1 Anatomy

```text
error[E0301]: `name` was already given away (moved), so it can't be used here
  --> hello.prr:3:11
   |
 2 |     let other = name;
   |                 ---- `name` was given away here
 3 |     print(name);
   |           ^^^^ used here after being given away
   |
   = note: after a move, the old name no longer owns the value
   = help: if you need both, make a copy before giving it away:
   |     let other = name.clone();
   = help: or lend it with `&name` instead of giving it away
```

Fixed rules:

- `error[E03xx]:` header, `-->` location, gutter with line numbers,
  `|` margin. Primary span underlined with `^^^^`, origin/secondary spans
  with `----`. Label text follows the underline on the same line when it
  fits terminal width, else on the next line indented to the caret.
- Multi-line spans: underline first line from span start, mark continuation
  lines in the margin, label at the end line. Never dump a whole function.
- Long lines are windowed around the primary span with `...` elision;
  elision must not move carets (recompute columns after eliding).
- Tabs expand to the next multiple of 4 for display; caret math uses the
  expanded form. CRLF and a missing final newline must not break spans.
- Colour only when stderr is a TTY and `NO_COLOR` is unset; `--color=never`
  always wins. Colour is decoration: removing it must lose no information
  (caret shape already distinguishes primary from origin).
- Warnings vs errors: borrow violations are errors; the format reserves
  `warning[...]` for future lints, unused in this slice.

### 6.2 Locale selection

Precedence: `--lang=en|bn|banglish` flag > `PIRBABA_LANG` env > config file
> `en`. An unknown value is itself an error listing the three valid values
in all three languages. Locale never affects exit code, error count, or
which errors are reported.

### 6.3 JSON output

`--error-format=json` emits one JSON object per diagnostic: `code`,
`severity`, `primary_span {file, byte_start, byte_end, line, col}`,
`labels[]`, `notes[]` (rendered in selected locale **plus** template key),
`suggestions[]` with applicability. Consumers must key on `code` + template
keys, never on rendered text.

### 6.4 `--explain E03xx`

Prints the long form in the selected locale: plain explanation, the rule,
a minimal wrong program, the fixed program, and "when this is not the fix"
(e.g. cloning a huge buffer). Every catalog code must have an explain page
in all three locales before it may ship.

---

## 7. Suggestions

### 7.1 Applicability grades (borrowed from `rustc`, deliberately)

| Grade | Meaning | Example |
|---|---|---|
| `MachineApplicable` | Compiler proved the edit fixes this error and changes nothing else; tools may auto-apply | shorten a borrow's scope by moving a statement after its last use, when dataflow proves it |
| `MaybeIncorrect` | Probably the intent, but semantics may change; human must confirm | insert `.clone()` (adds a copy, costs time/memory) |
| `HasPlaceholders` | Template with holes the user must fill | `let copy = name.clone(); // rename as needed` |

### 7.2 Suggestion menu per code (proposed, exhaustive for v2)

- `E0301/E0311` (use after move): borrow instead of move (`&name`);
  clone before move (`MaybeIncorrect`, with cost note); reorder uses.
- `E0302/E0303/E0304/E0312` (borrow conflicts): end the earlier borrow
  earlier (move its last use up / narrow its scope — `MachineApplicable`
  only when proven); split into disjoint field borrows when fields are
  provably disjoint; clone the smaller side (`MaybeIncorrect`).
- `E0305` (mutate through shared): take `&mut` at the borrow site if the
  owner is `mut` and unshared there; otherwise restructure — no suggestion
  if neither is provable.
- `E0306` (move out of borrow): clone the borrowed value
  (`MaybeIncorrect`); return a borrow instead, if lifetimes allow.
- `E0307` (outlives owner): return the owned value instead of a borrow;
  move the owner into the caller's scope. **Never** suggest leaking or
  `'static`-style escapes.
- `E0308` (temporary): bind the temporary to a `let` first
  (`MachineApplicable` when the temporary is a pure constructor call).
- `E0309` (assign while borrowed): move the assignment after the borrow's
  last use; or copy the borrowed value out before assigning.
- `E0310` (moved in loop): clone per iteration (`MaybeIncorrect`, cost
  note mandatory — it runs every round); borrow inside the loop; move the
  value back at the end of the body when the type allows.

### 7.3 Forbidden suggestions

Never suggest: `unsafe`, raw pointers, disabling the borrow checker,
reference-counted wrappers as a first resort (they hide the design problem;
allowed only as a last, clearly-labelled note), or deleting the offending
line. A diagnostic with no safe suggestion says so plainly and points to
`--explain`; an honest "no automatic fix" beats a confident wrong fix.

---

## 8. Recovery, ordering, deduplication

- Checking continues after a borrow error so one compile reports all
  independent borrow errors, sorted by primary span (file, then byte offset).
- If error B is caused by the same move/borrow as error A, B is suppressed
  and A gains a note ("…and 2 more uses of `name` after the move").
- Cap: at most 50 borrow diagnostics per compile, then one summary line
  with the suppressed count, in the selected locale. The cap and count are
  identical across locales.
- A poisoned (already-errored) value must not generate fresh borrow errors
  downstream; this is tested, not assumed (§10).

---

## 9. Worked examples

Source is shown once (English keywords); the same program in Bangla or
Banglish keywords produces the same code and spans with only the echoed
source line differing. Each example shows all three renderings.

### 9.1 `E0301` — use after move

```text
fn main() {
    let name = String::from("Rahim");
    let other = name;
    print(name);
}
```

English:

```text
error[E0301]: `name` was already given away (moved), so it can't be used here
  --> hello.prr:4:11
   |
 3 |     let other = name;
   |                 ---- `name` was given away here
 4 |     print(name);
   |           ^^^^ used here after being given away
   |
   = note: after a move, the old name no longer owns the value
   = help: if you need both, make a copy before giving it away:
   |     let other = name.clone();
   = help: or lend it with `&name` instead of giving it away
```

Bangla:

```text
error[E0301]: `name` আগেই দিয়ে দেওয়া হয়েছে (move), তাই এখানে আর ব্যবহার করা যাবে না
  --> hello.prr:4:11
   |
 3 |     let other = name;
   |                 ---- `name` এখানে দিয়ে দেওয়া হয়েছে
 4 |     print(name);
   |           ^^^^ দিয়ে দেওয়ার পর এখানে ব্যবহার করা হয়েছে
   |
   = নোট: move-এর পর পুরনো নামটি আর মানটির মালিক থাকে না
   = সাহায্য: দুটোই লাগলে, দিয়ে দেওয়ার আগে একটি কপি বানিয়ে নাও:
   |     let other = name.clone();
   = সাহায্য: অথবা দিয়ে না দিয়ে `&name` দিয়ে ধার দাও
```

Banglish:

```text
error[E0301]: `name` agei diye deowa hoyeche (move), tai ekhane ar bebohar kora jabe na
  --> hello.prr:4:11
   |
 3 |     let other = name;
   |                 ---- `name` ekhane diye deowa hoyeche
 4 |     print(name);
   |           ^^^^ diye deowar por ekhane bebohar kora hoyeche
   |
   = note: move-er por purono namti ar mantir malik thake na
   = sahajjo: dutoi lagle, diye deowar age ekti copy baniye nao:
   |     let other = name.clone();
   = sahajjo: othoba diye na diye `&name` diye dhar dao
```

### 9.2 `E0304` — two exclusive borrows

```text
fn main() {
    let mut scores = [10, 20, 30];
    let first = &mut scores;
    let second = &mut scores;
    first[0] = 99;
}
```

English:

```text
error[E0304]: `scores` is already borrowed for changing; only one changer is allowed at a time
  --> game.prr:4:18
   |
 3 |     let first = &mut scores;
   |                 ----------- first changer borrowed here
 4 |     let second = &mut scores;
   |                  ^^^^^^^^^^^ second changer borrowed here
 5 |     first[0] = 99;
   |     ----- first changer is still used here
   |
   = note: two changers at once could each see the other's half-finished work
   = help: finish with `first` before borrowing again, or use one borrow for both changes
```

Bangla:

```text
error[E0304]: `scores` ইতিমধ্যে বদলানোর জন্য ধার দেওয়া আছে; এক সময়ে একজনই বদলাতে পারবে
  --> game.prr:4:18
   |
 3 |     let first = &mut scores;
   |                 ----------- প্রথম বদলকারী এখানে ধার করা হয়েছে
 4 |     let second = &mut scores;
   |                  ^^^^^^^^^^^ দ্বিতীয় বদলকারী এখানে ধার করা হয়েছে
 5 |     first[0] = 99;
   |     ----- প্রথম বদলকারী এখনো এখানে ব্যবহার হচ্ছে
   |
   = নোট: একসঙ্গে দুজন বদলালে একজন অন্যজনের অর্ধেক-হওয়া কাজ দেখে ফেলতে পারে
   = সাহায্য: আবার ধার করার আগে `first`-এর কাজ শেষ করো, অথবা দুটি বদলের জন্য একটি ধারই ব্যবহার করো
```

Banglish:

```text
error[E0304]: `scores` itimodhye bodlanor jonno dhar deowa ache; ek somoye ekjoni bodlate parbe
  --> game.prr:4:18
   |
 3 |     let first = &mut scores;
   |                 ----------- prothom bodolkari ekhane dhar kora hoyeche
 4 |     let second = &mut scores;
   |                  ^^^^^^^^^^^ dwitiyo bodolkari ekhane dhar kora hoyeche
 5 |     first[0] = 99;
   |     ----- prothom bodolkari ekhono ekhane bebohar hocche
   |
   = note: eksonge dujon bodlale ekjon onnojoner ordhek-howa kaj dekhe felte pare
   = sahajjo: abar dhar korar age `first`-er kaj shesh koro, othoba duti bodoler jonno ekti dhari bebohar koro
```

### 9.3 `E0302` — shared borrow vs exclusive borrow

```text
fn main() {
    let mut cart = ["rice", "oil"];
    let view = &cart;
    cart[0] = "flour";
    print(view[0]);
}
```

English (Bangla/Banglish follow the same shape; titles from §4):

```text
error[E0302]: `cart` is borrowed for reading, so it can't also be borrowed for changing
  --> shop.prr:4:5
   |
 3 |     let view = &cart;
   |                ----- read-only borrow starts here
 4 |     cart[0] = "flour";
   |     ^^^^ changed here while the read-only borrow is alive
 5 |     print(view[0]);
   |           ---- read-only borrow is still used here
   |
   = note: if `cart` changed now, `view` would silently see different data
   = help: move the change after the last use of `view`, or copy what you need first:
   |     let first_item = view[0];
```

Bangla title + labels (full rendering required by parity test):

```text
error[E0302]: `cart` পড়ার জন্য ধার দেওয়া আছে, তাই একই সময়ে বদলানোর জন্য ধার দেওয়া যাবে না
   = নোট: এখন `cart` বদলে গেলে `view` চুপচাপ অন্য তথ্য দেখতে পাবে
   = সাহায্য: বদলটি `view`-এর শেষ ব্যবহারের পরে নাও, অথবা দরকারি অংশ আগে কপি করে নাও
```

Banglish title + labels:

```text
error[E0302]: `cart` porar jonno dhar deowa ache, tai eki somoye bodlanor jonno dhar deowa jabe na
   = note: ekhon `cart` bodle gele `view` chupchap onno tottho dekhte pabe
   = sahajjo: bodolti `view`-er shesh beboharer pore nao, othoba dorkari ongsho age copy kore nao
```

### 9.4 `E0307` — returning a borrow of a local

```text
fn greeting() -> &String {
    let msg = String::from("hello");
    return &msg;
}
```

English:

```text
error[E0307]: this borrow would outlive `msg`, which is destroyed at the end of its scope
  --> greet.prr:3:12
   |
 2 |     let msg = String::from("hello");
   |         --- `msg` is created here and lives only inside `greeting`
 3 |     return &msg;
   |            ^^^^ borrowed here, but the borrow would escape the function
   |
   = note: when `greeting` ends, `msg` is destroyed; the caller would hold a borrow of nothing
   = help: return the owned value instead of a borrow:
   |     fn greeting() -> String { ... return msg; }
```

Bangla:

```text
error[E0307]: এই ধারটি `msg`-এর চেয়ে বেশি দিন বাঁচবে, কিন্তু `msg` তার এলাকার শেষে মুছে যাবে
   = নোট: `greeting` শেষ হলে `msg` মুছে যাবে; ডাককারী তখন শূন্যের ধার ধরে থাকবে
   = সাহায্য: ধারের বদলে নিজের মানটিই ফেরত দাও
```

Banglish:

```text
error[E0307]: ei dharti `msg`-er cheye beshi din bachbe, kintu `msg` tar elakar sheshe muche jabe
   = note: `greeting` shesh hole `msg` muche jabe; dakkkari tokhon shunner dhar dhore thakbe
   = sahajjo: dharer bodle nijer mantii ferot dao
```

### 9.5 `E0306` — moving out of a borrow

```text
fn take(book: &String) -> String {
    return *book;
}
```

English:

```text
error[E0306]: can't give away `book` because it is only borrowed, not owned here
  --> library.prr:2:12
   |
 1 | fn take(book: &String) -> String {
   |         ---- `book` is borrowed here; the caller still owns it
 2 |     return *book;
   |            ^^^^^ tried to give away the borrowed value
   |
   = note: giving it away would leave the caller with a destroyed value
   = help: make your own copy, or return a borrow instead:
   |     return book.clone();
```

Bangla / Banglish titles: see §4 (`E0306`); notes follow the same pattern —
"দিয়ে দিলে ডাককারীর কাছে মুছে-যাওয়া মান থেকে যাবে" /
"diye dile dakkarir kache muche-jaowa man theke jabe", help: "নিজের কপি
বানাও, অথবা ধারই ফেরত দাও" / "nijer copy banao, othoba dhari ferot dao".

### 9.6 `E0308` — borrowing a temporary

```text
fn main() {
    let title = &String::from("news");
    print(title);
}
```

English:

```text
error[E0308]: can't borrow a temporary value that is destroyed right away
  --> paper.prr:2:17
   |
 2 |     let title = &String::from("news");
   |                 ^^^^^^^^^^^^^^^^^^^^^ this value has no owner and is destroyed at the `;`
   |
   = note: a borrow needs an owner that stays alive while the borrow is used
   = help: give the value a name first, then borrow the name:
   |     let owned = String::from("news");
   |     let title = &owned;
```

Bangla / Banglish: titles from §4 (`E0308`); help: "আগে মানটিকে একটি নাম
দাও, তারপর নামটি ধার করো" / "age mantike ekti nam dao, tarpor namti dhar
koro". Applicability: `MachineApplicable` (pure constructor).

### 9.7 `E0310` — moved inside a loop

```text
fn main() {
    let gift = String::from("book");
    for i in 1..=3 {
        give(gift);
    }
}
```

English:

```text
error[E0310]: `gift` is given away inside the loop, so the next round would have nothing
  --> party.prr:4:14
   |
 2 |     let gift = String::from("book");
   |         ---- `gift` is created once, before the loop
 4 |         give(gift);
   |              ^^^^ given away here, on every round
   |
   = note: round 1 gives `gift` away; round 2 would use a name that owns nothing
   = help: lend it each round with `give(&gift)`, or make a fresh copy each round:
   |         give(gift.clone());   // note: copies on every round
```

Bangla / Banglish: titles from §4 (`E0310`); the per-round cost warning on
the clone suggestion is mandatory in all three locales.

### 9.8 `E0305` / `E0309` / `E0311` / `E0312` — shape (full text via catalog)

These four follow the identical anatomy; specifying their label sets here
is the contract, wording lives in the catalog:

- `E0305`: primary = mutation site; origin = shared-borrow site; help =
  take `&mut` at origin (only if provably exclusive there).
- `E0309`: primary = assignment; origin = borrow site; last-use label;
  help = move assignment after last use.
- `E0311`: primary = use of whole; origin = partial move of the field
  (`person.name`); note names the moved field; help = use remaining fields
  or clone the field before moving.
- `E0312`: primary = second borrow; origin = first borrow; last-use label
  proving overlap; help = narrow scope / split fields.

---

## 10. Test plan (to be built; none exists yet)

1. **Golden snapshots:** for every code `E0301`–`E0312`, at least one
   failing program × 3 locales, byte-exact expected stderr checked in.
   Snapshot update requires human review of all three locales together.
2. **Parity test:** catalog key sets and placeholder sets identical across
   `en`/`bn`/`banglish`; every code has title, labels, note, help (or an
   explicit `help = none` with reason), and an `--explain` page × 3.
3. **No-leakage test:** `bn`/`banglish` output contains no English template
   text (identifiers, paths, code snippets, and parenthesised technical
   terms excepted, by allowlist).
4. **Span tests:** caret under the exact identifier for: Bangla identifiers
   with conjuncts/vowel signs (`ক্ষমা`, `কিতাব`), tab-indented code, CRLF
   files, multi-line spans, span at EOF, span in a second file, very long
   line with elision. Column = grapheme clusters, asserted numerically.
5. **Suggestion tests:** every `MachineApplicable` suggestion, when applied
   by the test harness, makes the program compile *and* preserves the
   behaviour of the nearest compiling variant; every `MaybeIncorrect`
   clone suggestion carries its cost note in all locales.
6. **Cascade tests:** one move + five later uses → exactly one `E0301`
   with a count note; two independent errors → both reported, span-sorted;
   >50 errors → cap + summary, same count in all locales.
7. **JSON tests:** schema-valid output; `code`/spans identical across
   locales for the same program; template keys present.
8. **Fuzz:** random/mutated sources never panic the renderer; worst case is
   a diagnostic with a degraded (whole-line) span, still with a code.
9. **Explain tests:** `--explain` succeeds for every code × 3 locales;
   unknown code errors in all three languages.

---

## 11. Acceptance criteria

This slice is done only when **all** hold on a real build:

- [ ] All 12 codes emitted by the real borrow checker for the §9 programs
      (and equivalents in Bangla/Banglish keyword source).
- [ ] 12 codes × 3 locales golden snapshots green; parity + no-leakage
      tests green; zero English fallback paths in code.
- [ ] Every diagnostic carries its §4/§9 origin labels; a diagnostic
      missing an origin span fails its snapshot test by construction.
- [ ] Span/grapheme/tab/CRLF/elision tests green, including Bangla
      identifiers.
- [ ] Suggestion applicability rules enforced: no `MachineApplicable`
      without the apply-and-recompile test; no forbidden suggestion (§7.3)
      reachable in code review.
- [ ] Cascade cap, ordering, JSON, and `--explain` behaviours as §6/§8.
- [ ] Compile-time budget (§12.3) measured and reported with numbers, or
      explicitly reported as missed — never silently dropped.
- [ ] A beginner read-through: a Bangla-first reader who has never seen
      Rust can fix the §9.1 and §9.2 programs from the `bn` diagnostic
      alone. (Human verdict; CI cannot pass this.)

---

## 12. C / Rust / Go criteria

Per charter: fast as C, memory-safe as Rust, compile-fast as Go — measured,
no claim without numbers. For *diagnostics specifically*:

### 12.1 vs C (`gcc -O2` / `clang`)

- C has no borrow checker, so there is no C borrow diagnostic to match;
  the comparison is (a) **safety**: the §9 programs' C equivalents compile
  silently and misbehave at runtime (use-after-free / double-mutation) —
  Pirbaba must reject all of them at compile time; (b) **rendering craft**:
  match `clang`'s caret/label/fix-it quality (primary + secondary ranges,
  fix-it hints) as the floor.
- **Runtime cost:** diagnostics are compile-time only. Acceptance: a
  compiling program's binary contains no diagnostic strings and its
  benchmark geomean vs `gcc -O2` is unchanged by this slice (measured on
  the standing benchmark set; report the number, whatever it is).

### 12.2 vs Rust (`rustc`)

- **Parity targets:** stable codes, primary+origin labels, notes, graded
  suggestions, `--explain`, JSON output — i.e. every mechanism in §5–§8
  exists because `rustc` proved it works.
- **Where Pirbaba must beat `rustc`:** plain-language first line and full
  `bn`/`banglish` parity (`rustc` diagnostics are English-only in
  practice). Acceptance is the beginner read-through (§11), not a feature
  checklist.
- **Where parity is not claimed:** lifetime-elision hints, trait-bound
  diagnostics, and async borrow errors are out of v2 scope (§1.1); do not
  claim "as good as rustc" generally — claim only the 12 codes, measured
  by the snapshot suite.

### 12.3 vs Go (compile speed)

- Borrow checking + diagnostic rendering must not make Pirbaba feel slow:
  proposed budget — borrow-check + render ≤ 10% of total compile time on
  the standing corpus, and total compile time reported side-by-side with
  `go build` on equivalent programs every step (charter rule).
- Rendering cost is paid only on error paths; the success path pays only
  the check itself. Error-path rendering of 50 diagnostics (the cap) must
  stay under 100 ms on the reference machine — a proposal to measure, not
  a result.
- If the budget is missed, the report says so with numbers and the slice
  is not "done" until the user rules on the trade-off.

---

## 13. Open questions for the user

- **Q1.** Are `&` / `&mut` sigils locale-invariant, or do Bangla/Banglish
  get word forms (e.g. `ধার` / `dhar`)? Affects every example snippet.
- **Q2.** Default locale when nothing is configured: `en`, or detect from
  the source file's keyword locale?
- **Q3.** Verbosity: is the plain+technical two-layer note always on, or is
  there a `--terse` mode for experienced users?
- **Q4.** Clone suggestions: always offer with cost note, or only when the
  type is cheap to copy?
- **Q5.** Final keyword spellings (§2) — needed before snapshots can freeze.

---

## 14. Honest status

| Item | State |
|---|---|
| This specification | Written (this file) |
| Borrow checker emitting `E03xx` | **Not implemented** |
| Diagnostic renderer (text/JSON/colour) | **Not implemented** |
| Message catalogs `en`/`bn`/`banglish` | **Not implemented** (titles drafted in §4 only) |
| `--explain` pages | **Not implemented** |
| Tests (§10) | **Not written** |
| C/Rust/Go measurements (§12) | **Not measured** — no numbers exist |
| Keyword spellings (§2) | Provisional, awaiting user ruling |

Next step if approved: implement the `Diagnostic` value + renderer against
hand-built diagnostics for `E0301`/`E0304` first (the two §9 full examples),
freeze their snapshots in all three locales, then wire the checker.

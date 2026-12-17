# 97 — Bangla Learning Section Plan (v2)

Status: **PLAN ONLY — UNIMPLEMENTED.**
Date: 2026-12-18
Slice: 97/100, Pirbaba RESTART v2
Repo state at writing: bootstrap only (`CHARTER.md`, `README.md`, empty
`asm/`, `bench/`, `tests/`, `docs/`). No learning section, no lessons, no
site, no generator, and no checker exist yet. Nothing in this document
claims otherwise. Every mechanism below is a proposal to build and verify
later, not a description of working software.

Governing charter lines this plan must not break:

1. Trilingual 1:1:1 — English, Bangla script, and Banglish, no subset.
2. Accurate over volume. Bootstrap only, then ask the user for suggestion.

Standing user orders this plan encodes: a Bangla learning section updated
in **every commit**, simple enough for a 10-year-old, premium design,
**SVG only, no emoji**.

---

## 1. Goal

A child of about 10, reading Bangla, can open the learning section, follow
one small lesson, run one tiny Pirbaba (`.prr`) program, understand what
happened, and want the next lesson — without a teacher standing beside
them, and without ever hitting a page that is stale, broken, or written
for adults.

Secondary goal: the learning section is the project's honest mirror. If a
feature is not in the learning section in simple Bangla, it is either not
finished or not explained — and either way that gap is visible, not hidden.

Non-goals for the bootstrap phase:

- No full curriculum, no video, no accounts, no comments, no gamified
  points system, no hosted playground. Each needs its own user ruling.
- No machine-translated filler. A short true lesson beats a long vague one.
- No claim that any lesson's code runs until it has actually been compiled
  and run by the real compiler and the output recorded (see section 8).

## 2. Audience and reading rules (the 10-year-old test)

Primary reader: age ~10, Bangla-first, possibly first contact with code,
possibly on a low-end phone or shared computer, possibly offline after
first load. Secondary readers: a parent or teacher checking safety and
correctness; an adult beginner who prefers simple language.

Hard writing rules for every lesson:

| Rule | Limit |
|---|---|
| One lesson | One new idea only |
| Sentence length (Bangla) | Aim at most 12 words; hard stop at 18 |
| Paragraph | At most 3 sentences |
| New words per lesson | At most 3, each defined where first used |
| Code block | At most 8 lines in early lessons; grows only with level |
| Screen | One idea per screenful; no wall of text |
| Tone | Warm, direct, second person; never condescending, never slang-heavy |
| Analogy | One concrete daily-life analogy per new idea (school bag, tiffin box, rickshaw fare, cricket score), then drop the analogy and show the real thing |

Forbidden in lesson text: unexplained jargon (define or do not use),
"simply / just / obviously" (they shame a stuck child), references to
features that do not exist yet, and any emoji anywhere (section 5).

Every technical term gets a three-column glossary entry the first time it
appears: Bangla script term, Banglish term, English term, plus a one-line
child-simple meaning in all three. This is how 1:1:1 parity is kept
visible instead of assumed.

## 3. Trilingual parity (1:1:1, no subset)

Each lesson exists in three full mirrors, not one original plus summaries:

```text
learn/
  bn/   Bangla script   (primary reading path for the child)
  bng/  Banglish        (Roman Bangla, same sentences, same order)
  en/   English         (same sentences, same order)
```

Parity rules:

- Same lesson number, same headings in the same order, same code, same
  expected output, same exercise, same answer in all three mirrors.
- Code examples show the keyword form matching the mirror where the
  language allows it, and the other two forms are shown once, side by
  side, so the child learns they are the same word in three clothes.
- A lesson is not "done" when one mirror is done. It is done when all
  three mirrors pass the checks in section 8. Publishing one mirror early
  is a parity defect, not progress.
- Diagnostics quoted in lessons must be the real compiler diagnostic in
  all three languages, copied from a recorded run — never invented
  friendly text that the compiler does not actually print.

Open question for the user (bootstrap gate): the exact keyword spellings
in Bangla script and Banglish are not fixed in this repo yet, so no lesson
in this plan hard-codes final spellings. Example code in section 7 uses
clearly marked placeholder spellings and must be rewritten once the
keyword table is ruled.

## 4. Curriculum ladder (plan, not content)

Levels are ordered so each lesson needs only earlier lessons. Lesson
count is deliberately small at bootstrap; volume is not progress.

| Level | Theme | Example lessons (titles only, unwritten) |
|---|---|---|
| 0 | First contact | What is a program; print your name; numbers and counting |
| 1 | Remembering things | A box with a name (variable); text vs number; ask and answer (input) |
| 2 | Choosing | If it rains (condition); bigger or smaller; yes/no values |
| 3 | Repeating | Count to ten (loop); repeat until done; avoid forever-loops |
| 4 | Grouping | A list of friends (array/list); find one thing in a list |
| 5 | Naming a job | Make your own command (function); give it things, get a thing back |
| 6 | Safety | Why the compiler says no; reading an error calmly; fixing one error at a time |
| 7 | Small projects | Guessing game; mark-sheet calculator; tiny shop bill |

Rules for the ladder:

- Level 6 (errors and safety) is not an appendix. Ownership/borrow and
  bounds-checking are charter promises, so "the compiler protects you"
  must be taught in child-simple words before any advanced topic.
- No lesson may use a language feature before the lesson that teaches it.
  The checker in section 8 enforces this from a declared feature list per
  lesson once tooling exists; until then it is a manual review item.
- Each level ends with one project lesson and one "what you can now do"
  recap page in all three mirrors.

## 5. Design: premium, SVG only, no emoji

Visual identity: calm, spacious, book-like; generous line height for
Bangla script; large tap targets; one accent colour family; dark text on
light ground by default with a checked dark theme. Premium here means
restraint and polish, not decoration density.

Hard rules:

- **No emoji** in text, headings, buttons, alt text, file names, or
  commit messages for the learning section. Meaning is carried by words
  and SVG, never by a pictograph character.
- **SVG only** for all illustration and iconography. No raster images
  (PNG/JPG/WebP) in the learning section. Diagrams are hand-authored or
  generated SVG with real `<title>` and `<desc>` for screen readers.
- Every SVG is inline or a local file; no external image hosts, no CDN,
  no web-font dependency that breaks offline reading. Fonts: locally
  embedded, open-licence only, with a Bangla-script face that renders
  conjuncts correctly — to be chosen and licence-checked before use,
  not assumed here.
- Icons are simple geometric marks (play triangle, check mark, arrow,
  box, loop arc) drawn as SVG paths, consistent stroke width, never
  borrowed icon-font glyphs that render as emoji on some platforms.
- Colour is never the only signal: correct/wrong, next/back, and
  warning states also differ by shape, label, or position.
- Contrast: body text at least WCAG AA (4.5:1); large headings at
  least 3:1; checked in both themes before a lesson ships.
- Motion: none required to understand a lesson. Any animation is SVG/CSS,
  respects `prefers-reduced-motion`, and has a static final state that
  teaches the same thing.

Illustrative SVG pattern (spec example only; no asset exists yet):

```svg
<svg viewBox="0 0 64 64" role="img" aria-labelledby="t d">
  <title id="t">A named box holding a number</title>
  <desc id="d">An open box labelled with a name, containing the number 5.</desc>
  <rect x="8" y="20" width="48" height="36" rx="4" fill="none" stroke="currentColor" stroke-width="3"/>
  <text x="32" y="44" text-anchor="middle" font-size="18">5</text>
</svg>
```

## 6. Lesson anatomy (fixed template)

Every lesson follows the same skeleton so a child always knows where
they are. Headings below are shown in English; each mirror uses its own
language with identical order and meaning.

1. **Title + one-line promise** — "After this, you can ___."
2. **A small story** — 3 to 5 short sentences, daily-life situation.
3. **The new idea** — one analogy, one SVG diagram, plain definition.
4. **See it** — smallest runnable code, expected output shown exactly.
5. **Try it** — one change for the reader to make, with a hint that
   does not give the answer away.
6. **Check yourself** — 2 or 3 questions; answers hidden behind a
   reveal control, with a kind explanation for each wrong choice.
7. **If it breaks** — the most likely error, the real diagnostic in
   three languages, and the one-line fix.
8. **Words we learned** — glossary table (Bangla / Banglish / English).
9. **Next lesson** — single forward link plus level recap link.

Template metadata (front matter, proposed): lesson id, level, order,
features used, features introduced, mirrors present, last-verified
commit, and the recorded compiler version that produced the shown
output. A lesson without a last-verified commit is unpublished by
definition.

## 7. Worked example outline (placeholder, unverified)

Lesson 0.2, "Print your name" — outline only. Keyword spellings are
placeholders pending the user's keyword ruling, the code has **not**
been compiled (no compiler exists in this repo yet), and the output is
the intended output, not a recorded one. It must not be published in
this form.

- Story: you write your name on your exercise book so everyone knows
  whose it is; a program can write words on the screen the same way.
- Diagram: SVG of a screen rectangle with one line of text inside.
- Code (placeholder spelling, 1 line) and intended output: the child's
  chosen name, exactly as typed, plus a newline.
- Try it: print a friend's name; then print two lines.
- Likely error: forgetting the closing quote — real diagnostic to be
  pasted from a recorded run in all three languages once the compiler
  can produce it.
- Glossary: print / screen / text, in Bangla, Banglish, English.

## 8. Updated every commit — the operating rule

This is the standing order, made mechanical so it cannot quietly lapse:

1. Every commit that changes user-visible language behaviour (keyword,
   type, builtin, diagnostic, standard library surface, CLI output)
   must, **in the same commit**, update the affected lesson(s) in all
   three mirrors, or add a new lesson stub marked unwritten.
2. Every commit that changes nothing user-visible must still add one
   line to `learn/CHANGELOG` (proposed path) in all three languages,
   in child-simple words, e.g. the pattern: "Today we fixed something
   inside. Your lessons work the same as before." Silence is not an
   update.
3. The commit message carries a `Learn:` line naming the lesson ids
   touched, or `Learn: changelog-only` with the reason. Reviewers and
   the checker read this line; a missing line fails the gate.
4. Each lesson's `last-verified commit` is bumped only when its code
   examples were re-run against that commit's compiler and the output
   matched. Editing prose alone does not bump verification.
5. If a commit makes a lesson wrong and the fix is not ready, the
   lesson gets a visible "being fixed" banner in all three mirrors in
   that same commit. A known-wrong lesson without a banner is a defect
   of the same severity as a compiler bug.

Enforcement, honestly staged:

- Bootstrap (now): manual checklist in the commit template; no tooling
  exists, so compliance is human-reviewed and can fail. Say so.
- Next: a small checker script (language of implementation to be ruled;
  must not depend on the unfinished compiler) that fails a commit when
  the `Learn:` line is missing, a mirror is missing, an emoji code
  point appears, a raster image is referenced, or an SVG lacks
  title/desc. This checker is **not built yet**.
- Later: example-extraction test that compiles and runs every lesson
  code block with the real compiler and diffs stdout against the
  lesson's stated output, in all three keyword forms. **Not built yet**;
  impossible until the compiler can run programs.

## 9. Test plan

| # | Check | Method | Stage |
|---|---|---|---|
| T1 | No emoji | Scan all learning files for emoji code points; allow-list is empty | Checker, then CI/local gate per project proof order |
| T2 | SVG only | Fail on raster extensions/references; parse each SVG as XML; require `<title>` and `<desc>` | Checker |
| T3 | Mirror parity | Same lesson ids, heading count/order, code blocks, exercises across bn/bng/en | Checker + human read |
| T4 | Examples true | Extract code, compile, run, diff output vs lesson | After compiler runs programs |
| T5 | Diagnostics true | Quoted diagnostics diffed against recorded compiler output in 3 languages | After diagnostics exist |
| T6 | Reading simplicity | Sentence/word/new-term limits from section 2 as lint warnings; human editor confirms | Lint + human |
| T7 | Feature order | Lesson uses only features introduced at or before it | Declared metadata + checker |
| T8 | Accessibility | Contrast ratios both themes; keyboard-only navigation; screen-reader pass on template | Manual + tooling |
| T9 | Offline/low-end | Pages readable with no network after first load; page weight budget set before build | Manual measurement |
| T10 | Child test | A real ~10-year-old (with guardian consent) completes a lesson unaided; stuck points logged verbatim | Human gate, never faked |
| T11 | Per-commit rule | Sample recent commits: each has `Learn:` line and matching lesson/changelog change | Audit |
| T12 | Bangla correctness | Native-speaker proofread of bn mirror; Banglish spelling consistent with ruled table | Human gate |

No test above is passing today, because the section does not exist.
T10 and T12 cannot be substituted by automated checks or by the
author's own reading.

## 10. Acceptance criteria

The learning section may be called "live for bootstrap" only when all
of the following are true and evidenced, not asserted:

- [ ] Keyword spellings for Bangla script and Banglish ruled by the user
      and recorded; placeholder spellings gone.
- [ ] Template (section 6) implemented in all three mirrors with the
      design rules of section 5; zero emoji, zero raster images.
- [ ] At least Level 0 complete in bn, bng, and en with full parity.
- [ ] Every shown code example compiled and run on the recorded commit;
      outputs match; diagnostics quoted from real runs.
- [ ] Checker (T1, T2, T3, T7) exists, runs in the project's proof
      path, and has been seen to fail on a deliberately broken input.
- [ ] Per-commit rule (section 8) followed for a run of consecutive
      commits and audited (T11), including at least one changelog-only
      commit done correctly.
- [ ] Bangla proofread (T12) done by a native speaker other than the
      author where possible; corrections applied to all mirrors.
- [ ] One child test (T10) completed, stuck points fixed or explicitly
      accepted by the user.
- [ ] User has seen the section and ruled it simple and premium enough,
      or named the fixes. The user's eyes are the final gate; green
      checks do not replace them.

Until then the correct status line, in any report, is:
"Learning section: planned (doc 97), unimplemented."

## 11. Risks and open questions

- Keyword table unruled: lessons cannot be finalised before it; writing
  many lessons first guarantees rework. Bootstrap order matters.
- Banglish has no single standard spelling; without a ruled table,
  mirrors will drift. Needs a user ruling, then T3/T12 enforce it.
- Per-commit updates add friction to every commit; if the changelog-only
  path is made heavy, it will be skipped. Keep it to one line.
- Premium design vs low-end devices: embedded fonts and SVG are cheap;
  heavy frameworks are not. Prefer static pages; framework choice is a
  separate ruling, not assumed here.
- Child testing needs guardian consent and care; never record or publish
  a child's data. If no child test is possible, say so and rely on
  teacher/parent review — do not claim the 10-year-old test passed.
- Translation drift: three mirrors triple the edit cost of every fix.
  The parity checker and same-commit rule exist precisely to pay that
  cost visibly instead of letting mirrors rot.

## 12. Bootstrap next steps (for user suggestion, per charter)

1. User rules: keyword spellings (bn/bng/en), Banglish spelling table,
   and whether Level 0 scope above is the right first slice.
2. Build the static template + one Level 0 lesson in three mirrors,
   with hand-checked SVG and no emoji.
3. Build the checker (T1/T2/T3/T7) and prove it fails on broken input.
4. Only then write more lessons, each verified against the real
   compiler as soon as it can run programs.

Nothing beyond this plan is authorised by this document. In particular,
it does not authorise building a site, choosing a framework, or writing
the full curriculum without the user's suggestion.

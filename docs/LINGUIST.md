# GitHub Linguist eligibility for Pirbaba

Goal: GitHub shows **Pirbaba** (colour `#006a4e`, Bangladesh flag green)
instead of Shell for `.prr` code. That only happens after
[github-linguist/linguist](https://github.com/github-linguist/linguist)
accepts Pirbaba as a language. This file records what that actually
requires, where Pirbaba stands measured, and the legitimate path to
get there. **No fake files, no padded repos, no sockpuppet usage** —
Linguist maintainers check distribution and reject manufactured usage,
and a rejected PR makes the next attempt harder.

## What Linguist requires (from its CONTRIBUTING)

1. **Usage:** at least **2,000 indexed files** with the extension on
   GitHub, excluding forks, and spread across many users/repositories —
   not one author's repos. Very new or hobby languages are closed.
2. **Grammar:** a TextMate grammar in its own repository under an
   approved open-source licence (MIT qualifies), added as a submodule.
3. **Samples:** real sample files in `samples/Pirbaba/` in Linguist.
4. **Entry:** `languages.yml` (type, colour, extension, interpreter,
   tm_scope, language_id) plus heuristics if `.prr` conflicts with
   other formats (it does: FPGA/video projects use `.prr` too, so a
   heuristic distinguishing Pirbaba source will be needed).
5. **Tests:** Linguist's test suite passing (`bundle exec rake test`).

## Measured state (2026-12-20)

- GitHub code search: ~1,214 indexed `.prr` files total; ~638 are
  Pirbaba, essentially all in the author's own repositories
  (`pirbaba-lang`, `pirbaba-gui`, `pirbaba-ripgrep`, trading-bot).
  Excluding the author, Pirbaba keyword usage found: **0 files**.
- Therefore the usage requirement is **not met** and a PR opened now
  would be closed under Linguist's own rules. It has deliberately
  **not** been opened.
- Prepared and ready in the fork
  [turjaun985123/linguist](https://github.com/turjaun985123/linguist)
  branch `add-pirbaba`: `languages.yml` entry (`.prr`, programming,
  `#006a4e`, interpreter `pirbaba`, `source.pirbaba`, language_id
  computed with Linguist's formula, no collision) and three samples
  (English/Bangla/Banglish).
- Grammar repo: [turjaun985123/language-pirbaba](https://github.com/turjaun985123/language-pirbaba)
  (MIT) — TextMate grammar, the same grammar the VS Code extension
  ships, so the submodule requirement can be met when the time comes.
- This repository is MIT-licensed (`LICENSE`), which also unblocks
  grammar reuse and adoption generally.
- Interim lever already in place: `.gitattributes` marks `.prr` as
  Pirbaba (ignored by Linguist until the language exists) and hides
  the test/bench Shell harness from language stats, so Shell no
  longer dominates the repo language bar.

## Legitimate growth plan (the only path)

Usage has to come from other people writing real Pirbaba in public
repos. Concretely, in order of leverage:

1. **Make adoption easy:** one-line install (done), VS Code extension
   on the Marketplace (packaged `.vsix` + publisher account — owner
   action), trilingual guides (done: `docs/guide/`), runnable
   examples repo ([pirbaba-examples](https://github.com/turjaun985123/pirbaba-examples))
   that builds in CI against the released compiler.
2. **Real programs, publicly:** keep dogfooding on real tools
   (pirbaba-ripgrep, trading bot, GUI dashboard) and publish each as
   its own repo — they prove the language, even though author repos
   alone do not satisfy distribution.
3. **Invite contributions:** `CONTRIBUTING.md`, good-first-issue
   labels, example contributions in any of the three surfaces.
   Every external contributor's public `.prr` code counts.
4. **Teach where Bangla speakers are:** Bangla/Banglish tutorials,
   short videos, university/community posts. Pirbaba's pitch —
   write code in Bangla, English or Banglish 1:1:1 — is the hook;
   no other language offers it.
5. **Package-manager presence:** publish std-adjacent libraries as
   prebuilt `.prlib` packages so consumers get value without
   rebuilding; each consumer repo adds real `.prr` files.
6. **Measure honestly, periodically:** re-run GitHub code search for
   `extension:prr` and for Pirbaba keywords excluding the author's
   repos; record counts here with dates. Open the Linguist PR only
   when 2,000+ files **and** real distribution are both true, with
   the grammar submodule and heuristic included, and state the
   numbers truthfully in the PR.

## What will not be done

- No generated/padded `.prr` files to inflate counts.
- No fake users, forks-as-usage, or copied sample spam.
- No claiming eligibility before the measured numbers support it.

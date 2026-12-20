# Contributing to Pirbaba / পিরবাবা / Pirbaba-te obodan

Pirbaba is English = Bangla = Banglish, 1:1:1. Contributions in any
of the three surfaces are welcome — code, examples, docs, bug reports.

## Quick start

```sh
curl -fsSL https://raw.githubusercontent.com/turjaun985123/pirbaba-lang/main/install.sh | sh
pirbaba --help        # or: pirbaba sahajjo / pirbaba সাহায্য
```

Write a program, build and run it:

```sh
pirbaba build hello.prr hello && ./hello; echo $?
```

Guides: `docs/guide/en.md`, `docs/guide/bn.md`,
`docs/guide/banglish.md`. Runnable programs:
[pirbaba-examples](https://github.com/turjaun985123/pirbaba-examples).

## Reporting bugs

Open an issue with a **minimal `.prr` repro**, the command you ran,
expected vs actual behaviour, and `pirbaba version` output. Silent
wrong results (miscompiles) are the highest severity — say so in the
title.

## Contributing code

- Language-facing changes must land in **both compilers** (assembly
  seed in `compiler/seed/`, self-hosted stage1 in `compiler/*.prr`)
  and in **all three surfaces** (English/Bangla/Banglish names,
  diagnostics, tests).
- Add tests under `tests/cases/` (exit 42 = pass) or `tests/reject/`
  for diagnostics, in each surface where the feature has names.
- Verify locally: `sh tests/run.sh` — full suite, including
  stage2 == stage3 byte-identical bootstrap.
- Honest limits in the PR description: what is not covered, what is
  slower, what is unverified. Measured numbers over claims.

## Contributing examples

Small, real, runnable programs are the most valuable contribution
right now — especially in Bangla or Banglish. Add them to
[pirbaba-examples](https://github.com/turjaun985123/pirbaba-examples)
with a one-line description; CI builds every example against the
released compiler.

## Licence

MIT — see `LICENSE`. By contributing you agree your contribution is
licensed under the same terms.

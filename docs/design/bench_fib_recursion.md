# 72 — Benchmark: Fibonacci / Recursion (v2)

Status: **specification only. No measurements have been taken under this
document, and no performance claim is made here.** Every result field is
`TBD` until a run following §7–§9 fills it in. Analytic call counts in §4
are mathematics, not measurements, and are labelled as such.

Charter anchors (`CHARTER.md`): fast as C (measured vs `gcc -O2`, no claim
without numbers), memory-safe as Rust, compile-fast as Go, trilingual
1:1:1. This slice supplies the recursion/call-overhead evidence for the
first three; it does not by itself prove any of them.

## 1. Purpose

Measure, with equivalent programs, what a naive recursive Fibonacci costs
in Pirbaba versus C and Go (Rust included as the safety/performance
reference), and decompose that cost into per-call overhead versus
arithmetic/branch work. Secondary: verify recursion correctness,
defined behaviour on deep recursion, and compile time of the same source.

Non-goals: memoised/dynamic-programming Fibonacci (a different algorithm —
allowed only as a clearly labelled control, §3.4); tail-call optimisation
claims from `fib` itself (it is not tail-recursive, §5.4); general
"language X is faster" conclusions from this single microbenchmark.

## 2. Equivalence rules (binding)

A comparison is valid only if all of the following hold; any deviation is
recorded in the report and the run is labelled non-equivalent.

1. **Same algorithm**: naive double recursion, `fib(n) = fib(n-1) +
   fib(n-2)`, base cases `n < 2 → n`. No memoisation, no closed form, no
   loop conversion by hand.
2. **Same integer type**: signed 64-bit in every language (`int64_t`,
   Go `int64`, Rust `i64`, Pirbaba's 64-bit signed integer — exact type
   name TBD against the real grammar, §3.3). Overflow behaviour must be
   specified per language (§6.3); timed inputs never overflow.
3. **Input from `argv`** (parsed at runtime), result printed. This defeats
   constant folding and dead-code elimination of the whole computation.
   A run whose output is wrong or missing is void, however fast.
4. **Optimised builds only**, flags recorded verbatim:
   - C: `gcc -O2` (charter baseline); `-O3` as a sensitivity row, never
     silently substituted.
   - Go: `go build` default optimisation; `GOAMD64`/target recorded.
   - Rust: `cargo build --release` or `rustc -O`, recorded; overflow
     checks state recorded (release default off) — see §6.3.
   - Pirbaba: its release/optimised mode, exact command TBD once the
     compiler exists; if no optimised mode exists yet, the report says
     so and the comparison is labelled "unoptimised vs optimised".
5. **No hand-tuning per language**: no `__attribute__((hot))`, no forced
   inlining directives, no `//go:noinline` games, no unsafe blocks, in
   the primary rows. Such variants may appear only as labelled ablations
   (§5.5).
6. **Same machine, same session** for any set of numbers compared with
   each other (§7).

## 3. Programs

### 3.1 C (reference)

```c
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

static int64_t fib(int64_t n) {
    if (n < 2) return n;
    return fib(n - 1) + fib(n - 2);
}

int main(int argc, char **argv) {
    if (argc != 2) return 2;
    int64_t n = strtoll(argv[1], NULL, 10);
    printf("%lld\n", (long long)fib(n));
    return 0;
}
```

### 3.2 Go

```go
package main

import (
	"fmt"
	"os"
	"strconv"
)

func fib(n int64) int64 {
	if n < 2 {
		return n
	}
	return fib(n-1) + fib(n-2)
}

func main() {
	n, err := strconv.ParseInt(os.Args[1], 10, 64)
	if err != nil {
		os.Exit(2)
	}
	fmt.Println(fib(n))
}
```

### 3.3 Pirbaba (proposed surface — NOT yet verified)

The repo at time of writing contains no grammar or compiler, so the
Pirbaba source below is a **semantic placeholder**, not a claim about
existing syntax. Before any run, it must be rewritten in the real grammar
and the rewrite checked line-by-line against §2. Per the trilingual
charter, the same program must also exist in Bangla-script and Banglish
forms, compile to equivalent code, and produce identical output; all
three forms are timed for compile time (§8) and at least one for runtime,
with the others spot-checked for identical results.

```
fn fib(n: i64) -> i64 {
    if n < 2 { return n; }
    return fib(n - 1) + fib(n - 2);
}

fn main(args) {
    n = parse_i64(args[1]);   // error handling per language spec, exit 2 on bad input
    print(fib(n));
}
```

Open questions this placeholder forces, to be answered by the language
spec before benchmarking: integer type names in all three scripts;
whether recursion needs any declaration; argument-parsing builtin and its
failure mode; print builtin. If any answer requires unsafe code or a
library call with no C/Go counterpart, that is a finding, recorded as
such — not papered over.

### 3.4 Controls (same harness, clearly labelled)

- **Iterative fib** (loop, O(n)): sanity floor showing how much of the
  naive cost is call count, not arithmetic. Not part of the headline ratio.
- **Leaf-call loop**: a non-recursive function returning its argument,
  called in a counted loop — isolates raw call/return cost from recursion
  bookkeeping (§5.2). Optimisers may inline it; if disassembly shows
  inlining, the control is reported as "inlined away" rather than faked
  with noinline in the primary row.
- **Tail-recursive countdown** `count(n) = n == 0 ? 0 : count(n - 1)`:
  tests whether tail calls are optimised and what deep recursion does
  (§6.2). Separate result, never merged into the fib ratio.
- **Mutual recursion** (`even`/`odd`): correctness only, small n.

### 3.5 Rust (reference)

Same shape as C with `i64`; included so the "safe as Rust" criterion (§10)
has a same-algorithm artefact to compare safety properties and speed
against. No `unsafe`.

## 4. Workload parameters

Correctness inputs (exact expected outputs, mathematical facts):
`fib(0)=0`, `fib(1)=1`, `fib(2)=1`, `fib(10)=55`, `fib(20)=6765`,
`fib(30)=832040`, `fib(35)=9227465`.

Timed inputs: default `n = 35`; sweep `n ∈ {25, 30, 32, 35}` for the
regression in §5.3; optional stress `n = 40` only if a single run's
duration is acceptable on the test machine (decided from the `n = 35`
timing of that session, not assumed here).

Analytic call count (derived, not measured): the number of calls
including the root is `C(n) = 2·F(n+1) − 1`. Hence `C(35) = 29,860,703`
calls and maximum stack depth is only `n` frames — this workload is
**breadth-dominated**: it stresses call/return throughput, register
saving, and branch prediction, not deep-stack behaviour, cache capacity,
or memory bandwidth. Any conclusion must be scoped to that.

`n` must stay ≤ 92 for `i64` correctness (`F(92)` is the largest Fibonacci
number fitting in signed 64-bit); timed `n` values are far below this, so
overflow never occurs in timed runs.

## 5. Call-overhead analysis

### 5.1 Cost model

Model one run as `T(n) ≈ C(n) · c + T_fixed`, where `c` is the average
per-call cost (call, frame setup/teardown, argument/result moves,
compares, the add, return) and `T_fixed` covers process start, parsing,
and printing. The analysis estimates `c` per language and compares
ratios; it does not claim `c` is a hardware constant.

### 5.2 What to inspect in generated code

For each language, archive the disassembly of `fib` (C/Rust/Pirbaba:
`objdump -d`; Go: `go tool objdump`) and record, as observed facts:

- frame size in bytes and what occupies it (saved registers, spills,
  alignment padding, return address);
- which registers are caller- vs callee-saved in practice, and whether
  `n` survives the first recursive call in a register or on the stack;
- whether either recursive call was transformed (sibling/tail call is
  impossible for the first call; check the second), cloned, or partially
  inlined;
- presence of stack-overflow checks, bounds checks, overflow checks, or
  GC/stack-growth checks in the hot path (Go's stack-growth check in the
  prologue is the known example to look for; Pirbaba's equivalents, if
  any, must be named, not assumed absent);
- branch layout for `n < 2` (which side falls through).

Differences in `c` must be explained from this list before being
attributed to "the language".

### 5.3 Estimating per-call cost

Primary method: least-squares fit of median `T(n)` against `C(n)` over
the §4 sweep; slope = `c`, intercept ≈ `T_fixed`. Report fit residuals;
if the fit is poor (e.g. frequency scaling during long runs), say so and
fall back to reporting `T(35)/C(35)` as an upper-bound average including
fixed costs. Secondary cross-check: leaf-call control (§3.4) if not
inlined. Subtracting the iterative control from naive fib is **not** a
valid per-call estimate (different instruction mix) and must not be
presented as one.

### 5.4 Tail calls

`fib`'s second recursive call is not in tail position (an add follows),
so fib numbers say nothing about tail-call optimisation. The countdown
control (§3.4) answers that separately: run it at a depth that would
overflow a naive stack (depth chosen from the machine's stack limit at
run time) and record whether it completes, and if the language spec
guarantees TCO or merely happens to do it.

### 5.5 Ablations (optional, labelled, never headline)

Only if a flag exists and is documented: Pirbaba with overflow checks
off; C at `-O3` / `-march=native`; Go with `GOGC=off` (expected
irrelevant here — if it changes anything, that itself is a finding).
Each ablation states what it isolates. Unsafe code is never an ablation
for passing §10.

## 6. Correctness and safety tests

1. **Outputs**: every §4 correctness input, every language, exact match.
   Bad input (missing/non-numeric argument) exits non-zero, no crash.
2. **Deep recursion**: countdown at increasing depths until failure;
   record failure mode. Pirbaba criterion: a defined, diagnosable error
   (or guaranteed TCO) — never silent memory corruption or a bare
   segfault with no diagnostic. Compare honestly with C (typically
   segfault) and Go (growable stacks, then a fatal error) as observed,
   not as assumed.
3. **Overflow**: `fib(93)` and negative `n` behaviour documented per
   language (wrap, trap, or diagnostic). Pirbaba must match its own spec;
   if the spec is silent, that gap is filed before any speed claim.
4. **Trilingual parity**: the three Pirbaba forms (§3.3) produce identical
   output on all correctness inputs; any keyword/type/builtin needed by
   this program but missing in one script is a charter violation, filed
   as such.
5. **No unsafe**: Pirbaba and Rust sources contain no unsafe construct;
   grep-able in the report.

## 7. Measurement protocol

- **Timing**: in-process monotonic clock around the `fib` call is
  preferred; if Pirbaba lacks one, whole-process wall time is used for
  **all** languages in that comparison (never mixed). State which.
- **Repetitions**: ≥ 3 warmup runs (discarded), ≥ 15 timed runs per
  (language, n); report median and IQR (or MAD), plus min. Means alone
  are not accepted (outlier-sensitive).
- **Interleaving**: run languages in rotating/randomised order within a
  session so thermal or background drift does not systematically favour
  one. Record the order scheme.
- **Environment record** (verbatim in every report): CPU model, core
  count, RAM, OS/kernel, compiler versions (`gcc --version`, `go
  version`, `rustc --version`, Pirbaba version/commit), flags, CPU
  governor/turbo state if known, whether the machine was otherwise idle,
  stack-size limit (`ulimit -s`), relevant env vars.
- **Pinning**: if `taskset` or equivalent is used, use it for all
  languages and record it; if not, say so.
- **Build/run separation**: compile time (§8) never inside runtime
  numbers; binaries built once per session, checksummed or path-recorded.
- **Void runs**: wrong output, crash, or a machine disturbance noted
  during the session voids that run; voided runs are counted and listed,
  not silently dropped.

## 8. Compile-time measurement

For the same sources: clean-build wall time, ≥ 10 repetitions, median +
IQR, caches in a stated state (cold vs warm — pick one, label it; Go's
build cache makes this distinction decisive). Pirbaba measured in all
three script forms. Report binary size alongside (context, not a gate).

## 9. Report template (fill per session; `TBD` until then)

```
Date / machine / OS / compilers / flags: TBD
Timing method (in-process | whole-process): TBD
n=35 median (IQR), ms — C -O2: TBD   Go: TBD   Rust -O: TBD   Pirbaba: TBD
Ratio vs C -O2 (median):              Go: TBD   Rust: TBD   Pirbaba: TBD
Per-call c from §5.3 fit (+residuals): C: TBD  Go: TBD  Rust: TBD  Pirbaba: TBD
Frame size / hot-path checks (§5.2):  TBD per language, disassembly archived at: TBD
Compile time median (IQR), cache state: C: TBD  Go: TBD  Rust: TBD  Pirbaba (×3 scripts): TBD
Correctness (§6.1, §6.4): TBD   Deep recursion (§6.2): TBD   Overflow (§6.3): TBD
Voided runs: TBD   Deviations from §2: TBD (or "none")
```

No number may be copied from a previous session, another machine, or the
internet into this table.

## 10. Acceptance criteria

Targets below are **proposed gates to be ratified by the user**, not
results. Until ratified and measured, status is `UNVERIFIED`.

| Axis | Criterion | Gate (proposed) |
|---|---|---|
| C (speed) | Pirbaba median `T(35)` ÷ C `gcc -O2` median, same session | ≤ 1.10 pass; 1.10–1.25 investigate with §5.2 evidence; > 1.25 fail |
| C (speed) | Per-call `c` ratio vs C (§5.3) | Reported with fit quality; no separate gate until first real data exists |
| Rust (safety) | No unsafe; defined deep-recursion and overflow behaviour (§6.2–6.3); correct outputs | All must hold; any silent corruption or undocumented overflow = fail regardless of speed |
| Rust (speed) | Ratio vs Rust `-O` | Reported for context; gate TBD after first measurement |
| Go (compile) | Pirbaba clean-build median ÷ Go clean-build median, same cache state | ≤ 1.00 target ("compile fast as Go"); > 1.00 reported honestly with cause |
| Go (runtime) | Ratio vs Go | Reported for context |
| Charter | Trilingual forms equivalent (§6.4); no claim without numbers | Mandatory; missing script form = fail |

A single fib result never upgrades to a general "fast as C" claim; that
requires the wider benchmark suite's geomean per the charter. This slice
contributes one row.

## 11. Threats to validity

- Optimiser transforming the recursion (memoisation-like transforms,
  closed-form substitution) — checked via §5.2 disassembly and by the
  runtime-`argv` input; if detected in any language, that row is
  labelled transformed, not compared as naive recursion.
- Frequency scaling / thermals over long `n=40` runs — mitigated by
  interleaving and medians; residual risk stated.
- Go stack growth and GC, C/Rust/Pirbaba fixed stack: depth here is ≤ 40,
  so stack policy should be irrelevant to fib timing; if numbers suggest
  otherwise, investigate rather than assert.
- Print/parse overhead inside whole-process timing — bounded by the
  §5.3 intercept; if intercept dominates at small `n`, those points are
  dropped from the fit and the drop is reported.
- Placeholder Pirbaba syntax (§3.3) drifting from the real grammar —
  equivalence re-checked against §2 at first real run.

## 12. Deliverables when implemented

Proposed layout (not created by this spec): `bench/fib/` containing the
C, Go, Rust, and three Pirbaba sources; a runner script implementing
§7–§8; archived disassembly per §5.2; and dated report files using the
§9 template. Implementation is a separate, user-approved step.

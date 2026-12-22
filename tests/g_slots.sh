#!/bin/sh
# g-slot registry check (docs/G_SLOTS.md). Shell only, no Python.
#
# The stage1 compiler keeps all state in one heap block `g`, addressed
# by literal word indices: load64(g, N) / store64(g, N, v). Two bugs
# came from unregistered allocations overlapping live slots:
#   SY1: iv_snapshot varcount array at g200+depth (depth cap 96)
#        overwrote g243..g258 assembler tables at depth >= 48.
#   C8:  idir arg records at g420+i / g423+i (i < 3) put arg3's reg
#        record on g425, the field-parse base-register scratch.
# Both are now in the 600+ region (g600..g695, g700..g705).
#
# What this check catches mechanically:
#   1. The set of literal slots load64/store64(g, N) in compiler/*.prr
#      differs from the registered snapshot below (new slot allocated
#      or old slot dropped without updating docs/G_SLOTS.md + here).
#   2. An indexed allocation load64/store64(g, BASE + var) whose BASE
#      is not registered, or a registered BASE that disappeared.
#   3. A registered indexed/operand extent containing a literal slot
#      that is not listed as part of that allocation (the SY1/C8
#      overlap shape), or two registered extents overlapping.
#   4. A wide indexed extent (> 16 words) starting below g600: wide
#      arrays belong in the 600+ region, never over the dense
#      scalar field below it.
#   5. Assembler operand records: a_operand/a_enc bases other than
#      the registered g200/g220, or an ob+N field offset above 11
#      (records are 12 words: g200..g211, g220..g231, g260..g271).
#   6. A g-slot form appearing in compiler/seed/*.s (the seed uses
#      named globals; duplicate labels are a linker error there).
#
# What it cannot catch (review still owns these):
#   - Two purposes sharing one literal slot with overlapping
#     lifetimes. Scalar scratch sharing is deliberate and pervasive;
#     only liveness reasoning (cf. CL18 g481, C8 g425) proves safety.
#   - An index expression not of the form BASE + var, or a base
#     passed through a variable other than the operand-record `ob`.
#   - Whether a declared extent end is actually enforced in code
#     (e.g. iv_snapshot's `d >= 96` die); the table trusts it.
#   - Collisions inside the arenas that pointer slots point to.
#
# Usage: sh tests/g_slots.sh [--self-test]
#   --self-test replays the SY1 and C8 shapes on a scratch copy and
#   requires this script to reject both.
set -eu
cd "$(dirname "$0")/.."
ROOT=${G_SLOTS_ROOT:-.}

# Registered literal slots, as contiguous ranges (449 slots).
LITERAL_RANGES="0-112 115-118 120-145 150-203 209-210 220-222 242-258 260-261 272-280 296-297 300-419 424-480 482-511 513-519 600 700 703"
# Registered indexed extents: base:end:literal-slots-inside-that-belong-to-it
INDEXED="69:73:69,70,71,72,73
155:157:155,156,157
177:185:177,178,179,180,181,182,183,184,185
252:254:252,253,254
255:258:255,256,257,258
416:418:416,417,418
600:695:600
700:702:700
703:705:703"
# Assembler operand records (ob parameter, 12 words each).
OPERAND="200:211:200,201,202,203,209,210
220:231:220,221,222
260:271:260,261"

fail=0
err() { echo "FAIL g-slots: $1"; fail=1; }

expand_ranges() {
  for r in $1; do
    case "$r" in
      *-*) i=${r%-*}; end=${r#*-}
           while [ "$i" -le "$end" ]; do echo "$i"; i=$((i + 1)); done ;;
      *) echo "$r" ;;
    esac
  done
}

TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT

# 1. literal slot snapshot
grep -rhoE '(load64|store64)\(g, [0-9]+' "$ROOT"/compiler/*.prr \
  | sed -E 's/.*g, //' | sort -n -u > "$TMP/literal.txt"
expand_ranges "$LITERAL_RANGES" | sort -n -u > "$TMP/registered.txt"
if ! cmp -s "$TMP/literal.txt" "$TMP/registered.txt"; then
  err "literal g-slot set differs from registry (docs/G_SLOTS.md):"
  diff "$TMP/registered.txt" "$TMP/literal.txt" | sed 's/^/  /' || true
  echo "  (< registered only, > in code only; update registry + snapshot together)"
fi

# 2. indexed bases
grep -rhoE '(load64|store64)\(g, [0-9]+ \+' "$ROOT"/compiler/*.prr \
  | sed -E 's/.*g, ([0-9]+) \+/\1/' | sort -n -u > "$TMP/bases.txt"
printf '%s\n' "$INDEXED" | cut -d: -f1 | sort -n -u > "$TMP/bases_reg.txt"
if ! cmp -s "$TMP/bases.txt" "$TMP/bases_reg.txt"; then
  err "indexed g-slot bases differ from registry:"
  diff "$TMP/bases_reg.txt" "$TMP/bases.txt" | sed 's/^/  /' || true
fi

# 3+4. extent overlap / literal-inside / wide-below-600
printf '%s\n%s\n' "$INDEXED" "$OPERAND" > "$TMP/extents.txt"
while IFS=: read -r base end allowed; do
  width=$((end - base + 1))
  if [ "$width" -gt 16 ] && [ "$base" -lt 600 ]; then
    err "wide indexed extent g$base..g$end ($width words) below g600 (SY1 shape)"
  fi
  # every literal slot inside the extent must be listed as belonging
  awk -v b="$base" -v e="$end" '$1 >= b && $1 <= e' "$TMP/literal.txt" \
    > "$TMP/inside.txt"
  printf '%s' "$allowed" | tr ',' '\n' | sort -n -u > "$TMP/allowed.txt"
  extra=$(comm -23 "$TMP/inside.txt" "$TMP/allowed.txt" | tr '\n' ' ')
  if [ -n "$extra" ]; then
    err "extent g$base..g$end overlaps literal slot(s) not part of it: $extra(C8 shape)"
  fi
done < "$TMP/extents.txt"
# pairwise extent overlap
sort -n -t: -k1,1 "$TMP/extents.txt" > "$TMP/extents_sorted.txt"
prev_end=-1; prev=""
while IFS=: read -r base end allowed; do
  if [ "$base" -le "$prev_end" ]; then
    err "registered extents overlap: $prev and g$base..g$end"
  fi
  prev_end=$end; prev="g$base..g$end"
done < "$TMP/extents_sorted.txt"

# 5. operand record bases + field offsets
grep -rhoE 'a_operand\(g, [0-9]+\)' "$ROOT"/compiler/assembler.prr \
  | sed -E 's/.*g, ([0-9]+)\)/\1/' | sort -n -u > "$TMP/ob.txt"
# a_enc(g, rexw, op1, op2, regfield, ob): ob is the last literal
# before the closing ');' on the line (regfield may be load64(g, N)).
grep -hE 'a_enc\(g,' "$ROOT"/compiler/assembler.prr \
  | sed -E 's/.*a_enc\(.*, ([0-9]+)\);.*/\1/' \
  | sort -n -u >> "$TMP/ob.txt"
sort -n -u "$TMP/ob.txt" > "$TMP/ob_sorted.txt"
printf '200\n220\n' > "$TMP/ob_reg.txt"
if ! cmp -s "$TMP/ob_sorted.txt" "$TMP/ob_reg.txt"; then
  err "a_operand/a_enc record bases differ from registered 200/220:"
  diff "$TMP/ob_reg.txt" "$TMP/ob_sorted.txt" | sed 's/^/  /' || true
fi
max_ob=$(grep -rhoE '\(g, ob \+ [0-9]+' "$ROOT"/compiler/assembler.prr \
  | sed -E 's/.*ob \+ //' | sort -n | tail -n 1)
if [ "${max_ob:-0}" -gt 11 ]; then
  err "operand record field ob+$max_ob exceeds 12-word record (g200/g220/g260)"
fi

# 6. seed has no g-slot form (named globals instead)
if grep -rqE '(load64|store64)\(g,' "$ROOT"/compiler/seed/*.s; then
  err "g-slot form found in compiler/seed/*.s (seed uses named globals)"
fi

if [ "$fail" != 0 ]; then
  echo "g-slots: FAILED (see docs/G_SLOTS.md for allocation rules)"
  exit 1
fi
echo "ok g-slots: $(wc -l < "$TMP/literal.txt" | tr -d ' ') literal slots, $(wc -l < "$TMP/bases.txt" | tr -d ' ') indexed extents, 3 operand records, no unregistered overlap"

if [ "${1:-}" = "--self-test" ]; then
  # Replay SY1 (600+d -> 200+d) and C8 (703+i -> 423+i) on a scratch
  # copy; this script must reject both. G_SLOTS_ROOT points it there.
  for shape in sy1 c8; do
    rm -rf "$TMP/$shape"; mkdir -p "$TMP/$shape/compiler/seed"
    cp compiler/*.prr "$TMP/$shape/compiler/"
    cp compiler/seed/*.s "$TMP/$shape/compiler/seed/"
    if [ "$shape" = sy1 ]; then
      sed -i 's/(g, 600 +/(g, 200 +/g' "$TMP/$shape/compiler/optimize.prr"
    else
      sed -i 's/(g, 703 + i/(g, 423 + i/g' "$TMP/$shape/compiler/codegen.prr"
    fi
    if G_SLOTS_ROOT="$TMP/$shape" sh tests/g_slots.sh >"$TMP/$shape.log" 2>&1; then
      echo "FAIL g-slots self-test: $shape shape was NOT rejected"
      exit 1
    fi
    echo "ok g-slots self-test: $shape shape rejected"
  done
fi

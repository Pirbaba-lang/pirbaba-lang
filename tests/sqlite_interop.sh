#!/bin/sh
# SQLite interop proof against real sqlite3, both directions.
# Usage: sh tests/sqlite_interop.sh [pirbabac]
# Skips (exit 0) when sqlite3 is not available.
set -eu
cd "$(dirname "$0")/.."
if ! command -v sqlite3 >/dev/null 2>&1; then
  echo "skip sqlite interop: sqlite3 not found"
  exit 0
fi
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
COMP=${1:-}
if [ -z "$COMP" ]; then
  sh scripts/build-seed.sh "$TMP/pirbabac"
  COMP="$TMP/pirbabac"
fi
"$COMP" tests/sqlite_interop.prr "$TMP/interop.s"
as "$TMP/interop.s" -o "$TMP/interop.o"
ld "$TMP/interop.o" -o "$TMP/interop"

fail() { echo "FAIL sqlite interop: $1"; exit 1; }
run42() {
  # interop program exits 42 on pass (suite convention)
  set +e
  "$TMP/interop" "$1" "$2"
  rc=$?
  set -e
  if [ "$rc" != 42 ]; then fail "$1 exit=$rc"; fi
}
expect() {
  # expect <label> <actual> <wanted>
  if [ "$2" != "$3" ]; then fail "$1: got [$2] want [$3]"; fi
  echo "ok sqlite interop $1"
}

# ---- direction 1: Pirbaba writes, sqlite3 reads ----
A="$TMP/a.db"
run42 write "$A"
expect integrity-a "$(sqlite3 "$A" 'PRAGMA integrity_check;')" "ok"
expect users-a "$(sqlite3 "$A" "SELECT id||'|'||name||'|'||score||'|'||typeof(data)||'|'||coalesce(note,'NULL') FROM users WHERE id<=3 ORDER BY id;")" "1|alice|9.5|blob|hello
2|bob|-0.25|null|NULL
3|carol|1.0|blob|x"
expect blob-a "$(sqlite3 "$A" "SELECT hex(data) FROM users WHERE id=1;")" "DEADBEEF"
expect extremes-a "$(sqlite3 "$A" "SELECT a||'|'||b||'|'||typeof(c) FROM extremes;")" "9223372036854775807|-9223372036854775808|real"
expect many-a "$(sqlite3 "$A" "SELECT count(*)||'|'||max(id) FROM many;")" "500|500"
expect big-a "$(sqlite3 "$A" "SELECT length(note) FROM users WHERE name='big';")" "20000"
expect seq-a "$(sqlite3 "$A" "SELECT seq FROM sqlite_sequence WHERE name='users';")" "4"

# ---- direction 2: sqlite3 writes, Pirbaba reads + updates ----
B="$TMP/b.db"
sqlite3 "$B" <<'SQL'
PRAGMA page_size=512;
CREATE TABLE users(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, score REAL, data BLOB, note TEXT);
INSERT INTO users(name, score, data, note) VALUES('alice', 9.5, X'deadbeef', 'hello'), ('bob', -0.25, X'00ff', NULL);
INSERT INTO users(name, note) VALUES('big', replace(hex(zeroblob(20000)), '00', 'y'));
CREATE TABLE extremes(a INTEGER, b INTEGER, c REAL);
INSERT INTO extremes VALUES(9223372036854775807, -9223372036854775808, 1.5e300);
CREATE TABLE many(id INTEGER PRIMARY KEY, v INTEGER);
WITH RECURSIVE c(x) AS (SELECT 1 UNION ALL SELECT x+1 FROM c WHERE x<500)
  INSERT INTO many SELECT x, x FROM c;
SQL
run42 read "$B"
echo "ok sqlite interop read-b"
run42 update "$B"
expect integrity-b "$(sqlite3 "$B" 'PRAGMA integrity_check;')" "ok"
expect updated-b "$(sqlite3 "$B" "SELECT score FROM users WHERE name='alice';")" "10.5"
expect inserted-b "$(sqlite3 "$B" "SELECT id||'|'||score FROM users WHERE name='dave';")" "4|3.5"
expect deleted-b "$(sqlite3 "$B" "SELECT count(*) FROM many;")" "250"

# ---- unsupported schema: SELECT ok, writes refused ----
C="$TMP/c.db"
sqlite3 "$C" "CREATE TABLE t(id INTEGER PRIMARY KEY, v INTEGER); CREATE INDEX idx_v ON t(v); INSERT INTO t(v) VALUES(10),(20),(30);"
run42 readindex "$C"
echo "ok sqlite interop readindex"
expect index-kept "$(sqlite3 "$C" "SELECT count(*) FROM sqlite_schema WHERE type='index';")" "1"

# ---- WAL mode and corrupt files are refused, not crashed ----
W="$TMP/w.db"
sqlite3 "$W" "PRAGMA journal_mode=WAL; CREATE TABLE t(a INTEGER); INSERT INTO t VALUES(1);" >/dev/null
run42 expectfail "$W"
echo "ok sqlite interop wal-refused"
printf 'this is not a sqlite database file at all........' > "$TMP/garbage.db"
run42 expectfail "$TMP/garbage.db"
echo "ok sqlite interop garbage-refused"
echo "sqlite interop: all ok"

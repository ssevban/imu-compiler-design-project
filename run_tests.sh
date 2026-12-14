#!/bin/bash
set -u
cd "$(dirname "$0")"

OPT=${OPT:-/opt/homebrew/opt/llvm/bin/opt}
TMP=$(mktemp -d)
trap 'rm -r "$TMP"' EXIT

make -s fplc >/dev/null || { echo "build failed"; exit 1; }

pass=0
fail=0
ok()  { pass=$((pass + 1)); echo "PASS $1"; }
bad() { fail=$((fail + 1)); echo "FAIL $1${2:+: $2}"; }

for dir in tests/errors tests/recovery; do
  for src in "$dir"/*.src; do
    [ -e "$src" ] || continue
    exp=${src%.src}.expected
    ./fplc "$src" --emit-ast > /dev/null 2> "$TMP/err"
    code=$?
    if [ $code -ne 1 ]; then bad "$src" "exit $code, expected 1"
    elif ! diff -u "$exp" "$TMP/err" > "$TMP/diff"; then bad "$src" "diagnostics differ"; cat "$TMP/diff"
    else ok "$src"; fi
  done
done

# truncating any valid program at any byte must not crash or hang the compiler
for src in tests/valid/*.src examples/*.src; do
  [ -e "$src" ] || continue
  size=$(wc -c < "$src")
  crashed=-1
  for ((n = 0; n < size; n++)); do
    if [ $n -eq 0 ]; then : > "$TMP/cut.src"; else head -c "$n" "$src" > "$TMP/cut.src"; fi
    perl -e 'alarm 2; exec @ARGV' ./fplc "$TMP/cut.src" --emit-ast > /dev/null 2>&1
    code=$?
    if [ $code -gt 1 ]; then crashed=$n; break; fi
  done
  if [ $crashed -ge 0 ]; then bad "truncate $src" "exit code $code at byte $crashed"
  else ok "truncate $src"; fi
done

echo
echo "$pass passed, $fail failed"
[ $fail -eq 0 ]

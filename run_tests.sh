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

compile() {
  ./fplc "$1" --emit-ll -o "$TMP/prog.ll" 2> "$TMP/cerr" || { echo "compile error: $(head -1 "$TMP/cerr")"; return 1; }
  "$OPT" -passes=verify -disable-output "$TMP/prog.ll" 2> "$TMP/verr" || { echo "opt -verify: $(head -1 "$TMP/verr")"; return 1; }
}

# -O2 runs the same IR through LLVM's optimizer, which exploits undefined behaviour if the IR has any
for src in tests/valid/*.imu; do
  exp=${src%.imu}.expected
  msg=$(compile "$src") || { bad "$src" "$msg"; continue; }
  failed=""
  for o in O0 O2; do
    clang -w -$o "$TMP/prog.ll" runtime.c -o "$TMP/prog.$o" || { failed="clang -$o failed"; break; }
    perl -e 'alarm 5; exec @ARGV' "$TMP/prog.$o" > "$TMP/out.$o" 2> "$TMP/err.$o"
    code=$?
    if [ $code -ne 0 ]; then failed="-$o exit $code: $(head -1 "$TMP/err.$o")"; break; fi
    if ! cmp -s "$exp" "$TMP/out.$o"; then failed="-$o output differs"; diff "$exp" "$TMP/out.$o" | head -5; break; fi
  done
  if [ -z "$failed" ]; then
    ./fplc "$src" --interp > "$TMP/out.interp" 2>&1
    cmp -s "$exp" "$TMP/out.interp" || failed="reference interpreter output differs"
  fi
  if [ -n "$failed" ]; then bad "$src" "$failed"; else ok "$src"; fi
done

# runtime errors: nonzero exit, stderr equals .expected, stdout printed before the error equals .stdout
for src in tests/runtime/*.imu; do
  msg=$(compile "$src") || { bad "$src" "$msg"; continue; }
  clang -w "$TMP/prog.ll" runtime.c -o "$TMP/prog" || { bad "$src" "clang failed"; continue; }
  perl -e 'alarm 5; exec @ARGV' "$TMP/prog" > "$TMP/out" 2> "$TMP/err"
  code=$?
  if [ $code -eq 0 ]; then bad "$src" "exit 0, expected an error"
  elif ! cmp -s "${src%.imu}.expected" "$TMP/err"; then bad "$src" "stderr differs: $(head -1 "$TMP/err")"
  elif ! cmp -s "${src%.imu}.stdout" "$TMP/out"; then bad "$src" "stdout differs"
  else
    ./fplc "$src" --interp > "$TMP/iout" 2> "$TMP/ierr"
    if [ $? -eq 0 ] || ! cmp -s "${src%.imu}.expected" "$TMP/ierr" || ! cmp -s "${src%.imu}.stdout" "$TMP/iout"; then
      bad "$src" "reference interpreter disagrees"
    else ok "$src"; fi
  fi
done

for src in examples/*.imu; do
  ll=${src%.imu}.ll
  if ./fplc "$src" --emit-ll -o "$ll" 2> "$TMP/cerr" && "$OPT" -passes=verify -disable-output "$ll" 2> "$TMP/verr"; then
    ok "$ll regenerated and verified"
  else
    bad "$ll" "$(head -1 "$TMP/cerr" "$TMP/verr" | grep -v '^==' | head -1)"
  fi
done

for dir in tests/errors tests/recovery; do
  for src in "$dir"/*.imu; do
    [ -e "$src" ] || continue
    exp=${src%.imu}.expected
    ./fplc "$src" --check > /dev/null 2> "$TMP/err"
    code=$?
    if [ $code -ne 1 ]; then bad "$src" "exit $code, expected 1"
    elif ! diff -u "$exp" "$TMP/err" > "$TMP/diff"; then bad "$src" "diagnostics differ"; cat "$TMP/diff"
    else ok "$src"; fi
  done
done

for src in tests/json/*.imu; do
  [ -e "$src" ] || continue
  exp=${src%.imu}.expected
  ./fplc "$src" --check --diagnostics=json > /dev/null 2> "$TMP/err"
  code=$?
  if [ $code -ne 1 ]; then bad "$src" "exit $code, expected 1"
  elif ! diff -u "$exp" "$TMP/err" > "$TMP/diff"; then bad "$src" "json diagnostics differ"; cat "$TMP/diff"
  elif ! python3 -I -c 'import json,sys; json.load(open(sys.argv[1]))' "$TMP/err"; then bad "$src" "invalid JSON"
  else ok "$src"; fi
done

# truncating any valid program at any byte must not crash or hang the compiler
for src in tests/valid/*.imu examples/*.imu; do
  [ -e "$src" ] || continue
  size=$(wc -c < "$src")
  crashed=-1
  for ((n = 0; n < size; n++)); do
    if [ $n -eq 0 ]; then : > "$TMP/cut.imu"; else head -c "$n" "$src" > "$TMP/cut.imu"; fi
    perl -e 'alarm 2; exec @ARGV' ./fplc "$TMP/cut.imu" --check > /dev/null 2>&1
    code=$?
    if [ $code -gt 1 ]; then crashed=$n; break; fi
  done
  if [ $crashed -ge 0 ]; then bad "truncate $src" "exit code $code at byte $crashed"
  else ok "truncate $src"; fi
done

echo
echo "$pass passed, $fail failed"
[ $fail -eq 0 ]

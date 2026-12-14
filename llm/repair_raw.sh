#!/bin/bash
# usage: llm/repair_raw.sh <source round> <tasks dir> <out round>
# Feeds each unmodified first reply of <source round> to the compiler and runs one repair
# round on it, with no fence stripping anywhere.
set -u
SRC=$(pwd)/llm/results/${1:?source round}
TASKS=${2:?tasks dir}
OUT=$(pwd)/llm/results/${3:?out round}
MODEL=${MODEL:-haiku}
mkdir -p "$OUT"

SYSTEM="You write programs in the language defined by the specification you are given. Reply with only the source code."
WORK=$(mktemp -d)

ask() {
  (cd "$WORK" && claude -p --model "$MODEL" --tools "" --no-session-persistence \
    --strict-mcp-config --setting-sources "" --system-prompt "$SYSTEM")
}

# prints OK, COMPILE or WRONG
evaluate() {
  local src=$1 base=$2 exp=$3
  if ! ./fplc "$src" --emit-ll -o "$base.ll" 2> "$base.err"; then
    echo COMPILE; return
  fi
  clang -w "$base.ll" runtime.c -o "$base.bin" 2>> "$base.err"
  perl -e 'alarm 5; exec @ARGV' "$base.bin" > "$base.out" 2>> "$base.err"
  if cmp -s "$base.out" "$exp"; then echo OK; else echo WRONG; fi
}

printf 'task\tfirst\terrors\trepair\n' > "$OUT/results.tsv"
for t in "$TASKS"/*.txt; do
  name=$(basename "$t" .txt)
  exp=$TASKS/$name.expected
  b=$OUT/$name
  cp "$SRC/$name.raw" "$b.imu"
  r1=$(evaluate "$b.imu" "$b" "$exp")
  n=$(grep -c ': error: ' "$b.err")
  r2=-
  if [ "$r1" = COMPILE ]; then
    { cat "$SRC/$name.prompt"; echo
      echo "Your previous program:"; echo "<program>"; cat "$b.imu"; echo "</program>"; echo
      echo "The compiler reported:"; echo "<errors>"; cat "$b.err"; echo "</errors>"; echo
      echo "Fix the program. Reply with only the corrected source code."; } > "$b.repair.prompt"
    ask < "$b.repair.prompt" > "$b.repair.imu"
    r2=$(evaluate "$b.repair.imu" "$b.repair" "$exp")
  fi
  printf '%s\t%s\t%s\t%s\n' "$name" "$r1" "$n" "$r2" | tee -a "$OUT/results.tsv"
done
rmdir "$WORK"

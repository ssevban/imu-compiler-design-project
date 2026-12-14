#!/bin/bash
# usage: llm/run.sh <round>   (run from the project root, after ./run_tests.sh built ./fplc)
set -u
ROUND=${1:?round name}
ROOT=$(pwd)
OUT=$ROOT/llm/results/$ROUND
MODEL=${MODEL:-haiku}
TASKS=${TASKS:-llm/tasks}
SPEC=${SPEC:-SPEC.md}
mkdir -p "$OUT"
cp "$SPEC" "$OUT/SPEC.used.md"

SYSTEM="You write programs in the language defined by the specification you are given. Reply with only the source code."
# empty cwd and no tools, so the model sees nothing but the prompt
WORK=$(mktemp -d)

ask() {
  (cd "$WORK" && claude -p --model "$MODEL" --tools "" --no-session-persistence \
    --strict-mcp-config --setting-sources "" --system-prompt "$SYSTEM")
}

extract() {
  if grep -q '^```' "$1"; then
    awk '/^```/{n++; next} n==1' "$1"
  else
    cat "$1"
  fi
}

# prints OK, COMPILE or WRONG; leaves compiler stderr in $2.err and program stdout in $2.out
evaluate() {
  local src=$1 base=$2 exp=$3
  if ! ./fplc "$src" --emit-ll -o "$base.ll" 2> "$base.err"; then
    echo COMPILE; return
  fi
  clang -w "$base.ll" runtime.c -o "$base.bin" 2>> "$base.err"
  perl -e 'alarm 5; exec @ARGV' "$base.bin" > "$base.out" 2>> "$base.err"
  if cmp -s "$base.out" "$exp"; then echo OK; else echo WRONG; fi
}

printf 'task\traw_compiles\tfirst\tfirst_error\trepair\n' > "$OUT/results.tsv"
for t in "$TASKS"/*.txt; do
  name=$(basename "$t" .txt)
  exp=$TASKS/$name.expected
  b=$OUT/$name
  { echo "Here is the specification of a programming language:"; echo
    echo "<spec>"; cat "$SPEC"; echo "</spec>"; echo
    echo "Task: $(cat "$t")"; echo
    echo "Reply with only the program source code."; } > "$b.prompt"
  ask < "$b.prompt" > "$b.raw"
  if ./fplc "$b.raw" --check 2>/dev/null; then raw=yes; else raw=no; fi
  extract "$b.raw" > "$b.src"
  r1=$(evaluate "$b.src" "$b" "$exp")
  e1=$(head -1 "$b.err" | sed 's/^[^:]*:/:/')
  r2=-
  if [ "$r1" = COMPILE ]; then
    { cat "$b.prompt"; echo
      echo "Your previous program:"; echo "<program>"; cat "$b.src"; echo "</program>"; echo
      echo "The compiler reported:"; echo "<errors>"; cat "$b.err"; echo "</errors>"; echo
      echo "Fix the program. Reply with only the corrected source code."; } > "$b.repair.prompt"
    ask < "$b.repair.prompt" > "$b.repair.raw"
    extract "$b.repair.raw" > "$b.repair.src"
    r2=$(evaluate "$b.repair.src" "$b.repair" "$exp")
  fi
  printf '%s\t%s\t%s\t%s\t%s\n' "$name" "$raw" "$r1" "$e1" "$r2" | tee -a "$OUT/results.tsv"
done
rmdir "$WORK"

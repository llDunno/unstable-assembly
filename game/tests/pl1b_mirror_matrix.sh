#!/bin/bash
# The measurements of item 83 (mirrors at render rate): every scene before (--mirror=old, the 60 Hz tick) and after (new), at several frame rates, and on a bad line.
# About 15 minutes. Usage: tests/pl1b_mirror_matrix.sh <port> [outfile]   (APPDATA must point at an own folder)
cd "$(dirname "$0")/../.." || exit 2
P=${1:-34224}; OUT=${2:-scratch/mirror/results.jsonl}
mkdir -p "$(dirname "$OUT")"; : > "$OUT"
run() { # scene fps lag loss
  for m in old new; do
    r=$(game/tests/pl1b_mirror.sh $P $1 $m $2 $3 $4 6 | grep -a "RESULT" | sed 's/.*RESULT //')
    [ -n "$r" ] && echo "$r" >> "$OUT" || echo "{\"scene\":\"$1\",\"mirror\":\"$m\",\"fps_cap\":$2,\"failed\":true}" >> "$OUT"
  done
}
for f in 144 60 30 0; do run fly $f 0 0; done
run fly 144 100 2
run fly 60 100 2
for f in 144 60; do run lift $f 0 0; run car $f 0 0; done
run rope 144 0 0
run weld 144 0 0
run crowd 144 0 0
run crowd 60 0 0
echo done >> "$OUT.done"

#!/bin/bash
# Runs the single-process n_srv scenarios in parallel: tests/n_srv.sh [scenario...]  (default: all). Logs in n_logs/.
cd "$(dirname "$0")/../.."
mkdir -p n_logs
declare -A MAP=([inv]=void [meadow]=meadow [town]=town [wall]=void [crates]=void [kinds]=void [perf]=town)
declare -A PORT=([inv]=25800 [meadow]=25801 [town]=25802 [wall]=25803 [crates]=25804 [kinds]=25805 [perf]=25806)
list=${@:-inv meadow town wall crates kinds perf}
run() { for s in "$@"; do
  timeout 200 ./gd run -- --server --port=${PORT[$s]} --no-save --seed=7 --map=${MAP[$s]} --test=res://tests/n_srv.gd --scn=$s > n_logs/$s.log 2>&1 &
done; wait; }
if [ $# -gt 0 ]; then run $list; else run inv meadow town kinds; run wall crates; run perf; fi
fail=0
for s in $list; do
  grep -E "SCRIPT ERROR|ERROR:" n_logs/$s.log | grep -v "max channels\|BUG: Unreferenced\|leaked at exit\|Pages in use" > /dev/null && { echo "!! errors in $s"; grep -E "SCRIPT ERROR|ERROR:" -A2 n_logs/$s.log | grep -v "BUG: Unref\|leaked at exit\|Pages in use" | head -12; fail=1; }
  grep -E "^\[n\]" n_logs/$s.log | grep -E "FAIL|RESULT|perf|crates" 
  grep -q "$s RESULT PASS" n_logs/$s.log || fail=1
done
[ $fail = 0 ] && echo "== n_srv PASSED" || echo "== n_srv FAILED"
exit $fail

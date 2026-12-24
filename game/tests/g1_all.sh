#!/bin/bash
# Runs the single-process suites of agent/G1 (depth wave 2 world and combat), on ports 32900-32907:
#   tests/g1_all.sh [first port]
# Pass = exit 0 and no error line in the log (harmless: max channels, leaked at exit, Unreferenced static string, Pages in use).
# The networked one (tests/g1_net.sh) is run by hand.
cd "$(dirname "$0")/../.." || exit 2
B=${1:-32900}; L=scratch/g1all; rm -rf "$L"; mkdir -p "$L"
SUITES="g1_world g1_climb g1_platform g1_soft g1_lights g1_text g1_keys g1_smoke"
i=-1; running=0
for name in $SUITES; do
  i=$((i+1)); port=$((B+i))
  ( timeout 100 ./gd run -- --host --map=void --port=$port --no-ui --no-save --test=res://tests/$name.gd > $L/$name.log 2>&1; echo $? > $L/$name.rc ) &
  running=$((running+1)); if [ $running -ge 3 ]; then wait -n; running=$((running-1)); fi
done
wait
fail=0
for name in $SUITES; do
  rc=$(cat $L/$name.rc 2>/dev/null)
  err=$(grep -E "SCRIPT ERROR|^ERROR:" $L/$name.log | grep -v "max channels\|leaked at exit\|Unreferenced static\|Pages in use exist at exit\|still in use at exit" | wc -l)
  if [ "$rc" = 0 ] && [ "$err" = 0 ]; then echo "ok   $name"; else echo "FAIL $name (exit $rc, $err error lines)"; fail=1; fi
done
exit $fail

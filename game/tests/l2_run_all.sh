#!/bin/bash
# L2: every headless check, one after the other (about 90 seconds). Run from the work folder: bash game/tests/l2_run_all.sh
cd "$(dirname "$0")/../.." || exit 2
fail=0
echo "== unit"
out=$(timeout 90 ./gd run -- --server --map=void --port=31101 --no-save --max_props_per_player=14 --test=res://tests/l2_unit.gd 2>&1)
echo "$out" | grep -aE "FAIL|RESULT"
echo "$out" | grep -qa "RESULT PASS" || fail=1
echo "$out" | grep -a "SCRIPT ERROR" && fail=1
echo "== network (dedicated server, late join)"
bash game/tests/l2_net.sh 31110 | tail -3; [ "${PIPESTATUS[0]}" = 0 ] || fail=1
echo "== listen host"
bash game/tests/l2_listen.sh 31140 | tail -3; [ "${PIPESTATUS[0]}" = 0 ] || fail=1
[ "$fail" = 0 ] && echo "L2 ALL PASS" || echo "L2 FAILED"
exit $fail

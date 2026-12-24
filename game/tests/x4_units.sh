#!/bin/bash
# The adversarial unit tests of the final review. Any SCRIPT ERROR is a failure.   bash game/tests/x4_units.sh
cd "$(dirname "$0")/../.." || exit 2
RC=0
for t in x4_cap x4_unblock x4_hostile_view; do
  out=$(./gd run -- --no-ui --no-save --test=res://tests/$t.gd 2>&1)
  echo "$out" | grep -E "^\[test\] (FAIL|PASS)"
  echo "$out" | grep -q "PASS $t" || RC=1
  if echo "$out" | grep -q "SCRIPT ERROR"; then echo "SCRIPT ERROR in $t"; echo "$out" | grep "SCRIPT ERROR" | head -3; RC=1; fi
done
echo "x4_units exit $RC"
exit $RC

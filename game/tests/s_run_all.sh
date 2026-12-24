#!/bin/bash
# Runs every Slipstream test: tests/s_run_all.sh. The quick headless ones run in parallel, the networked ones one after the other.
cd "$(dirname "$0")/../.." || exit 2
mkdir -p s_logs
fail=0
for t in s_load s_sim s_valid s_lab; do
  ( timeout 100 ./gd run -- --no-ui --no-save --test=res://tests/$t.gd > s_logs/unit_$t.log 2>&1 ) &
done
for m in surf_light surf_spiral surf_over; do
  ( timeout 100 ./gd run -- --no-ui --no-save --test=res://tests/s_maps.gd --map=$m > s_logs/unit_s_maps_$m.log 2>&1 ) &
done
wait
for t in s_load s_sim s_valid s_lab s_maps_surf_light s_maps_surf_spiral s_maps_surf_over; do
  if grep -q "\[test\] PASS" s_logs/unit_$t.log && ! grep -q "SCRIPT ERROR" s_logs/unit_$t.log; then echo "ok   $t"; else echo "FAIL $t"; fail=1; fi
done
for s in full anticheat forge practice lab; do
  if bash game/tests/s_run.sh $s > s_logs/net_$s.log 2>&1; then echo "ok   net $s"; else echo "FAIL net $s"; fail=1; fi
done
exit $fail

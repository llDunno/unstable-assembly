#!/bin/bash
# Regression: every map x mode combination, 3 at a time, through the T_spawns probe (res://tests/t_spawns.gd).
# Fails when the probe prints a "BAD" line (spawn, spot or pickup inside geometry, board in the view, roof spots ...).
# usage: game/tests/x_spawns.sh [first_port] [combos...]
cd "$(dirname "$0")/../.."
P0=${1:-28310}; shift
combos=${*:-"meadow:sandbox meadow:koth meadow:hideseek flatgrass:sandbox town:prophunt town:brawl town:koth town:gungame town:hideseek town:traitor arena:fortwars arena:brawl arena:koth arena:gungame stackpads:skystack yard:sandbox"}
L=${XLOG:-scratch/X}; mkdir -p $L
i=0
run() { m=${1%%:*}; o=${1##*:}; timeout 150 ./gd run -- --host --no-ui --map=$m --mode=$o --no-save --port=$(($P0 + $2)) --test=res://tests/t_spawns.gd > $L/$m-$o.log 2>&1; }
for c in $combos; do run $c $i & i=$((i+1)); if (( i % 3 == 0 )); then wait; fi; done
wait
fail=0
for c in $combos; do
  f=$L/${c%%:*}-${c##*:}.log
  if ! grep -q "SUMMARY" $f; then echo "NO SUMMARY $c"; fail=1; continue; fi
  n=$(grep -c "\[T\] BAD" $f); if (( n > 0 )); then echo "FAIL $c: $n bad"; grep "\[T\] BAD" $f | cut -c1-200 | head -8; fail=1; else echo "ok $c"; fi
done
exit $fail

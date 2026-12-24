#!/bin/bash
# Runs the suites of the survival and deception variants one after the other (ports 33690-33719). From the work folder: bash game/tests/v4_all.sh [single|net|listen|all]
cd "$(dirname "$0")/../.."
MODE=${1:-all}
mkdir -p scratch
FAILS=0
bad() { echo "FAIL $1"; FAILS=$((FAILS+1)); }
one() {   # name, expected pass line, then the arguments of ./gd run
	local name=$1 pass=$2; shift 2
	timeout 115 ./gd run "$@" > scratch/v4all_$name.log 2>&1
	local rc=$?
	if [ $rc = 0 ] && grep -aq "$pass" scratch/v4all_$name.log && ! grep -aE "SCRIPT ERROR|^ERROR:" scratch/v4all_$name.log | grep -avq "max channels\|leaked at exit\|still in use at exit\|Unreferenced static string\|PagedAllocator\|Pages in use\|BUG"; then echo "PASS $name"; else bad $name; fi
}
if [ $MODE = single ] || [ $MODE = all ]; then
	one unit "v4_unit\] PASS" -- --no-ui --no-save --test=res://tests/v4_unit.gd
	one route_flat "v4_route\] PASS" -- --server --port=33701 --no-save --map=flatgrass --mode=sandbox --test=res://tests/v4_route.gd
	one route_town "v4_route\] PASS" -- --server --port=33701 --no-save --map=town --mode=sandbox --test=res://tests/v4_route.gd
	one ground "v4_ground\] PASS" -- --server --port=33690 --no-save --rule-scale=0.12 --map=wasteland --mode=lastzone --lastzone_variant=1 --test=res://tests/v4_ground.gd
	one ground_lag "v4_ground_lag\] PASS" -- --server --port=33691 --no-save --map=wasteland --mode=sandbox --test=res://tests/v4_ground_lag.gd
	one grid "v4_grid\] PASS" -- --server --port=33693 --no-save --rule-scale=0.12 --map=bunker --mode=laststand --laststand_variant=1 --test=res://tests/v4_grid.gd
	one base "v4_base\] PASS variant=true" -- --server --port=33696 --no-save --rule-scale=0.12 --map=bunker --mode=traitor --turncoat_variant=1 --test=res://tests/v4_base.gd
	one base_plain "v4_base\] PASS variant=false" -- --server --port=33697 --no-save --rule-scale=0.12 --map=bunker --mode=traitor --test=res://tests/v4_base.gd
	one truck "v4_truck\] PASS" -- --server --port=33702 --no-save --rule-scale=0.1 --map=flatgrass --mode=barricade --barricade-waves=5 --barricade_variant=1 --test=res://tests/v4_truck.gd
fi
if [ $MODE = listen ] || [ $MODE = all ]; then   # the same suites on a listen host (the host is a player and the server in one process)
	one ground_listen "v4_ground\] PASS" -- --host --no-ui --port=33706 --no-save --rule-scale=0.12 --map=wasteland --mode=lastzone --lastzone_variant=1 --test=res://tests/v4_ground.gd
	one grid_listen "v4_grid\] PASS" -- --host --no-ui --port=33707 --no-save --rule-scale=0.12 --map=bunker --mode=laststand --laststand_variant=1 --test=res://tests/v4_grid.gd
	one base_listen "v4_base\] PASS variant=true" -- --host --no-ui --port=33708 --no-save --rule-scale=0.12 --map=bunker --mode=traitor --turncoat_variant=1 --test=res://tests/v4_base.gd
	one truck_listen "v4_truck\] PASS" -- --host --no-ui --port=33709 --no-save --rule-scale=0.1 --map=flatgrass --mode=barricade --barricade-waves=5 --barricade_variant=1 --test=res://tests/v4_truck.gd
fi
if [ $MODE = net ] || [ $MODE = all ]; then
	for t in ground:33692 grid:33694 base:33698 truck:33714; do
		n=${t%%:*}; p=${t##*:}
		if bash game/tests/v4_${n}_net.sh $p > scratch/v4all_${n}_net.log 2>&1; then echo "PASS ${n}_net"; else bad ${n}_net; fi
	done
fi
[ $FAILS = 0 ] && echo "== v4_all PASSED" || { echo "== v4_all: $FAILS failed"; exit 1; }

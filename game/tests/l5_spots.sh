#!/bin/bash
# tests/l5_spots.sh: spawn and spot check of every new map in every mode it is built for (dedicated server, a few seconds each).
cd "$(dirname "$0")/../.." || exit 2
P=${1:-31410}; FAIL=0
for pair in harbour:fortwars harbour:brawl harbour:koth harbour:gungame topout:skystack neonrow:prophunt neonrow:traitor neonrow:hideseek neonrow:gungame neonrow:brawl \
		frostline:hideseek frostline:barricade frostline:koth frostline:traitor frostline:brawl switchyard:koth switchyard:gungame switchyard:brawl switchyard:barricade switchyard:traitor; do
	M=${pair%%:*}; O=${pair##*:}; P=$((P+1))
	R=$(timeout 60 ./gd run -- --server --map=$M --mode=$O --port=$P --no-save --test=res://tests/int_spots.gd 2>&1)
	echo "$R" | grep -E "^\[int\] (PASS|FAIL)|blocked|SCRIPT ERROR" | sed "s/^/$M:$O /"
	echo "$R" | grep -q "SCRIPT ERROR" && FAIL=1
	echo "$R" | grep -q "\[int\] PASS" || FAIL=1
done
exit $FAIL

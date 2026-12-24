#!/bin/bash
# tests/l5_soak.sh [bots] [seconds] [port]: tests/int_soak.sh for every new map in every mode it is built for, three runs at a time.
cd "$(dirname "$0")/../.." || exit 2
N=${1:-3}; D=${2:-20}; P=${3:-31450}; i=0
for pair in harbour:fortwars harbour:brawl harbour:koth harbour:gungame topout:skystack neonrow:prophunt neonrow:traitor neonrow:hideseek neonrow:gungame neonrow:brawl \
		frostline:hideseek frostline:barricade frostline:koth frostline:traitor frostline:brawl switchyard:koth switchyard:gungame switchyard:brawl switchyard:barricade switchyard:traitor \
		lesson_physics:sandbox lesson_wiring:sandbox lesson_chip:sandbox yard:sandbox; do
	M=${pair%%:*}; O=${pair##*:}; i=$((i+1))
	game/tests/int_soak.sh $M $O $N $D $((P+i)) > .soak/l5-$M-$O.out 2>&1 &
	[ $((i % 3)) -eq 0 ] && wait
done
wait
FAIL=0
for f in .soak/l5-*.out; do
	n=$(basename $f .out); n=${n#l5-}
	grep -q "FAIL" $f && FAIL=1
	grep -q "SCRIPT ERROR" $f && FAIL=1
	echo "$n: $(grep -c 'PASS' $f) pass, $(grep -c 'FAIL' $f) fail, $(grep -c 'SCRIPT ERROR' $f) script errors; $(grep -h 'tick p50' $f | head -1 | sed 's/.*\] //' | cut -c1-80)"
done
exit $FAIL

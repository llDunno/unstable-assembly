#!/bin/bash
# Tabletop Replay Hologram: a listen host (unit checks), a dedicated server with a player and a late joiner, and a server with recording off.
# Usage: tests/v6_holo.sh   (ports 33770-33773)
cd "$(dirname "$0")/../.."
mkdir -p scratch; rm -f scratch/v6_holo_*.log scratch/v6_holo_*.txt
T=res://tests/v6_holo.gd
timeout 60 ./gd run -- --host --map=void --port=33773 --no-ui --no-save --test=$T --role=unit > scratch/v6_holo_unit.log 2>&1 &
U=$!
timeout 110 ./gd run -- --server --name=HoloS --map=void --port=33770 --no-save --test=$T --tag=main --role=server > scratch/v6_holo_s.log 2>&1 &
S=$!
timeout 60 ./gd run -- --server --name=HoloD --map=void --port=33771 --no-save --allow-recording=false --test=$T --tag=denied --role=denied > scratch/v6_holo_d.log 2>&1 &
D=$!
for i in $(seq 1 60); do grep -q listening scratch/v6_holo_s.log 2>/dev/null && grep -q listening scratch/v6_holo_d.log 2>/dev/null && break; sleep 0.5; done
timeout 80 ./gd run -- --no-ui --no-save --connect=127.0.0.1:33770 --name=Alice --test=$T --tag=main --role=client > scratch/v6_holo_client.log 2>&1 &
C=$!
timeout 40 ./gd run -- --no-ui --no-save --connect=127.0.0.1:33771 --name=Dora --test=$T --tag=denied --role=denied_client > scratch/v6_holo_dclient.log 2>&1 &
X=$!
sleep 24
timeout 60 ./gd run -- --no-ui --no-save --connect=127.0.0.1:33770 --name=Late --test=$T --role=late > scratch/v6_holo_late.log 2>&1
L=$?
wait $C; CR=$?
wait $U; UR=$?
wait $X; XR=$?
echo 99 > scratch/v6_holo_step_main.txt; sleep 2
kill $S $D 2>/dev/null; wait $S $D 2>/dev/null
grep -h "v6_holo" scratch/v6_holo_unit.log scratch/v6_holo_client.log scratch/v6_holo_late.log scratch/v6_holo_dclient.log scratch/v6_holo_s.log
ERR=$(grep -hE "SCRIPT ERROR|^ERROR:|^WARNING:" scratch/v6_holo_*.log | grep -v "max channels\|leaked at exit\|still in use at exit\|Unreferenced static string\|PagedAllocator\|ObjectDB instances" | wc -l)
echo "unit $UR, client $CR, late $L, denied client $XR, error lines: $ERR"
[ "$UR" = 0 ] && [ "$CR" = 0 ] && [ "$L" = 0 ] && [ "$XR" = 0 ] && [ "$ERR" = 0 ] && echo "== v6_holo PASSED" || { echo "== v6_holo FAILED"; exit 1; }

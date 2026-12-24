#!/bin/bash
# The Flood HUD of a remote client (dedicated server, client with the interface, no window: headless). Usage: tests/pl2h_net.sh [port]
cd "$(dirname "$0")/../.."
P=${1:-34510}
mkdir -p scratch/pl2h_net_appdata
export APPDATA="$PWD/scratch/pl2h_net_appdata"
timeout 80 ./gd run -- --server --map=tidewater --mode=flood --port=$P --no-save --test=res://tests/pl2h_net.gd --role=server > scratch/pl2h_net_s.log 2>&1 &
S=$!
for i in $(seq 1 60); do grep -q listening scratch/pl2h_net_s.log 2>/dev/null && break; sleep 0.5; done
timeout 70 ./gd run -- --no-save --no-first-run --connect=127.0.0.1:$P --name=HClient --test=res://tests/pl2h_net.gd --role=client > scratch/pl2h_net_c.log 2>&1
CR=$?
wait $S; SR=$?
grep -h "pl2h_net" scratch/pl2h_net_s.log scratch/pl2h_net_c.log
ERR=$(grep -hE "SCRIPT ERROR|^ERROR:" scratch/pl2h_net_*.log | grep -v "max channels\|leaked at exit\|still in use at exit\|Unreferenced static string" | wc -l)
echo "client $CR, server $SR, error lines: $ERR"
[ "$CR" = 0 ] && [ "$SR" = 0 ] && [ "$ERR" = 0 ] && echo "== pl2h_net PASSED" || { echo "== pl2h_net FAILED"; exit 1; }

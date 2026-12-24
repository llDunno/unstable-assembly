#!/bin/bash
# Wave 8, party: the night/day vote of Heist Night on a real network. A dedicated server on vault_row (the night, the default), two clients vote for the day,
# the server switches, a late joiner comes in on the day map. Ports: pass one (default 34531). Run from anywhere; set APPDATA to a scratch folder first.
#   APPDATA=<scratch folder> bash game/tests/pl2p_net.sh [port]
cd "$(dirname "$0")/../.."
P=${1:-34531}; L=scratch/pl2p_net; mkdir -p $L
timeout 110 ./gd run -- --server --port=$P --no-save --beacon=false --mode=heist --map=vault_row --test=res://tests/pl2p_net_server.gd --limit=100 > $L/server.log 2>&1 &
S=$!
for i in $(seq 1 60); do grep -q listening $L/server.log 2>/dev/null && break; sleep 0.5; done
for n in P1 P2; do
  timeout 100 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=$n --test=res://tests/pl2p_net_client.gd --limit=90 > $L/$n.log 2>&1 &
done
for i in $(seq 1 120); do grep -q "switched to vault_row_day" $L/server.log 2>/dev/null && break; sleep 0.5; done
timeout 80 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=P3 --test=res://tests/pl2p_net_client.gd --late=1 --limit=60 > $L/P3.log 2>&1
LC=$?
wait $S; SR=$?
sleep 1
grep -ah "\[pl2p-s\]" $L/server.log | cut -c1-220
grep -ah "\[pl2p-c\]" $L/P1.log $L/P2.log $L/P3.log | cut -c1-220
ERR=$(grep -ahE "SCRIPT ERROR|^ERROR:" $L/*.log | grep -avE "BUG: Unreferenced|leaked at exit|Pages in use|still in use|max channels|PagedAllocator|Unreferenced static" | wc -l)
echo "late $LC, server $SR, error lines $ERR"
[ "$LC" = 0 ] && [ "$SR" = 0 ] && [ "$ERR" = 0 ] && grep -aq "OK day built" $L/P1.log && grep -aq "OK day built" $L/P2.log && echo "== pl2p_net PASSED" || { echo "== pl2p_net FAILED"; exit 1; }

#!/bin/bash
# Matter layer over the network: a dedicated server, a client and a late client. Usage: tests/t_net.sh [port]
cd "$(dirname "$0")/../.."
P=${1:-27230}
mkdir -p scratch
timeout 90 ./gd run -- --server --map=void --port=$P --no-save --test=res://tests/t_net.gd --role=server > scratch/t_net_s.log 2>&1 &
S=$!
for i in $(seq 1 60); do grep -q listening scratch/t_net_s.log 2>/dev/null && break; sleep 0.5; done
timeout 70 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=TClient --test=res://tests/t_net.gd --role=client > scratch/t_net_c.log 2>&1 &
C=$!
sleep 14
timeout 60 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=TLate --test=res://tests/t_net.gd --role=late > scratch/t_net_l.log 2>&1
L=$?
wait $C; CR=$?
wait $S; SR=$?
echo "client $CR, late $L, server $SR"
grep -h "t_net" scratch/t_net_s.log scratch/t_net_c.log scratch/t_net_l.log
ERR=$(grep -hE "SCRIPT ERROR|^ERROR:" scratch/t_net_*.log | grep -v "max channels\|leaked at exit" | wc -l)
echo "error lines: $ERR"
[ "$CR" = 0 ] && [ "$L" = 0 ] && [ "$SR" = 0 ] && [ "$ERR" = 0 ] && echo "== t_net PASSED" || { echo "== t_net FAILED"; exit 1; }

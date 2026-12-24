#!/bin/bash
# t_gad.sh <port> <tag>
cd "$(dirname "$0")/../.." || exit 2
P=$1; L=.soak/$2; rm -rf $L; mkdir -p $L
A="--no-save --test=res://tests/t_gad.gd --bclog $3"
timeout 80 ./gd run -- --server --port=$P --map=meadow --mode=sandbox $A > $L/server.log 2>&1 &
for i in $(seq 40); do grep -q listening $L/server.log && break; sleep 0.3; done
for i in 1 2; do timeout 75 ./gd run -- --no-ui --connect=127.0.0.1:$P --name=Soak$i $A > $L/bot$i.log 2>&1 & done; wait
grep -h "\[gad\]\|\[soak\]" $L/*.log

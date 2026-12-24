#!/bin/bash
# tests/int_soak.sh <map> <mode> <bots> <seconds> <port>
cd "$(dirname "$0")/../.." || exit 2
M=${1:-meadow}; O=${2:-sandbox}; N=${3:-6}; D=${4:-45}; P=${5:-25030}; L=.soak/$M-$O${6:+-chaos}-$P; rm -rf "$L"; mkdir -p "$L"
mkdir -p scratch
A="--no-save --test=res://tests/int_soak.gd --dur=$D ${6:-}"
timeout $((D*2+80)) ./gd run -- --server --port=$P --map=$M --mode=$O $A > $L/server.log 2>&1 &
for i in $(seq 40); do grep -q listening $L/server.log && break; sleep 0.3; done
for i in $(seq $N); do timeout $((D*2+75)) ./gd run -- --no-ui --connect=127.0.0.1:$P --name=Soak$i $A > $L/bot$i.log 2>&1 & done; wait
echo "== $M/$O"; grep -h '\[soak\]' $L/*.log | sort | uniq -c
grep -h '\[prof\]' $L/server.log
grep -hE 'SCRIPT ERROR|ERROR:|kick' -A2 $L/*.log | grep -v '^--' | sort | uniq -c | sort -rn | head -14

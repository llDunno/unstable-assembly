#!/bin/bash
# like f_net.sh, but the client builds the chip's program with blocks only (ports 35022)
cd "$(dirname "$0")/../.."
timeout 80 ./gd run -- --server --map=void --port=35022 --no-save --expect=2 --test=res://tests/f_net_server.gd > scratch/netb_s.log 2>&1 &
S=$!
sleep 6
timeout 60 ./gd run -- --no-ui --connect=127.0.0.1:35022 --name=Builder --no-save --test=res://tests/f_net_client_blocks.gd > scratch/netb_c.log 2>&1 &
C=$!
sleep 14
timeout 40 ./gd run -- --no-ui --connect=127.0.0.1:35022 --name=Late --late --no-save --test=res://tests/f_net_client_blocks.gd > scratch/netb_l.log 2>&1 &
L=$!
wait $C; echo "client exit $?"
wait $L; echo "late exit $?"
wait $S; echo "server exit $?"
for f in scratch/netb_s scratch/netb_c scratch/netb_l; do echo "== $f"; grep -E "net_|FAIL|SCRIPT ERROR|^ERROR|   at:" $f.log | grep -v "BUG: Unref" | head -20; done

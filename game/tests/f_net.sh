#!/bin/bash
# runs the server + client network test (and a late joiner), prints results
cd "$(dirname "$0")/../.."
timeout 80 ./gd run -- --server --map=void --port=25611 --no-save --expect=2 --test=res://tests/f_net_server.gd > net_s.log 2>&1 &
S=$!
sleep 6
timeout 60 ./gd run -- --no-ui --connect=127.0.0.1:25611 --name=Builder --no-save --test=res://tests/f_net_client.gd > net_c.log 2>&1 &
C=$!
sleep 14
timeout 40 ./gd run -- --no-ui --connect=127.0.0.1:25611 --name=Late --late --no-save --test=res://tests/f_net_client.gd > net_l.log 2>&1 &
L=$!
wait $C; echo "client exit $?"
wait $L; echo "late exit $?"
wait $S; echo "server exit $?"
for f in net_s net_c net_l; do echo "== $f"; grep -E "net_|FAIL|SCRIPT ERROR|^ERROR|   at:" $f.log | grep -v "BUG: Unref" | head -20; done

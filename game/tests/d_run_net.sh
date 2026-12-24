#!/bin/bash
# Chat / admin / kick / ban test: one dedicated server and two clients. Run from the work folder: bash game/tests/d_run_net.sh
cd "$(dirname "$0")/../.."
PORT=25420
rm -f srv.log ca.log cb.log
./gd run -- --server --port=$PORT --no-save --admin_password=secret --beacon=false > srv.log 2>&1 &
SRV=$!
sleep 7
./gd run -- --no-ui --no-save --name=Bee --connect=127.0.0.1:$PORT --role=b --test=res://tests/d_chat_client.gd > cb.log 2>&1 &
B=$!
timeout 80 ./gd run -- --no-ui --no-save --name=Admin --connect=127.0.0.1:$PORT --role=a --test=res://tests/d_chat_client.gd > ca.log 2>&1
RA=$?
wait $B; RB=$?
kill $SRV 2>/dev/null; wait $SRV 2>/dev/null
grep -aE "PASS|FAIL" ca.log cb.log
if grep -aE "SCRIPT ERROR|^ERROR" srv.log ca.log cb.log | grep -aqvE "BUG: Unreferenced|leaked at exit|Pages in use"; then echo "log errors:"; grep -aE "SCRIPT ERROR|^ERROR" srv.log ca.log cb.log | grep -avE "BUG: Unreferenced|leaked at exit|Pages in use" | head; RA=1; fi
exit $(( RA + RB ))

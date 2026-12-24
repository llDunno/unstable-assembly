#!/bin/bash
# Q 0.1: key-pair identity. Unit test plus a dedicated server with two clients (one key dialling four ways, one other key).
# Run from the work folder: bash game/tests/q_identity.sh
cd "$(dirname "$0")/../.."
mkdir -p scratch
P=26000
timeout 60 ./gd run -- --no-ui --no-save --test=res://tests/q_identity_unit.gd > scratch/q_id_unit.log 2>&1 &
U=$!
timeout 90 ./gd run -- --server --port=$P --no-save --beacon=false --admin_password=secret --test=res://tests/q_id_server.gd > scratch/q_id_srv.log 2>&1 &
S=$!
for i in $(seq 1 60); do grep -q "listening" scratch/q_id_srv.log 2>/dev/null && break; sleep 0.5; done
timeout 80 ./gd run -- --no-ui --no-save --name=Other --role=other --connect=127.0.0.1:$P --test=res://tests/q_id_client.gd > scratch/q_id_other.log 2>&1
sleep 1
timeout 80 ./gd run -- --no-ui --no-save --name=Seq --role=seq --connect=127.0.0.1:$P --test=res://tests/q_id_client.gd > scratch/q_id_seq.log 2>&1
RC=$?
sleep 1
./gd run -- --no-ui --no-save --name=Done --connect=127.0.0.1:$P --test=res://tests/core_smoke.gd > scratch/q_id_done.log 2>&1
wait $S; RS=$?; wait $U; RU=$?
grep -ah "FAIL\|PASS" scratch/q_id_unit.log scratch/q_id_srv.log scratch/q_id_seq.log scratch/q_id_other.log
if grep -aE "SCRIPT ERROR|^ERROR:" scratch/q_id_*.log | grep -avE "BUG: Unreferenced|leaked at exit|Pages in use" | head -5 | grep -q .; then echo "log errors"; RC=1; fi
exit $(( RC + RS + RU ))

#!/bin/bash
# X3 fuzz: files, codes and JSON (unit), hostile client messages (unit), then a dedicated server fed thousands of hostile
# messages in-process while a real client sends type garbage and another checks the server still works.
# Run from the work folder: bash game/tests/x3_fuzz.sh [seed]
cd "$(dirname "$0")/../.."
mkdir -p scratch
SEED=${1:-$RANDOM}
timeout 60 ./gd run -- --no-ui --no-save --seed=$SEED --test=res://tests/x3_fuzz.gd > scratch/x3_fuzz_unit.log 2>&1 &
U=$!
timeout 90 ./gd run -- --server --port=27811 --no-save --beacon=false --expect=2 --seed=$SEED --test=res://tests/x3_fuzz_server.gd > scratch/x3_fuzz_srv.log 2>&1 &
S=$!
for i in $(seq 1 60); do grep -q "hostile messages in" scratch/x3_fuzz_srv.log 2>/dev/null && break; sleep 0.5; done
RC=0
timeout 60 ./gd run -- --no-ui --no-save --identity=junk --name=Junk --role=junk --seed=$SEED --connect=127.0.0.1:27811 --test=res://tests/x3_fuzz_client.gd > scratch/x3_fuzz_junk.log 2>&1 || RC=1
timeout 60 ./gd run -- --no-ui --no-save --identity=wit --name=Witness --role=witness --connect=127.0.0.1:27811 --test=res://tests/x3_fuzz_client.gd > scratch/x3_fuzz_wit.log 2>&1 || RC=1
wait $S || RC=1; wait $U || RC=1
grep -ah "FAIL\|PASS" scratch/x3_fuzz_*.log
if grep -aE "SCRIPT ERROR|^ERROR:" scratch/x3_fuzz_*.log | grep -avE "BUG: Unreferenced|leaked at exit|Pages in use" | head -5 | grep -q .; then echo "log errors"; grep -aE "SCRIPT ERROR|^ERROR:" scratch/x3_fuzz_*.log | head; RC=1; fi
echo "seed $SEED"
exit $RC

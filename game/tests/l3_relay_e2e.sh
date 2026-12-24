#!/bin/bash
# Real game over the relay on 127.0.0.1: relay program, dedicated server, one client that connects straight (hole punching on loopback)
# and one that is forced through the relay, joining late while the first is playing.
# Run from the work folder: bash game/tests/l3_relay_e2e.sh
cd "$(dirname "$0")/../.."
RP=31250; GP=31270; HP=31271
rm -f l3_*.log
./gd run -- --relay --no-save --relay-port=$RP --relay-bind=127.0.0.1 --relay-slots=16 --relay-stats-seconds=5 > l3_relay.log 2>&1 &
REL=$!
sleep 3
./gd run -- --server --port=$GP --no-save --beacon=false --relay-address=127.0.0.1:$RP > l3_srv.log 2>&1 &
SRV=$!
CODE=""
for i in $(seq 1 40); do
  CODE=$(grep -aoE "join code [2-9BCDFGHJKMNPQRSTVWXYZ]{3}-[2-9BCDFGHJKMNPQRSTVWXYZ]{3}" l3_srv.log | head -1 | cut -d' ' -f3)
  [ -n "$CODE" ] && break
  sleep 1
done
echo "server relay code: ${CODE:-none}"
FAIL=0
if [ -z "$CODE" ]; then FAIL=1; else
  ./gd run -- --no-ui --no-save --name=Direct --connect-code=$CODE@127.0.0.1:$RP --stay=22 --test=res://tests/l3_join_client.gd > l3_a.log 2>&1 &
  A=$!
  sleep 8
  timeout 80 ./gd run -- --no-ui --no-save --name=Relayed --relay-force --connect-code=$CODE@127.0.0.1:$RP --stay=12 --test=res://tests/l3_join_client.gd > l3_b.log 2>&1
  RB=$?
  wait $A; RA=$?
  sleep 3
  grep -aE "PASS|FAIL|\[relay\]" l3_a.log l3_b.log
  [ $RA -ne 0 ] && FAIL=1
  [ $RB -ne 0 ] && FAIL=1
  grep -aq "connected (direct)" l3_a.log || { echo "client A did not connect directly"; FAIL=1; }
  grep -aq "connected (relay)" l3_b.log || { echo "client B did not go through the relay"; FAIL=1; }
  grep -aq "unbound" l3_srv.log && { echo "a relayed identity was unbound"; FAIL=1; }
  grep -a "joined" l3_srv.log | head -3
fi
grep -a "\[relay\] sessions" l3_relay.log | tail -2
kill $SRV 2>/dev/null; wait $SRV 2>/dev/null
kill $REL 2>/dev/null; wait $REL 2>/dev/null
if grep -aE "SCRIPT ERROR|^ERROR" l3_*.log | grep -avE "BUG: Unreferenced|leaked at exit|still in use|max channels|Pages in use" | grep -aq .; then echo "log errors:"; grep -aE "SCRIPT ERROR|^ERROR" l3_*.log | grep -avE "BUG: Unreferenced|leaked at exit|still in use|max channels|Pages in use" | head; FAIL=1; fi
[ $FAIL -eq 0 ] && echo "L3 E2E PASS" || echo "L3 E2E FAIL"
exit $FAIL

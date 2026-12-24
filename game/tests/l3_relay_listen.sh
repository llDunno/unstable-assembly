#!/bin/bash
# A listen host (the player who clicked "Host a game") with its own relay code and a friend who joins with it.
# Run from the work folder: bash game/tests/l3_relay_listen.sh
cd "$(dirname "$0")/../.."
RP=31260; HP=31271; FAIL=0
rm -f l3b_*.log
./gd run -- --relay --no-save --relay-port=$RP --relay-bind=127.0.0.1 --relay-slots=8 > l3b_relay.log 2>&1 &
REL=$!
sleep 3
# listen host (the player who clicked Host a game) with its own code, and a friend who comes through the relay
./gd run -- --no-ui --no-save --name=Hosty --host --port=$HP --relay-address=127.0.0.1:$RP --relay-enabled=true --test=res://tests/l3_listen_host.gd > l3b_host.log 2>&1 &
HST=$!
CODE=""
for i in $(seq 1 60); do
  CODE=$(grep -aoE "CODE [2-9BCDFGHJKMNPQRSTVWXYZ]{3}-[2-9BCDFGHJKMNPQRSTVWXYZ]{3}" l3b_host.log | head -1 | cut -d' ' -f2)
  [ -n "$CODE" ] && break
  sleep 1
done
echo "listen host relay code: ${CODE:-none}"
if [ -z "$CODE" ]; then FAIL=1; else
  timeout 80 ./gd run -- --no-ui --no-save --name=Friend --connect-code=$CODE@127.0.0.1:$RP --stay=6 --test=res://tests/l3_join_client.gd > l3b_c.log 2>&1
  [ $? -ne 0 ] && FAIL=1
  wait $HST; [ $? -ne 0 ] && FAIL=1
  grep -aE "PASS|FAIL|\[relay\]" l3b_c.log l3b_host.log
fi
kill $REL 2>/dev/null; wait $REL 2>/dev/null
if grep -aE "SCRIPT ERROR|^ERROR" l3b_*.log | grep -avE "BUG: Unreferenced|leaked at exit|still in use|max channels|Pages in use" | grep -aq .; then echo "log errors:"; grep -aE "SCRIPT ERROR|^ERROR" l3b_*.log | grep -avE "BUG: Unreferenced|leaked at exit|still in use|max channels|Pages in use" | head; FAIL=1; fi
[ $FAIL -eq 0 ] && echo "L3 LISTEN PASS" || echo "L3 LISTEN FAIL"
exit $FAIL

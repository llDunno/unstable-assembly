#!/bin/bash
# The L0 end-to-end story: relay + listen host + friend by code. Run from the work folder: bash game/tests/l0_story.sh
cd "$(dirname "$0")/../.." || exit 2
RP=31520; HP=31540; G2=31541
LOG=$PWD/.l0_logs; mkdir -p "$LOG"; find "$LOG" -name '*.log' -delete
./gd run -- --relay --no-save --relay-port=$RP --relay-bind=127.0.0.1 --relay-slots=8 > $LOG/relay.log 2>&1 &
REL=$!
sleep 3
T=res://tests/l0_story.gd
./gd run -- --no-ui --no-save --name=Hosty --host --map=flatgrass --port=$HP --relay-address=127.0.0.1:$RP --relay-enabled=true --rule-scale=0.1 --test=$T > $LOG/host.log 2>&1 &
HST=$!
CODE=""
for i in $(seq 1 60); do
  CODE=$(grep -aoE "CODE [2-9BCDFGHJKMNPQRSTVWXYZ]{3}-[2-9BCDFGHJKMNPQRSTVWXYZ]{3}" $LOG/host.log | head -1 | cut -d' ' -f2)
  [ -n "$CODE" ] && break; sleep 1
done
echo "relay code: ${CODE:-none}"
if [ -n "$CODE" ]; then
  timeout 170 ./gd run -- --no-ui --no-save --name=Friend --relay-force --connect-code=$CODE@127.0.0.1:$RP --port2=$G2 --rule-scale=0.1 --test=$T > $LOG/guest.log 2>&1 &
  GST=$!
  wait $HST; RC=$?
  wait $GST
fi
kill $REL 2>/dev/null
grep -ah "^\[b\]" $LOG/host.log $LOG/guest.log | grep -av "ok  "
ERR=$(grep -ahE "SCRIPT ERROR|^ERROR:" $LOG/*.log | grep -avE "max channels|leaked at exit|still in use at exit|Unreferenced static string|Pages in use" | wc -l)
echo "error lines: $ERR; ok checks: $(grep -ah '^\[b\] ok' $LOG/*.log | wc -l)"
FAILS=$(grep -ah "^\[b\] FAIL" $LOG/*.log | wc -l)
[ "${RC:-1}" = 0 ] && [ "$ERR" = 0 ] && [ "$FAILS" = 0 ] && echo "L0 STORY PASS" || echo "L0 STORY FAIL"

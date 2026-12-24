#!/bin/bash
# Deadlands on the streamed Frontier: dedicated server, a bot, a late joiner.  bash game/tests/g3_dead_net.sh [port]
cd "$(dirname "$0")/../.." || exit 2
P=${1:-32976}
mkdir -p scratch
WD="$(cygpath -m "$PWD/scratch/g3_dead_world")"; rm -rf "$WD"
T="--no-save --test=res://tests/g3_dead_net.gd"
timeout 230 ./gd run -- --server --port=$P --map=frontier --mode=deadlands --world-size=1024x128x1024 --world-dir="$WD" --seed=4242 --rule-scale=0.12 $T > scratch/g3_dn.server.log 2>&1 &
for i in $(seq 80); do grep -q listening scratch/g3_dn.server.log && break; sleep 0.5; done
timeout 220 ./gd run -- --no-ui --connect=127.0.0.1:$P --name=BotA $T > scratch/g3_dn.botA.log 2>&1 &
sleep 40
timeout 180 ./gd run -- --no-ui --connect=127.0.0.1:$P --name=BotB $T > scratch/g3_dn.botB.log 2>&1 &
wait
grep -h '\[g3n\]' scratch/g3_dn.server.log
grep -hE 'SCRIPT ERROR|ERROR:' -A2 scratch/g3_dn.*.log | grep -v 'BUG\|leaked\|Pages\|max channels\|^--' | head -12

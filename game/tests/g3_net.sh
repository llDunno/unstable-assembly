#!/bin/bash
# Zombies and drones on a streamed world: dedicated server, a bot, a late joiner.  bash game/tests/g3_net.sh [port]
cd "$(dirname "$0")/../.." || exit 2
P=${1:-32964}
mkdir -p scratch
WD="$(cygpath -m "$PWD/scratch/g3_net_world")"; rm -rf "$WD"
T="--no-save --test=res://tests/g3_net.gd"
timeout 260 ./gd run -- --server --port=$P --map=frontier --world-size=1024x128x1024 --world-dir="$WD" --seed=4242 $T > scratch/g3_net.server.log 2>&1 &
for i in $(seq 80); do grep -q listening scratch/g3_net.server.log && break; sleep 0.5; done
timeout 210 ./gd run -- --no-ui --connect=127.0.0.1:$P --name=BotA $T > scratch/g3_net.botA.log 2>&1 &
sleep 22
timeout 190 ./gd run -- --no-ui --connect=127.0.0.1:$P --name=BotB $T > scratch/g3_net.botB.log 2>&1 &
for i in $(seq 300); do grep -q 'far ready' scratch/g3_net.server.log && break; sleep 0.5; done
timeout 120 ./gd run -- --no-ui --connect=127.0.0.1:$P --name=BotC $T > scratch/g3_net.botC.log 2>&1 &
wait
grep -h '\[g3\]' scratch/g3_net.server.log
grep -hE 'SCRIPT ERROR|ERROR:' -A2 scratch/g3_net.*.log | grep -v '^--' | head -12

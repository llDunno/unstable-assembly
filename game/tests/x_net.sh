#!/bin/bash
# x_net.sh: network security regression tests (names and /trust, password lockouts, stale and hostile server messages).
# Ports 28400-28449. Run from anywhere: bash game/tests/x_net.sh
cd "$(dirname "$0")/../.." || exit 2
mkdir -p scratch
P=${1:-28400}
RC=0
run_server() { # <port> <log> <args...>
	local port=$1 log=$2; shift 2
	timeout 100 ./gd run -- --server --port=$port --no-save --beacon=false --map=meadow "$@" > "$log" 2>&1 &
	for i in $(seq 1 80); do grep -q "listening" "$log" 2>/dev/null && break; sleep 0.5; done
}
client() { # <name> <port> <role> <log> [more args]
	local name=$1 port=$2 role=$3 log=$4; shift 4
	timeout 95 ./gd run -- --no-ui --no-save --name=$name --role=$role --connect=127.0.0.1:$port --test=res://tests/x_net_client.gd "$@" > "$log" 2>&1 &
}

# 1. look-alike names and /trust
run_server $P scratch/xn_names_srv.log --admin_password=secret --scenario=names --test=res://tests/x_net_server.gd --limit=70
client Alice $P idle scratch/xn_alice.log --identity=xa
sleep 3; client alice $P idle scratch/xn_alice2.log --identity=xb
sleep 3; client Boss $P admin scratch/xn_boss.log --identity=xc
wait
grep -a "\[xnet" scratch/xn_names_srv.log

# 2. lockouts and 3. hostile messages, in parallel on two servers
run_server $((P+1)) scratch/xn_lock_srv.log --password=pw1 --admin_password=secret --test=res://tests/x_net_server.gd --limit=95
run_server $((P+2)) scratch/xn_stale_srv.log --test=res://tests/x_net_server.gd --limit=95
client Brute $((P+1)) lock scratch/xn_lock.log --identity=xd --password=pw1
client Joiner $((P+2)) stale scratch/xn_stale.log --identity=xe
timeout 60 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$((P+9)) --test=res://tests/x_net_dead.gd > scratch/xn_dead.log 2>&1 &
wait
grep -a "\[xnet" scratch/xn_lock.log scratch/xn_stale.log scratch/xn_dead.log

for f in scratch/xn_*.log; do
	grep -aE "SCRIPT ERROR|^ERROR:" "$f" | grep -avE "leaked at exit|still in use at exit|Unreferenced static string|max channels|Pages in use" | head -3
done > scratch/xn_errors.txt
if [ -s scratch/xn_errors.txt ]; then cat scratch/xn_errors.txt; RC=1; fi
if grep -a "FAIL\|timeout" scratch/xn_*.log | grep -av "PASS" | grep -q .; then RC=1; fi
for f in scratch/xn_names_srv.log scratch/xn_lock.log scratch/xn_stale.log; do grep -aq "done, failures=0" $f || { echo "FAIL $f did not finish cleanly"; RC=1; }; done
grep -aq "xnet-dead\] ok" scratch/xn_dead.log || { echo "FAIL dead address test"; RC=1; }
[ $RC = 0 ] && echo "x_net: PASS" || echo "x_net: FAIL"
exit $RC

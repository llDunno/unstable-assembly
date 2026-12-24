#!/bin/bash
# CHAOS=1 tests/int_load.sh [port] [bots] [seconds] [map] [extra server args]: the soak (int_soak.gd) with the server's own CPU time
# measured from outside, because on a shared machine the wall-clock tick only says how busy the other programs were. Prints
# the soak report (tick p50/p95, bandwidth) and the server's CPU use as a percentage of one core between 14 s and the end
# of the active phase. A weak host needs this below about 50 (one of two cores), with a client on top of it.
cd "$(dirname "$0")/../.." || exit 2
P=${1:-27740}; N=${2:-15}; D=${3:-40}; MAP=${4:-meadow}; L=scratch/int_load_$P; rm -rf "$L"; mkdir -p "$L"
A="--no-save --test=res://tests/int_soak.gd --dur=$D"
[ -n "$CHAOS" ] && A="$A --chaos"
A="$A $5"
cpu() { powershell -NoProfile -Command "\$t = 0; Get-CimInstance Win32_Process | Where-Object { \$_.CommandLine -match '--server' -and \$_.CommandLine -match '--port=$P ' } | ForEach-Object { \$t += (Get-Process -Id \$_.ProcessId -ErrorAction SilentlyContinue).TotalProcessorTime.TotalSeconds }; \$t" | tr -d '\r'; }
timeout $((D+50)) ./gd run -- --server --port=$P --map=$MAP --mode=sandbox $A > $L/server.log 2>&1 &
for i in $(seq 60); do grep -q listening $L/server.log && break; sleep 0.3; done
for i in $(seq $N); do timeout $((D+45)) ./gd run -- --no-ui --connect=127.0.0.1:$P --name=Soak$i $A > $L/bot$i.log 2>&1 & done
sleep 16; C1=$(cpu); T1=$(date +%s.%N)
sleep $((D-12)); C2=$(cpu); T2=$(date +%s.%N)
wait
echo "== int_load $MAP, $N bots"
grep -h '\[soak\]' $L/server.log
echo "$C1 $T1 $C2 $T2" | awk '{ if ($1 != "" && $3 != "") printf "server CPU: %.0f%% of one core over %.0f s\n", ($3-$1)/($4-$2)*100, $4-$2; else print "server CPU: not measured" }'
echo "bots: $(grep -h '\[soak\] PASS' $L/bot*.log | wc -l) passed, $(grep -h '\[soak\] FAIL' $L/bot*.log | wc -l) failed"
grep -hE "SCRIPT ERROR|^ERROR:" $L/server.log $L/bot*.log | grep -v "max channels\|leaked at exit\|Unreferenced static" | sort | uniq -c | head

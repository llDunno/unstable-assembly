#!/bin/bash
# Export check: starts the exported Windows server, connects the exported Windows client, then stops the server.
# Run packaging\build.ps1 first. Usage (work folder): bash game/tests/d_run_export.sh [build dir]
cd "$(dirname "$0")/../.."
B=${1:-build}
N=$(grep -o 'config/name="[^"]*"' game/project.godot | cut -d'"' -f2 | tr -cd 'A-Za-z0-9')
PORT=25440
rm -f exp_srv.log
"$B/$N-Server-Windows/${N}Server.console.exe" --headless -- --server --port=$PORT --beacon=false > exp_srv.log 2>&1 &
SRV=$!
for i in $(seq 1 30); do grep -aq "listening on UDP" exp_srv.log 2>/dev/null && break; sleep 1; done
grep -a "listening on UDP\|join code" exp_srv.log
timeout 60 "$B/$N-Client-Windows/$N.exe" --headless -- --no-ui --connect=127.0.0.1:$PORT --name=ExportBot --test=res://tests/d_client_connect.gd
RC=$?
sleep 1
grep -a "ExportBot joined" exp_srv.log
kill $SRV 2>/dev/null; sleep 1; taskkill //PID $SRV //F > /dev/null 2>&1
echo "exported client exit code: $RC"
if grep -aq "SCRIPT ERROR" exp_srv.log; then grep -a "SCRIPT ERROR" exp_srv.log | head -5; RC=1; fi
exit $RC

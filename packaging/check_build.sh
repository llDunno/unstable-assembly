#!/bin/bash
# Starts the exported Windows builds (not the project): one client hosts and takes pictures, another joins the
# exported dedicated server. Windows open on an invisible desktop only. Usage: packaging/check_build.sh
cd "$(dirname "$0")/.." || exit 2
ROOT="$(cygpath -m "$PWD")"
OUT="${2:-build}"   # second argument: folder the packages are in
CDIR="$ROOT/$OUT/UnstableAssembly-Client-Windows"; SDIR="$ROOT/$OUT/UnstableAssembly-Server-Windows"
CEXE=$(ls "$CDIR"/*.exe | grep -v console | head -1); SEXE=$(ls "$SDIR"/*.exe | grep -v console | head -1)
mkdir -p shots .tools/check; rm -f .tools/check/*.log
hidden() { # name, game arguments
  powershell -NoProfile -ExecutionPolicy Bypass -File tools/run_hidden.ps1 -Exe "$(cygpath -w "$CEXE")" \
    -Arguments "--audio-driver Dummy --log-file ${ROOT}/.tools/check/${1}.log -- ${2}" -TimeoutSec 150 -WorkDir "$(cygpath -w "$CDIR")"
}
bad=0
echo "== host a game"; hidden host "--host --port=25071 --no-save --map=${1:-town} --test=res://tests/int_shot.gd --out=demo --shots=${ROOT}/shots" || bad=1
echo "== join the exported server"
(cd "$SDIR" && timeout 30 "$SEXE" --log-file "${ROOT}/.tools/check/server.log" -- --port=25072 --no-save >/dev/null 2>&1) &
sleep 5; hidden join "--connect=127.0.0.1:25072 --name=Demo --no-save --test=res://tests/d_client_connect.gd" || bad=1; wait
grep -hE '\[test\]|\[int\]|listening|joined' .tools/check/*.log
grep -hE 'SCRIPT ERROR|^ERROR|Failed' .tools/check/*.log | grep -vE 'leaked at exit|Unreferenced static|still in use' | sort | uniq -c | head && true
[ $bad = 0 ] && echo "== build check PASSED" || echo "== build check FAILED"
exit $bad

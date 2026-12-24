#!/bin/bash
# An external Python MCP client against a running game, over HTTP and over the stdio bridge. Port 31320. Exit 0 = pass.
cd "$(dirname "$0")/../.." || exit 2
ROOT=$PWD; [[ "$ROOT" == */.tools/work/* ]] && ROOT="${ROOT%%/.tools/work/*}"
GODOT="$ROOT/.tools/godot/Godot_v4.8-stable_win64_console.exe"
LOG=$PWD/.l4_logs
FLAGS=$PWD/.l4_flags
mkdir -p "$LOG" "$FLAGS"
find "$FLAGS" -maxdepth 1 -type f -delete
export L4_TOKEN=0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef
timeout 100 ./gd run -- --no-ui --no-save --host --map=flatgrass --port=31321 --allow_ai=all --mcp-port=31320 --test=res://tests/l4_serve.gd > "$LOG/serve.log" 2>&1 &
for i in $(seq 1 300); do [ -f "$FLAGS/serve_ready" ] && break; sleep 0.1; done
[ -f "$FLAGS/serve_ready" ] || { echo "game did not start"; exit 1; }
fail=0
python -I game/tests/mcp_client.py http --port 31320 --token $L4_TOKEN --flags "$FLAGS" || fail=1
python -I game/tests/mcp_client.py stdio --port 31320 --token $L4_TOKEN --godot "$GODOT" --game "$PWD/game" || fail=1
touch "$FLAGS/stop"
wait
grep -E "SCRIPT ERROR|^ERROR:" "$LOG/serve.log" | grep -vE "leaked at exit|still in use at exit|Unreferenced static string|max channels" && fail=1
[ $fail = 0 ] && echo "== l4_py PASSED" || echo "== l4_py FAILED"
exit $fail

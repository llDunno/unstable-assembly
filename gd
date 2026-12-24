#!/bin/bash
# Godot runner that never opens a window on a real monitor.
#   ./gd import | ./gd run <args> | ./gd shot <seconds> <args>
# GD_LOG=<file> sends the log of ./gd shot there instead of shot.log (parallel runs need their own).
cd "$(dirname "$0")"
ROOT="$PWD"; [[ "$ROOT" == */.tools/work/* ]] && ROOT="${ROOT%%/.tools/work/*}"
BIN=$ROOT/.tools/godot/Godot_v4.8-stable_win64
W="$(cygpath -w "$PWD")"
# Tests never use the owner's real player folder: without an own APPDATA they get one in this worktree.
case "$(cygpath -u "${APPDATA:-}" 2>/dev/null | tr A-Z a-z)" in ""|*/appdata/roaming|*/appdata/roaming/) mkdir -p scratch/appdata_guard; export APPDATA="$PWD/scratch/appdata_guard"; echo "[gd] real player folder refused, APPDATA is now $APPDATA" >&2 ;; esac
[ -f "$ROOT/.tools/PAUSE" ] && { echo "[gd] PAUSED: $(cat "$ROOT/.tools/PAUSE")" >&2; exit 75; }
cmd=$1; shift
case $cmd in
  import) timeout 240 "${BIN}_console.exe" --headless --path game --import 2>&1 | grep -vE '^\s*$|reimport|first_scan|loading_editor|update_scripts|\[ DONE \]|\[ *[0-9]+% \]' ;;
  run) exec "${BIN}_console.exe" --headless --path game "$@" ;;
  shot) t=$1; shift
    powershell -NoProfile -ExecutionPolicy Bypass -File "$(cygpath -w "$ROOT/tools/run_hidden.ps1")" -Exe "$(cygpath -w $BIN.exe)" \
      -Arguments "--path game --audio-driver Dummy --log-file \"${GD_LOG:-$W\\shot.log}\" $*" -TimeoutSec "$t" -WorkDir "$W" ;;
  *) echo "usage: ./gd import | run <args> | shot <seconds> <args>"; exit 2 ;;
esac

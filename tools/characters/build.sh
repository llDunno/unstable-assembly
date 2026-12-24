#!/bin/bash
# Rebuilds the human garments (or everything with "all") with Blender in the background (no window) and imports them into Godot.
#   tools/characters/build.sh [garments|all] [lines of log to show]
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
MAIN="${ROOT%%/.tools/work/*}"
BL="$MAIN/.tools/blender/blender-4.5.18-windows-x64/blender.exe"
cd "$ROOT"
if [ "$1" == "all" ]; then A=""; else A="--garments-only"; fi
"$BL" -b -P tools/characters/build_humans.py -- $A 2>&1 | grep -v "Cannot read\|Missing image\|^$\|INFO\|^lod \|^body tris\|^wrote\|Blender" | tail -${2:-40}
./gd import 2>&1 | grep -iv "^\s*$\|\[0m" | tail -5

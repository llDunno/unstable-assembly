#!/bin/bash
# Downloads what the repository leaves out: Godot 4.8 with export templates (checksum-verified), into .tools/.
# --assets also fetches the CC0 source packs that tools/import_assets.py reads (only needed to re-import assets).
set -e
cd "$(dirname "$0")/.."; mkdir -p .tools/dl .tools/godot .tools/src; touch .tools/.gdignore
B=https://github.com/godotengine/godot/releases/download/4.8-stable
cd .tools/dl
for f in SHA512-SUMS.txt Godot_v4.8-stable_win64.exe.zip Godot_v4.8-stable_export_templates.tpz; do [ -f $f ] || curl -fL --retry 4 -O $B/$f; done
grep -E 'stable_(win64.exe.zip|export_templates.tpz)$' SHA512-SUMS.txt | sha512sum -c -
unzip -oq Godot_v4.8-stable_win64.exe.zip -d ../godot; touch ../godot/._sc_
T=../godot/editor_data/export_templates/4.8.stable; mkdir -p $T
unzip -oqj Godot_v4.8-stable_export_templates.tpz 'templates/version.txt' 'templates/windows_*_x86_64*.exe' 'templates/linux_*.x86_64' -d $T
if [ "$1" = --assets ]; then cd ../src
  for r in KayKit-Game-Assets/KayKit-{Character-Pack-Adventures,City-Builder-Bits,Dungeon-Remastered,Prototype-Bits,Restaurant-Bits,Halloween-Bits,Furniture-Bits,Space-Base-Bits}-1.0 KenneyNL/Starter-Kit-{FPS,Racing,3D-Platformer,City-Builder}; do
    [ -d "$(basename $r)" ] || git clone -q --depth 1 https://github.com/$r.git; done; fi
cd "$(git rev-parse --show-toplevel 2>/dev/null || echo ../..)" && ./gd import | tail -3; echo "ready: ./gd run -- --server"

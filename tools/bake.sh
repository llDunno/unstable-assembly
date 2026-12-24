#!/bin/bash
# Re-bakes game/data/props.json and thumbnails, one invisible Godot per group of packs.
cd "$(dirname "$0")/.."; W="$(cygpath -w $PWD)"; X="$(cygpath -w .tools/godot/Godot_v4.8-stable_win64.exe)"
PACKS=("$@"); [ ${#PACKS[@]} -eq 0 ] && PACKS=(city dungeon "furniture space" halloween proto kitchen)
for k in "${PACKS[@]}"; do n=${k// /_}
powershell -NoProfile -ExecutionPolicy Bypass -File .tools/run_hidden.ps1 -Exe "$X" -Arguments "--path game --log-file $W\\.tools\\bake_$n.log -s tools_dev/bake_props.gd -- $k" -TimeoutSec 400 -WorkDir "$W" & done; wait
grep -hE 'BAKED|ERROR|SKIP|TIMEOUT' .tools/bake_*.log | sort | uniq -c | head -20
python - <<'P'
import json,glob,os
d=json.load(open('game/data/props.json')) if os.path.exists('game/data/props.json') else {}
for f in glob.glob('game/data/props_*.json'): d.update(json.load(open(f)))
if d:
    json.dump(d,open('game/data/props.json','w'),separators=(',',':'))
    for f in glob.glob('game/data/props_*.json'): os.remove(f)
    print(len(d), os.path.getsize('game/data/props.json'), 'thumbs', len([f for f in os.listdir('game/data/thumbs') if f.endswith('.webp')]), 'box only', sum(not v['hulls'] for v in d.values()))
P

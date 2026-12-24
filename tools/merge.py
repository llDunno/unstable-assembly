"""Copies each owner's files from .tools/work/<X>/game into game/. Usage: python tools/merge.py [A B ...]
Reports files an owner changed outside its area instead of copying them."""
import filecmp, os, shutil, sys
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OWN = {
    'A': ['voxel/', 'maps/', 'data/blocks.json', 'assets/blocks/', 'tools_dev/gen_blocks', 'tests/a_'],
    'B': ['props/', 'tools_game/', 'tests/b_'],
    'C': ['player/', 'combat/', 'tests/c_'],
    'D': ['ui/', 'connect/', 'audio/', 'assets/icons/', 'assets/sounds/', 'assets/theme/', 'tools_dev/gen_icons',
          'tools_dev/gen_sounds', 'export_presets.cfg', 'tests/d_', '../packaging/'],
    'E': ['modes/', 'vehicles/', 'data/vehicles.json', 'data/thumbs/vehicle', 'assets/models/drone/', 'tests/e_'],
    'F': ['logic/', 'data/gadgets.json', 'data/thumbs/gadget_', 'assets/models/gadgets/', 'tests/f_'],
    'G': ['core/world.gd', 'core/map_def.gd', 'gfx/', 'voxel/', 'maps/', 'player/', 'combat/', 'props/', 'tools_game/', 'vehicles/', 'modes/drone_view.gd', 'assets/blocks/', 'data/blocks.json', 'tools_dev/gen_blocks', 'tests/g_'],
    'N': ['npc/', 'items/', 'combat/', 'data/weapons.json', 'assets/models/npc/', 'assets/icons/weapon_', 'assets/icons/item_', 'assets/sounds/n_', 'tools_dev/gen_n_', 'tests/n_'],
    'P': ['modes/king_hill.gd', 'modes/gun_game.gd', 'modes/hide_seek.gd', 'modes/traitor.gd', 'modes/p_', 'tests/p_'],
    'Z': ['modes/last_stand.gd', 'modes/barricade.gd', 'modes/deadlands.gd', 'modes/last_zone.gd', 'modes/z_', 'maps/bunker.gd', 'maps/wasteland.gd', 'tests/z_'],
}
SKIP = ('.godot/', '.import', '.uid', 'shot.log')

def files(base):
    for d, _, fs in os.walk(base):
        for f in fs:
            p = os.path.relpath(os.path.join(d, f), base).replace('\\', '/')
            if not p.startswith('.godot/'): yield p

def main(owners):
    for o in owners:
        src = os.path.join(R, '.tools', 'work', o, 'game')
        copied, stray = 0, []
        roots = [src, os.path.join(src, '..', 'packaging')]
        for base, prefix in ((src, ''), (os.path.join(R, '.tools', 'work', o, 'packaging'), '../packaging/')):
            if not os.path.isdir(base): continue
            for rel in files(base):
                p = prefix + rel
                dst = os.path.join(R, 'game', p)
                owned = any(p.startswith(x) for x in OWN[o])
                if os.path.exists(dst) and filecmp.cmp(os.path.join(base, rel), dst, shallow=False): continue
                if p.endswith(('.import', '.uid')) and not owned: continue
                if not owned:
                    if not p.endswith(('.png', '.log')) or 'shot' not in p: stray.append(p)
                    continue
                os.makedirs(os.path.dirname(dst), exist_ok=True)
                shutil.copy2(os.path.join(base, rel), dst); copied += 1
        print(f'{o}: copied {copied}' + (f', NOT copied (outside area): {stray[:30]}' if stray else ''))

main(sys.argv[1:] or list(OWN))

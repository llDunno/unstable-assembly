"""All 203 dungeon pieces carry the same 1024 x 1024 texture, extracted by the glTF importer once per model (identical file, 203 copies
in graphics memory when loaded). This points every dungeon .glb at ONE external material that uses one shared texture, so a piece
costs nothing extra and the pieces share a material (see docs/plans/WEAK_PCS.md A4). Run after tools/import_assets.py; idempotent.
Needs ./gd import afterwards (the editor re-reads the changed .import files)."""
import glob, os, shutil, re
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
D = os.path.join(R, 'game', 'assets', 'models', 'dungeon')
SRC = 'banner_blue_dungeon_texture.png'
TEX = 'dungeon_shared.png'
MAT = 'dungeon_shared.tres'
SUB = ('_subresources={\n"materials": {\n"texture": {\n"use_external/enabled": true,\n'
       '"use_external/path": "res://assets/models/dungeon/' + MAT + '"\n}\n}\n}')
TRES = '''[gd_resource type="StandardMaterial3D" load_steps=2 format=3]

[ext_resource type="Texture2D" path="res://assets/models/dungeon/%s" id="1"]

[resource]
resource_name = "texture"
albedo_texture = ExtResource("1")
metallic = 0.0
roughness = 0.45
''' % TEX

def main():
    if not os.path.exists(os.path.join(D, TEX)):
        shutil.copy2(os.path.join(D, SRC), os.path.join(D, TEX))
        imp = open(os.path.join(D, SRC + '.import'), encoding='utf8', newline='').read()
        imp = re.sub(r'^uid=.*\n', '', imp, flags=re.M)
        imp = imp.replace(SRC, TEX)
        imp = re.sub(r'(path|dest_files)=(\[?)"(res://\.godot/imported/)[^"]*"', lambda m: '%s=%s"%s%s-0.ctex"' % (m.group(1), m.group(2), m.group(3), TEX), imp)
        open(os.path.join(D, TEX + '.import'), 'w', encoding='utf8', newline='').write(imp)
    open(os.path.join(D, MAT), 'w', encoding='utf8', newline='').write(TRES)
    n = 0
    for f in glob.glob(os.path.join(D, '*.glb.import')):
        s = open(f, encoding='utf8', newline='').read()
        if '_subresources={}' in s:
            open(f, 'w', encoding='utf8', newline='').write(s.replace('_subresources={}', SUB)); n += 1
    print(n, 'models now use the shared material')

if __name__ == '__main__': main()

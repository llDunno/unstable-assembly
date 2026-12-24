"""Copies the CC0 models/sounds the game uses from .tools/src into game/assets."""
import glob, os, shutil
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
S, G = os.path.join(R, '.tools', 'src'), os.path.join(R, 'game', 'assets')
PACKS = {'city': 'City-Builder', 'dungeon': 'Dungeon', 'furniture': 'Furniture', 'halloween': 'Halloween',
         'proto': 'Prototype', 'kitchen': 'Restaurant', 'space': 'Space-Base'}
def cp(pattern, dst, rename=None):
    os.makedirs(dst, exist_ok=True); n = 0
    for f in glob.glob(os.path.join(S, pattern), recursive=True):
        if os.path.isfile(f):
            shutil.copy2(f, os.path.join(dst, rename or os.path.basename(f))); n += 1
    print(n, pattern); assert n, pattern
for k, p in PACKS.items():
    for ext in ('gltf', 'bin', 'glb', 'png'):
        d = glob.glob(os.path.join(S, f'KayKit-{p}*', 'addons', '*', 'Assets', 'gltf'))[0]
        if glob.glob(os.path.join(d, '*.' + ext)): cp(os.path.relpath(os.path.join(d, '*.' + ext), S), os.path.join(G, 'models', k))
    cp(f'KayKit-{p}*/LICENSE.txt', os.path.join(G, 'models', k))
C = 'KayKit-Character*/addons/*/'
for ext in ('glb', 'png'):
    if glob.glob(os.path.join(S, C + 'Characters/gltf/*.' + ext)): cp(C + 'Characters/gltf/*.' + ext, os.path.join(G, 'characters'))
cp('KayKit-Character*/LICENSE.txt', os.path.join(G, 'characters'))
for ext in ('gltf', 'bin', 'png'): cp(C + 'Assets/gltf/*.' + ext, os.path.join(G, 'weapons'))
cp('Starter-Kit-FPS/models/blaster*.glb', os.path.join(G, 'weapons'))
cp('Starter-Kit-FPS/models/Textures/*.png', os.path.join(G, 'weapons', 'Textures'))
cp('Starter-Kit-Racing/models/vehicle-*.glb', os.path.join(G, 'vehicles'))
cp('Starter-Kit-Racing/models/Textures/*.png', os.path.join(G, 'vehicles', 'Textures'))
for kit in ('FPS', '3D-Platformer', 'City-Builder'): cp(f'Starter-Kit-{kit}/sounds/*.ogg', os.path.join(G, 'sounds'))
cp('Starter-Kit-Racing/audio/*.ogg', os.path.join(G, 'sounds'))
cp('Starter-Kit-FPS/fonts/*.ttf', os.path.join(G, 'fonts')); cp('Starter-Kit-FPS/fonts/license.txt', os.path.join(G, 'fonts'))

# the dungeon pieces share one texture and material (see the script)
import sys; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import share_dungeon_texture; share_dungeon_texture.main()

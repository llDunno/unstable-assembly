import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gunlib import *
OUT = os.environ.get('GUN_OUT', os.path.join(os.path.dirname(os.path.abspath(__file__)), 'out'))
reset()
G = 'Body'
# worn wooden bat, lathe-turned along Y, origin at the grip (y=0)
pr = [(0.0, -0.205), (0.017, -0.205), (0.025, -0.197), (0.0285, -0.185), (0.0270, -0.172), (0.0185, -0.160), (0.0150, -0.150)]
for i in range(1, 25):
    t = i / 24
    y = -0.150 + t * 0.78
    if t < 0.38: r = 0.0150 + 0.0008 * math.sin(t * 6)
    else: r = 0.0150 + (0.0345 - 0.0150) * math.sin((t - 0.38) / 0.62 * math.pi / 2) ** 1.4
    pr.append((r, y))
pr += [(0.0345, 0.640), (0.0335, 0.652), (0.030, 0.660), (0.021, 0.664), (0.0, 0.665)]
lathe(G, (0, 0, 0), pr, seg=28, m='wood_worn', name='wood')
# grain rings (subtle raised rings)
for y in (0.12, 0.30, 0.46, 0.58):
    r = 0.015 + (0.0345 - 0.0150) * math.sin(max(0, (( (y + 0.15) / 0.78) - 0.38)) / 0.62 * math.pi / 2) ** 1.4
    tube(G, (0, y, 0), r + 0.0009, r - 0.0020, 0.0022, 'Y', m='wood_worn', seg=28, bev=0, steel=False, name='grain')
# cloth tape wrap on the handle (stacked angled bands)
for i in range(13):
    y = -0.140 + i * 0.0155
    tube(G, (0, y, 0), 0.0176, 0.0140, 0.0125, 'Y', m='tape_cloth', seg=24, bev=0.0004, bseg=1, steel=False, name='tape', rot=(0, 0, 0))
for i in range(2):
    tube(G, (0, -0.152 + i * 0.230, 0), 0.0180, 0.0140, 0.0050, 'Y', m='accent_amber', seg=32, bev=0.0004, steel=False, name='tapeamb')
# steel straps + nails at the hitting end
for y in (0.40, 0.575):
    r = 0.015 + (0.0345 - 0.0150) * math.sin(((y + 0.15) / 0.78 - 0.38) / 0.62 * math.pi / 2) ** 1.4
    tube(G, (0, y, 0), r + 0.0022, r - 0.003, 0.020, 'Y', m='steel_worn', seg=28, bev=0.0008, steel=False, name='strap')
    for k in range(10):
        a = RAD(36 * k)
        rr = r + 0.0022
        bolt(G, (rr * math.cos(a), y, rr * math.sin(a)), 'X', 1, r=0.0024, h=0.0016, seg=8) if False else None
        cyl(G, (rr * math.cos(a), y, rr * math.sin(a)), 0.0026, 0.003, 'X', m='steel_worn', seg=8, bev=0, steel=False, rot=(0, 0, 0)) if False else None
for k in range(8):
    a = RAD(45 * k)
    rr = 0.0345 + 0.0022
    bx, bz = rr * math.cos(a), rr * math.sin(a)
    box(G, (bx, 0.56 + 0.0, bz), (0.0045, 0.0045, 0.0045), 'steel_worn', bev=0.0005, seg=1, steel=False, name='nailhead', rot=(0, math.degrees(a), 0)) if False else None
for k in range(10):
    a = RAD(36 * k)
    rr = 0.0345 + 0.0022
    box(G, (rr * math.cos(a), 0.4, rr * math.sin(a)), (0.005, 0.005, 0.005), 'steel_worn', bev=0.0005, seg=1, steel=False, name='nail', rot=(0, -math.degrees(a), 0))
glow = None
box('Glow', (0.0, 0.0, 0.0), (0.0, 0.0, 0.0), 'glow_white', bev=0, seg=1, steel=False) if False else None
merge('Body', 'Body')
empty('Muzzle', (0, 0.665, 0)); empty('Grip', (0, 0.0, 0))
finish_dims(); export(os.path.join(OUT, 'bat.glb'))

import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gunlib import *
OUT = os.environ.get('GUN_OUT', os.path.join(os.path.dirname(os.path.abspath(__file__)), 'out'))
reset()
G = 'Body'
# vertical grenade (fuze up, +Z): body is a segmented egg, 36 sides
prof = []
N = 22
for i in range(N + 1):
    t = i / N
    z = -0.040 + 0.080 * t
    r = 0.0285 * math.sqrt(max(0.0, 1 - ((t - 0.5) / 0.5) ** 2) ** 1.0) ** 0.8
    r = max(r, 0.004)
    if i % 2 == 1:
        r *= 0.965
    prof.append((r, z))
lathe(G, (0, 0, 0), prof, seg=36, axis='Z', m='gunmetal_dark', name='shell')
for z in (-0.016, 0.016):
    r = 0.0285 * math.sqrt(max(0.0, 1 - ((z / 0.04)) ** 2)) ** 0.8
    tube(G, (0, 0, z), r + 0.0016, r - 0.004, 0.0045, 'Z', m='steel_worn', seg=36, bev=0, steel=False, name='band')
# vertical ridges (grid look)
for k in range(24):
    a = RAD(15 * k)
    box(G, (0.0262 * math.cos(a), 0.0262 * math.sin(a), 0.0), (0.0022, 0.0022, 0.040), 'gunmetal_dark', rot=(0, 0, math.degrees(a)), bev=0.0004, seg=1, steel=False, name='ridge')
# amber paint band + glow indicator
tube(G, (0, 0, -0.030), 0.0200, 0.0120, 0.0045, 'Z', m='accent_amber', seg=24, bev=0, steel=False, name='ambband') if False else None
box(G, (0.0245, 0.0, -0.026), (0.003, 0.012, 0.010), 'accent_amber', bev=0.0004, seg=1, steel=False, name='mark')
cyl('Glow', (0, 0.0265, 0.0), 0.0042, 0.003, 'Y', m='glow_white', seg=14, bev=0, name='led') if False else None
box('Glow', (0.0, 0.0278, -0.004), (0.005, 0.002, 0.005), 'glow_white', bev=0, seg=1, steel=False, name='led')
# fuze
cyl(G, (0, 0, 0.0445), 0.0115, 0.011, 'Z', m='steel_worn', seg=20, bev=0.0006, steel=False, name='collar')
cyl(G, (0, 0, 0.056), 0.0095, 0.014, 'Z', seg=20, bev=0.0008, bseg=1, name='fuze')
cyl(G, (0, 0, 0.0655), 0.0115, 0.005, 'Z', m='steel_worn', seg=20, bev=0.0005, steel=False, name='cap')
for k in range(8):
    a = RAD(45 * k)
    bolt(G, (0.0095 * math.cos(a), 0.0095 * math.sin(a), 0.0455), 'Z', 1, r=0.0012, h=0.0016) if False else None
# Lever (spoon): curved plate on the +X side, pivot at the fuze top
def rb(z):
    return 0.0285 * math.sqrt(max(0.0, 1 - (z / 0.04) ** 2)) ** 0.8 if abs(z) < 0.04 else 0.0
pts = []
for i in range(12):
    zz = 0.064 - 0.092 * i / 11
    xx = 0.0125 if zz >= 0.042 else max(0.0125, rb(zz) + 0.0028)
    pts.append((xx, zz))
outer = [(x + 0.0022, z) for (x, z) in pts]
poly = pts + outer[::-1]
prism('Lever', poly, -0.0075, 0.0075, 'XY', bev=0.0005, seg=1, m='steel_worn', steel=False, name='spoon', rot=None) if False else None
# lever drawn in the XZ plane: pts = (x, z), extruded along Y
prism('Lever', poly, -0.0085, 0.0085, 'XZ', bev=0.0005, seg=1, m='steel_worn', steel=False, name='spoon')
box('Lever', (0.0155, 0.0, 0.0675), (0.014, 0.016, 0.0035), 'steel_worn', bev=0.0005, seg=1, steel=False, name='spoontop')
# Pin: pull ring + shaft through the fuze (along Y)
cyl('Pin', (0, 0.0, 0.0555), 0.0014, 0.032, 'Y', m='steel_worn', seg=10, bev=0, name='pinshaft', steel=False)
ring('Pin', (0, 0.0235, 0.0555), 0.0085, 0.0013, 'X', m='steel_worn', seg=20, mseg=6, name='pinring')
ring('Pin', (0, 0.0235, 0.0555), 0.0085, 0.0013, 'X', m='steel_worn', seg=20, mseg=6, name='pinring2') if False else None
# base plug
cyl(G, (0, 0, -0.0425), 0.012, 0.007, 'Z', m='steel_worn', seg=20, bev=0.0006, steel=False, name='plug')
merge('Body', 'Body'); merge('Glow', 'Glow'); merge('Lever', 'Lever', pivot=(0.0105, 0, 0.066)); merge('Pin', 'Pin', pivot=(0, 0.0, 0.0555))
empty('Muzzle', (0, 0, 0.07)); empty('Grip', (0, 0, 0))
finish_dims(); export(os.path.join(OUT, 'grenade.glb'))

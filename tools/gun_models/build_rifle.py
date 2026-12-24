import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gunlib import *
OUT = os.environ.get('GUN_OUT', os.path.join(os.path.dirname(os.path.abspath(__file__)), 'out'))
MARK = os.environ.get('GUN_VARIANT', 'rifle') == 'marksman'
reset()
R = 0.074; G = 'Body'; W = 'glow_white'
# receiver
cuts = [((0.0255, 0.01, 0.092), (0.012, 0.08, 0.012), (0, 0, 0))]   # bolt slot
for sx in (-1, 1):
    for i in range(4):
        cuts.append(((sx * 0.0255, -0.085 + i * 0.012, 0.062), (0.010, 0.006, 0.022), (0, 0, 0)))
prism(G, [(-0.13, 0.048), (-0.13, 0.102), (-0.10, 0.110), (0.13, 0.110), (0.15, 0.098), (0.15, 0.050), (0.09, 0.042), (-0.10, 0.042)],
      -0.0255, 0.0255, 'YZ', cuts=cuts, name='receiver', bev=0.002)
for sx in (-1, 1):
    for i in range(4):
        box('Glow', (sx * 0.0178, -0.085 + i * 0.012, 0.062), (0.0018, 0.0045, 0.018), W, bev=0, seg=1, steel=False, name='slotglow')
    bolts(G, [(sx * 0.0255, -0.12, 0.100), (sx * 0.0255, 0.14, 0.100), (sx * 0.0255, 0.14, 0.058)], 'X', sx, r=0.0034)
    hazard(G, 'YZ', (0.03, 0.052), 0.07, 0.010, sx * 0.0255, thick=0.0012 * sx, stripe=0.006)
# rail
box(G, (0, 0.02, 0.1135), (0.020, 0.32, 0.009), cuts=[((0, -0.12 + i * 0.022, 0.1185), (0.03, 0.008, 0.007), (0, 0, 0)) for i in range(15)], bev=0.0014, name='rail')
# bolt: handle + body (cycles +Z)
cyl('Bolt', (0, 0.0, 0.090), 0.0085, 0.11, 'Y', seg=14, bev=0.0006, bseg=1, name='boltbody', m='steel_worn', steel=False)
box('Bolt', (0.034, -0.045, 0.090), (0.036, 0.008, 0.008), 'steel_worn', bev=0.001, seg=1, steel=False, name='boltarm')
sphere('Bolt', (0.055, -0.045, 0.090), 0.0105, 'polymer_grip', seg=14, ring=8, name='boltknob')
cyl('Bolt', (0, -0.058, 0.090), 0.0105, 0.012, 'Y', m='accent_amber', seg=14, bev=0.0006, steel=False, name='boltcap')
# grip + guard + trigger + stock
pgrip(G, -0.040, 0.030, 0.046, -0.084, 0.0205, rake=0.018)
guard(G, 0.030, 0.108, 0.048, -0.014)
trigger('Trigger', 0.048, 0.044)
prism(G, [(-0.13, 0.100), (-0.13, 0.058), (-0.28, 0.014), (-0.305, 0.014), (-0.305, 0.112), (-0.28, 0.118), (-0.2, 0.116)], -0.0175, 0.0175, 'YZ',
      m='polymer_grip', bev=0.003, name='stock', steel=False,
      cuts=[((0, -0.205, 0.062), (0.05, 0.05, 0.034), (0, 0, 0))])
box(G, (0, -0.2085, 0.064), (0.036, 0.008, 0.108), 'hose_rubber', bev=0.003, name='butt') if False else None
box(G, (0, -0.309, 0.064), (0.037, 0.008, 0.102), 'hose_rubber', bev=0.003, name='butt')
for i in range(4):
    box(G, (0, -0.3135, 0.034 + i * 0.020), (0.030, 0.002, 0.004), 'steel_worn', bev=0, seg=1, steel=False, name='buttstrip')
# magazine (own node)
prism('Mag', [(-0.012, 0.044), (0.056, 0.044), (0.056, -0.050), (0.040, -0.062), (-0.0, -0.062), (-0.012, -0.045)], -0.0185, 0.0185, 'YZ', bev=0.0022, name='mag')
box('Mag', (0, 0.022, -0.067), (0.040, 0.066, 0.010), 'accent_amber', bev=0.0015, seg=1, steel=False, name='magfloor') if False else None
for sx in (-1, 1):
    box('Mag', (sx * 0.0188, 0.022, -0.012), (0.0022, 0.016, 0.085), W, bev=0, seg=1, steel=False, name='magwin')
for i in range(5):
    box('Mag', (0, 0.0225, 0.030 - i * 0.021), (0.040, 0.060, 0.0035), 'steel_worn', bev=0.0005, seg=1, steel=False, name='magrib')
box('Mag', (0, 0.021, -0.0655), (0.040, 0.062, 0.005), 'accent_amber', bev=0.0008, seg=1, steel=False, name='magmark')
# handguard + barrel
L = 0.52 if not MARK else 0.62
hg = 0.42 if not MARK else 0.44
prism(G, [(0.15, 0.100), (hg, 0.092), (hg, 0.048), (0.15, 0.048)], -0.0215, 0.0215, 'YZ',
      m='polymer_grip', bev=0.003, name='handguard', steel=False,
      cuts=[((sx * 0.0215, 0.19 + i * 0.026, 0.074), (0.010, 0.016, 0.026), (0, 0, 0)) for sx in (-1, 1) for i in range(8)])
for i in range(8):
    for sx in (-1, 1):
        box('Glow', (sx * 0.0165, 0.19 + i * 0.026, 0.074), (0.0016, 0.0125, 0.022), W, bev=0, seg=1, steel=False, name='hgglow') if i % 2 == 0 else None
cyl(G, (0, 0.15 + (L - 0.15) / 2 + 0.0, R), 0.0105, L - 0.15 + 0.1 * 0, 'Y', seg=18, bev=0.001, bseg=1, name='barrel') if False else None
cyl(G, (0, (hg + L) / 2 + 0.05 * 0, R), 0.0108, L + 0.0 - 0.15 + (0.0), 'Y', seg=18, bev=0.001, bseg=1, name='barrel') if False else None
BL = 0.40 if not MARK else 0.56
BC = 0.33 if not MARK else 0.35
cyl(G, (0, BC, R), 0.0112, BL, 'Y', seg=18, bev=0.001, bseg=1, name='barrel')
yb = BC + BL / 2
cyl(G, (0, yb + 0.02, R), 0.0165, 0.050, 'Y', m='steel_worn', seg=18, bev=0.0012, bseg=1, steel=False, name='brake')
for i in range(3):
    box(G, (0, yb + 0.012 + i * 0.014, R), (0.040, 0.0045, 0.012), 'gunmetal_dark', bev=0.0005, seg=1, steel=False, name='brakeslot') if False else None
tube(G, (0, yb + 0.047, R), 0.0165, 0.0075, 0.005, 'Y', m='gunmetal_dark', seg=18, bev=0)
prism(G, [(0.0, 0.0), (0.0, 0.0), (0.0, 0.0)], 0, 0, 'YZ') if False else None
# front sight post and rear aperture (rifle) / low iron sights (marksman)
if not MARK:
    prism(G, [(0.36, 0.092), (0.39, 0.092), (0.385, 0.128), (0.37, 0.128)], -0.005, 0.005, 'YZ', bev=0.001, seg=1, name='fsight')
    box('Glow', (0, 0.3775, 0.1295), (0.002, 0.002, 0.002), W, bev=0, seg=1, steel=False, name='fdot')
    box(G, (0, -0.095, 0.1245), (0.016, 0.014, 0.020), bev=0.0012, seg=1, name='rsight')
    tube(G, (0, -0.1015, 0.1275), 0.0058, 0.0032, 0.003, 'Y', m='steel_worn', seg=12, bev=0, steel=False)
else:
    # scope with lens quad
    SZ = 0.136
    for y in (-0.02, 0.17):
        box(G, (0, y, 0.1325), (0.020, 0.024, 0.026), bev=0.0014, seg=1, name='scopemount')
        tube(G, (0, y, SZ), 0.0245, 0.0215, 0.012, 'Y', m='steel_worn', seg=20, bev=0, steel=False, name='scopering')
    cyl(G, (0, 0.075, SZ), 0.0205, 0.30, 'Y', seg=24, bev=0.001, bseg=1, name='scopetube')
    cyl(G, (0, 0.265, SZ), 0.0205, 0.075, 'Y', r2=0.031, seg=24, bev=0.001, bseg=1, name='objective')
    cyl(G, (0, -0.085, SZ), 0.0275, 0.065, 'Y', r2=0.0205, seg=24, bev=0.001, bseg=1, name='eyepiece')
    cyl(G, (0, -0.1225, SZ), 0.0275, 0.012, 'Y', m='hose_rubber', seg=24, bev=0, name='eyecup')
    cyl(G, (0, 0.075, SZ + 0.0235), 0.010, 0.020, 'Z', seg=16, bev=0.0008, bseg=1, name='turret')
    cyl(G, (0.0235, 0.075, SZ), 0.010, 0.020, 'X', seg=16, bev=0.0008, bseg=1, name='turret2')
    ring('Glow', (0, 0.222, SZ), 0.0215, 0.0022, 'Y', m=W, seg=24, mseg=6, name='scopering_glow')
    quad('Lens', 'Lens', (0, -0.1292, SZ), 0.044, 0.044, rot=(90, 0, 0), m='lens')
    quad('Lens2', 'Lens2', (0, 0.3035, SZ), 0.058, 0.058, rot=(-90, 0, 0), m='lens') if False else None
    cyl('Glow', (0, 0.3035, SZ), 0.027, 0.002, 'Y', m='lens', seg=20, bev=0, name='frontglass')
    # bipod (folded)
    for sx in (-1, 1):
        box(G, (sx * 0.014, 0.42, 0.040), (0.006, 0.006, 0.07), bev=0.0008, seg=1, name='bipodleg', rot=(0, 0, 0))
    box(G, (0, 0.42, 0.078), (0.036, 0.020, 0.012), bev=0.0014, seg=1, name='bipodmount')
cyl('Core', (0, 0.06, 0.082), 0.0058, 0.05, 'Y', m=W, seg=12, bev=0, name='chamber')
merge('Body', 'Body'); merge('Core', 'Core', pivot=(0, 0.06, 0.082)); merge('Glow', 'Glow')
merge('Bolt', 'Bolt', pivot=(0, 0.0, 0.090)); merge('Mag', 'Mag', pivot=(0, 0.022, 0.0)); merge('Trigger', 'Trigger', pivot=(0, 0.0535, 0.044))
if MARK:
    merge('Lens', 'Lens')
empty('Muzzle', (0, yb + 0.05, R)); empty('Grip', (0, -0.01, -0.02))
finish_dims(); export(os.path.join(OUT, 'marksman.glb' if MARK else 'rifle.glb'))

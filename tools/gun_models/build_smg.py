import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gunlib import *
OUT = os.environ.get('GUN_OUT', os.path.join(os.path.dirname(os.path.abspath(__file__)), 'out'))
reset()
R = 0.068; G = 'Body'; W = 'glow_white'
cuts = [((0.0235, 0.0, 0.085), (0.010, 0.05, 0.012), (0, 0, 0))]
for i in range(5):
    cuts.append(((-0.0235, 0.03 + i * 0.011, 0.062), (0.010, 0.005, 0.02), (0, 0, 0)))
prism(G, [(-0.115, 0.050), (-0.115, 0.098), (-0.09, 0.105), (0.09, 0.105), (0.115, 0.092), (0.115, 0.052), (0.08, 0.044), (-0.095, 0.044)],
      -0.0235, 0.0235, 'YZ', cuts=cuts, name='receiver', bev=0.002)
for i in range(5):
    box('Glow', (-0.0160, 0.03 + i * 0.011, 0.062), (0.0018, 0.0035, 0.016), W, bev=0, seg=1, steel=False, name='slotglow')
for sx in (-1, 1):
    hazard(G, 'YZ', (-0.105, 0.052), 0.075, 0.036, sx * 0.0235, thick=0.0011 * sx, stripe=0.0075, every=2)
    bolts(G, [(sx * 0.0235, -0.105, 0.097), (sx * 0.0235, 0.105, 0.097), (sx * 0.0235, 0.105, 0.056)], 'X', sx, r=0.003)
# top rail + sights
box(G, (0, 0.0, 0.1085), (0.017, 0.2, 0.008), cuts=[((0, -0.085 + i * 0.020, 0.1125), (0.03, 0.007, 0.006), (0, 0, 0)) for i in range(9)], bev=0.0014, name='rail')
prism(G, [(0.085, 0.108), (0.112, 0.108), (0.108, 0.128), (0.095, 0.128)], -0.005, 0.005, 'YZ', bev=0.001, seg=1, name='fsight')
box('Glow', (0, 0.1015, 0.1295), (0.002, 0.002, 0.002), W, bev=0, seg=1, steel=False, name='fdot')
box(G, (0, -0.105, 0.118), (0.015, 0.011, 0.018), bev=0.0012, seg=1, name='rsight')
# grip, guard, trigger
pgrip(G, -0.032, 0.030, 0.048, -0.082, 0.0195, rake=0.016)
guard(G, 0.030, 0.092, 0.050, -0.010)
trigger('Trigger', 0.044, 0.046, hw=0.004)
# side magazine (left): curved-look slab with glowing cell
prism(G, [(-0.010, 0.095), (0.075, 0.095), (0.075, 0.020), (0.060, 0.008), (0.0, 0.008), (-0.010, 0.020)], -0.0485, -0.0245, 'YZ', bev=0.002, name='mag')
box('Core', (-0.0495, 0.0325, 0.052), (0.0025, 0.030, 0.050), W, bev=0, seg=1, steel=False, name='cell')
box(G, (-0.0505, 0.0325, 0.052), (0.0016, 0.040, 0.068), 'steel_worn', bev=0, seg=1, steel=False, name='celframe') if False else None
for i in range(4):
    box(G, (-0.0498, 0.0325, 0.082 - i * 0.0), (0.0, 0.0, 0.0), bev=0) if False else None
box(G, (-0.0505, 0.0325, 0.082), (0.0022, 0.050, 0.004), 'accent_amber', bev=0, seg=1, steel=False, name='magmark')
box(G, (-0.0505, 0.0325, 0.022), (0.0022, 0.050, 0.004), 'steel_worn', bev=0, seg=1, steel=False, name='magplate')
box(G, (-0.036, 0.0325, 0.0975), (0.026, 0.030, 0.008), bev=0.0012, seg=1, name='magneck')
# barrel + vented shroud
prism(G, [(0.115, 0.098), (0.20, 0.092), (0.20, 0.044), (0.115, 0.044)], -0.0205, 0.0205, 'YZ',
      cuts=[((sx * 0.0205, 0.135 + i * 0.016, 0.072), (0.010, 0.008, 0.032), (0, 0, 0)) for sx in (-1, 1) for i in range(4)], bev=0.002, name='shroud')
for i in range(4):
    for sx in (-1, 1):
        box('Glow', (sx * 0.0165, 0.135 + i * 0.016, 0.072), (0.0016, 0.0058, 0.028), W, bev=0, seg=1, steel=False, name='shroudglow')
cyl(G, (0, 0.225, R + 0.0), 0.0105, 0.05, 'Y', seg=16, bev=0.0008, bseg=1, name='barrel')
cyl(G, (0, 0.243, R), 0.0145, 0.022, 'Y', m='steel_worn', seg=16, bev=0.0008, steel=False, name='brake')
tube(G, (0, 0.254, R), 0.0145, 0.0075, 0.004, 'Y', m='gunmetal_dark', seg=16, bev=0)
# foregrip
prism(G, [(0.130, 0.044), (0.180, 0.044), (0.172, -0.036), (0.140, -0.036)], -0.0155, 0.0155, 'YZ', m='polymer_grip', bev=0.0028, name='fore', steel=False)
for i in range(6):
    box(G, (0, 0.1335 + 0.0 - i * 0.0006, 0.030 - i * 0.0105), (0.033, 0.0035, 0.004), 'polymer_grip', bev=0.0008, seg=1, steel=False, name='rib')
# wire stock
for sx in (-1, 1):
    hose(G, [(sx * 0.012, -0.11, 0.095), (sx * 0.016, -0.17, 0.092), (sx * 0.018, -0.17, 0.062), (sx * 0.012, -0.11, 0.056)], r=0.0032, seg=8, per=3, name='wire', m='gunmetal_dark')
box(G, (0, -0.168, 0.077), (0.045, 0.012, 0.050), 'hose_rubber', bev=0.003, name='pad')
box(G, (0, -0.1745, 0.077), (0.030, 0.002, 0.004), 'accent_amber', bev=0, seg=1, steel=False, name='padmark')
merge('Body', 'Body'); merge('Core', 'Core', pivot=(-0.0495, 0.0325, 0.052)); merge('Glow', 'Glow'); merge('Trigger', 'Trigger', pivot=(0, 0.0495, 0.046))
empty('Muzzle', (0, 0.258, R)); empty('Grip', (0, -0.01, -0.02))
finish_dims(); export(os.path.join(OUT, 'smg.glb'))

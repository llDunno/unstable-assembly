import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gunlib import *
OUT = os.environ.get('GUN_OUT', os.path.join(os.path.dirname(os.path.abspath(__file__)), 'out'))
reset()
R = 0.072; G = 'Body'; W = 'glow_white'
# receiver with ejection port + ammo glow strip
cuts = [((0.0285, 0.03, 0.082), (0.012, 0.07, 0.016), (0, 0, 0))]
for sx in (-1, 1):
    for i in range(3):
        cuts.append(((sx * 0.0285, -0.07 + i * 0.012, 0.062), (0.012, 0.006, 0.022), (0, 0, 0)))
prism(G, [(-0.12, 0.045), (-0.12, 0.100), (-0.09, 0.108), (0.11, 0.108), (0.13, 0.095), (0.13, 0.048), (0.07, 0.040), (-0.10, 0.040)],
      -0.0285, 0.0285, 'YZ', cuts=cuts, name='receiver', bev=0.002)
for sx in (-1, 1):
    for i in range(3):
        box('Glow', (sx * 0.0195, -0.07 + i * 0.012, 0.062), (0.0018, 0.0045, 0.018), W, bev=0, seg=1, steel=False, name='slotglow')
    bolts(G, [(sx * 0.0285, -0.105, 0.095), (sx * 0.0285, 0.115, 0.095), (sx * 0.0285, 0.115, 0.055)], 'X', sx, r=0.0034)
    hazard(G, 'YZ', (0.0, 0.050), 0.05, 0.010, sx * 0.0285, thick=0.0012 * sx, stripe=0.006)
# top rail + sights
box(G, (0, 0.0, 0.1125), (0.020, 0.2, 0.010), cuts=[((0, -0.07 + i * 0.022, 0.1175), (0.03, 0.008, 0.008), (0, 0, 0)) for i in range(8)], bev=0.0016, name='rail')
# grip, guard, trigger
pgrip(G, -0.036, 0.034, 0.045, -0.085, 0.0215, rake=0.018)
guard(G, 0.034, 0.100, 0.046, -0.012)
trigger('Trigger', 0.046, 0.044)
# stock
prism(G, [(-0.12, 0.100), (-0.12, 0.050), (-0.30, 0.012), (-0.325, 0.012), (-0.325, 0.108), (-0.30, 0.112), (-0.20, 0.108)], -0.0165, 0.0165, 'YZ',
      m='polymer_grip', bev=0.003, name='stock', steel=False)
box(G, (0, -0.3285, 0.060), (0.036, 0.008, 0.108), 'hose_rubber', bev=0.003, name='butt')
for i in range(5):
    box(G, (0, -0.333, 0.022 + i * 0.020), (0.030, 0.002, 0.004), 'steel_worn', bev=0, seg=1, steel=False, name='buttstrip')
for i in range(7):
    box(G, (0, -0.15 - i * 0.024, 0.0555 + 0.0 - i * 0.0), (0.035, 0.004, 0.003), 'polymer_grip', bev=0.0006, seg=1, steel=False, name='cheekrib') if False else None
bolts(G, [(0.0168, -0.22, 0.075), (-0.0168, -0.22, 0.075)], 'X', 1, r=0.0034) if False else None
# barrel, magazine tube, shroud
cyl(G, (0, 0.38, R), 0.0145, 0.52, 'Y', seg=20, bev=0.001, bseg=1, name='barrel')
cyl(G, (0, 0.32, 0.040), 0.0125, 0.40, 'Y', seg=16, bev=0.001, bseg=1, name='magtube')
cyl(G, (0, 0.61, R), 0.019, 0.04, 'Y', m='steel_worn', seg=20, bev=0.001, steel=False, name='muzzle')
tube(G, (0, 0.635, R), 0.019, 0.0125, 0.012, 'Y', m='steel_worn', seg=20, bev=0, steel=False, name='crown')
cyl('Glow', (0, 0.6035, R), 0.0205, 0.004, 'Y', m=W, seg=20, bev=0, name='muzzlering') if False else None
cyl(G, (0, 0.11, 0.056), 0.023, 0.05, 'Y', seg=20, bev=0.0016, bseg=1, name='barrelblock')
tube(G, (0, 0.36, R), 0.022, 0.0155, 0.20, 'Y', seg=20, bev=0.001, name='shroud')
for i in range(5):
    tube(G, (0, 0.28 + i * 0.045, R), 0.0245, 0.0155, 0.008, 'Y', m='steel_worn', seg=20, bev=0.0006, steel=False, name='shroudband')
box(G, (0, 0.60, R + 0.0225), (0.004, 0.012, 0.008), 'steel_worn', bev=0.0006, seg=1, steel=False, name='bead')
box('Glow', (0, 0.60, R + 0.0275), (0.0025, 0.0025, 0.0025), W, bev=0, seg=1, steel=False, name='beaddot')
cyl(G, (0, 0.526, 0.040), 0.0165, 0.012, 'Y', seg=16, bev=0.001, bseg=1, name='magcap')
box(G, (0, 0.526, 0.0575), (0.005, 0.012, 0.012), bev=0.001, seg=1, name='magclamp')
hose(G, [(0.026, -0.10, 0.060), (0.036, -0.05, 0.050), (0.036, 0.06, 0.046), (0.022, 0.12, 0.046)], r=0.0035, seg=8, per=6, name='hose')
# pump forend (slides)
prism('Pump', [(0.20, 0.022), (0.20, 0.066), (0.215, 0.074), (0.32, 0.074), (0.335, 0.066), (0.335, 0.022), (0.32, 0.014), (0.215, 0.014)], -0.0295, 0.0295, 'YZ',
      m='polymer_grip', bev=0.004, name='forend', steel=False)
for i in range(9):
    for sx in (-1, 1):
        box('Pump', (sx * 0.0305, 0.222 + i * 0.012, 0.044), (0.003, 0.0045, 0.040), 'gunmetal_dark', bev=0.0006, seg=1, steel=False, name='pumprib')
box('Pump', (0, 0.2675, 0.0745), (0.035, 0.12, 0.004), 'accent_amber', bev=0.001, seg=1, steel=False, name='pumpstripe') if False else None
box('Glow', (0, 0.2675, 0.0755), (0.012, 0.09, 0.0014), W, bev=0, seg=1, steel=False, name='pumpglow') if False else None
for sx in (-1, 1):
    tube('Pump', (sx * 0.0, 0.2675, 0.040), 0.0, 0.0, 0.0, 'Y') if False else None
box('Pump', (0, 0.2675, 0.019), (0.030, 0.138, 0.004), 'steel_worn', bev=0.0006, seg=1, steel=False, name='pumpplate')
# core: the shell chamber glow in the receiver front (visible through ejection port)
cyl('Core', (0, 0.03, 0.085), 0.007, 0.06, 'Y', m=W, seg=12, bev=0, name='chamber')
merge('Body', 'Body'); merge('Core', 'Core', pivot=(0, 0.03, 0.085)); merge('Glow', 'Glow')
merge('Pump', 'Pump', pivot=(0, 0.2675, 0.04)); merge('Trigger', 'Trigger', pivot=(0, 0.0515, 0.044))
empty('Muzzle', (0, 0.642, R)); empty('Grip', (0, -0.012, -0.02))
finish_dims(); export(os.path.join(OUT, 'shotgun.glb'))

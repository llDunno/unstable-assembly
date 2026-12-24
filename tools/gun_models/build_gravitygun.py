import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gunlib import *

OUT = os.environ.get('GUN_OUT', os.path.join(os.path.dirname(os.path.abspath(__file__)), 'out'))
reset()
R = 0.09
G = 'Body'
O = 'glow_orange'

# ---- rear receiver with horizontal heat slots
cuts = []
for sx in (-1, 1):
    for i in range(4):
        cuts.append(((sx * 0.034, -0.115, 0.066 + i * 0.0155), (0.020, 0.07, 0.008), (0, 0, 0)))
prism(G, [(-0.20, 0.058), (-0.20, 0.118), (-0.175, 0.135), (0.065, 0.135), (0.09, 0.118), (0.09, 0.062), (0.05, 0.045), (-0.17, 0.045)],
      -0.034, 0.034, 'YZ', cuts=cuts, name='receiver', bev=0.0022)
for sx in (-1, 1):
    for i in range(4):
        box('Glow', (sx * 0.0247, -0.115, 0.066 + i * 0.0155), (0.0018, 0.062, 0.0065), O, bev=0, seg=1, steel=False, name='slotglow')
    bolts(G, [(sx * 0.034, -0.185, 0.125), (sx * 0.034, -0.185, 0.056), (sx * 0.034, 0.055, 0.125), (sx * 0.034, 0.075, 0.07)], 'X', sx)
    hazard(G, 'YZ', (-0.035, 0.049), 0.05, 0.011, sx * 0.034, thick=0.0012 * sx, stripe=0.0065)

# ---- rear face: gauge bars + hazard
for i in range(5):
    box('Glow', (0, -0.2007, 0.066 + i * 0.0125), (0.04, 0.0025, 0.007), O if i < 4 else 'glow_orange', bev=0, seg=1, steel=False, name='gauge')
box(G, (0, -0.2012, 0.0925), (0.052, 0.002, 0.075), 'steel_worn', bev=0, seg=1, steel=False, name='gaugeframe') if False else None
hazard(G, 'XZ', (-0.030, 0.124), 0.06, 0.009, -0.200, thick=-0.0012, stripe=0.0065)

# ---- top rail
box(G, (0, -0.06, 0.141), (0.030, 0.2, 0.012), cuts=[((0, -0.14 + i * 0.027, 0.1475), (0.04, 0.009, 0.01), (0, 0, 0)) for i in range(7)], name='rail', bev=0.002)
prism(G, [(-0.19, 0.134), (-0.17, 0.134), (-0.168, 0.158), (-0.19, 0.158)], -0.011, 0.011, 'YZ', bev=0.0015, seg=1, name='rearsight')

# ---- grip + guard + trigger
prism(G, [(-0.048, 0.048), (0.036, 0.048), (0.024, -0.10), (-0.064, -0.10)], -0.023, 0.023, 'YZ', m='polymer_grip', bev=0.003, name='grip', steel=False)
for i in range(11):
    z = 0.034 - i * 0.0125
    t = (0.048 - z) / 0.148
    box(G, (0, -0.048 - 0.016 * t - 0.001, z), (0.048, 0.0035, 0.0045), 'polymer_grip', bev=0.0009, seg=1, steel=False, name='rib')
    box(G, (0, 0.036 - 0.012 * t + 0.001, z), (0.048, 0.0035, 0.0045), 'polymer_grip', bev=0.0009, seg=1, steel=False, name='rib')
box(G, (0, -0.0225, -0.104), (0.054, 0.092, 0.012), bev=0.003, name='basecap')
for sx in (-1, 1):
    box(G, (sx * 0.0237, -0.014, -0.025), (0.0025, 0.034, 0.08), 'steel_worn', rot=(-4.5, 0, 0), bev=0.0012, seg=1, steel=False, name='inlay')
prism(G, [(0.024, -0.012), (0.100, -0.012), (0.100, 0.050), (0.088, 0.050), (0.088, 0.0), (0.024, 0.0)], -0.0065, 0.0065, 'YZ', bev=0.0016, seg=1, name='guard')
prism('Trigger', [(0.042, 0.046), (0.054, 0.046), (0.052, 0.024), (0.045, 0.002), (0.038, 0.004), (0.045, 0.024)], -0.005, 0.005, 'YZ',
      m='accent_amber', bev=0.0012, seg=1, steel=False, name='trigger')

# ---- energy drum: two end discs, four struts, glowing core
for y in (0.077, 0.208):
    cyl(G, (0, y, R), 0.058, 0.014, 'Y', seg=32, bev=0.0016, bseg=2, name='drumdisc')
for k in range(4):
    a = RAD(45 + 90 * k)
    c = (0.047 * math.cos(a), 0.1425, R + 0.047 * math.sin(a))
    box(G, c, (0.013, 0.135, 0.013), 'steel_worn', rot=(0, -math.degrees(a) + 0, 0), bev=0.0012, seg=1, steel=False, name='strut')
cyl(G, (0, 0.1425, R), 0.0365, 0.006, 'Y', m='steel_worn', seg=28, bev=0.0008, steel=False, name='bandA')
cyl('Core', (0, 0.1425, R), 0.031, 0.118, 'Y', m=O, seg=24, bev=0, name='corecyl')
for y in (0.086, 0.199):
    cyl('Core', (0, y, R), 0.036, 0.006, 'Y', m=O, seg=24, bev=0, name='corecap')
box(G, (0, 0.0425, R + 0.005), (0.03, 0.03, 0.01), name='drumjoin') if False else None
cyl(G, (0, 0.077, R + 0.050), 0.0, 0.0, 'Y', seg=3, bev=0, name='x').name if False else None
bolts(G, [(0.0, 0.2155, R + 0.052)], 'Y', 1, r=0.003)
for k in range(6):
    a = RAD(30 + 60 * k)
    bolt(G, (0.051 * math.cos(a), 0.2165, R + 0.051 * math.sin(a)), 'Y', 1, r=0.0028)

# ---- cone shroud with rings
cyl(G, (0, 0.27, R), 0.046, 0.10, 'Y', r2=0.032, seg=28, bev=0.0016, bseg=1, name='cone')
tube(G, (0, 0.2285, R), 0.054, 0.0, 0.007, 'Y', m='steel_worn', seg=28, bev=0.001, steel=False) if False else cyl(G, (0, 0.2275, R), 0.0505, 0.009, 'Y', m='steel_worn', seg=28, bev=0.0011, steel=False, name='conecollar')
for i, y in enumerate((0.245, 0.27, 0.295)):
    r = 0.046 - 0.014 * (y - 0.22) / 0.10
    tube(G, (0, y, R), r + 0.0032, r - 0.004, 0.007, 'Y', seg=28, bev=0.0009, name='conering')
cyl(G, (0, 0.319, R), 0.044, 0.014, 'Y', seg=28, bev=0.0016, bseg=2, name='clawbase')
bolts(G, [(0.0, 0.3265, R + 0.0415)], 'Z', 1, r=0.0028)

# ---- coil rings with staggered lugs (spin around Y)
for i, y in enumerate((0.337, 0.357, 0.377)):
    ring('Coils', (0, y, R), 0.0295, 0.0048, 'Y', m=O, seg=20, mseg=6, name='coil')
    for j in range(6):
        a = RAD(60 * j + 20 * i)
        box('Coils', (0.0295 * math.cos(a), y, R + 0.0295 * math.sin(a)), (0.009, 0.007, 0.009), 'steel_worn', rot=(0, -math.degrees(a), 0), bev=0.0008, seg=1, steel=False, name='lug')
cyl('Coils', (0, 0.331, R), 0.0245, 0.012, 'Y', m='steel_worn', seg=20, bev=0, name='coilhub', steel=False)

# ---- front glow core between claws
sphere('Glow', (0, 0.40, R), 0.0145, O, seg=16, ring=8, name='frontglow')

# ---- fore-grip pump
cyl(G, (0, 0.15, 0.004), 0.021, 0.095, 'Y', m='polymer_grip', seg=20, bev=0.002, bseg=1, steel=False, name='pump')
for i in range(6):
    cyl(G, (0, 0.112 + i * 0.0155, 0.004), 0.0235, 0.0045, 'Y', m='polymer_grip', seg=16, bev=0.0007, steel=False, name='pumprib')
box(G, (0, 0.15, 0.027), (0.024, 0.06, 0.016), bev=0.0018, seg=1, name='pumpbracket')
cyl(G, (0, 0.2025, 0.004), 0.023, 0.010, 'Y', m='accent_amber', seg=20, bev=0.001, steel=False, name='pumpcap')

# ---- hose
hose(G, [(0.034, -0.19, 0.075), (0.047, -0.13, 0.062), (0.047, -0.03, 0.06), (0.047, 0.05, 0.072), (0.052, 0.085, 0.090), (0.052, 0.100, R)], r=0.0048, seg=8, per=7, name='hose')
for (x, y, z) in [(0.047, -0.1, 0.061), (0.047, 0.01, 0.063)]:
    box(G, (x, y, z), (0.0125, 0.008, 0.0125), 'steel_worn', bev=0.0012, seg=1, steel=False, name='clamp')

# ---- claws
HY, HR = 0.326, 0.041
root = empty('Prongs', (0, HY, R))
for k, th in enumerate((90, 210, 330)):
    prof = [(0.032, 0), (0.050, 0), (0.050, 0.04), (0.045, 0.095), (0.028, 0.134), (0.0195, 0.134), (0.0215, 0.112), (0.032, 0.07)]
    prof = [(x - HR, y) for (x, y) in prof]
    parts = [prism(None, prof, -0.0135, 0.0135, 'XY', bev=0.0018, seg=1, name='claw', group_obj=False),
             box(None, (0.0318 - HR - 0.0004, 0.052, 0), (0.0016, 0.07, 0.010), O, bev=0, seg=1, steel=False, name='clawglow', group_obj=False),
             box(None, (0.0505 - HR, 0.014, 0), (0.0016, 0.02, 0.012), 'accent_amber', bev=0, seg=1, steel=False, name='mark', group_obj=False)]
    ob = merge(None, 'Prong_%d' % k, objs=parts)
    t = RAD(th)
    ob.rotation_euler = (0, t, 0)
    ob.location = (HR * math.cos(t), HY, R - HR * math.sin(t))
    ob.parent = root
    ob.matrix_parent_inverse = root.matrix_world.inverted()

merge('Body', 'Body')
merge('Core', 'Core', pivot=(0, 0.1425, R))
merge('Glow', 'Glow')
merge('Coils', 'Coils', pivot=(0, 0.357, R))
merge('Trigger', 'Trigger', pivot=(0, 0.048, 0.046))
empty('Muzzle', (0, 0.46, R))
empty('Grip', (0, -0.014, -0.025))
finish_dims()
export(os.path.join(OUT, 'gravitygun.glb'))

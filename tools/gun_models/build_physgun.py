import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gunlib import *

OUT = os.environ.get('GUN_OUT', os.path.join(os.path.dirname(os.path.abspath(__file__)), 'out'))
reset()
R = 0.088          # barrel axis height
G = 'Body'

# ---- receiver (side-profile prism) with side vent slots that reveal glowing plates
cuts = []
for sx in (-1, 1):
    for i in range(5):
        cuts.append(((sx * 0.030, -0.105 + i * 0.0145, 0.092), (0.020, 0.0085, 0.05), (0, 0, 0)))
prism(G, [(-0.125, 0.05), (0.125, 0.05), (0.138, 0.065), (0.138, 0.108), (0.115, 0.132), (-0.085, 0.132), (-0.125, 0.112)],
      -0.030, 0.030, 'YZ', cuts=cuts, name='receiver')
for sx in (-1, 1):
    for i in range(5):
        box('Glow', (sx * 0.0207, -0.105 + i * 0.0145, 0.092), (0.0018, 0.0066, 0.044), 'glow_cyan', bev=0, seg=1, steel=False, name='ventglow')

# ---- top spine with cross vents
spine_cuts = [((0, -0.07 + i * 0.026, 0.1425), (0.05, 0.009, 0.01), (0, 0, 0)) for i in range(5)]
box(G, (0, -0.01, 0.1385), (0.034, 0.17, 0.013), cuts=spine_cuts, name='spine', bev=0.002)
box(G, (0, 0.105, 0.1385), (0.012, 0.03, 0.012), 'steel_worn', bev=0.0015, seg=1, name='sight', steel=False)

# ---- side access plates + bolts
for sx in (-1, 1):
    box(G, (sx * 0.0305, 0.045, 0.098), (0.003, 0.058, 0.032), 'gunmetal_dark', bev=0.0015, seg=1, name='plate')
    bolts(G, [(sx * 0.032, 0.02, 0.109), (sx * 0.032, 0.07, 0.109), (sx * 0.032, 0.02, 0.087), (sx * 0.032, 0.07, 0.087)], 'X', sx)
    hazard(G, 'YZ', (0.085, 0.060), 0.045, 0.014, sx * 0.030, thick=0.0012 * sx, stripe=0.0065)
    bolts(G, [(sx * 0.030, 0.080, 0.058), (sx * 0.030, 0.125, 0.058)], 'X', sx, r=0.0035)

# ---- grip (polymer) with ribs, steel side inserts, base cap
prism(G, [(-0.044, 0.056), (0.030, 0.056), (0.019, -0.095), (-0.060, -0.095)], -0.0215, 0.0215, 'YZ',
      m='polymer_grip', bev=0.003, name='grip', steel=False)
for i in range(11):
    z = 0.040 - i * 0.0125
    yb = -0.044 + (-0.016) * ((0.056 - z) / 0.151)
    box(G, (0, yb - 0.001, z), (0.046, 0.0035, 0.0045), 'polymer_grip', bev=0.0009, seg=1, steel=False, name='rib')
    yf = 0.030 - 0.011 * ((0.056 - z) / 0.151)
    box(G, (0, yf + 0.001, z), (0.046, 0.0035, 0.0045), 'polymer_grip', bev=0.0009, seg=1, steel=False, name='rib')
for sx in (-1, 1):
    box(G, (sx * 0.0222, -0.012, -0.02), (0.0025, 0.036, 0.085), 'steel_worn', rot=(-4.5, 0, 0), bev=0.0012, seg=1, steel=False, name='inlay')
    bolts(G, [(sx * 0.0235, -0.012, 0.012), (sx * 0.0235, -0.021, -0.05)], 'X', sx, r=0.0035)
box(G, (0, -0.0305, -0.099), (0.05, 0.088, 0.012), bev=0.003, name='basecap')


# ---- trigger guard
prism(G, [(0.018, -0.012), (0.085, -0.012), (0.085, 0.056), (0.073, 0.056), (0.073, 0.0), (0.018, 0.0)], -0.0065, 0.0065, 'YZ', bev=0.0016, seg=1, name='guard')

# ---- rear power cell housing + glowing cell window
battery_cuts = [((0, -0.158, R + 0.036), (0.030, 0.056, 0.03), (0, 0, 0))]
cyl(G, (0, -0.158, R), 0.034, 0.075, 'Y', seg=28, bev=0.0022, bseg=2, cuts=battery_cuts, name='battery', steel=True)
tube(G, (0, -0.196, R), 0.037, 0.0, 0.010, 'Y', seg=28, name='endcap', m='steel_worn', bev=0.0015) if False else cyl(G, (0, -0.1965, R), 0.0365, 0.010, 'Y', m='steel_worn', seg=28, bev=0.0015, steel=False, name='endcap')
cyl(G, (0, -0.128, R), 0.0355, 0.0035, 'Y', m='accent_amber', seg=28, bev=0.001, steel=False, name='amberband')
cyl('Glow', (0, -0.158, R + 0.017), 0.0105, 0.050, 'Y', m='glow_cyan', seg=14, bev=0, name='cell')
for yy in (-0.176, -0.14):
    box(G, (0, yy, R + 0.0235), (0.027, 0.0045, 0.0045), bev=0.001, seg=1, name='cellbar')
cyl(G, (0, -0.2035, R), 0.025, 0.004, 'Y', seg=24, bev=0.001, bseg=1, name='dish')
cyl('Glow', (0, -0.2065, R), 0.0085, 0.003, 'Y', m='glow_cyan', seg=16, bev=0, name='dot')
for i in range(6):
    a = 2*math.pi*i/6
    bolt(G, (0.0315*math.cos(a), -0.2015, R + 0.0315*math.sin(a)), 'Y', -1, r=0.0034)

# ---- hoses along the right and left side
hose(G, [(0.0, -0.19, 0.070), (0.040, -0.15, 0.064), (0.0405, -0.07, 0.063), (0.0405, 0.04, 0.066), (0.038, 0.115, 0.074), (0.026, 0.150, 0.088), (0.014, 0.17, R)],
     r=0.0048, seg=8, per=7, name='hose_r')
hose(G, [(0.0, -0.19, 0.105), (-0.038, -0.15, 0.108), (-0.0395, -0.06, 0.112), (-0.037, 0.05, 0.116), (-0.032, 0.12, 0.116), (-0.020, 0.15, 0.104), (-0.014, 0.17, R)],
     r=0.0035, seg=8, per=7, name='hose_l')
for (x, y, z) in [(0.0405, -0.10, 0.063), (0.0405, 0.02, 0.0655), (-0.0395, -0.10, 0.1125), (-0.0375, 0.03, 0.1155)]:
    box(G, (x, y, z), (0.0125, 0.008, 0.0125), 'steel_worn', bev=0.0012, seg=1, steel=False, name='clamp')

# ---- nose, coil sleeve, rings
cyl(G, (0, 0.158, R), 0.031, 0.050, 'Y', seg=28, bev=0.002, bseg=2, name='nose')
cyl(G, (0, 0.2475, R), 0.0185, 0.145, 'Y', seg=24, bev=0.001, bseg=1, name='sleeve')
tube(G, (0, 0.188, R), 0.027, 0.0, 0.010, 'Y', m='steel_worn', seg=28, bev=0.0012) if False else cyl(G, (0, 0.188, R), 0.0265, 0.010, 'Y', m='steel_worn', seg=28, bev=0.0012, steel=False, name='collar')
for i, y in enumerate((0.208, 0.238, 0.268)):
    ring('Glow', (0, y, R), 0.0195, 0.0058, 'Y', m='glow_cyan', seg=24, mseg=8, name='coil')
    cyl(G, (0, y + 0.015, R), 0.0225, 0.007, 'Y', seg=24, bev=0.0012, bseg=1, name='spacer')
cyl(G, (0, 0.2965, R), 0.029, 0.014, 'Y', seg=28, bev=0.0018, bseg=2, name='prongbase')
bolts(G, [(0.0, 0.1815, R + 0.0285)], 'Z', 1, r=0.003)

# ---- core (energy slug) between the prongs
cyl('Core', (0, 0.350, R), 0.0112, 0.10, 'Y', m='glow_cyan', seg=16, bev=0, name='corecyl')
sphere('Core', (0, 0.400, R), 0.0112, 'glow_cyan', seg=16, ring=8, name='coretip')
cyl('Core', (0, 0.304, R), 0.0165, 0.012, 'Y', m='glow_cyan', seg=16, bev=0, name='corebase')

# ---- trigger
prism('Trigger', [(0.035, 0.050), (0.047, 0.050), (0.0455, 0.028), (0.039, 0.004), (0.0325, 0.006), (0.0385, 0.028)], -0.005, 0.005, 'YZ',
      m='accent_amber', bev=0.0012, seg=1, steel=False, name='trigger')

# ---- prongs (4 hinged claws, children of an empty at the hinge ring)
HY = 0.3095
HR = 0.0225
prongs_root = empty('Prongs', (0, HY, R))
claws = []
for k in range(4):
    th = 45 + 90 * k
    parts = []
    prof = [(0.015, 0), (0.030, 0), (0.030, 0.045), (0.027, 0.085), (0.016, 0.105), (0.010, 0.105), (0.010, 0.09), (0.0148, 0.06)]
    prof = [(x - HR, y) for (x, y) in prof]
    parts.append(prism(None, prof, -0.0075, 0.0075, 'XY', m='gunmetal_dark', bev=0.0016, seg=1, name='claw', group_obj=False))
    parts.append(box(None, (0.0148 - HR - 0.0004, 0.046, 0), (0.0016, 0.058, 0.006), 'glow_cyan', bev=0, seg=1, steel=False, name='clawglow', group_obj=False))
    parts.append(box(None, (0.0305 - HR, 0.012, 0), (0.0015, 0.016, 0.0095), 'accent_amber', bev=0, seg=1, steel=False, name='clawmark', group_obj=False))
    ob = merge(None, 'Prong_%d' % k, objs=parts)
    t = RAD(th)
    ob.rotation_euler = (0, t, 0)
    ob.location = (HR * math.cos(t), HY, R - HR * math.sin(t))
    ob.parent = prongs_root
    ob.matrix_parent_inverse = prongs_root.matrix_world.inverted()
    # parent inverse computed after transform: re-apply so world pose is unchanged
    claws.append(ob)

merge('Body', 'Body')
merge('Core', 'Core', pivot=(0, 0.350, R))
merge('Glow', 'Glow')
merge('Trigger', 'Trigger', pivot=(0, 0.041, 0.048))
empty('Muzzle', (0, 0.415, R))
empty('Grip', (0, -0.012, -0.02))
finish_dims()
export(os.path.join(OUT, 'physgun.glb'))

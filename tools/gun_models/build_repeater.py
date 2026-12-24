import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gunlib import *

OUT = os.environ.get('GUN_OUT', os.path.join(os.path.dirname(os.path.abspath(__file__)), 'out'))
reset()
R = 0.085
G = 'Body'
W = 'glow_white'

# ---- receiver with ejection/vent slots (glow behind)
cuts = []
for sx in (-1, 1):
    for i in range(4):
        cuts.append(((sx * 0.0255, -0.085 + i * 0.0125, 0.103), (0.018, 0.0068, 0.032), (0, 0, 0)))
prism(G, [(-0.14, 0.055), (-0.14, 0.118), (-0.115, 0.128), (0.07, 0.128), (0.092, 0.115), (0.092, 0.058), (0.06, 0.046), (-0.10, 0.046)],
      -0.0255, 0.0255, 'YZ', cuts=cuts, name='receiver', bev=0.002)
for sx in (-1, 1):
    for i in range(4):
        box('Glow', (sx * 0.0172, -0.085 + i * 0.0125, 0.103), (0.0018, 0.0054, 0.028), W, bev=0, seg=1, steel=False, name='slotglow')
    bolts(G, [(sx * 0.0255, -0.125, 0.118), (sx * 0.0255, -0.125, 0.064), (sx * 0.0255, 0.075, 0.108), (sx * 0.0255, 0.075, 0.066)], 'X', sx, r=0.0034)
    hazard(G, 'YZ', (-0.030, 0.062), 0.050, 0.010, sx * 0.0255, thick=0.0012 * sx, stripe=0.0058)

# ---- top: carry rail with sight posts
box(G, (0, -0.02, 0.1345), (0.024, 0.18, 0.011), cuts=[((0, -0.095 + i * 0.024, 0.140), (0.04, 0.008, 0.009), (0, 0, 0)) for i in range(7)], name='rail', bev=0.0018)
prism(G, [(0.045, 0.128), (0.075, 0.128), (0.072, 0.152), (0.060, 0.152)], -0.0055, 0.0055, 'YZ', bev=0.0012, seg=1, name='fsight')
box(G, (0, -0.120, 0.138), (0.020, 0.012, 0.020), bev=0.0014, seg=1, name='rsight')
box('Glow', (0, 0.0675, 0.1485), (0.0025, 0.0025, 0.0025), W, bev=0, seg=1, steel=False, name='fdot')

# ---- grip, guard, trigger
prism(G, [(-0.040, 0.050), (0.030, 0.050), (0.020, -0.098), (-0.056, -0.098)], -0.0205, 0.0205, 'YZ', m='polymer_grip', bev=0.003, name='grip', steel=False)
for i in range(10):
    z = 0.036 - i * 0.0125
    t = (0.050 - z) / 0.148
    box(G, (0, -0.040 - 0.016 * t - 0.001, z), (0.043, 0.0035, 0.0045), 'polymer_grip', bev=0.0009, seg=1, steel=False, name='rib')
    box(G, (0, 0.030 - 0.010 * t + 0.001, z), (0.043, 0.0035, 0.0045), 'polymer_grip', bev=0.0009, seg=1, steel=False, name='rib')
box(G, (0, -0.0185, -0.1025), (0.048, 0.084, 0.011), bev=0.003, name='basecap')
prism(G, [(0.022, -0.012), (0.082, -0.012), (0.082, 0.052), (0.071, 0.052), (0.071, -0.001), (0.022, -0.001)], -0.0062, 0.0062, 'YZ', bev=0.0015, seg=1, name='guard')
prism('Trigger', [(0.038, 0.047), (0.049, 0.047), (0.047, 0.026), (0.041, 0.005), (0.034, 0.007), (0.040, 0.026)], -0.0048, 0.0048, 'YZ',
      m='accent_amber', bev=0.0011, seg=1, steel=False, name='trigger')

# ---- stock
prism(G, [(-0.14, 0.112), (-0.14, 0.060), (-0.165, 0.014), (-0.188, 0.014), (-0.188, 0.115), (-0.165, 0.120)], -0.0135, 0.0135, 'YZ',
      m='polymer_grip', bev=0.003, name='stock', steel=False,
      cuts=[((0, -0.158, 0.080), (0.05, 0.016, 0.034), (0, 0, 0))])
box(G, (0, -0.1915, 0.066), (0.030, 0.008, 0.106), 'hose_rubber', bev=0.003, name='buttpad')
for i in range(4):
    box(G, (0, -0.1957, 0.040 + i * 0.020), (0.026, 0.002, 0.004), 'steel_worn', bev=0, seg=1, steel=False, name='padstrip')

# ---- drum magazine under the receiver front (axis along X, glowing cells between two side discs)
DC = (0.0, 0.083, 0.017)
for sx in (-1, 1):
    cyl(G, (sx * 0.0215, DC[1], DC[2]), 0.0445, 0.011, 'X', seg=32, bev=0.0016, bseg=2, name='drumdisc')
    cyl(G, (sx * 0.0278, DC[1], DC[2]), 0.016, 0.003, 'X', m='steel_worn', seg=20, bev=0.0005, steel=False, name='drumhub')
    for k in range(8):
        a = RAD(22.5 + 45 * k)
        bolt(G, (sx * 0.0272, DC[1] + 0.0345 * math.cos(a), DC[2] + 0.0345 * math.sin(a)), 'X', sx, r=0.0022, h=0.0018)
cyl('Core', DC, 0.0405, 0.032, 'X', m=W, seg=32, bev=0, name='drumcore')
for k in range(8):
    a = RAD(45 * k)
    box(G, (0, DC[1] + 0.0415 * math.cos(a), DC[2] + 0.0415 * math.sin(a)), (0.034, 0.006, 0.006), 'gunmetal_dark', rot=(math.degrees(a) , 0, 0), bev=0.0008, seg=1, name='drumrib')
box(G, (0, 0.083, 0.047), (0.030, 0.046, 0.012), bev=0.0015, seg=1, name='drummount')

# ---- barrel housing + fore-grip
cyl(G, (0, 0.108, R), 0.0295, 0.034, 'Y', seg=28, bev=0.002, bseg=2, name='housing')
cyl(G, (0, 0.128, R), 0.0325, 0.008, 'Y', m='steel_worn', seg=28, bev=0.0012, steel=False, name='housingcollar')
ring('Glow', (0, 0.1255, R), 0.0285, 0.0034, 'Y', m=W, seg=28, mseg=6, name='housingring') if False else None
prism(G, [(0.136, 0.052), (0.182, 0.052), (0.176, -0.04), (0.146, -0.04)], -0.0155, 0.0155, 'YZ', m='polymer_grip', bev=0.003, name='foregrip', steel=False)
for i in range(5):
    box(G, (0, 0.135 + 0.0 + i * -0.0003, 0.040 - i * 0.0155 - 0.0), (0.033, 0.0035, 0.0045), 'polymer_grip', bev=0.0009, seg=1, steel=False, name='rib') if False else None
box(G, (0, 0.159, -0.043), (0.034, 0.034, 0.008), bev=0.002, seg=1, name='foregripcap')
box(G, (0, 0.159, 0.062), (0.026, 0.044, 0.016), bev=0.002, seg=1, name='foregripmount')
hose(G, [(0.024, 0.058, 0.0), (0.050, 0.06, 0.038), (0.040, 0.020, 0.078), (0.0275, -0.004, 0.095)], r=0.004, seg=8, per=6, name='feed')

# ---- spinning 3-barrel cluster
BY = 0.205
for k in range(3):
    a = RAD(90 + 120 * k)
    bx, bz = 0.0175 * math.cos(a), R + 0.0175 * math.sin(a)
    tube('Barrel', (bx, 0.209, bz), 0.0085, 0.0052, 0.188, 'Y', seg=16, bev=0.0008, name='bar')
    tube('Barrel', (bx, 0.3025, bz), 0.0098, 0.0052, 0.008, 'Y', m='steel_worn', seg=16, bev=0.0006, steel=False, name='baromuzzle')
cyl('Barrel', (0, 0.209, R), 0.0105, 0.188, 'Y', seg=16, bev=0.0006, name='barrod')
for y in (0.17, 0.24):
    cyl('Barrel', (0, y, R), 0.0285, 0.010, 'Y', seg=30, bev=0.0014, bseg=1, name='barclamp')
cyl('Barrel', (0, 0.1405, R), 0.0285, 0.010, 'Y', m='steel_worn', seg=30, bev=0.001, steel=False, name='barrear')
ring('Barrel', (0, 0.205, R), 0.0215, 0.0026, 'Y', m=W, seg=30, mseg=6, name='barglow') if False else None
for k in range(3):
    a = RAD(90 + 120 * k)
    box('Barrel', (0.0285 * math.cos(a), 0.17, R + 0.0285 * math.sin(a)), (0.004, 0.010, 0.004), 'accent_amber', bev=0, seg=1, steel=False, name='clampmark') if False else None
box('Barrel', (0.0, 0.17, R + 0.0286), (0.012, 0.0102, 0.003), 'accent_amber', bev=0, seg=1, steel=False, name='clampmark')

# ---- glow ring on the housing and ammo bars on the receiver top-rear
ring('Glow', (0, 0.1355, R), 0.0295, 0.0022, 'Y', m=W, seg=30, mseg=6, name='housingring')
for i in range(5):
    box('Glow', (0.0, -0.095 + 0.0 + i * 0.0, 0.1295 + 0.0), (0.0, 0.0, 0.0), W, bev=0, seg=1, steel=False, name='nop') if False else None
for i in range(6):
    box('Glow', (0.0, -0.095 + i * 0.011, 0.1272), (0.011, 0.006, 0.0012), W if i < 5 else 'glow_amber', bev=0, seg=1, steel=False, name='ammobar')

merge('Body', 'Body')
merge('Core', 'Core', pivot=DC)
merge('Glow', 'Glow')
merge('Barrel', 'Barrel', pivot=(0, 0.215, R))
merge('Trigger', 'Trigger', pivot=(0, 0.0435, 0.047))
empty('Muzzle', (0, 0.307, R))
empty('Grip', (0, -0.01, -0.02))
finish_dims()
export(os.path.join(OUT, 'repeater.glb'))

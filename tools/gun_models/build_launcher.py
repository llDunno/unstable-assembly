import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gunlib import *
OUT = os.environ.get('GUN_OUT', os.path.join(os.path.dirname(os.path.abspath(__file__)), 'out'))
reset()
R = 0.075; G = 'Body'; W = 'glow_white'; A = 'glow_amber'
# frame above the drum
prism(G, [(-0.14, 0.050), (-0.14, 0.108), (-0.10, 0.126), (0.14, 0.126), (0.16, 0.110), (0.16, 0.052), (0.10, 0.044), (-0.12, 0.044)],
      -0.034, 0.034, 'YZ', name='frame', bev=0.0025,
      cuts=[((sx * 0.034, -0.07 + i * 0.014, 0.088), (0.014, 0.007, 0.034), (0, 0, 0)) for sx in (-1, 1) for i in range(4)])
for sx in (-1, 1):
    for i in range(4):
        box('Glow', (sx * 0.0245, -0.07 + i * 0.014, 0.088), (0.0018, 0.0056, 0.030), A, bev=0, seg=1, steel=False, name='slotglow')
    hazard(G, 'YZ', (0.04, 0.058), 0.075, 0.012, sx * 0.034, thick=0.0013 * sx, stripe=0.007)
    bolts(G, [(sx * 0.034, -0.125, 0.118), (sx * 0.034, 0.145, 0.118), (sx * 0.034, 0.145, 0.060), (sx * 0.034, -0.125, 0.060)], 'X', sx, r=0.004)
# drum (revolves about Y): 6 chambers
DY = 0.03
drum_cuts = []
for k in range(6):
    a = RAD(60 * k)
    drum_cuts.append(((0.037 * math.cos(a), DY, R - 0.008 + 0.037 * math.sin(a)), (0.0165, 0.2, 0.0165), (0, 0, 0)))
cyl('Drum', (0, DY, R - 0.008), 0.062, 0.12, 'Y', seg=36, bev=0.0016, bseg=1, name='drum', cuts=drum_cuts)
for k in range(6):
    a = RAD(60 * k)
    tube('Drum', (0.037 * math.cos(a), DY + 0.0, R - 0.008 + 0.037 * math.sin(a)), 0.0135, 0.0085, 0.122, 'Y', m='steel_worn', seg=14, bev=0.0006, steel=False, name='chamber')
cyl('Drum', (0, DY - 0.061, R - 0.008), 0.026, 0.006, 'Y', m='steel_worn', seg=20, bev=0, steel=False, name='drumhubR')
cyl('Drum', (0, DY + 0.061, R - 0.008), 0.026, 0.006, 'Y', m='steel_worn', seg=20, bev=0, steel=False, name='drumhubF')
for k in range(6):
    a = RAD(30 + 60 * k)
    bolt('Drum', (0.055 * math.cos(a), DY + 0.06, R - 0.008 + 0.055 * math.sin(a)), 'Y', 1, r=0.0032, h=0.002)
cyl('Core', (0, DY, R - 0.008), 0.028, 0.10, 'Y', m=A, seg=20, bev=0, name='corecyl')
# barrel: wide launcher tube with flare + glow ring
cyl(G, (0, 0.34, R + 0.0), 0.0345, 0.40, 'Y', seg=28, bev=0.0014, bseg=1, name='tube')
cyl(G, (0, 0.570, R), 0.0345, 0.06, 'Y', r2=0.047, seg=28, bev=0.0014, bseg=1, name='flare')
tube(G, (0, 0.604, R), 0.047, 0.036, 0.012, 'Y', m='steel_worn', seg=28, bev=0.0008, steel=False, name='lip')
ring('Glow', (0, 0.1835, R), 0.0365, 0.0034, 'Y', m=A, seg=28, mseg=6, name='ring1')
for y in (0.30, 0.40, 0.50):
    tube(G, (0, y, R), 0.0385, 0.0335, 0.012, 'Y', seg=28, bev=0.0008, name='band')
box(G, (0, 0.40, R + 0.0405), (0.014, 0.014, 0.003), 'accent_amber', bev=0, seg=1, steel=False, name='bandmark')
cyl(G, (0, 0.157, R), 0.040, 0.022, 'Y', seg=28, bev=0.0016, bseg=2, name='breech')
# top sight ring + rail
box(G, (0, 0.0, 0.1325), (0.018, 0.22, 0.008), cuts=[((0, -0.09 + i * 0.022, 0.1365), (0.03, 0.008, 0.006), (0, 0, 0)) for i in range(9)], bev=0.0012, name='rail')
tube(G, (0, 0.12, 0.158), 0.020, 0.0165, 0.006, 'X', seg=20, bev=0, name='sightring', m='gunmetal_dark') if False else None
prism(G, [(0.10, 0.130), (0.135, 0.130), (0.130, 0.170), (0.112, 0.170)], -0.004, 0.004, 'YZ', bev=0.001, seg=1, name='fsight')
box('Glow', (0, 0.121, 0.172), (0.002, 0.002, 0.002), W, bev=0, seg=1, steel=False, name='sightdot')
box(G, (0, -0.115, 0.138), (0.020, 0.012, 0.026), bev=0.0012, seg=1, name='rsight')
# grips
pgrip(G, -0.044, 0.028, 0.044, -0.088, 0.0215, rake=0.018)
guard(G, 0.028, 0.100, 0.046, -0.014)
trigger('Trigger', 0.046, 0.042)
# vertical foregrip
prism(G, [(0.18, 0.044), (0.226, 0.044), (0.222, -0.052), (0.190, -0.052)], -0.0185, 0.0185, 'YZ', m='polymer_grip', bev=0.003, name='fore', steel=False)
for i in range(7):
    box(G, (0, 0.1825, 0.028 - i * 0.0125), (0.040, 0.0035, 0.0045), 'polymer_grip', bev=0.0008, seg=1, steel=False, name='rib')
box(G, (0, 0.205, 0.052), (0.030, 0.07, 0.014), bev=0.002, seg=1, name='foremount')
box(G, (0, 0.205, -0.056), (0.046, 0.054, 0.010), bev=0.0022, name='forecap')
# stock
prism(G, [(-0.14, 0.108), (-0.14, 0.058), (-0.26, 0.020), (-0.285, 0.020), (-0.285, 0.115), (-0.26, 0.120)], -0.0185, 0.0185, 'YZ', m='polymer_grip', bev=0.003, name='stock', steel=False,
      cuts=[((0, -0.2, 0.072), (0.05, 0.05, 0.030), (0, 0, 0))])
box(G, (0, -0.289, 0.068), (0.040, 0.008, 0.100), 'hose_rubber', bev=0.003, name='butt')
hose(G, [(0.034, -0.10, 0.060), (0.050, -0.05, 0.040), (0.048, 0.06, 0.038), (0.030, 0.10, 0.052)], r=0.0045, seg=8, per=6, name='hose')
merge('Body', 'Body'); merge('Core', 'Core', pivot=(0, DY, R - 0.008)); merge('Glow', 'Glow')
merge('Drum', 'Drum', pivot=(0, DY, R - 0.008)); merge('Trigger', 'Trigger', pivot=(0, 0.0515, 0.042))
empty('Muzzle', (0, 0.61, R)); empty('Grip', (0, -0.01, -0.02))
finish_dims(); export(os.path.join(OUT, 'launcher.glb'))

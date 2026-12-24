import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gunlib import *

OUT = os.environ.get('GUN_OUT', os.path.join(os.path.dirname(os.path.abspath(__file__)), 'out'))
reset()
R = 0.075
G = 'Body'
A = 'glow_amber'

# ---- main housing with side slots
cuts = []
for sx in (-1, 1):
    for i in range(3):
        cuts.append(((sx * 0.032, 0.045 + i * 0.0105, 0.06), (0.018, 0.0088, 0.035), (0, 0, 0)))
prism(G, [(-0.09, 0.042), (-0.09, 0.090), (-0.015, 0.1175), (0.075, 0.1175), (0.098, 0.100), (0.098, 0.046), (0.07, 0.040)],
      -0.031, 0.031, 'YZ', cuts=cuts, name='housing', bev=0.0014)
for sx in (-1, 1):
    for i in range(3):
        box('Glow', (sx * 0.0228, 0.045 + i * 0.0105, 0.06), (0.0018, 0.0070, 0.030), A, bev=0, seg=1, steel=False, name='slotglow')
    bolts(G, [(sx * 0.031, -0.075, 0.105), (sx * 0.031, -0.075, 0.052), (sx * 0.031, 0.06, 0.105), (sx * 0.031, 0.06, 0.052)], 'X', sx, r=0.0036)
    hazard(G, 'YZ', (-0.055, 0.05), 0.045, 0.010, sx * 0.031, thick=0.0012 * sx, stripe=0.0058)

# ---- rear battery block with glow bar
box(G, (0, -0.105, 0.075), (0.058, 0.030, 0.07), bev=0.0025, name='rearblock')
box('Glow', (0, -0.1205, 0.075), (0.040, 0.0025, 0.012), A, bev=0, seg=1, steel=False, name='rearbar')
for i in range(2):
    box(G, (0, -0.1195, 0.092 - i * 0.034 + 0.0), (0.050, 0.002, 0.004), 'steel_worn', bev=0, seg=1, steel=False, name='rearstrip')

# ---- screen: thin bezel + quad (own material, UV 0..1) lying on the sloped rear deck
slope = (0.1175 - 0.090) / 0.075
tilt = math.degrees(math.atan(slope))
n = Vector((0, -math.sin(RAD(tilt)), math.cos(RAD(tilt))))
ycen = -0.052
zcen = 0.090 + (ycen + 0.09) * slope
cs = Vector((0, ycen, zcen))
box(G, cs + n * 0.0012, (0.062, 0.064, 0.0045), rot=(tilt, 0, 0), bev=0.0013, seg=1, name='bezel')
quad('Screen', 'Screen', cs + n * 0.0037, 0.048, 0.050, rot=(tilt, 0, 0))
# indicator leds on the flat deck
for i, x in enumerate((-0.016, 0.0, 0.016)):
    box('Glow', (x, 0.0225, 0.1185), (0.008, 0.0045, 0.0025), A if i != 1 else 'glow_white', bev=0, seg=1, steel=False, name='led')
box(G, (0.0, 0.0225, 0.1178), (0.050, 0.014, 0.003), bev=0.001, seg=1, name='ledstrip')

# ---- rotary selector dial
cyl(G, (0.0, 0.058, 0.1235), 0.0165, 0.012, 'Z', seg=28, bev=0.0012, bseg=1, name='dial')
for k in range(14):
    a = RAD(360 / 14 * k)
    box(G, (0.0165 * math.cos(a), 0.058 + 0.0165 * math.sin(a), 0.1235), (0.003, 0.0035, 0.012), 'steel_worn', rot=(0, 0, math.degrees(a)), bev=0, seg=1, steel=False, name='knurl')
box(G, (0.0, 0.058, 0.1300), (0.004, 0.026, 0.002), 'accent_amber', bev=0, seg=1, steel=False, name='pointer', rot=(0, 0, 40))
ring('Glow', (0.0, 0.058, 0.1185), 0.0195, 0.0022, 'Z', m=A, seg=28, mseg=6, name='dialring')

# ---- grip, guard, trigger
prism(G, [(-0.038, 0.044), (0.030, 0.044), (0.020, -0.085), (-0.052, -0.085)], -0.0205, 0.0205, 'YZ', m='polymer_grip', bev=0.003, name='grip', steel=False)
for i in range(9):
    z = 0.030 - i * 0.0125
    t = (0.044 - z) / 0.129
    box(G, (0, -0.038 - 0.014 * t - 0.001, z), (0.044, 0.0035, 0.0045), 'polymer_grip', bev=0.0009, seg=1, steel=False, name='rib')
    box(G, (0, 0.030 - 0.010 * t + 0.001, z), (0.044, 0.0035, 0.0045), 'polymer_grip', bev=0.0009, seg=1, steel=False, name='rib')
box(G, (0, -0.0225, -0.089), (0.050, 0.085, 0.011), bev=0.003, name='basecap')
prism(G, [(0.022, -0.010), (0.085, -0.010), (0.085, 0.046), (0.074, 0.046), (0.074, 0.001), (0.022, 0.001)], -0.0062, 0.0062, 'YZ', bev=0.0015, seg=1, name='guard')
prism('Trigger', [(0.040, 0.042), (0.051, 0.042), (0.049, 0.022), (0.043, 0.004), (0.0365, 0.006), (0.0425, 0.022)], -0.0048, 0.0048, 'YZ',
      m='accent_amber', bev=0.0011, seg=1, steel=False, name='trigger')

# ---- nozzle: collar, tapered barrel, emitter cup, amber core
cyl(G, (0.0, 0.1045, R), 0.030, 0.014, 'Y', seg=28, bev=0.0016, bseg=2, name='collar')
cyl(G, (0.0, 0.141, R), 0.0245, 0.062, 'Y', r2=0.0185, seg=28, bev=0.0012, bseg=1, name='nozzle')
for y in (0.12, 0.138):
    cyl(G, (0.0, y, R), 0.0265 - (y - 0.12) * 0.25, 0.006, 'Y', seg=28, bev=0.001, bseg=1, name='nring')
cyl(G, (0.0, 0.173, R), 0.0215, 0.008, 'Y', m='steel_worn', seg=28, bev=0.001, steel=False, name='cupring')
tube(G, (0.0, 0.1925, R), 0.0215, 0.0125, 0.032, 'Y', seg=20, bev=0.0012, name='cup')
cyl('Core', (0.0, 0.1995, R), 0.0098, 0.044, 'Y', m=A, seg=16, bev=0, name='corecyl')
sphere('Core', (0.0, 0.2215, R), 0.0098, A, seg=16, ring=8, name='coretip')
for k in range(3):
    a = RAD(90 + 120 * k)
    box(G, (0.0185 * math.cos(a), 0.2085, R + 0.0185 * math.sin(a)), (0.004, 0.008, 0.004), 'accent_amber', bev=0, seg=1, steel=False, name='emitmark', rot=(0, 0, 0)) if False else None

# ---- cable from rear block to the nozzle collar
hose(G, [(0.018, -0.118, 0.090), (0.037, -0.09, 0.096), (0.0375, 0.0, 0.092), (0.0365, 0.075, 0.094), (0.026, 0.100, 0.092), (0.018, 0.108, R + 0.01)],
     r=0.0036, seg=8, per=6, name='cable')
box(G, (0.0375, -0.05, 0.0935), (0.010, 0.008, 0.010), 'steel_worn', bev=0.001, seg=1, steel=False, name='clamp')

merge('Body', 'Body')
merge('Core', 'Core', pivot=(0, 0.2, R))
merge('Glow', 'Glow')
merge('Screen', 'Screen')
merge('Trigger', 'Trigger', pivot=(0.0, 0.0425, 0.044))
empty('Muzzle', (0, 0.235, R))
empty('Grip', (0, -0.012, -0.02))
finish_dims()
export(os.path.join(OUT, 'toolgun.glb'))

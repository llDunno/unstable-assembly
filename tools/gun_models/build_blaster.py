import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gunlib import *

OUT = os.environ.get('GUN_OUT', os.path.join(os.path.dirname(os.path.abspath(__file__)), 'out'))
reset()
R = 0.060          # slide centre height
G = 'Body'
W = 'glow_white'

# ---- frame: dust cover + grip with a window onto the glowing cell
prism(G, [(-0.058, 0.040), (0.150, 0.040), (0.150, 0.048), (0.168, 0.048), (0.168, 0.030), (0.030, 0.030),
          (0.030, 0.034), (-0.058, 0.034)], -0.0125, 0.0125, 'YZ', bev=0.0018, seg=1, name='frame')
grip_cut = [((0, -0.0125, -0.028), (0.06, 0.020, 0.052), (-5, 0, 0))]
prism(G, [(-0.052, 0.040), (0.028, 0.040), (0.017, -0.090), (-0.066, -0.090)], -0.0135, 0.0135, 'YZ', m='polymer_grip',
      bev=0.0028, name='grip', steel=False, cuts=grip_cut)
for i in range(7):
    z = 0.025 - i * 0.0118 - (0.012 if i > 3 else 0)
    t = (0.040 - z) / 0.130
    if -0.045 < z < -0.0 and False:
        continue
    box(G, (0, -0.052 - 0.014 * t - 0.001, z), (0.0285, 0.0032, 0.0042), 'polymer_grip', bev=0.0008, seg=1, steel=False, name='rib')
    box(G, (0, 0.028 - 0.011 * t + 0.001, z), (0.0285, 0.0032, 0.0042), 'polymer_grip', bev=0.0008, seg=1, steel=False, name='rib')
cyl('Core', (-0.0235, -0.027, -0.028), 0.0062, 0.060, 'Z', m=W, seg=14, bev=0, name='cell', rot=(-5, 0, 0)) if False else None
cyl('Core', (0.0, -0.0125 - 0.0016, -0.028), 0.0062, 0.056, 'Z', m=W, seg=14, bev=0, name='cell', rot=(-5, 0, 0))
box(G, (0, -0.0125, -0.0985), (0.032, 0.080, 0.010), bev=0.0022, name='basecap')
box(G, (0, -0.0125 - 0.0, -0.1055), (0.026, 0.060, 0.005), 'accent_amber', bev=0.001, seg=1, steel=False, name='basestripe')
for sx in (-1, 1):
    bolts(G, [(sx * 0.0125, 0.150, 0.0385), (sx * 0.0125, 0.040, 0.0385)], 'X', sx, r=0.0026, h=0.002)
prism(G, [(0.020, -0.005), (0.068, -0.005), (0.068, 0.036), (0.060, 0.036), (0.060, 0.003), (0.020, 0.003)], -0.0045, 0.0045, 'YZ', bev=0.0012, seg=1, name='guard')
prism('Trigger', [(0.0335, 0.037), (0.0425, 0.037), (0.0405, 0.018), (0.0345, 0.0), (0.0285, 0.002), (0.0335, 0.018)], -0.0035, 0.0035, 'YZ',
      m='steel_worn', bev=0.0009, seg=1, steel=False, name='trigger')

# ---- slide
serr = []
for sx in (-1, 1):
    for i in range(7):
        serr.append(((sx * 0.0115, -0.057 + i * 0.0072, 0.060), (0.0036, 0.0030, 0.040), (0, 0, 0)))
    serr.append(((sx * 0.0115, 0.075, R + 0.0), (0.0034, 0.052, 0.0045), (0, 0, 0)))    # glow groove
serr.append(((0.0115, 0.030, 0.067), (0.012, 0.046, 0.014), (0, 0, 0)))   # ejection port, right side
for i in range(3):
    serr.append(((0, 0.088 + i * 0.020, 0.082), (0.0085, 0.011, 0.007), (0, 0, 0)))   # top windows
for sx in (-1, 1):
    for i in range(3):
        serr.append(((sx * 0.0112, 0.112 + i * 0.016, 0.0655), (0.004, 0.0045, 0.022), (0, 0, 28)))   # diagonal vents
prism('Slide', [(-0.066, 0.040), (0.152, 0.040), (0.152, 0.047), (0.178, 0.047), (0.178, 0.068), (0.160, 0.082), (-0.040, 0.082), (-0.066, 0.068)], -0.0115, 0.0115, 'YZ',
      cuts=serr, bev=0.0018, seg=1, name='slide')
for sx in (-1, 1):
    box('Glow', (sx * 0.0112, 0.075, R), (0.0016, 0.048, 0.0035), W, bev=0, seg=1, steel=False, name='slideglow')
box('Slide', (0, 0.150, 0.0855), (0.0045, 0.012, 0.007), 'steel_worn', bev=0.0008, seg=1, steel=False, name='fsight')
box('Glow', (0, 0.1535, 0.0895), (0.0022, 0.0022, 0.0022), W, bev=0, seg=1, steel=False, name='fdot')
for sx in (-1, 1):
    box('Slide', (sx * 0.0065, -0.020, 0.0855), (0.0045, 0.010, 0.007), 'steel_worn', bev=0.0008, seg=1, steel=False, name='rsight')
    box('Glow', (sx * 0.0065, -0.0145, 0.0885), (0.0022, 0.0015, 0.0022), W, bev=0, seg=1, steel=False, name='rdot')
bolts('Slide', [(0.0, 0.178 - 0.0, 0.056)], 'Y', 1, r=0.0028, h=0.002)
cyl('Slide', (0.0, 0.1795, 0.0545), 0.0085, 0.003, 'Y', m='steel_worn', seg=16, bev=0, name='muzzlering', steel=False)
box('Slide', (0.0, 0.0, 0.0825), (0.012, 0.050, 0.0014), 'accent_amber', bev=0, seg=1, steel=False, name='topstripe')

# ---- barrel stub peeking out under the slide nose
cyl(G, (0.0, 0.1865, 0.0545), 0.0062, 0.026, 'Y', seg=16, bev=0.0008, bseg=1, name='barrelstub')
tube(G, (0.0, 0.1995, 0.0545), 0.0078, 0.0048, 0.004, 'Y', m='steel_worn', seg=16, bev=0, steel=False, name='crown')


for sx in (-1, 1):
    for i in range(3):
        box('Glow', (sx * 0.0087, 0.112 + i * 0.016, 0.0655), (0.0016, 0.0032, 0.020), W, rot=(0, 0, 28), bev=0, seg=1, steel=False, name='ventglow')
for i in range(6):
    box('Slide', (0, -0.0 + i * 0.0108, 0.0865), (0.019, 0.0045, 0.0075), 'gunmetal_dark', bev=0.0007, seg=1, name='fin')
box('Slide', (0, 0.0, 0.0905), (0.0, 0.0, 0.0), bev=0) if False else None
prism('Slide', [(0.0, 0.0), (0.0, 0.0), (0.0, 0.0)], 0, 0) if False else None
# ---- extra hardware: top lightening cuts are glow windows, takedown lever, mag release, safety, muzzle slots
for i in range(3):
    box('Glow', (0, 0.088 + i * 0.020, 0.0795), (0.0075, 0.0095, 0.0016), W, bev=0, seg=1, steel=False, name='topwin')
# under-barrel emitter module (sci-fi lens) on the dust cover
box(G, (0, 0.135, 0.0255), (0.0215, 0.062, 0.016), bev=0.0014, seg=1, name='module')
cyl('Glow', (0, 0.1675, 0.0255), 0.0062, 0.003, 'Y', m=W, seg=16, bev=0, name='lens')
tube(G, (0, 0.1665, 0.0255), 0.0085, 0.0058, 0.005, 'Y', m='steel_worn', seg=16, bev=0, steel=False, name='lensring')
bolts(G, [(0.0, 0.10, 0.0335), (0.0, 0.12, 0.0335)], 'Z', 1, r=0.0024, h=0.0018)
for sx in (-1, 1):
    cyl(G, (sx * 0.0135, 0.058, 0.0355), 0.0052, 0.004, 'X', m='steel_worn', seg=14, bev=0, steel=False, name='takedown') if False else None
cyl(G, (0.0158, 0.060, 0.0345), 0.0052, 0.0048, 'X', m='steel_worn', seg=14, bev=0.0006, steel=False, name='takedown')
box(G, (0.0150, 0.0185, 0.0175), (0.003, 0.014, 0.0065), 'steel_worn', bev=0.0007, seg=1, steel=False, name='magrelease')
box(G, (-0.0136, -0.030, 0.0405), (0.004, 0.022, 0.006), 'accent_amber', bev=0.0008, seg=1, steel=False, name='safety')
for i in range(4):
    box('Slide', (0, 0.1595 + i * 0.0 , 0.0), (0.0, 0.0, 0.0), 'steel_worn', bev=0, seg=1, steel=False, name='nop') if False else None
for i in range(5):
    box('Slide', (0, 0.150 + i * 0.0 , 0.0), (0.0, 0.0, 0.0), 'steel_worn', bev=0, seg=1, steel=False, name='nop') if False else None
for sx in (-1, 1):
    for i in range(4):
        box('Slide', (sx * 0.0117, 0.1565 + i * 0.0045, 0.0555), (0.0014, 0.0022, 0.022), 'gunmetal_dark', bev=0, seg=1, steel=False, name='frontserr')
bolts(G, [(0.0, -0.0125 - 0.0, 0.0), ], 'X', 1, r=0.0001) if False else None
# lanyard ring
tube(G, (0, -0.048, -0.0955), 0.0052, 0.0028, 0.006, 'X', m='steel_worn', seg=14, bev=0, steel=False, name='lanyard')
# amber mag floor plate marker
box(G, (0.0, -0.0125, -0.1095), (0.012, 0.030, 0.0012), 'accent_amber', bev=0, seg=1, steel=False, name='magmark')

merge('Body', 'Body')
merge('Core', 'Core', pivot=(0, -0.0141, -0.028))
merge('Glow', 'Glow')
merge('Slide', 'Slide', pivot=(0, 0.0, 0.0))
merge('Trigger', 'Trigger', pivot=(0, 0.0335, 0.037))
empty('Muzzle', (0, 0.205, 0.0545))
empty('Grip', (0, -0.012, -0.03))
finish_dims()
export(os.path.join(OUT, 'blaster.glb'))

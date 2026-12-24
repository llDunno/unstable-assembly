import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gunlib import *
OUT = os.environ.get('GUN_OUT', os.path.join(os.path.dirname(os.path.abspath(__file__)), 'out'))
reset()
G = 'Body'
# handle (lathe), polymer-wrapped lower half, wood upper half
pr = [(0.0, -0.285), (0.020, -0.285), (0.0255, -0.275), (0.0255, -0.262), (0.0185, -0.250)]
for i in range(1, 17):
    t = i / 16
    pr.append((0.0185 - 0.0035 * math.sin(t * math.pi) * 0.6 + 0.0 * t, -0.25 + t * 0.78))
pr += [(0.0185, 0.535), (0.0, 0.535)]
lathe(G, (0, 0, 0), pr, seg=24, m='wood_worn', name='haft')
for i in range(10):
    y = -0.243 + i * 0.0235
    tube(G, (0, y, 0), 0.0215, 0.0160, 0.0165, 'Y', m='polymer_grip', seg=24, bev=0.0004, steel=False, name='wrap')
for y in (-0.255, -0.015):
    tube(G, (0, y, 0), 0.0225, 0.0165, 0.012, 'Y', m='accent_amber', seg=28, bev=0.0006, steel=False, name='ambband')
tube(G, (0, 0.40, 0), 0.0215, 0.0160, 0.060, 'Y', m='steel_worn', seg=28, bev=0.0006, steel=False, name='ferrule')
# head: eye block + blade (edge +Z) + pick (-Z); edge is worn steel via bevel material
HY = 0.45
prism(G, [(HY - 0.035, 0.040), (HY + 0.035, 0.040), (HY + 0.035, -0.040), (HY - 0.035, -0.040)], -0.0205, 0.0205, 'YZ', bev=0.002, name='eye')
prism(G, [(HY - 0.030, 0.038), (HY - 0.052, 0.080), (HY - 0.040, 0.118), (HY + 0.010, 0.130), (HY + 0.062, 0.112), (HY + 0.040, 0.075), (HY + 0.030, 0.038)],
      -0.0105, 0.0105, 'YZ', bev=0.0022, seg=2, name='blade')
prism(G, [(HY - 0.030, -0.038), (HY + 0.030, -0.038), (HY + 0.036, -0.070), (HY + 0.020, -0.115), (HY - 0.020, -0.075)], -0.0075, 0.0075, 'YZ', bev=0.0018, seg=2, name='pick')
for sx in (-1, 1):
    box(G, (sx * 0.0212, HY, 0.0), (0.0035, 0.050, 0.060), 'accent_amber', bev=0.0006, seg=1, steel=False, name='headpaint')
    bolts(G, [(sx * 0.0205, HY - 0.026, 0.026), (sx * 0.0205, HY + 0.026, 0.026), (sx * 0.0205, HY - 0.026, -0.026), (sx * 0.0205, HY + 0.026, -0.026)], 'X', sx, r=0.0045, h=0.0035)
    hazard(G, 'YZ', (HY - 0.060, 0.050), 0.050, 0.020, sx * 0.0205, thick=0.0009 * sx, stripe=0.0075) if False else None
box('Glow', (0, HY - 0.06, 0.098), (0.003, 0.0016, 0.036), 'glow_white', bev=0, seg=1, steel=False, name='edgeglow') if False else None
for i in range(6):
    box(G, (0, 0.44 + 0.0, 0.0), (0, 0, 0), bev=0) if False else None
merge('Body', 'Body')
empty('Muzzle', (0, HY + 0.01, 0.13)); empty('Grip', (0, -0.04, 0))
finish_dims(); export(os.path.join(OUT, 'axe.glb'))

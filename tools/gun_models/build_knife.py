import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gunlib import *
OUT = os.environ.get('GUN_OUT', os.path.join(os.path.dirname(os.path.abspath(__file__)), 'out'))
reset()
G = 'Body'; W = 'glow_white'
# blade: drop point, edge down (-Z), spine up; serrations + fuller cut
ser = [((0, 0.045 + i * 0.011, 0.0135), (0.01, 0.006, 0.006), (0, 0, 0)) for i in range(9)]
ser += [((sx * 0.002, 0.10, 0.0035), (0.002, 0.095, 0.0045), (0, 0, 0)) for sx in (-1, 1)]    # fuller
prism(G, [(0.030, 0.0145), (0.150, 0.0145), (0.172, 0.011), (0.215, -0.003), (0.205, -0.0075), (0.150, -0.0145), (0.030, -0.0145)], -0.0021, 0.0021, 'YZ',
      m='steel_worn', bev=0.0009, seg=2, steel=False, name='blade', cuts=ser)
box(G, (0, 0.20, -0.0045), (0.0031, 0.03, 0.001), 'steel_worn', bev=0, seg=1, steel=False, name='edgeglint') if False else None
# guard + ricasso
box(G, (0, 0.026, 0.0), (0.016, 0.012, 0.050), bev=0.0014, name='guard')
for sx in (-1, 1):
    box(G, (sx * 0.0085, 0.026, 0.0235), (0.0035, 0.016, 0.006), bev=0.0007, seg=1, name='guardtip')
    box(G, (sx * 0.0085, 0.026, -0.0235), (0.0035, 0.016, 0.006), bev=0.0007, seg=1, name='guardtip')
# handle: polymer prism with finger grooves, tang inlay, rivets
prism(G, [(-0.100, 0.0125), (0.020, 0.0125), (0.020, -0.0165), (-0.015, -0.0185), (-0.060, -0.0165), (-0.105, -0.010), (-0.108, 0.003)], -0.0105, 0.0105, 'YZ',
      m='polymer_grip', bev=0.0022, name='handle', steel=False,
      cuts=[((0, -0.003 - i * 0.017, -0.0185), (0.03, 0.007, 0.006), (0, 0, 0)) for i in range(4)])
for i in range(6):
    box(G, (0, -0.095 + i * 0.0 - 0.0 + 0.0, 0.0), (0, 0, 0), bev=0) if False else None
for sx in (-1, 1):
    for i in range(8):
        box(G, (sx * 0.0108, -0.088 + i * 0.0135, 0.0045), (0.0025, 0.0045, 0.019), 'polymer_grip', bev=0.0005, seg=1, steel=False, name='grip')
    for y in (-0.092, -0.035, 0.008):
        bolt(G, (sx * 0.0105, y, 0.0075), 'X', sx, r=0.0032, h=0.0022, seg=8)
box('Glow', (0, -0.04, 0.0128), (0.0028, 0.07, 0.0016), W, bev=0, seg=1, steel=False, name='spineglow')
box(G, (0, -0.109, 0.0), (0.0225, 0.010, 0.026), bev=0.002, name='pommel')
tube(G, (0, -0.1165, -0.0035), 0.0105, 0.0065, 0.0035, 'X', m='steel_worn', seg=20, bev=0, steel=False, name='lanyard') if False else None
tube(G, (0, -0.1055, -0.0035), 0.0072, 0.0038, 0.024, 'X', m='accent_amber', seg=18, bev=0.0005, steel=False, name='lanyardloop')
box(G, (0, -0.045, -0.0185), (0.0215, 0.012, 0.0014), 'accent_amber', bev=0, seg=1, steel=False, name='stripe') if False else None
merge('Body', 'Body'); merge('Glow', 'Glow')
empty('Muzzle', (0, 0.215, 0.0)); empty('Grip', (0, -0.04, 0.0))
finish_dims(); export(os.path.join(OUT, 'knife.glb'))

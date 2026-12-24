"""build_undead.py - procedural rigged undead for the survival modes (Blender 4.5, run with --background).

env: UNDEAD_KIND = walker|runner|brute|crawler|climber   UNDEAD_LOD = 0 (near) | 1 (far)
Output: deliver/undead/Skeleton_<Kind>.glb (LOD0) and Skeleton_<Kind>_far.glb (LOD1)
Blender axes: character faces +Y (glTF -Z), +Z up, +X = the character's right.
One vertex-colour material (no textures): the game's tint multiplies all of it, tint white = as authored.
"""
import bpy, bmesh, math, os, sys, random
from mathutils import Vector, Matrix, Euler

KIND = os.environ.get('UNDEAD_KIND', 'walker')
LOD = int(os.environ.get('UNDEAD_LOD', '0'))
OUT = os.environ.get('UNDEAD_OUT', os.path.join(os.path.dirname(os.path.abspath(__file__)), 'out', 'undead'))
RAD = math.radians
random.seed(7 + sum(map(ord, KIND)))

# ------------------------------------------------------------------ per-kind parameters
SKIN = (0.21, 0.27, 0.12)       # muted grey-green (linear)
SKIN_D = (0.10, 0.125, 0.09)
HAIR = (0.035, 0.03, 0.028)
BOOT = (0.035, 0.03, 0.026)
P = {
 'walker':  dict(H=1.80, girth=1.0, limb=1.0, arm=1.0, leg=1.0, shoulder=1.0, hunch=14, headscale=1.0, speed=1.0,
                 shirt=(0.055, 0.085, 0.13), pants=(0.12, 0.105, 0.065), vest=(0.30, 0.11, 0.02)),
 'runner':  dict(H=1.78, girth=0.9, limb=0.92, arm=1.08, leg=1.08, shoulder=0.92, hunch=6, headscale=1.0, speed=1.0,
                 shirt=(0.035, 0.07, 0.045), pants=(0.035, 0.04, 0.05), vest=None),
 'brute':   dict(H=2.40, girth=1.35, limb=1.45, arm=1.05, leg=0.92, shoulder=1.45, hunch=24, headscale=0.72, speed=0.8,
                 shirt=None, pants=(0.08, 0.085, 0.10), vest=None),
 'crawler': dict(H=1.70, girth=0.95, limb=0.9, arm=1.15, leg=0.62, shoulder=1.0, hunch=0, headscale=1.0, speed=1.0,
                 shirt=(0.15, 0.045, 0.03), pants=(0.12, 0.105, 0.065), vest=None),
 'climber': dict(H=1.76, girth=0.86, limb=0.86, arm=1.22, leg=1.0, shoulder=0.95, hunch=10, headscale=1.0, speed=1.0,
                 shirt=(0.09, 0.075, 0.05), pants=(0.06, 0.06, 0.07), vest=(0.30, 0.11, 0.02)),
}[KIND]
S = P['H'] / 1.8          # uniform scale from the 1.8 m template
SEG = 18 if LOD == 0 else 8

# ------------------------------------------------------------------ skeleton (template metres, 1.8 m, then scaled)
def bonespec():
    a, l, sh = P['arm'], P['leg'], P['shoulder']
    hipz = 0.93 * (0.5 + 0.5 * l) if l != 1 else 0.93
    legh = hipz
    knee = legh * 0.54
    ank = 0.09
    sx = 0.21 * sh
    shz = 1.43 + (hipz - 0.93)
    ua = 0.28 * a
    la = 0.27 * a
    ha = 0.14 * a
    B = {}
    B['Root'] = ((0, 0, 0), (0, 0, 0.12), None)
    B['Hips'] = ((0, 0, hipz), (0, 0, hipz + 0.12), 'Root')
    B['Spine'] = ((0, 0, hipz + 0.12), (0, 0, hipz + 0.29), 'Hips')
    B['Chest'] = ((0, 0, hipz + 0.29), (0, 0, hipz + 0.49), 'Spine')
    B['Neck'] = ((0, 0, hipz + 0.49), (0, 0, hipz + 0.61), 'Chest')
    B['Head'] = ((0, 0, hipz + 0.61), (0, 0, hipz + 0.87), 'Neck')
    for s, n in ((1, 'R'), (-1, 'L')):
        B['UpperArm_' + n] = ((s * sx, 0, shz), (s * (sx + 0.01), 0, shz - ua), 'Chest')
        B['LowerArm_' + n] = ((s * (sx + 0.01), 0, shz - ua), (s * (sx + 0.01), 0, shz - ua - la), 'UpperArm_' + n)
        B['Hand_' + n] = ((s * (sx + 0.01), 0, shz - ua - la), (s * (sx + 0.01), 0, shz - ua - la - ha), 'LowerArm_' + n)
        B['UpperLeg_' + n] = ((s * 0.095, 0, hipz), (s * 0.095, 0, knee), 'Hips')
        B['LowerLeg_' + n] = ((s * 0.095, 0, knee), (s * 0.095, 0, ank), 'UpperLeg_' + n)
        B['Foot_' + n] = ((s * 0.095, 0, ank), (s * 0.095, 0.17, 0.035), 'LowerLeg_' + n)
    return B, dict(hipz=hipz, knee=knee, ank=ank, sx=sx, shz=shz, ua=ua, la=la, ha=ha)

BONES, K = bonespec()
BONE_ORDER = list(BONES.keys())

def sc(v):
    return Vector(v) * S

# ------------------------------------------------------------------ scene + armature
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.fps = 30
arm_data = bpy.data.armatures.new('Skeleton')
arm = bpy.data.objects.new('Skeleton', arm_data)
scene.collection.objects.link(arm)
bpy.context.view_layer.objects.active = arm
arm.select_set(True)
bpy.ops.object.mode_set(mode='EDIT')
for n in BONE_ORDER:
    h, t, par = BONES[n]
    eb = arm_data.edit_bones.new(n)
    eb.head = sc(h)
    eb.tail = sc(t)
    if par:
        eb.parent = arm_data.edit_bones[par]
bpy.ops.object.mode_set(mode='OBJECT')
REST = {n: arm_data.bones[n].matrix_local.to_3x3() for n in BONE_ORDER}

# ------------------------------------------------------------------ mesh builder (one bmesh, vertex colours + weights)
bm = bmesh.new()
colL = bm.loops.layers.float_color.new('Col')
dfl = bm.verts.layers.deform.verify()
GI = {n: i for i, n in enumerate(BONE_ORDER)}


def _mk(co, col, w):
    v = bm.verts.new(co)
    for b, wt in w.items():
        v[dfl][GI[b]] = wt
    v.tag = False
    v[dfl]  # keep
    _vcol[v.index if v.index >= 0 else id(v)] = col
    return v

_vcol = {}
_vc_by_vert = {}

def vert(co, col, w):
    v = bm.verts.new(co)
    for b, wt in w.items():
        v[dfl][GI[b]] = wt
    _vc_by_vert[v] = col
    return v

def tube(rings, seg=None, cap_top=False, cap_bot=False, close_color=None):
    """rings: list of dict(c=(x,y,z) template m, rx, ry, col, w, jag=0). Elliptical rings in the XY plane."""
    seg = seg or SEG
    rows = []
    pre = []
    for i, r in enumerate(rings):
        if i > 0 and not r.get('jag') and not rings[i - 1].get('jag') and r['col'] != rings[i - 1]['col']:
            d = dict(r); d['col'] = rings[i - 1]['col']; d['_dup'] = True
            pre.append(d)
        pre.append(r)
    rings = pre
    for r in rings:
        row = []
        for i in range(seg):
            a = 2 * math.pi * i / seg
            c = Vector(r['c'])
            jag = r.get('jag', 0.0)
            dz = (random.uniform(-jag, jag) if jag else 0.0)
            col = r['col']
            if jag and (i % 2 == 0):
                col = r.get('col2', col)
            co = (c.x + r['rx'] * math.cos(a), c.y + r['ry'] * math.sin(a), c.z + dz)
            row.append(vert(sc(co), col, r['w']))
        rows.append(row)
    for a in range(len(rows) - 1):
        if rings[a + 1].get('_dup') is None and rings[a].get('_dup'):
            continue
        for i in range(seg):
            j = (i + 1) % seg
            bm.faces.new((rows[a][i], rows[a][j], rows[a + 1][j], rows[a + 1][i]))
    if cap_top:
        bm.faces.new(rows[-1])
    if cap_bot:
        bm.faces.new(rows[0][::-1])
    return rows

def box(c, size, col, bone, rot=(0, 0, 0), taper=None, w=None):
    """Rigid box (template metres) weighted to one bone."""
    cb = bmesh.new()
    bmesh.ops.create_cube(cb, size=1.0)
    if taper:
        for v in cb.verts:
            if v.co.z > 0:
                v.co.x *= taper[0]; v.co.y *= taper[1]
    M = Matrix.Translation(Vector(c)) @ Euler([RAD(a) for a in rot]).to_matrix().to_4x4() @ Matrix.Diagonal(Vector((size[0], size[1], size[2], 1)))
    vm = {}
    for v in cb.verts:
        vm[v] = vert(sc(M @ v.co), col, w or {bone: 1.0})
    for f in cb.faces:
        bm.faces.new([vm[v] for v in f.verts])
    cb.free()

def ellipsoid(c, r, col, w, rings=7, taper_bottom=1.0, seg=None, squash=(1, 1, 1)):
    seg = seg or SEG
    rows = []
    for k in range(1, rings):
        phi = -math.pi / 2 + math.pi * k / rings
        z = math.sin(phi) * r[2]
        rr = math.cos(phi)
        tb = taper_bottom if phi < 0 else 1.0
        row = []
        for i in range(seg):
            a = 2 * math.pi * i / seg
            row.append(vert(sc((c[0] + r[0] * rr * math.cos(a) * (1 - (1 - tb) * (-math.sin(phi) if phi < 0 else 0)),
                                c[1] + r[1] * rr * math.sin(a) * (1 - (1 - tb) * 0.4 * (-math.sin(phi) if phi < 0 else 0)),
                                c[2] + z)), col, w))
        rows.append(row)
    for a in range(len(rows) - 1):
        for i in range(seg):
            j = (i + 1) % seg
            bm.faces.new((rows[a][i], rows[a][j], rows[a + 1][j], rows[a + 1][i]))
    top = vert(sc((c[0], c[1], c[2] + r[2])), col, w)
    bot = vert(sc((c[0], c[1], c[2] - r[2])), col, w)
    for i in range(seg):
        j = (i + 1) % seg
        bm.faces.new((rows[-1][j], rows[-1][i], top))
        bm.faces.new((rows[0][i], rows[0][j], bot))
    return rows

def lerp(a, b, t):
    return a + (b - a) * t

def mix(c1, c2, t):
    return tuple(lerp(c1[i], c2[i], t) for i in range(3))

def blend_w(z, stops):
    """stops: list of (z, bone) top to bottom or any; linear blend between neighbours by z."""
    stops = sorted(stops, key=lambda s: s[0])
    if z <= stops[0][0]:
        return {stops[0][1]: 1.0}
    if z >= stops[-1][0]:
        return {stops[-1][1]: 1.0}
    for i in range(len(stops) - 1):
        z0, b0 = stops[i]; z1, b1 = stops[i + 1]
        if z0 <= z <= z1:
            t = (z - z0) / (z1 - z0)
            return {b0: 1 - t, b1: t} if b0 != b1 else {b0: 1.0}
    return {stops[-1][1]: 1.0}


G = P['girth']; LB = P['limb']
hz = K['hipz']
# ------------------------------------------------------------------ torso (hips -> neck base), skin or shirt
shirt = P['shirt']
bare_torso = shirt is None
tcol_main = SKIN if bare_torso else shirt
if KIND == 'walker': tcol_main = shirt
tor_stops = [(hz - 0.08, 'Hips'), (hz + 0.12, 'Hips'), (hz + 0.22, 'Spine'), (hz + 0.38, 'Chest'), (hz + 0.52, 'Chest'), (hz + 0.58, 'Neck')]
sh_half = 0.17 * P['shoulder'] * G
rings = []
prof = [  # (z above hip, rx, ry)
    (-0.10, 0.145, 0.095), (0.0, 0.165, 0.105), (0.10, 0.150, 0.100), (0.20, 0.145, 0.098), (0.30, 0.165, 0.105),
    (0.40, sh_half + 0.01, 0.112), (0.47, sh_half, 0.105), (0.52, 0.10, 0.08), (0.56, 0.058, 0.058)]
for (dz, rx, ry) in prof:
    z = hz + dz
    col = tcol_main
    if bare_torso:
        col = SKIN
    if dz < 0.0 and KIND != 'brute':
        col = P['pants']
    if dz > 0.50:
        col = SKIN
    rings.append(dict(c=(0, 0.0 + (0.01 if dz > 0.3 else 0), z), rx=rx * G * 1.05 if dz < 0.52 else rx, ry=ry * (0.9 + 0.1 * G) * 1.22, col=col, w=blend_w(z, tor_stops)))
tube(rings, cap_bot=True)
# neck
tube([dict(c=(0, 0.01, hz + 0.55), rx=0.052 * LB ** 0.5, ry=0.052 * LB ** 0.5, col=SKIN, w={'Neck': 1.0}),
      dict(c=(0, 0.02, hz + 0.64), rx=0.050 * LB ** 0.5, ry=0.052 * LB ** 0.5, col=SKIN, w={'Neck': 1.0})], seg=max(SEG // 2, 6) if LOD else SEG)
# belt + torn hem flaps
if KIND != 'runner' and LOD == 0:
    tube([dict(c=(0, 0, hz + 0.0), rx=0.172 * G, ry=0.112, col=(0.03, 0.025, 0.02), w={'Hips': 1.0}),
          dict(c=(0, 0, hz + 0.045), rx=0.172 * G, ry=0.112, col=(0.03, 0.025, 0.02), w={'Hips': 1.0})])
    box((0.17 * G, 0.0, hz + 0.02), (0.05, 0.10, 0.07), (0.05, 0.04, 0.03), 'Hips')                  # pouch
    box((-0.11 * G, -0.10, hz + 0.02), (0.07, 0.04, 0.06), (0.07, 0.05, 0.03), 'Hips')
    for k, x in enumerate((-0.10, -0.03, 0.05, 0.12)):          # frayed shirt hem strips
        box((x * G, 0.105, hz - 0.075), (0.045, 0.012, 0.11 + 0.03 * (k % 2)), tcol_main if not bare_torso else P['pants'], 'Hips', rot=(8, 0, 0))
# ------------------------------------------------------------------ head
hc = (0, 0.02, hz + 0.745)
hs = P['headscale']
H_R = (0.092 * hs, 0.110 * hs, 0.130 * hs)
rows = ellipsoid(hc, H_R, SKIN, {'Head': 1.0}, rings=7 if LOD == 0 else 4, taper_bottom=0.78, seg=SEG)
# dark eye sockets / pale eyes / mouth on the front rows (+Y) of the head
for row in rows:
    for v in row:
        pass
for v in list(bm.verts):
    p = v.co / S
    if p.y > hc[1] + 0.05 * hs and (_vc_by_vert.get(v) == SKIN) and v[dfl].get(GI['Head'], 0) == 1.0:
        for sx in (-1, 1):
            if (Vector((sx * 0.038 * hs, p.y, p.z)) - Vector((sx * 0.038 * hs, p.y, hc[2] + 0.025 * hs))).length < 0.026 * hs and abs(p.x - sx * 0.038 * hs) < 0.032 * hs:
                _vc_by_vert[v] = (0.02, 0.02, 0.018)
        if hc[2] - 0.065 * hs < p.z < hc[2] - 0.045 * hs and abs(p.x) < 0.03 * hs:
            _vc_by_vert[v] = (0.04, 0.025, 0.02)
# nose, brow, jaw/chin, ears, hair patch
box((0, hc[1] + 0.105 * hs, hc[2] - 0.012 * hs), (0.022 * hs, 0.03 * hs, 0.05 * hs), SKIN_D, 'Head', rot=(-18, 0, 0))
box((0, hc[1] + 0.092 * hs, hc[2] + 0.035 * hs), (0.15 * hs, 0.03 * hs, 0.022 * hs), SKIN_D, 'Head')
box((0, hc[1] + 0.075 * hs, hc[2] - 0.095 * hs), (0.07 * hs, 0.05 * hs, 0.05 * hs), SKIN, 'Head')
if LOD == 0:
    for sx in (-1, 1):
        box((sx * 0.09 * hs, hc[1], hc[2] - 0.005 * hs), (0.014 * hs, 0.03 * hs, 0.05 * hs), SKIN_D, 'Head')
        box((sx * 0.037 * hs, hc[1] + 0.098 * hs, hc[2] + 0.025 * hs), (0.02 * hs, 0.01 * hs, 0.012 * hs), (0.42, 0.42, 0.34), 'Head')   # pale eyes
# hair / headwear per kind
if KIND == 'walker':
    box((0, hc[1] - 0.012, hc[2] + 0.095 * hs), (0.15, 0.17, 0.05), (0.07, 0.06, 0.04), 'Head', taper=(0.9, 0.9))   # grimy cap
    box((0, hc[1] + 0.105, hc[2] + 0.075 * hs), (0.12, 0.09, 0.012), (0.07, 0.06, 0.04), 'Head', rot=(-6, 0, 0))       # cap brim
elif KIND == 'brute':
    box((0, hc[1] - 0.01, hc[2] + 0.115 * hs), (0.19, 0.22, 0.07), (0.60, 0.33, 0.04), 'Head', taper=(0.92, 0.92), rot=(6, 0, 12))   # amber hard hat, askew
    box((0, hc[1] + 0.04, hc[2] + 0.085 * hs), (0.21, 0.07, 0.014), (0.60, 0.33, 0.04), 'Head', rot=(0, 0, 12))
elif KIND == 'runner':
    box((0, hc[1] - 0.05, hc[2] + 0.02), (0.20, 0.13, 0.20), P['shirt'], 'Head', taper=(0.85, 0.85))   # hood bunched behind
    box((0, hc[1] - 0.10, hc[2] - 0.06), (0.16, 0.08, 0.12), P['shirt'], 'Head')
elif KIND == 'climber':
    box((0, hc[1] - 0.005, hc[2] + 0.10 * hs), (0.17, 0.19, 0.045), (0.55, 0.15, 0.03), 'Head', taper=(0.9, 0.9))   # faded climbing helmet
else:
    box((0, hc[1] - 0.03, hc[2] + 0.1 * hs), (0.14, 0.15, 0.04), HAIR, 'Head')

# ------------------------------------------------------------------ arms
for s, n in ((1, 'R'), (-1, 'L')):
    sx0 = K['sx'] + 0.0
    ua, la = K['ua'], K['la']
    shz, ex, wz = K['shz'], K['shz'] - ua, K['shz'] - ua - la
    r_u = 0.062 * LB; r_e = 0.049 * LB; r_w = 0.038 * LB
    bw = lambda z: blend_w(z, [(ex - 0.06, 'LowerArm_' + n), (ex + 0.06, 'UpperArm_' + n)]) if abs(z - ex) < 0.06 else ({'UpperArm_' + n: 1.0} if z > ex else {'LowerArm_' + n: 1.0})
    # sleeve (cloth) on upper arm; short/torn sleeve for walker left; bare for brute
    sleeve = None if (bare_torso) else P['shirt']
    if KIND == 'walker' and n == 'L': sleeve_end = ex + 0.10
    elif KIND == 'runner': sleeve_end = wz + 0.02
    else: sleeve_end = ex - 0.08
    cols = lambda z: (sleeve if (sleeve and z > sleeve_end) else SKIN)
    zs = [shz + 0.03, shz - 0.05, shz - ua * 0.5, ex + 0.04, ex - 0.04, ex - la * 0.5, wz + 0.05, wz]
    rr = [r_u * 0.95, r_u, r_u * 0.88, r_e * 1.05, r_e, r_e * 0.9, r_w, r_w * 0.9]
    rings = []
    for z, r in zip(zs, rr):
        col = cols(z)
        rings.append(dict(c=(s * (sx0 + 0.01 * (z < ex)), 0, z), rx=r, ry=r, col=col, col2=SKIN_D if col == SKIN else col, jag=0.012 if (sleeve and abs(z - sleeve_end) < 0.07) else 0, w=bw(z)))
    tube(rings)
    if sleeve and KIND != 'runner' and LOD == 0:      # ragged sleeve edge flaps
        for k in range(3):
            a = RAD(120 * k)
            box((s * (sx0 + 0.005) + 0.045 * LB * math.cos(a), 0.045 * LB * math.sin(a), sleeve_end - 0.01), (0.02, 0.014, 0.05), sleeve, 'UpperArm_' + n if sleeve_end > ex else 'LowerArm_' + n, rot=(0, 0, math.degrees(a)))
    # hands: palm + 4 fingers + thumb, weighted to Hand
    hx = s * (sx0 + 0.01)
    hb = 'Hand_' + n
    gloved = KIND in ('brute', 'climber')
    hcol = (0.06, 0.05, 0.04) if gloved else SKIN
    hsz = 1.35 if KIND == 'brute' else 1.0
    box((hx, 0.0, wz - 0.045 * K['ha'] / 0.14), (0.085 * LB * hsz, 0.035 * hsz, 0.095 * hsz), hcol, hb)
    if LOD == 0:
        for k in range(4):
            box((hx + (k - 1.5) * 0.02 * LB * hsz, 0.0, wz - 0.125 * hsz), (0.016 * hsz, 0.022 * hsz, 0.075 * hsz), hcol, hb, rot=(12, 0, 0))
        box((hx - s * 0.05 * hsz, 0.015, wz - 0.07 * hsz), (0.018 * hsz, 0.022 * hsz, 0.06 * hsz), hcol, hb, rot=(0, 0, s * 25))
# ------------------------------------------------------------------ legs
hipz = K['hipz']; knee = K['knee']; ank = K['ank']
for s, n in ((1, 'R'), (-1, 'L')):
    x0 = s * 0.095
    r_t = 0.095 * LB; r_k = 0.068 * LB; r_a = 0.048 * LB
    zs = [hipz + 0.02, hipz - 0.12, (hipz + knee) / 2, knee + 0.05, knee - 0.05, (knee + ank) / 2, ank + 0.08, ank + 0.03]
    rr = [r_t, r_t * 1.03, r_t * 0.85, r_k, r_k, r_k * 0.85, r_a, r_a]
    hem = knee - 0.04 if (KIND == 'walker' and n == 'L') else (ank + 0.09 if KIND != 'brute' else knee - 0.02)
    rings = []
    for z, r in zip(zs, rr):
        if z > hipz - 0.07: w = {'Hips': 0.5, 'UpperLeg_' + n: 0.5}
        elif abs(z - knee) < 0.06: w = blend_w(z, [(knee - 0.06, 'LowerLeg_' + n), (knee + 0.06, 'UpperLeg_' + n)])
        elif z > knee: w = {'UpperLeg_' + n: 1.0}
        else: w = {'LowerLeg_' + n: 1.0}
        cloth = z > hem
        col = P['pants'] if cloth else SKIN
        if KIND == 'brute' and z <= hem: col = SKIN
        rings.append(dict(c=(x0, 0, z), rx=r, ry=r * 1.05, col=col, col2=SKIN_D if not cloth else col, jag=0.02 if abs(z - hem) < 0.1 else 0, w=w))
    tube(rings, cap_bot=True)
    # boot
    fb = 'Foot_' + n
    box((x0, 0.05, 0.05), (0.095 * LB ** 0.5, 0.26, 0.10), BOOT, fb)
    box((x0, 0.115, 0.035), (0.088 * LB ** 0.5, 0.10, 0.07), BOOT, fb)
    if LOD == 0:
        box((x0, -0.03, 0.12), (0.10 * LB ** 0.5, 0.09, 0.10), BOOT, 'LowerLeg_' + n)               # boot shaft
        box((x0, 0.05, 0.004), (0.10 * LB ** 0.5, 0.27, 0.014), (0.015, 0.014, 0.012), fb)            # sole

# ------------------------------------------------------------------ kind specific extras
if LOD == 0:
    if KIND == 'walker':
        # hi-vis vest, torn: two panels with ragged lower edge + straps
        for sx in (-1, 1):
            box((sx * 0.085 * G, 0.10, hz + 0.33), (0.10 * G, 0.03, 0.34), P['vest'], 'Chest')
            box((sx * 0.085 * G, -0.10, hz + 0.33), (0.10 * G, 0.03, 0.34), P['vest'], 'Chest')
        box((0.0, 0.105, hz + 0.30), (0.30 * G, 0.028, 0.022), (0.55, 0.55, 0.45), 'Spine')        # reflective band
        box((0.0, -0.105, hz + 0.30), (0.30 * G, 0.028, 0.022), (0.55, 0.55, 0.45), 'Spine')
    if KIND == 'climber':
        # harness webbing + rope coil on one shoulder + pack
        for sx in (-1, 1):
            box((sx * 0.07, 0.10, hz + 0.32), (0.03, 0.026, 0.34), P['vest'], 'Chest')
            box((sx * 0.07, -0.10, hz + 0.32), (0.03, 0.026, 0.34), P['vest'], 'Chest')
        box((0, -0.15, hz + 0.33), (0.26, 0.12, 0.34), (0.06, 0.07, 0.05), 'Chest')          # pack
        box((0, -0.215, hz + 0.40), (0.30, 0.04, 0.10), (0.30, 0.11, 0.02), 'Chest')         # rolled mat
        cx = -0.13
        for k in range(5):
            tube([dict(c=(cx, 0.0, hz + 0.42 + 0.012 * k), rx=0.17, ry=0.12, col=(0.28, 0.24, 0.16), w={'Chest': 1.0}),
                  dict(c=(cx, 0.0, hz + 0.432 + 0.012 * k), rx=0.17, ry=0.12, col=(0.28, 0.24, 0.16), w={'Chest': 1.0})]) if False else None
        tube([dict(c=(0, 0, hz + 0.43 + 0.014 * k), rx=0.205 * G, ry=0.135, col=(0.30, 0.25, 0.15), w={'Chest': 1.0}) for k in range(3)] , seg=SEG)
    if KIND == 'brute':
        # leather apron + shoulder straps + heavy belt + one big pauldron plate
        box((0, 0.15 * G, hz + 0.20), (0.28 * G, 0.03, 0.34), (0.16, 0.085, 0.04), 'Spine')
        for sx in (-1, 1):
            box((sx * 0.10 * G, 0.0, hz + 0.50), (0.06, 0.26, 0.03), (0.06, 0.04, 0.025), 'Chest', rot=(0, 0, 0))
    if KIND == 'runner':
        box((0, 0.11, hz + 0.20), (0.18, 0.02, 0.14), (0.035, 0.07, 0.045), 'Spine')     # hoodie pocket
        tube([dict(c=(0, 0.01, hz + 0.54 + 0.02 * k), rx=0.085, ry=0.085, col=(0.18, 0.04, 0.03), w={'Neck': 1.0}) for k in range(3)], seg=SEG)   # scarf
    if KIND == 'crawler':
        tube([dict(c=(0, 0, hz + 0.02 * k - 0.07), rx=0.18 * G, ry=0.115, col=(0.15, 0.045, 0.03), w={'Hips': 1.0}) for k in range(2)], seg=SEG)

# ------------------------------------------------------------------ finish mesh
for f in bm.faces:
    f.smooth = True
    for l in f.loops:
        l[colL] = (*_vc_by_vert.get(l.vert, SKIN), 1.0)
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
if LOD == 1:
    pass
me = bpy.data.meshes.new('Undead_' + KIND)
bm.to_mesh(me)
bm.free()
ob = bpy.data.objects.new('Undead_' + KIND, me)
scene.collection.objects.link(ob)
for n in BONE_ORDER:
    ob.vertex_groups.new(name=n)
mt = bpy.data.materials.new('undead_cloth_skin')
mt.use_nodes = True
nt = mt.node_tree
b = nt.nodes['Principled BSDF']
b.inputs['Roughness'].default_value = 0.88
b.inputs['Metallic'].default_value = 0.0
ca = nt.nodes.new('ShaderNodeVertexColor')
ca.layer_name = 'Col'
nt.links.new(ca.outputs['Color'], b.inputs['Base Color'])
me.materials.append(mt)
ob.parent = arm
md = ob.modifiers.new('Armature', 'ARMATURE')
md.object = arm

# ------------------------------------------------------------------ animation
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode='POSE')
pb = arm.pose.bones
for p in pb:
    p.rotation_mode = 'XYZ'
_prev = {}

def setrot(bone, rx=0.0, ry=0.0, rz=0.0):
    """Rotate `bone` by (rx,ry,rz) degrees about the WORLD axes of the rest pose (X right, Y forward, Z up)."""
    M = REST[bone]
    Rw = Euler((RAD(rx), RAD(ry), RAD(rz)), 'XYZ').to_matrix()
    Rl = M.inverted() @ Rw @ M
    e = Rl.to_euler('XYZ', _prev.get(bone, Euler((0, 0, 0))))
    _prev[bone] = e
    pb[bone].rotation_euler = e

HIPZ = K['hipz'] * S
def setloc(v):
    pb['Hips'].location = REST['Hips'].inverted() @ Vector(v)

def keyframe(frame):
    for n in BONE_ORDER:
        pb[n].keyframe_insert('rotation_euler', frame=frame)
    pb['Hips'].keyframe_insert('location', frame=frame)

def pose_clear():
    for n in BONE_ORDER:
        setrot(n)
    pb['Hips'].location = (0, 0, 0)

HUN = P['hunch']
ACTIONS = {}

def make(name, frames, fn, step=2, loop=True):
    act = bpy.data.actions.new(name)
    if arm.animation_data is None:
        arm.animation_data_create()
    arm.animation_data.action = act
    _prev.clear()
    fl = list(range(0, frames, step)) + ([frames] if not loop else [frames])
    for f in fl:
        t = f / frames
        pose_clear()
        fn(t)
        keyframe(f + 1)
    act.use_fake_user = True
    ACTIONS[name] = act
    return act

def base_lean(extra=0.0):
    """constant zombie hunch distributed over the spine."""
    setrot('Spine', rx=-(HUN * 0.45 + extra * 0.4))
    setrot('Chest', rx=-(HUN * 0.35 + extra * 0.3))
    setrot('Neck', rx=-(HUN * 0.12 + extra * 0.1))
    setrot('Head', rx=HUN * 0.15 - extra * 0.1)

def legs_gait(t, A, Kb, foot=0.5, off=0.0):
    for s, n, ph in ((1, 'R', 0.0), (-1, 'L', 0.5)):
        q = 2 * math.pi * (t + ph + off)
        hip = A * math.sin(q)
        kn = -(6 + Kb * max(0.0, math.cos(q + 0.4)) ** 1.2)
        setrot('UpperLeg_' + n, rx=hip, ry=-s * 3)
        setrot('LowerLeg_' + n, rx=kn)
        setrot('Foot_' + n, rx=-(hip + kn) * foot + 6 * math.sin(q))

def arms_pose(n_up_fwd, elbow, sway=0.0, t=0.0, spread=8):
    for s, n, ph in ((1, 'R', 0.0), (-1, 'L', 0.5)):
        q = 2 * math.pi * (t + ph)
        setrot('UpperArm_' + n, rx=n_up_fwd + sway * math.sin(q + math.pi), ry=-s * spread, rz=0)
        setrot('LowerArm_' + n, rx=elbow + sway * 0.4 * math.sin(q))
        setrot('Hand_' + n, rx=-10)

SP = P['speed']
def a_idle(t):
    q = 2 * math.pi * t
    base_lean(2)
    setrot('Chest', rx=-(HUN * 0.35 + 2) + 1.5 * math.sin(q), rz=3 * math.sin(q))
    setrot('Head', rx=HUN * 0.15 + 4 * math.sin(q + 1), rz=6 * math.sin(q * 0.5), ry=4 * math.sin(q * 0.5 + 1))
    arms_pose(28 if KIND != 'brute' else 14, 25, 3, t, 7)
    setrot('UpperLeg_R', rx=3, ry=-3); setrot('UpperLeg_L', rx=-2, ry=3)
    setrot('LowerLeg_R', rx=-6); setrot('LowerLeg_L', rx=-4)
    setloc((0.01 * math.sin(q), 0, -0.01 * (0.5 - 0.5 * math.cos(q))))

def a_walk(t):
    q = 2 * math.pi * t
    base_lean(4)
    legs_gait(t, 20 * SP if KIND != 'brute' else 17, 38)
    arms_pose(62 if KIND != 'crawler' else 70, 28, 14 if KIND != 'brute' else 8, t, 6)
    setrot('Chest', rx=-(HUN * 0.35 + 4 * 0.3), rz=7 * math.sin(q))
    setrot('Spine', rx=-(HUN * 0.45 + 2), rz=-4 * math.sin(q))
    setrot('Head', rx=HUN * 0.15, rz=-5 * math.sin(q), ry=7 * math.sin(q))
    setloc((0.015 * math.sin(q), 0, -0.018 * abs(math.cos(q)) * S))
    setrot('Hips', rz=-5 * math.sin(q), ry=2 * math.sin(q))

def a_run(t):
    q = 2 * math.pi * t
    base_lean(14)
    legs_gait(t, 52 if KIND != 'brute' else 38, 100, 0.55)
    for s, n, ph in ((1, 'R', 0.0), (-1, 'L', 0.5)):
        qa = 2 * math.pi * (t + ph + 0.5)
        setrot('UpperArm_' + n, rx=20 + 55 * math.sin(qa), ry=-s * 14)
        setrot('LowerArm_' + n, rx=75 + 25 * math.sin(qa))
    setrot('Chest', rx=-(HUN * 0.35 + 14 * 0.3), rz=10 * math.sin(q))
    setrot('Head', rx=HUN * 0.15 + 12, rz=-6 * math.sin(q))
    setloc((0.02 * math.sin(q), 0, 0.045 * S * (math.cos(2 * q) - 1) * 0.5))
    setrot('Hips', rz=-8 * math.sin(q))

def a_attack(t):
    # 0..0.36 raise both arms overhead and lean back; 0.36..0.5 slam; then recover
    if t < 0.36:
        u = t / 0.36; u = u * u * (3 - 2 * u)
    elif t < 0.5:
        u = 1.0 - (t - 0.36) / 0.14; u = max(u, 0.0)
        u = -0.1 + u * 1.1
    else:
        u = max(0.0, -0.1 * (1 - (t - 0.5) / 0.5))
    lean = -HUN * 0.8 + 18 * u - 38 * max(0.0, -u) * 0 - (30 * (1 - u) if t >= 0.36 and t < 0.6 else 0) * (0 if u > 0 else 1)
    up = u
    setrot('Spine', rx=-(HUN * 0.45) + 14 * up - (22 * (1 - min(1, up * 1.0)) if 0.36 <= t < 0.6 else 0))
    setrot('Chest', rx=-(HUN * 0.35) + 12 * up)
    setrot('Neck', rx=-HUN * 0.12 + 4 * up)
    setrot('Head', rx=HUN * 0.15 - 8 * up)
    for s, n in ((1, 'R'), (-1, 'L')):
        setrot('UpperArm_' + n, rx=40 + 135 * up, ry=-s * (10 + 6 * up))
        setrot('LowerArm_' + n, rx=25 + 20 * up)
    setrot('UpperLeg_R', rx=22 * (1 - up) + 8, ry=-3); setrot('UpperLeg_L', rx=-14 * (1 - up), ry=3)
    setrot('LowerLeg_R', rx=-12); setrot('LowerLeg_L', rx=-10)
    setloc((0, 0.07 * S * (1 - up) if 0.36 <= t < 0.6 else -0.03 * S * up, -0.03 * S * (1 - up) * (1 if 0.36 <= t < 0.6 else 0)))

def a_slice(t):
    # horizontal sweep: both arms swing across the body (world yaw)
    u = math.sin(math.pi * min(t / 0.7, 1.0)) if t < 0.7 else 0.0
    sw = -1 + 2 * min(t / 0.6, 1.0) if t < 0.6 else 1 - 2 * (t - 0.6) / 0.4 * 0.5
    base_lean(4)
    setrot('Spine', rx=-(HUN * 0.45 + 2), rz=40 * sw * -1)
    setrot('Chest', rx=-(HUN * 0.35), rz=30 * sw * -1)
    for s, n in ((1, 'R'), (-1, 'L')):
        setrot('UpperArm_' + n, rx=85, ry=-s * 10, rz=20 * sw)
        setrot('LowerArm_' + n, rx=20)
    setrot('UpperLeg_R', rx=14); setrot('UpperLeg_L', rx=-10)

def a_hit(t):
    u = math.sin(math.pi * min(t / 0.6, 1.0)) if t < 0.6 else 0.0
    base_lean(0)
    setrot('Spine', rx=-(HUN * 0.45) + 20 * u, rz=10 * u)
    setrot('Chest', rx=-(HUN * 0.35) + 16 * u)
    setrot('Head', rx=HUN * 0.15 + 24 * u, rz=-14 * u)
    for s, n in ((1, 'R'), (-1, 'L')):
        setrot('UpperArm_' + n, rx=28 - 40 * u, ry=-s * (7 + 30 * u))
        setrot('LowerArm_' + n, rx=25 + 20 * u)
    setloc((0, -0.05 * S * u, 0))

def a_death(t, back=True):
    u = min(t / 0.7, 1.0); u = u * u * (3 - 2 * u) if t < 0.7 else 1.0
    sgn = 1 if back else -1
    base_lean(0)
    setrot('Hips', rx=sgn * 92 * u)
    fall = 0.0
    setloc((0, 0, -(HIPZ - 0.15 * S) * u * 0.92 - 0.05 * S * u))
    for s, n in ((1, 'R'), (-1, 'L')):
        setrot('UpperArm_' + n, rx=(28 - sgn * 40 * u), ry=-s * (7 + 55 * u))
        setrot('LowerArm_' + n, rx=25 + 20 * u)
        setrot('UpperLeg_' + n, rx=sgn * 9 * u, ry=-s * 8 * u)
        setrot('LowerLeg_' + n, rx=-20 * u)
    setrot('Head', rx=HUN * 0.15 - sgn * 20 * u)

def a_climb(t):
    q = 2 * math.pi * t
    setrot('Spine', rx=-4); setrot('Chest', rx=-3); setrot('Head', rx=-15)
    for s, n, ph in ((1, 'R', 0.0), (-1, 'L', 0.5)):
        qa = 2 * math.pi * (t + ph)
        reach = 0.5 + 0.5 * math.sin(qa)           # 1 = hand high
        setrot('UpperArm_' + n, rx=100 + 75 * reach, ry=-s * (14 - 6 * reach))
        setrot('LowerArm_' + n, rx=75 - 55 * reach)
        setrot('Hand_' + n, rx=-20)
        lift = 0.5 + 0.5 * math.sin(qa + math.pi)
        setrot('UpperLeg_' + n, rx=25 + 60 * lift, ry=-s * 12)
        setrot('LowerLeg_' + n, rx=-30 - 70 * lift)
        setrot('Foot_' + n, rx=30)
    setloc((0.015 * math.sin(q), 0.04 * S, 0.03 * S * math.sin(2 * q)))
    setrot('Chest', rx=-3, rz=8 * math.sin(q))

def a_crawl(t):
    q = 2 * math.pi * t
    setrot('Hips', rx=-80)
    setloc((0, 0.0, -(HIPZ - 0.36 * S)))
    setrot('Spine', rx=-2); setrot('Chest', rx=-6, rz=10 * math.sin(q)); setrot('Neck', rx=24); setrot('Head', rx=8)
    for s, n, ph in ((1, 'R', 0.0), (-1, 'L', 0.5)):
        qa = 2 * math.pi * (t + ph)
        reach = math.sin(qa)
        setrot('UpperArm_' + n, rx=140 + 22 * reach, ry=-s * 14)
        setrot('LowerArm_' + n, rx=18 - 14 * reach)
        setrot('Hand_' + n, rx=-10 + 20 * reach)
        setrot('UpperLeg_' + n, rx=14 + 9 * math.sin(qa + math.pi), ry=-s * 10)
        setrot('LowerLeg_' + n, rx=-24 - 10 * max(0, math.sin(qa)))
        setrot('Foot_' + n, rx=50)

def a_crawl_idle(t):
    q = 2 * math.pi * t
    a_crawl(0.25)
    setrot('Chest', rx=14 + 1.5 * math.sin(q))
    setrot('Head', rx=24 + 5 * math.sin(q + 1), rz=8 * math.sin(q * 0.5))

make('Idle', 60, a_crawl_idle if KIND == 'crawler' else a_idle, step=4)
make('Walk', 36, a_crawl if KIND == 'crawler' else a_walk)
make('Run', 20, a_crawl if KIND == 'crawler' else a_run)
make('Attack', 33, a_attack, loop=False)
make('Attack2', 33, a_slice, loop=False)
make('Climb', 32, a_climb)
make('Hit', 14, a_hit, step=1, loop=False)
make('Death', 48, lambda t: a_death(t, True), step=2, loop=False)
make('Death2', 48, lambda t: a_death(t, False), step=2, loop=False)
make('Crawl', 36, a_crawl)
# KayKit-compatible clip names so npc_view.gd / npc_kinds.gd keep working unchanged
ALIAS = {'Walking_A': 'Walk', 'Walking_B': 'Crawl' if KIND == 'crawler' else 'Walk', 'Walking_C': 'Walk', 'Running_A': 'Climb' if False else 'Run',
         'Running_B': 'Run', '1H_Melee_Attack_Chop': 'Attack', '1H_Melee_Attack_Slice_Horizontal': 'Attack2',
         'Hit_A': 'Hit', 'Death_A': 'Death', 'Death_B': 'Death2'}
for new, old in ALIAS.items():
    c = ACTIONS[old].copy()
    c.name = new
    c.use_fake_user = True
bpy.ops.object.mode_set(mode='OBJECT')
arm.animation_data.action = ACTIONS['Idle']
pose_clear()

# ------------------------------------------------------------------ export
os.makedirs(OUT, exist_ok=True)
fn = os.path.join(OUT, 'Skeleton_%s%s.glb' % (KIND.capitalize(), '_far' if LOD else ''))
for o in scene.objects:
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=fn, export_format='GLB', export_yup=True, export_apply=False, export_materials='EXPORT',
                          export_animations=True, export_animation_mode='ACTIONS', export_force_sampling=True,
                          export_frame_range=False, export_optimize_animation_size=False, export_skins=True,
                          export_cameras=False, export_lights=False, export_def_bones=False, export_extras=False)
me.calc_loop_triangles()
print('EXPORT', fn, 'TRIS', len(me.loop_triangles), 'H', P['H'], 'actions', len(bpy.data.actions))

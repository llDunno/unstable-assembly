"""gunlib.py - shared helpers for generating the viewmodel guns with Blender (bpy), run with --background.

Conventions (Blender space): +Y = barrel direction, +Z = up, +X = right.  The glTF exporter (Y-up)
turns that into barrel = -Z, up = +Y, right = +X, in metres.  Origin = where the hand holds the gun.

Everything is built from a handful of primitives that get a bevel modifier (the bevel faces use the
'steel_worn' material slot so every edge carries a bright worn-metal highlight), smooth-by-angle
shading and a weighted-normal pass.  Parts are collected into groups; each group is joined into one
named node.
"""
import bpy, bmesh, math, os, sys
from mathutils import Vector, Matrix, Euler

RAD = math.radians
GROUPS = {}
MATCACHE = {}

# ---------------------------------------------------------------- materials
MATS = {
    # name: (base colour linear, metallic, roughness, emission colour, emission strength)
    'gunmetal_dark': ((0.085, 0.09, 0.105), 0.85, 0.40, None, 0),
    'steel_worn':    ((0.60, 0.62, 0.66), 1.0, 0.28, None, 0),
    'polymer_grip':  ((0.05, 0.054, 0.062), 0.0, 0.78, None, 0),
    'accent_amber':  ((0.888, 0.366, 0.042), 0.05, 0.5, None, 0),   # #F2A33A
    'hose_rubber':   ((0.035, 0.037, 0.042), 0.0, 0.88, None, 0),
    'glow_cyan':     ((0.02, 0.10, 0.12), 0.0, 0.3, (0.05, 0.75, 1.0), 2.0),
    'glow_orange':   ((0.15, 0.04, 0.0), 0.0, 0.3, (1.0, 0.20, 0.02), 1.4),
    'glow_amber':    ((0.15, 0.07, 0.0), 0.0, 0.3, (1.0, 0.40, 0.03), 1.25),
    'glow_white':    ((0.2, 0.18, 0.14), 0.0, 0.3, (1.0, 0.8, 0.55), 2.0),
    'wood_worn':     ((0.20, 0.11, 0.055), 0.0, 0.85, None, 0),
    'tape_cloth':    ((0.045, 0.047, 0.05), 0.0, 0.95, None, 0),
    'lens':          ((0.01, 0.02, 0.04), 0.0, 0.05, (0.02, 0.09, 0.14), 1.0),
    'screen':        ((0.01, 0.015, 0.02), 0.0, 0.2, (0.01, 0.05, 0.07), 1.0),
}


def mat(name):
    if name in MATCACHE and name in bpy.data.materials:
        return MATCACHE[name]
    c, m, r, e, es = MATS[name]
    mt = bpy.data.materials.new(name)
    mt.use_nodes = True
    b = mt.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = (c[0], c[1], c[2], 1)
    b.inputs['Metallic'].default_value = m
    b.inputs['Roughness'].default_value = r
    if e:
        b.inputs['Emission Color'].default_value = (e[0], e[1], e[2], 1)
        b.inputs['Emission Strength'].default_value = es
    MATCACHE[name] = mt
    return mt


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    GROUPS.clear()
    MATCACHE.clear()


# ---------------------------------------------------------------- object plumbing
def _link(ob):
    bpy.context.scene.collection.objects.link(ob)


def _apply_modifiers(ob):
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    ev = ob.evaluated_get(dg)
    me = bpy.data.meshes.new_from_object(ev)
    old = ob.data
    ob.modifiers.clear()
    ob.data = me
    bpy.data.meshes.remove(old)


def _smooth(ob, deg):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    for f in bm.faces:
        f.smooth = True
    for e in bm.edges:
        if len(e.link_faces) == 2:
            e.smooth = e.calc_face_angle(0.0) < RAD(deg)
        else:
            e.smooth = False
    bm.to_mesh(ob.data)
    bm.free()


def _emit(grp, bm, mats, name, bev=0.0025, seg=2, steel=None, cuts=None, wn=True, group_obj=True):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    _link(ob)
    mnames = list(mats)
    if steel is None:
        steel = (mnames[0] == 'gunmetal_dark')
    if steel and 'steel_worn' not in mnames:
        mnames.append('steel_worn')
    for m in mnames:
        me.materials.append(mat(m))
    # boolean cuts first
    if cuts:
        cutters = []
        for (c, s, rot) in cuts:
            cb = bmesh.new()
            bmesh.ops.create_cube(cb, size=1.0)
            M = Matrix.Translation(c) @ Euler([RAD(a) for a in rot]).to_matrix().to_4x4() @ \
                Matrix.Diagonal(Vector((s[0], s[1], s[2], 1)))
            bmesh.ops.transform(cb, matrix=M, verts=cb.verts)
            cm = bpy.data.meshes.new('cut')
            cb.to_mesh(cm)
            cb.free()
            co = bpy.data.objects.new('cut', cm)
            _link(co)
            md = ob.modifiers.new('bool', 'BOOLEAN')
            md.operation = 'DIFFERENCE'
            md.solver = 'EXACT'
            md.object = co
            cutters.append(co)
        _apply_modifiers(ob)
        for co in cutters:
            m = co.data
            bpy.data.objects.remove(co)
            bpy.data.meshes.remove(m)
    if bev > 0:
        d = min(ob.dimensions)
        w = min(bev, max(d * 0.3, 0.0004))
        md = ob.modifiers.new('bev', 'BEVEL')
        md.width = w
        md.segments = seg
        md.limit_method = 'ANGLE'
        md.angle_limit = RAD(32)
        md.use_clamp_overlap = True
        md.loop_slide = True
        if steel:
            md.material = len(mnames) - 1
        _apply_modifiers(ob)
    _smooth(ob, 52 if seg >= 2 else 30)
    if wn:
        md = ob.modifiers.new('wn', 'WEIGHTED_NORMAL')
        md.mode = 'FACE_AREA'
        md.weight = 50
        md.keep_sharp = True
        _apply_modifiers(ob)
    if group_obj:
        GROUPS.setdefault(grp, []).append(ob)
    return ob


def _xf(loc, rot):
    return Matrix.Translation(Vector(loc)) @ Euler([RAD(a) for a in rot]).to_matrix().to_4x4()


# ---------------------------------------------------------------- primitives
def box(grp, c, s, m='gunmetal_dark', rot=(0, 0, 0), bev=0.0025, seg=2, steel=None, cuts=None,
        taper=None, name='box', mats=None, group_obj=True):
    """Box centred at c with size s=(x,y,z). taper=(sx,sz) scales the front (+Y) end."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    if taper:
        for v in bm.verts:
            if v.co.y > 0:
                v.co.x *= taper[0]
                v.co.z *= taper[1]
    bmesh.ops.transform(bm, matrix=_xf(c, rot) @ Matrix.Diagonal(Vector((s[0], s[1], s[2], 1))), verts=bm.verts)
    return _emit(grp, bm, mats or [m], name, bev, seg, steel, cuts, group_obj=group_obj)


def cyl(grp, c, r, l, axis='Y', m='gunmetal_dark', seg=20, r2=None, bev=0.0015, bseg=1, steel=None,
        rot=(0, 0, 0), name='cyl', cuts=None, wn=True, group_obj=True, cap=True):
    """Cylinder/cone along axis. r is the rear/-axis end radius, r2 the front/+axis end."""
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=cap, cap_tris=False, segments=seg, radius1=r,
                          radius2=(r if r2 is None else r2), depth=l)
    R = {'Z': Matrix.Identity(4),
         'Y': Matrix.Rotation(RAD(-90), 4, 'X'),
         'X': Matrix.Rotation(RAD(90), 4, 'Y')}[axis]
    bmesh.ops.transform(bm, matrix=_xf(c, rot) @ R, verts=bm.verts)
    return _emit(grp, bm, [m], name, bev, bseg, steel, cuts, wn=wn, group_obj=group_obj)


def sphere(grp, c, r, m='gunmetal_dark', seg=16, ring=10, scale=(1, 1, 1), name='sph', group_obj=True):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=ring, radius=r)
    bmesh.ops.transform(bm, matrix=Matrix.Translation(Vector(c)) @ Matrix.Diagonal(Vector((scale[0], scale[1], scale[2], 1))), verts=bm.verts)
    return _emit(grp, bm, [m], name, 0, 1, False, None, group_obj=group_obj)


def tube(grp, c, r_out, r_in, l, axis='Y', m='gunmetal_dark', seg=24, bev=0.0012, bseg=1, steel=None,
         name='tube', r_out2=None, rot=(0, 0, 0), group_obj=True):
    """Hollow cylinder (collar / ring)."""
    bm = bmesh.new()
    ro2 = r_out if r_out2 is None else r_out2
    ring = {}
    for key, (rad, z) in {'oa': (r_out, -l / 2), 'ob': (ro2, l / 2), 'ia': (r_in, -l / 2), 'ib': (r_in, l / 2)}.items():
        ring[key] = [bm.verts.new((rad * math.cos(2 * math.pi * i / seg), rad * math.sin(2 * math.pi * i / seg), z)) for i in range(seg)]
    for i in range(seg):
        j = (i + 1) % seg
        bm.faces.new((ring['oa'][i], ring['oa'][j], ring['ob'][j], ring['ob'][i]))   # outer wall
        bm.faces.new((ring['ia'][j], ring['ia'][i], ring['ib'][i], ring['ib'][j]))   # inner wall
        bm.faces.new((ring['oa'][j], ring['oa'][i], ring['ia'][i], ring['ia'][j]))   # cap a
        bm.faces.new((ring['ob'][i], ring['ob'][j], ring['ib'][j], ring['ib'][i]))   # cap b
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    R = {'Z': Matrix.Identity(4), 'Y': Matrix.Rotation(RAD(-90), 4, 'X'), 'X': Matrix.Rotation(RAD(90), 4, 'Y')}[axis]
    bmesh.ops.transform(bm, matrix=_xf(c, rot) @ R, verts=bm.verts)
    return _emit(grp, bm, [m], name, bev, bseg, steel, None, group_obj=group_obj)


def _map(plane, u, v, w):
    if plane == 'YZ':
        return (w, u, v)
    if plane == 'XZ':
        return (u, w, v)
    return (u, v, w)  # 'XY'


def prism(grp, pts, a0, a1, plane='YZ', m='gunmetal_dark', bev=0.0025, seg=2, steel=None, cuts=None,
          name='prism', mats=None, rot=None, origin=(0, 0, 0), group_obj=True, wn=True):
    """Extrude the 2D polygon pts. plane 'YZ': pts=(y,z) extruded along X from a0..a1;
    'XZ': pts=(x,z) along Y; 'XY': pts=(x,y) along Z."""
    bm = bmesh.new()
    lo = [bm.verts.new(_map(plane, u, v, a0)) for (u, v) in pts]
    hi = [bm.verts.new(_map(plane, u, v, a1)) for (u, v) in pts]
    n = len(pts)
    bm.faces.new(lo)
    bm.faces.new(hi[::-1])
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((lo[i], lo[j], hi[j], hi[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if rot is not None:
        bmesh.ops.transform(bm, matrix=_xf(origin, rot), verts=bm.verts)
    return _emit(grp, bm, mats or [m], name, bev, seg, steel, cuts, group_obj=group_obj, wn=wn)


def ring(grp, c, R, r, axis='Y', m='glow_cyan', seg=24, mseg=8, name='ring', group_obj=True):
    """Torus."""
    bm = bmesh.new()
    verts = []
    for i in range(seg):
        a = 2 * math.pi * i / seg
        row = []
        for j in range(mseg):
            b = 2 * math.pi * j / mseg
            rr = R + r * math.cos(b)
            row.append(bm.verts.new((rr * math.cos(a), rr * math.sin(a), r * math.sin(b))))
        verts.append(row)
    for i in range(seg):
        for j in range(mseg):
            i2, j2 = (i + 1) % seg, (j + 1) % mseg
            bm.faces.new((verts[i][j], verts[i2][j], verts[i2][j2], verts[i][j2]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    Rm = {'Z': Matrix.Identity(4), 'Y': Matrix.Rotation(RAD(-90), 4, 'X'), 'X': Matrix.Rotation(RAD(90), 4, 'Y')}[axis]
    bmesh.ops.transform(bm, matrix=Matrix.Translation(Vector(c)) @ Rm, verts=bm.verts)
    return _emit(grp, bm, [m], name, 0, 1, False, None, group_obj=group_obj)


def _catmull(pts, n):
    P = [pts[0]] + list(pts) + [pts[-1]]
    out = []
    segs = len(pts) - 1
    for s in range(segs):
        p0, p1, p2, p3 = [Vector(p) for p in P[s:s + 4]]
        for k in range(n):
            t = k / n
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t +
                              (-p0 + 3 * p1 - 3 * p2 + p3) * t ** 3))
    out.append(Vector(pts[-1]))
    return out


def hose(grp, pts, r=0.005, seg=8, per=8, m='hose_rubber', name='hose', group_obj=True):
    """Smooth tube through the control points (Catmull-Rom)."""
    path = _catmull(pts, per)
    bm = bmesh.new()
    rings = []
    prev_n = None
    for i, p in enumerate(path):
        t = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
        if prev_n is None:
            a = Vector((0, 0, 1)) if abs(t.z) < 0.9 else Vector((1, 0, 0))
            nrm = t.cross(a).normalized()
        else:
            nrm = (prev_n - t * prev_n.dot(t)).normalized()
        prev_n = nrm
        bn = t.cross(nrm)
        rings.append([bm.verts.new(p + (nrm * math.cos(2 * math.pi * k / seg) + bn * math.sin(2 * math.pi * k / seg)) * r) for k in range(seg)])
    for i in range(len(rings) - 1):
        for k in range(seg):
            k2 = (k + 1) % seg
            bm.faces.new((rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]))
    bm.faces.new(rings[0][::-1])
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return _emit(grp, bm, [m], name, 0, 1, False, None, group_obj=group_obj)


def bolt(grp, c, axis='X', sign=1, r=0.0042, h=0.003, seg=6, m='steel_worn', group_obj=True):
    cc = Vector(c)
    off = {'X': Vector((sign * h / 2, 0, 0)), 'Y': Vector((0, sign * h / 2, 0)), 'Z': Vector((0, 0, sign * h / 2))}[axis]
    return cyl(grp, cc + off, r, h, axis=axis, m=m, seg=seg, bev=0, wn=False, name='bolt', group_obj=group_obj)


def bolts(grp, centres, axis='X', sign=1, **kw):
    for c in centres:
        bolt(grp, c, axis, sign, **kw)


def _clip(poly, lo, hi):
    """Clip polygon to lo<=u<=hi."""
    def clip_edge(pl, inside, inter):
        out = []
        for i in range(len(pl)):
            a, b = pl[i], pl[(i + 1) % len(pl)]
            ia, ib = inside(a), inside(b)
            if ia:
                out.append(a)
            if ia != ib:
                out.append(inter(a, b))
        return out
    def ix(val):
        return lambda a, b: (val, a[1] + (b[1] - a[1]) * (val - a[0]) / (b[0] - a[0]))
    poly = clip_edge(poly, lambda p: p[0] >= lo, ix(lo))
    if poly:
        poly = clip_edge(poly, lambda p: p[0] <= hi, ix(hi))
    return poly


def hazard(grp, plane, origin_uv, W, H, a0, thick=0.0012, stripe=0.006, m='accent_amber', every=2, slant=1.0, group_obj=True):
    """Amber diagonal stripes in a W x H rectangle (u,v from origin_uv), raised from a0 by thick (or sunk if negative)."""
    u0, v0 = origin_uv
    k = -H * slant
    n = 0
    while k < W:
        if n % every == 0:
            poly = [(k, 0), (k + stripe, 0), (k + stripe + H * slant, H), (k + H * slant, H)]
            poly = _clip(poly, 0, W)
            if len(poly) >= 3:
                pts = [(u0 + p[0], v0 + p[1]) for p in poly]
                lo, hi = (a0, a0 + thick) if thick > 0 else (a0 + thick, a0)
                prism(grp, pts, lo, hi, plane=plane, m=m, bev=0, seg=1, steel=False, wn=False, name='haz', group_obj=group_obj)
        k += stripe
        n += 1


def ribs(grp, c0, step, count, size, axis_step='Z', m='polymer_grip', bev=0.0008, rot=(0, 0, 0)):
    for i in range(count):
        c = Vector(c0) + Vector({'X': (1, 0, 0), 'Y': (0, 1, 0), 'Z': (0, 0, 1)}[axis_step]) * (step * i)
        box(grp, c, size, m, rot=rot, bev=bev, seg=1, steel=False, name='rib')


# ---------------------------------------------------------------- finishing
def empty(name, loc, parent=None):
    e = bpy.data.objects.new(name, None)
    e.empty_display_type = 'PLAIN_AXES'
    e.empty_display_size = 0.02
    e.location = loc
    _link(e)
    if parent:
        e.parent = parent
        e.matrix_parent_inverse = parent.matrix_world.inverted()
    return e


def merge(grp, name, pivot=(0, 0, 0), parent=None, objs=None):
    objs = objs if objs is not None else GROUPS.get(grp, [])
    if not objs:
        raise RuntimeError('empty group ' + grp)
    for o in bpy.context.scene.objects:
        o.select_set(False)
    with bpy.context.temp_override(active_object=objs[0], selected_editable_objects=objs, selected_objects=objs):
        bpy.ops.object.join()
    ob = objs[0]
    ob.name = name
    ob.data.name = name
    p = Vector(pivot)
    if p.length > 0:
        ob.data.transform(Matrix.Translation(-p))
        ob.location = p
    if parent:
        ob.parent = parent
        ob.matrix_parent_inverse = parent.matrix_world.inverted()
    return ob


def tri_count(ob):
    me = ob.data
    me.calc_loop_triangles()
    return len(me.loop_triangles)


def export(path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    for o in bpy.context.scene.objects:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', export_yup=True, export_apply=False,
                              export_materials='EXPORT', export_normals=True, export_cameras=False,
                              export_lights=False, export_extras=False, use_selection=False,
                              export_image_format='AUTO', export_texcoords=True, export_tangents=False)
    tot = 0
    rep = []
    for o in bpy.context.scene.objects:
        if o.type == 'MESH':
            t = tri_count(o)
            tot += t
            rep.append('%s=%d' % (o.name, t))
    print('EXPORT', path, 'TRIS', tot, ' '.join(rep))
    return tot


def finish_dims():
    mn = Vector((1e9, 1e9, 1e9))
    mx = Vector((-1e9, -1e9, -1e9))
    for o in bpy.context.scene.objects:
        if o.type == 'MESH':
            for corner in o.bound_box:
                w = o.matrix_world @ Vector(corner)
                for i in range(3):
                    mn[i] = min(mn[i], w[i])
                    mx[i] = max(mx[i], w[i])
    print('BBOX min', tuple(round(x, 3) for x in mn), 'max', tuple(round(x, 3) for x in mx), 'LEN(y)=%.3f' % (mx.y - mn.y))


def quad(grp, name, c, w, h, rot=(0, 0, 0), m='screen', group_obj=True):
    """Flat quad in the local XY plane facing +Z, UVs 0..1 (v=1 at +Y/top), transformed by rot/c."""
    bm = bmesh.new()
    vs = [bm.verts.new((-w / 2, -h / 2, 0)), bm.verts.new((w / 2, -h / 2, 0)),
          bm.verts.new((w / 2, h / 2, 0)), bm.verts.new((-w / 2, h / 2, 0))]
    f = bm.faces.new(vs)
    uv = bm.loops.layers.uv.new('UVMap')
    for l, (u, v) in zip(f.loops, [(0, 0), (1, 0), (1, 1), (0, 1)]):
        l[uv].uv = (u, v)
    bmesh.ops.transform(bm, matrix=_xf(c, rot), verts=bm.verts)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat(m))
    ob = bpy.data.objects.new(name, me)
    _link(ob)
    if group_obj:
        GROUPS.setdefault(grp, []).append(ob)
    return ob


def lathe(grp, c, pts, seg=24, m='gunmetal_dark', name='lathe', bev=0, group_obj=True, closed_ends=True, axis='Y', smooth=1):
    """Revolve profile pts=(radius, y) around the Y axis through centre c."""
    bm = bmesh.new()
    rows = []
    for (r, y) in pts:
        rows.append([bm.verts.new((r * math.cos(2 * math.pi * i / seg), y, r * math.sin(2 * math.pi * i / seg)) if axis == 'Y' else (r * math.cos(2 * math.pi * i / seg), r * math.sin(2 * math.pi * i / seg), y)) for i in range(seg)])
    for a in range(len(rows) - 1):
        for i in range(seg):
            j = (i + 1) % seg
            bm.faces.new((rows[a][i], rows[a][j], rows[a + 1][j], rows[a + 1][i]))
    if closed_ends:
        if pts[0][0] > 0: bm.faces.new(rows[0][::-1])
        if pts[-1][0] > 0: bm.faces.new(rows[-1])
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.transform(bm, matrix=Matrix.Translation(Vector(c)), verts=bm.verts)
    return _emit(grp, bm, [m], name, bev, 1, False, None, group_obj=group_obj)


def pgrip(grp, yb, yf, ztop, zbot, hw, rake=0.016, nrib=9, m='polymer_grip', cap=True):
    """Polymer pistol grip: back edge at yb, front at yf (at ztop), leaning back by rake going down."""
    prism(grp, [(yb, ztop), (yf, ztop), (yf - rake * 0.75, zbot), (yb - rake, zbot)], -hw, hw, 'YZ', m=m, bev=0.003, name='grip', steel=False)
    h = ztop - zbot
    for i in range(nrib):
        z = ztop - 0.012 - i * (h - 0.02) / max(nrib - 1, 1)
        t = (ztop - z) / h
        box(grp, (0, yb - rake * t - 0.001, z), (hw * 2 + 0.002, 0.0035, 0.0045), m, bev=0.0009, seg=1, steel=False, name='rib')
        box(grp, (0, yf - rake * 0.75 * t + 0.001, z), (hw * 2 + 0.002, 0.0035, 0.0045), m, bev=0.0009, seg=1, steel=False, name='rib')
    if cap:
        box(grp, (0, (yb + yf) / 2 - rake - 0.002, zbot - 0.005), (hw * 2 + 0.008, yf - yb + 0.012, 0.011), bev=0.003, name='basecap')


def guard(grp, y0, y1, ztop, zbot, hw=0.0055):
    prism(grp, [(y0, zbot), (y1, zbot), (y1, ztop), (y1 - 0.011, ztop), (y1 - 0.011, zbot + 0.011), (y0, zbot + 0.011)], -hw, hw, 'YZ', bev=0.0014, seg=1, name='guard')


def trigger(grp, y, ztop, m='accent_amber', hw=0.0045):
    prism(grp, [(y, ztop), (y + 0.011, ztop), (y + 0.009, ztop - 0.02), (y + 0.003, ztop - 0.040), (y - 0.004, ztop - 0.038), (y + 0.002, ztop - 0.02)], -hw, hw, 'YZ', m=m, bev=0.001, seg=1, steel=False, name='trigger')

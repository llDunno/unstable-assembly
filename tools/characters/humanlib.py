"""Blender-side library of the human pipeline (imported by build_humans.py; needs bpy)."""
import bpy, bmesh, os, math, json
from mathutils import Vector, Matrix, kdtree

import paths

# ------------------------------------------------------------------------------------------------------ constants
REGIONS = ["head", "neck", "torso_u", "torso_l", "arm_u", "arm_l", "hand", "thigh", "calf", "foot"]
SPINE_U = ("spine_02", "spine_03", "clavicle_l", "clavicle_r")
SPINE_L = ("root", "pelvis", "spine_01")
FINGERS = ("index", "middle", "ring", "pinky", "thumb")
LOD_RATIO = {0: 1.0, 1: None, 2: None}          # LOD1/LOD2 use a triangle target per body, see TARGET_TRIS
TARGET_TRIS = {1: 3300, 2: 700}                  # body only; with eyes and brows the dressed character is about 4000 / 900
EYE_TRIS = {0: None, 1: 100}
BROW_TRIS = {0: None, 1: 160}
POINTS = ["head_top", "hair", "face", "neck", "chest", "back", "shoulder_l", "shoulder_r", "waist_front", "waist_back", "hand_l", "hand_r"]

# "plain" (less muscular) shape: per bone, how the skin around its axis is scaled. radial = around the bone segment,
# torso = width (x) and depth (y) about the body centre line. Female factors are applied as (1 - (1 - k) * F_FACTOR).
PLAIN = {
    "upperarm": ("radial", 0.74), "lowerarm": ("radial", 0.82), "thigh": ("radial", 0.83), "calf": ("radial", 0.88),
    "clavicle": ("torso", 0.92, 0.98),
    "spine_03": ("torso", 0.83, 0.88), "spine_02": ("torso", 0.88, 0.92), "spine_01": ("torso", 0.93, 0.94), "pelvis": ("torso", 0.95, 0.95),
    "neck_01": ("radial", 0.93)}
F_FACTOR = 0.8


def weld_key(p):
    return (round(p.x * 20000), round(p.y * 20000), round(p.z * 20000))


def region_of_bone(name):
    if name == "Head":
        return "head"
    if name == "neck_01":
        return "neck"
    if name in SPINE_U:
        return "torso_u"
    if name in SPINE_L:
        return "torso_l"
    if name.startswith("upperarm"):
        return "arm_u"
    if name.startswith("lowerarm"):
        return "arm_l"
    if name.startswith("hand") or name.split("_")[0] in FINGERS:
        return "hand"
    if name.startswith("thigh"):
        return "thigh"
    if name.startswith("calf"):
        return "calf"
    if name.startswith("foot") or name.startswith("ball"):
        return "foot"
    return None


# ------------------------------------------------------------------------------------------------------ scene helpers
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def import_gltf(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    return [o for o in bpy.data.objects if o not in before]


def link(o):
    if o.name not in bpy.context.scene.collection.objects:
        bpy.context.scene.collection.objects.link(o)


def select_only(objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]


def make_material(name, color=(0.8, 0.8, 0.8, 1.0)):
    m = bpy.data.materials.get(name)
    if m is None:
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = color
    return m


def tri_count(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


def dominant_regions(obj, arm):
    """Per vertex: dict region -> summed weight."""
    groups = {g.index: region_of_bone(g.name) for g in obj.vertex_groups}
    out = []
    for v in obj.data.vertices:
        d = {}
        for ge in v.groups:
            r = groups.get(ge.group)
            if r:
                d[r] = d.get(r, 0.0) + ge.weight
        out.append(d)
    return out


def boundary_planes(arm):
    """Planes that give the region borders a clean cut: (region on the + side, region on the - side, point, normal, side filter)."""
    B = arm.data.bones
    up = Vector((0, 0, 1))
    out = [("torso_u", "torso_l", B["spine_02"].head_local.copy(), up, None),
           ("neck", "torso_u", B["neck_01"].head_local.copy(), up, None),
           ("head", "neck", B["Head"].head_local.copy(), up, None)]
    for sd, sg in (("l", 1), ("r", -1)):
        ua = (B["upperarm_" + sd].tail_local - B["upperarm_" + sd].head_local).normalized()
        out.append(("arm_l", "arm_u", B["lowerarm_" + sd].head_local.copy(), ua, sg))
        th = (B["thigh_" + sd].tail_local - B["thigh_" + sd].head_local).normalized()
        out.append(("calf", "thigh", B["calf_" + sd].head_local.copy(), th, sg))
        ca = (B["calf_" + sd].tail_local - B["calf_" + sd].head_local).normalized()
        out.append(("foot", "calf", B["foot_" + sd].head_local.copy(), ca, sg))
    return out


def cut_borders(obj, arm):
    """Bisects the mesh at the border planes so a border can follow a straight line (new loops of vertices), see assign_regions."""
    bm = bmesh.new(); bm.from_mesh(obj.data)
    for a, b, co, no, sg in boundary_planes(arm):
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        bmesh.ops.bisect_plane(bm, geom=geom, plane_co=co, plane_no=no, dist=1e-5)
    bm.to_mesh(obj.data); bm.free()
    obj.data.update()


def assign_regions(obj, arm, straight=True):
    """Gives every face the region with the most weight over its corners; stores material slots reg_<name>."""
    me = obj.data
    vreg = dominant_regions(obj, arm)
    me.materials.clear()
    for r in REGIONS:
        me.materials.append(make_material("reg_" + r))
    counts = {r: 0 for r in REGIONS}
    for p in me.polygons:
        acc = {}
        for vi in p.vertices:
            for r, w in vreg[vi].items():
                acc[r] = acc.get(r, 0.0) + w
        r = max(acc, key=acc.get) if acc else "torso_l"
        p.material_index = REGIONS.index(r)
    smooth_labels(me, 2)
    # straight borders: faces of the two regions next to a plane take the region of the side of the plane they lie on
    for a, b, co, no, sg in (boundary_planes(arm) if straight else []):
        ia, ib = REGIONS.index(a), REGIONS.index(b)
        for p in me.polygons:
            if p.material_index not in (ia, ib):
                continue
            c = p.center
            if sg is not None and c.x * sg < 0.02:
                continue
            if a in ("neck", "head") and abs(c.x) > 0.075:   # the neck plane would cut into the shoulder muscles
                continue
            p.material_index = ia if (c - co).dot(no) > 0 else ib
    for p in me.polygons:
        counts[REGIONS[p.material_index]] += 1
    return counts


def smooth_labels(me, rounds):
    """Majority filter on the region of faces (adjacency by position, so UV seams do not matter): removes the saw teeth that a
    per-face choice leaves along a border, without changing which regions exist."""
    key = lambda vi: weld_key(me.vertices[vi].co)
    edges = {}
    for p in me.polygons:
        vs = [key(v) for v in p.vertices]
        for i in range(len(vs)):
            e = frozenset((vs[i], vs[(i + 1) % len(vs)]))
            edges.setdefault(e, []).append(p.index)
    nbrs = [[] for _ in me.polygons]
    for lst in edges.values():
        if len(lst) == 2:
            nbrs[lst[0]].append(lst[1]); nbrs[lst[1]].append(lst[0])
    for _ in range(rounds):
        new = [p.material_index for p in me.polygons]
        for p in me.polygons:
            cnt = {}
            for n in nbrs[p.index]:
                m = me.polygons[n].material_index
                cnt[m] = cnt.get(m, 0) + 1
            if not cnt:
                continue
            best = max(cnt, key=cnt.get)
            if best != p.material_index and cnt[best] >= 2 and cnt.get(p.material_index, 0) <= 1:
                new[p.index] = best
        for p in me.polygons:
            p.material_index = new[p.index]


def vertex_weights(obj):
    """List (per vertex) of {bone name: weight}, top 4 normalised."""
    names = {g.index: g.name for g in obj.vertex_groups}
    out = []
    for v in obj.data.vertices:
        d = sorted(((names[g.group], g.weight) for g in v.groups if g.weight > 1e-4), key=lambda t: -t[1])[:4]
        s = sum(w for _, w in d) or 1.0
        out.append({n: w / s for n, w in d})
    return out


# ------------------------------------------------------------------------------------------------------ plain shape
def bone_segments(arm):
    return {b.name: (b.head_local.copy(), b.tail_local.copy()) for b in arm.data.bones}


def plain_pos(p, wts, segs, fem):
    acc = Vector((0, 0, 0)); tw = 0.0
    for bn, w in wts.items():
        key = bn[:-2] if bn.endswith(("_l", "_r")) else bn
        spec = PLAIN.get(key)
        q = p
        if spec and bn in segs:
            f = (lambda k: 1.0 - (1.0 - k) * F_FACTOR) if fem else (lambda k: k)
            a, b = segs[bn]
            if spec[0] == "radial":
                ab = b - a
                t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
                c = a + ab * t
                q = c + (p - c) * f(spec[1])
            else:
                ab = b - a
                t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
                cy = (a + ab * t).y
                q = Vector((p.x * f(spec[1]), cy + (p.y - cy) * f(spec[2]), p.z))
        acc += q * w; tw += w
    return acc / tw if tw > 0 else p


def add_plain_key(obj, segs, fem, wts=None):
    wts = wts or vertex_weights(obj)
    obj.shape_key_add(name="Basis", from_mix=False)
    key = obj.shape_key_add(name="plain", from_mix=False)
    for i, v in enumerate(obj.data.vertices):
        key.data[i].co = plain_pos(v.co, wts[i], segs, fem)
    key.value = 0.0


# ------------------------------------------------------------------------------------------------------ armature extras
def extreme_y(obj, z, halfw=0.05, front=True, zr=0.02):
    ys = [v.co.y for v in obj.data.vertices if abs(v.co.z - z) < zr and abs(v.co.x) < halfw]
    if not ys:
        return 0.0
    return min(ys) if front else max(ys)   # the body faces -Y in Blender (+Z in glTF)


def add_points(arm, body):
    """Adds handslot_l/r and the twelve wp_<point> bones. Their orientation does not matter for skinned items."""
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones
    H = lambda n: eb[n].head.copy()
    head = H("Head"); neck = H("neck_01"); s3 = H("spine_03"); pel = H("pelvis"); s1 = H("spine_01")
    top = max(v.co.z for v in body.data.vertices if v.co.z > head.z)
    zeye = head.z + 0.8 * (top - head.z) * 0.62
    pts = {}
    pts["head_top"] = (Vector((0, head.y, top)), "Head")
    pts["hair"] = (Vector((0, head.y, head.z + (top - head.z) * 0.62)), "Head")
    pts["face"] = (Vector((0, extreme_y(body, head.z + (top - head.z) * 0.45, 0.02, True, 0.03), head.z + (top - head.z) * 0.45)), "Head")
    pts["neck"] = (neck + Vector((0, 0, 0.03)), "neck_01")
    zc = s3.z - 0.03
    pts["chest"] = (Vector((0, extreme_y(body, zc, 0.05, True), zc)), "spine_03")
    pts["back"] = (Vector((0, extreme_y(body, zc, 0.05, False), zc)), "spine_03")
    for sd in ("l", "r"):
        pts["shoulder_" + sd] = (H("upperarm_" + sd) + Vector((0, 0, 0.03)), "clavicle_" + sd)
    zw = s1.z
    pts["waist_front"] = (Vector((0, extreme_y(body, zw, 0.05, True), zw)), "spine_01")
    pts["waist_back"] = (Vector((0, extreme_y(body, zw, 0.05, False), zw)), "spine_01")
    for sd in ("l", "r"):
        hnd = H("hand_" + sd); mid = H("middle_01_" + sd)
        grip = hnd.lerp(mid, 0.55) + Vector((0, 0, -0.012))
        e = eb.new("handslot_" + sd); e.head = grip; e.tail = grip + Vector((0, 0, 0.04)); e.parent = eb["hand_" + sd]
        pts["hand_" + sd] = (grip, "hand_" + sd)
    for name, (pos, parent) in pts.items():
        if name.startswith("hand_"):
            e = eb.new("wp_" + name); e.head = pos; e.tail = pos + Vector((0, 0, 0.04)); e.parent = eb["handslot_" + name[-1]]
            continue
        e = eb.new("wp_" + name); e.head = pos; e.tail = pos + Vector((0, 0, 0.04)); e.parent = eb[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    return {n: tuple(round(c, 4) for c in p) for n, (p, _) in pts.items()}


# ------------------------------------------------------------------------------------------------------ LODs
def copy_mesh_object(src, name):
    o = src.copy(); o.data = src.data.copy(); o.name = name; o.data.name = name
    o.modifiers.clear()
    link(o)
    o.parent = src.parent
    o.matrix_parent_inverse = src.matrix_parent_inverse.copy()
    return o


def decimate_to(o, target_tris):
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True); bpy.context.view_layer.objects.active = o
    bpy.ops.object.mode_set(mode="OBJECT")
    # custom normals do not survive decimation
    try:
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
    except Exception:
        pass
    bm = bmesh.new(); bm.from_mesh(o.data)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bm.to_mesh(o.data); bm.free()
    cur = tri_count(o)
    if target_tris and cur > target_tris:
        md = o.modifiers.new("dec", "DECIMATE")
        md.decimate_type = "COLLAPSE"
        md.ratio = target_tris / cur
        md.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=md.name)
    for p in o.data.polygons:
        p.use_smooth = True
    o.data.update()


def add_armature_modifier(o, arm):
    md = o.modifiers.new("Armature", "ARMATURE")
    md.object = arm


# ------------------------------------------------------------------------------------------------------ export
def export_glb(path, objs):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    select_only(objs)
    bpy.ops.export_scene.gltf(
        filepath=path, export_format="GLB", use_selection=True, export_yup=True, export_apply=False,
        export_animations=False, export_skins=True, export_morph=True, export_morph_normal=False,
        export_texcoords=True, export_normals=True, export_materials="EXPORT", export_image_format="NONE",
        export_vertex_color="ACTIVE", export_all_influences=False, export_cameras=False, export_lights=False,
        export_extras=False, export_def_bones=False)
    print("wrote", path, os.path.getsize(path), "bytes")


# ------------------------------------------------------------------------------------------------------ garments
DBG = {}
ROLE_NAMES = ["main", "second", "trim"]


def flatten_open_edges(edges, segs, bone_names, dl):
    """The open edge of a shell follows the zigzag of the triangles of the body. Every closed edge loop is moved into the plane
    across its bone axis at the loop's mean position, so hems, cuffs and waists are straight lines."""
    parent = {}
    def find(x):
        while parent.setdefault(x, x) != x:
            parent[x] = parent[parent[x]]
            x = parent[x]
        return x
    open_edges = [lst[0] for lst in edges.values() if len(lst) == 1]
    for a, b in open_edges:
        parent[find(a[0])] = find(b[0])
    loops = {}
    for a, b in open_edges:
        for v in (a[0], b[0]):
            loops.setdefault(find(v), set()).add(v)
    for verts in loops.values():
        votes = {}
        for v in verts:
            w = {bone_names[g]: x for g, x in v[dl].items()}
            if w:
                bn = max(w, key=w.get)
                votes[bn] = votes.get(bn, 0) + 1
        if not votes:
            continue
        bn = max(votes, key=votes.get)
        h, t = segs[bn]
        ax = (t - h).normalized()
        ss = [(v.co - h).dot(ax) for v in verts]
        mean = sum(ss) / len(ss)
        for v, sv in zip(verts, ss):
            v.co += ax * (mean - sv)


def _hash3(ix, iy, iz, seed):
    h = (ix * 73856093) ^ (iy * 19349663) ^ (iz * 83492791) ^ (seed * 2654435761)
    h = (h ^ (h >> 13)) * 1274126177
    h = h ^ (h >> 16)
    return (h & 0xFFFFFF) / float(0x1000000)


def vnoise3(p, freq, seed):
    """Smooth value noise in 0..1 (deterministic; the same position gives the same value in every level of detail)."""
    x, y, z = p.x * freq, p.y * freq, p.z * freq
    ix, iy, iz = math.floor(x), math.floor(y), math.floor(z)
    fx, fy, fz = x - ix, y - iy, z - iz
    fx, fy, fz = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy), fz * fz * (3 - 2 * fz)
    def l(a, b, t):
        return a + (b - a) * t
    c = [[[_hash3(ix + i, iy + j, iz + k, seed) for k in (0, 1)] for j in (0, 1)] for i in (0, 1)]
    return l(l(l(c[0][0][0], c[0][0][1], fz), l(c[0][1][0], c[0][1][1], fz), fy),
             l(l(c[1][0][0], c[1][0][1], fz), l(c[1][1][0], c[1][1][1], fz), fy), fx)


def tatter_select(me, sel, spec, lod):
    """Torn cloth: drops faces of the selected body polygons so the garment gets ragged hems and holes.
    spec: {"seed", "borders": [region names whose border with the garment is torn], "depth": ragged depth in m, "freq": noise frequency of the hem,
           "holes": fraction (0..0.4) of the cloth that is missing, "hole_size": hole size in m}. Holes are only made at lod 0;
    the hem is torn at lod 0 and 1."""
    seed = int(spec.get("seed", 1))
    selset = set(p.index for p in sel)
    # border edges (welded) of the selection and the region on the other side
    edge_polys = {}
    for p in me.polygons:
        vs = p.vertices
        for i in range(len(vs)):
            k = frozenset((weld_key(me.vertices[vs[i]].co), weld_key(me.vertices[vs[(i + 1) % len(vs)]].co)))
            edge_polys.setdefault(k, []).append(p)
    border_pts = []
    tear = set(spec.get("borders", []))
    for k, ps in edge_polys.items():
        ins = [p for p in ps if p.index in selset]
        outs = [p for p in ps if p.index not in selset]
        if ins and outs and REGIONS[outs[0].material_index] in tear:
            for vk in k:
                border_pts.append(Vector((vk[0] / 20000.0, vk[1] / 20000.0, vk[2] / 20000.0)))
    kd = kdtree.KDTree(max(len(border_pts), 1))
    for i, v in enumerate(border_pts):
        kd.insert(v, i)
    kd.balance()
    depth = float(spec.get("depth", 0.06))
    freq = float(spec.get("freq", 14.0))
    holes = float(spec.get("holes", 0.0)) if lod == 0 else 0.0
    hsize = float(spec.get("hole_size", 0.07))
    keep = []
    for p in sel:
        c = p.center
        if border_pts:
            d = kd.find(c)[2]
            n = vnoise3(c, freq, seed) * 0.75 + vnoise3(c, freq * 2.7, seed + 5) * 0.25
            if d < depth * n * n * 2.2:
                continue
        if holes > 0:
            h = vnoise3(c, 1.0 / hsize, seed + 11)
            if h < holes * 0.9:
                continue
        keep.append(p)
    return keep


def make_garment(spec, lods, arm, fem):
    """Body-derived shell garment. lods: {lod: body mesh object (triangulated, region material slots)}.
    Returns {lod: garment object}. The shell is the covered body faces moved out along the smoothed normal by the thickness,
    closed with a rim wall that reaches back to the body surface at every open edge."""
    segs = bone_segments(arm)
    bone_names = [b.name for b in arm.data.bones]
    chain = {}

    def chain_len(bn):
        if bn in chain:
            return chain[bn]
        b = arm.data.bones[bn]
        v = 0.0 if b.parent is None else chain_len(b.parent.name) + (b.head_local - b.parent.head_local).length
        chain[bn] = v
        return v

    out = {}
    thick = spec.get("thickness", {})
    dthick = float(spec.get("default_thickness", 0.006))
    roles = spec.get("roles", {})
    rules = spec.get("rules", [])
    for lod, body in sorted(lods.items()):
        me = body.data
        wts = vertex_weights(body)
        sel = [p for p in me.polygons if REGIONS[p.material_index] in spec["regions"]]
        if not sel:
            continue
        if spec.get("tatter") and lod < 1:
            sel = tatter_select(me, sel, spec["tatter"], lod)
        nsum = {}
        for p in me.polygons:
            n = p.normal * p.area
            for vi in p.vertices:
                k = weld_key(me.vertices[vi].co)
                nsum[k] = nsum.get(k, Vector((0, 0, 0))) + n
        bm = bmesh.new()
        dl = bm.verts.layers.deform.verify()
        verts = {}
        nsum_of = {}
        def vert(vi, reg):
            co = me.vertices[vi].co
            k = weld_key(co)
            if k in verts:
                return verts[k]
            n = nsum[k].normalized() if nsum[k].length > 1e-9 else Vector((0, 0, 1))
            t = float(thick.get(reg, dthick)) * (1.0 if lod == 0 else (0.4 if lod == 1 else 0.25))   # far levels: thin shell, so open edges show no gap
            pos = co + n * t
            if "floor_z" in spec:
                pos.z = max(pos.z, float(spec["floor_z"]))
            outer = bm.verts.new(pos)
            inner = bm.verts.new(co)
            for vv in (outer, inner):
                for bn, w in wts[vi].items():
                    vv[dl][bone_names.index(bn)] = w
            verts[k] = (outer, inner)
            nsum_of[outer] = n
            return verts[k]
        edges = {}
        recs = []
        for p in sel:
            reg = REGIONS[p.material_index]
            vs = [vert(vi, reg) for vi in p.vertices]
            outer = [v[0] for v in vs]
            if len(set(outer)) < 3:
                DBG["degen"] = DBG.get("degen", 0) + 1
                continue
            try:
                f = bm.faces.new(outer)
            except ValueError:
                DBG["dup"] = DBG.get("dup", 0) + 1
                continue
            recs.append((f, reg))
            for i in range(len(vs)):
                a = vs[i]; b = vs[(i + 1) % len(vs)]
                key = frozenset((a[0], b[0]))
                edges.setdefault(key, []).append((a, b))
        sm = int(spec.get("smooth", 0)) if lod == 0 else 0     # smoothing shrinks coarse meshes: only the near level is smoothed
        if sm:
            outers = [v[0] for v in verts.values()]
            inner_of = {v[0]: v[1] for v in verts.values()}
            for _ in range(sm):
                bmesh.ops.smooth_vert(bm, verts=outers, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
            gap = float(spec.get("min_gap", 0.004))
            for o, i in inner_of.items():
                n = (o.co - i.co)
                # keep the shell at least `gap` outside the skin along the original direction
                nn = nsum_of[o]
                d = n.dot(nn)
                if d < gap:
                    o.co += nn * (gap - d)
            if "floor_z" in spec:
                for o in outers:
                    o.co.z = max(o.co.z, float(spec["floor_z"]))
        if spec.get("flatten_edges", False):
            flatten_open_edges(edges, segs, bone_names, dl)
        rim = set()
        for lst in edges.values():
            if len(lst) == 1:
                a, b = lst[0]
                rim.add(a[0]); rim.add(b[0])
                if lod > 0:      # the rim walls are only worth their triangles up close
                    continue
                a, b = lst[0]
                try:
                    bm.faces.new([a[0], a[1], b[1], b[0]])
                except ValueError:
                    pass
                rim.add(a[0]); rim.add(b[0])
        kd = kdtree.KDTree(max(len(rim), 1))
        for i, v in enumerate(rim):
            kd.insert(v.co, i)
        kd.balance()
        rec_set = {f: reg for f, reg in recs}
        for f in bm.faces:
            reg = rec_set.get(f)
            if reg is None:      # rim wall: takes the role of the cloth edge
                f.material_index = ROLE_NAMES.index(spec.get("rim_role", "trim")) if spec.get("rim_role") else 0
                continue
            role = roles.get(reg, "main")
            c = f.calc_center_median()
            for r in rules:
                if "region" in r and r["region"] != reg:
                    continue
                if "below_z" in r and not c.z < r["below_z"]:
                    continue
                if "above_z" in r and not c.z > r["above_z"]:
                    continue
                if "near_edge" in r and rim:
                    if kd.find(c)[2] > r["near_edge"]:
                        continue
                role = r["role"]
            f.material_index = ROLE_NAMES.index(role)
        # pattern coordinates (UV0) and the colour role (UV1.x) per face corner
        uv = bm.loops.layers.uv.new("UVMap")
        uv2 = bm.loops.layers.uv.new("Role")
        for f in bm.faces:
            ang0 = None
            for loop in f.loops:
                vv = loop.vert
                w = {bone_names[g]: x for g, x in vv[dl].items()}
                bn = max(w, key=w.get) if w else "pelvis"
                a, b = segs.get(bn, (Vector((0, 0, 0)), Vector((0, 0, 1))))
                ax = b - a
                ax = ax / max(ax.length, 1e-6)
                rel = vv.co - a
                s = rel.dot(ax)
                rad = rel - ax * s
                ref = Vector((0, -1, 0)) - ax * ax.y * -1.0
                if ref.length < 0.2:
                    ref = Vector((1, 0, 0)) - ax * ax.x
                ref.normalize()
                ang = math.atan2(rad.dot(ax.cross(ref)), rad.dot(ref))
                if ang0 is None:
                    ang0 = ang
                while ang - ang0 > math.pi:
                    ang -= 2 * math.pi
                while ang - ang0 < -math.pi:
                    ang += 2 * math.pi
                loop[uv].uv = (ang * 0.09, chain_len(bn) + s)
                loop[uv2].uv = (float(f.material_index), 0.0)
        for v in [v for v in bm.verts if not v.link_faces]:
            bm.verts.remove(v)
        me2 = bpy.data.meshes.new("garment_%s_lod%d" % (spec["id"], lod))
        bm.to_mesh(me2); bm.free()
        for r in ROLE_NAMES:
            me2.materials.append(make_material("role_" + r))
        for p in me2.polygons:
            p.use_smooth = True
        o = bpy.data.objects.new("lod%d" % lod, me2)
        link(o)
        for bn in bone_names:
            o.vertex_groups.new(name=bn)
        o.parent = arm
        add_armature_modifier(o, arm)
        add_plain_key(o, segs, fem)
        out[lod] = o
    return out


# ------------------------------------------------------------------------------------------------------ the whole build
HAIR = {"m": ["Beard"], "f": []}      # the hair styles are made by hairlib.py; the beard is the pack's own mesh
HAIR_LOD_TRIS = {1: 300, 2: 100}
GARMENT_BASE_TRIS = {0: 6800, 1: 1700, 2: 400}      # the thinned bodies the garments of each level are made from (the full body has 13,700)


def build_sex(sex, skip_hair=False, garments_only=False):
    fem = sex == "f"
    reset()
    objs = import_gltf(os.path.join(paths.BODY_DIR, paths.SEXES[sex]))
    arm = next(o for o in objs if o.type == "ARMATURE")
    meshes = [o for o in objs if o.type == "MESH"]
    junk = [o for o in meshes if o.name.startswith("Icosphere")]
    meshes = [o for o in meshes if o not in junk]
    for o in junk:
        bpy.data.objects.remove(o)
    body = max(meshes, key=lambda o: len(o.data.vertices))
    eyes = next(o for o in meshes if o.name.startswith("Eyes"))
    brows = next(o for o in meshes if o.name.startswith("Eyebrows"))
    pts = add_points(arm, body)
    segs = bone_segments(arm)
    print("body tris", tri_count(body), "eyes", tri_count(eyes), "brows", tri_count(brows))
    lods = {}
    for lod in (0, 1, 2):
        o = copy_mesh_object(body, "body_lod%d" % lod)
        if lod == 0:
            bm = bmesh.new(); bm.from_mesh(o.data)
            bmesh.ops.triangulate(bm, faces=bm.faces[:])
            bm.to_mesh(o.data); bm.free()
        else:
            decimate_to(o, TARGET_TRIS[lod])
        if lod == 0:
            cut_borders(o, arm)
        counts = assign_regions(o, arm, straight=(lod == 0))
        print("lod", lod, "tris", tri_count(o), counts)
        lods[lod] = o
    extra = []
    for name, src, tri in (("eyes", eyes, EYE_TRIS), ("brows", brows, BROW_TRIS)):
        for lod in (0, 1):
            o = copy_mesh_object(src, "%s_lod%d" % (name, lod))
            if tri[lod]:
                decimate_to(o, tri[lod])
            o.data.materials.clear()
            o.data.materials.append(make_material(name))
            extra.append(o)
    for o in list(lods.values()) + extra:
        add_armature_modifier(o, arm)
    for o in lods.values():
        add_plain_key(o, segs, fem)
    for o in (body, eyes, brows):
        bpy.data.objects.remove(o)
    if not garments_only:
        export_glb(os.path.join(paths.OUT, "body_%s.glb" % sex), [arm] + list(lods.values()) + extra)
        json.dump({"points": pts}, open(os.path.join(paths.OUT, "points_%s.json" % sex), "w"), indent=1)
    # garments (garmentlib.py): one json per garment, one glb per garment and body.
    # Cloth is smooth, so the near level is made from a thinned copy of the body (about 60 %), mid and far from the body levels.
    import garmentlib
    glods = {}
    for lv in (0, 1, 2):
        gb = copy_mesh_object(lods[0], "body_lodg%d" % lv)
        gb.shape_key_clear()
        bmw = bmesh.new(); bmw.from_mesh(gb.data)      # the pack splits vertices at UV seams: weld them, or decimation tears cracks along the seams
        bmesh.ops.remove_doubles(bmw, verts=bmw.verts[:], dist=2e-5)
        bmw.to_mesh(gb.data); bmw.free()
        decimate_to(gb, GARMENT_BASE_TRIS[lv])
        assign_regions(gb, arm, straight=False)
        glods[lv] = gb
    lods = glods
    gdir = os.path.join(HERE_G, "garments")
    mpath = os.path.join(paths.OUT, "garments.json")
    manifest = json.load(open(mpath)) if os.path.exists(mpath) else {}
    for fn in sorted(os.listdir(gdir)):
        if not fn.endswith(".json"):
            continue
        spec = json.load(open(os.path.join(gdir, fn)))
        if os.environ.get("GARMENTS") and spec["id"] not in os.environ["GARMENTS"].split(","):      # GARMENTS=id,id: rebuild only these (development)
            continue
        if "cover" not in spec:
            # legacy shell garments (the torn undead cloth): the body's own faces moved out; whole regions are hidden, `bare` regions keep their skin at the near level
            manifest[spec["id"]] = {k: spec[k] for k in ("name", "slot", "regions", "palette", "bare") if k in spec}
            res = make_garment(spec, lods, arm, fem)
        else:
            res, hide = garmentlib.make_garment(spec, lods, arm, fem)
            ent = manifest.get(spec["id"], {})
            ent.update({k: spec[k] for k in ("name", "slot", "palette") if k in spec})
            ent["regions"] = sorted({r for c in spec["cover"] for r in (c["region"] if isinstance(c["region"], list) else [c["region"]])})
            for k in ("covers_top", "lod_under"):
                if k in spec:
                    ent[k] = spec[k]
            ent.setdefault("hide", {})[sex] = hide[0]
            ent.setdefault("vol", {})[sex] = hide[1]
            manifest[spec["id"]] = ent
        export_glb(os.path.join(paths.OUT, "garments", "%s_%s.glb" % (spec["id"], sex)), [arm] + list(res.values()))
        print("garment", spec["id"], {l: tri_count(o) for l, o in res.items()})
        for o in res.values():
            bpy.data.objects.remove(o)
    ids = {json.load(open(os.path.join(gdir, fn)))["id"] for fn in os.listdir(gdir) if fn.endswith(".json")}
    manifest = {k: v for k, v in manifest.items() if k in ids}
    os.makedirs(paths.OUT, exist_ok=True)
    json.dump(manifest, open(mpath, "w"), indent=1, sort_keys=True)
    if not skip_hair and not garments_only:
        import hairlib
        hairlib.build_hair_styles(sex)
        for style in HAIR[sex]:
            build_hair(style, sex)


HERE_G = os.path.dirname(os.path.abspath(__file__))


def build_hair(style, sex):
    """Imports the head-rigged hair on its own and exports lod0..2 as hair_<style>_<sex>.glb."""
    reset()
    objs = import_gltf(os.path.join(paths.HAIR_DIR, "Hair_%s.gltf" % style))
    arm = next(o for o in objs if o.type == "ARMATURE")
    m = [o for o in objs if o.type == "MESH" and not o.name.startswith("Icosphere") and not o.name.startswith("Eyebrows")]
    for o in objs:
        if o.type == "MESH" and o not in m:
            bpy.data.objects.remove(o)
    src = max(m, key=lambda o: len(o.data.vertices))
    matname = src.data.materials[0].name if src.data.materials else "MI_Hair_1"
    tex = "hair_2" if "2" in matname else "hair_1"
    out = []
    for lod in (0, 1, 2):
        o = copy_mesh_object(src, "lod%d" % lod)
        if lod > 0:
            decimate_to(o, HAIR_LOD_TRIS[lod])
        else:
            bm = bmesh.new(); bm.from_mesh(o.data)
            bmesh.ops.triangulate(bm, faces=bm.faces[:])
            bm.to_mesh(o.data); bm.free()
        o.data.materials.clear(); o.data.materials.append(make_material(tex))
        add_armature_modifier(o, arm)
        out.append(o)
    print("hair", style, "tris", [tri_count(o) for o in out], tex)
    bpy.data.objects.remove(src)
    export_glb(os.path.join(paths.OUT, "hair_%s_%s.glb" % (style.lower(), sex)), [arm] + out)
    for o in out:
        bpy.data.objects.remove(o)


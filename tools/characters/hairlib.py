"""Hair styles of the human pipeline (Blender side, imported by humanlib.build_sex through build_hair_styles).

The pack gives five caps and cuts (Buzzed, SimpleParted, Long, Buns, BuzzedFemale; the beard is made by humanlib.HAIR). The wardrobe asks for ten styles
(hair_crop, hair_side, hair_swept, hair_curls, hair_bun, hair_ponytail, hair_braids, hair_afro, hair_buzz, hair_long). Five of them are the pack's
meshes; the others are made here from the pack's cap (inflated, bumped, swept, with a bun, a tail or braids added) so that every style has the
hairline of a real cap. Every style is exported with three levels of detail and, for each, a "hat" variant: the volume above the hat line is
squeezed into the dome of a hat (afro, bun, quiff) while what hangs below stays.

Output: hair_<style>_<m|f>.glb with meshes lod0..2 and lod0h..2h, all rigged to the Head bone, one material (hair_1, hair_2 or hair_3).
"""
import bpy, bmesh, math, os, json
from mathutils import Vector

import humanlib as H
import paths

# style -> (pack base, recipe function name); the cap bases per sex
BASE = {"m": "Buzzed", "f": "BuzzedFemale"}
STYLES = {
    "m": {"crop": ("Buzzed", "plain"), "side": ("SimpleParted", "plain"), "swept": ("Buzzed", "swept"), "curls": ("Buzzed", "curls"),
          "bun": ("Buzzed", "bun"), "ponytail": ("Buzzed", "ponytail"), "braids": ("Buzzed", "braids"), "afro": ("Buzzed", "afro"),
          "buzz": ("Buzzed", "buzz"), "long": ("Long", "long_m")},
    "f": {"crop": ("BuzzedFemale", "plain"), "side": ("Long", "bob"), "swept": ("BuzzedFemale", "swept"), "curls": ("BuzzedFemale", "curls"),
          "bun": ("Buns", "plain"), "ponytail": ("BuzzedFemale", "ponytail"), "braids": ("BuzzedFemale", "braids"), "afro": ("BuzzedFemale", "afro"),
          "buzz": ("BuzzedFemale", "buzz"), "long": ("Long", "plain")},
}
HAIR_LOD_TRIS = {1: 320, 2: 110}
HAT_FROM = {"m": 1.752, "f": 1.709}      # the hat line: hair above it is squeezed (head top is 1.814 / 1.771)
HEAD_AXIS = Vector((0.0, 0.017, 0.0))


def sex_shift(sex):
    return 0.0 if sex == "m" else -0.043      # the woman's head is 4.3 cm lower than the man's


# ---------------------------------------------------------------------------------------------------- mesh helpers
def head_weight(bm, dl, v, group):
    v[dl][group] = 1.0


def ring_tube(bm, dl, group, path, radii, sides=8, flat=1.0, bumps=None, cap=True, mat=0):
    """A tube along `path` (list of Vectors) with the radius per point; returns the faces."""
    rings = []
    n = len(path)
    for i, p in enumerate(path):
        t = (path[min(i + 1, n - 1)] - path[max(i - 1, 0)]).normalized()
        a = Vector((1, 0, 0)) if abs(t.x) < 0.9 else Vector((0, 1, 0))
        u = t.cross(a).normalized()
        w = t.cross(u).normalized()
        r = radii[i]
        ring = []
        for k in range(sides):
            ang = 2 * math.pi * k / sides
            rr = r * (1.0 + (bumps(i, k) if bumps else 0.0))
            v = bm.verts.new(p + u * math.cos(ang) * rr + w * math.sin(ang) * rr * flat)
            head_weight(bm, dl, v, group)
            ring.append(v)
        rings.append(ring)
    faces = []
    for i in range(n - 1):
        for k in range(sides):
            j = (k + 1) % sides
            faces.append(bm.faces.new([rings[i][k], rings[i][j], rings[i + 1][j], rings[i + 1][k]]))
    if cap:
        for ring, tip in ((rings[0], path[0] - (path[1] - path[0]).normalized() * radii[0] * 0.6), (rings[-1], path[-1] + (path[-1] - path[-2]).normalized() * radii[-1] * 0.8)):
            tv = bm.verts.new(tip)
            head_weight(bm, dl, tv, group)
            for k in range(sides):
                j = (k + 1) % sides
                try:
                    faces.append(bm.faces.new([ring[j], ring[k], tv] if ring is rings[0] else [ring[k], ring[j], tv]))
                except ValueError:
                    pass
    return faces


def uv_sphere(bm, dl, group, centre, rx, ry, rz, seg=10, rings=6, noise=0.0):
    verts = []
    top = bm.verts.new(centre + Vector((0, 0, rz)))
    head_weight(bm, dl, top, group)
    for i in range(1, rings):
        th = math.pi * i / rings
        row = []
        for k in range(seg):
            ph = 2 * math.pi * k / seg
            nz = 1.0 + noise * math.sin(3 * ph + i) * math.sin(th * 2)
            v = bm.verts.new(centre + Vector((math.sin(th) * math.cos(ph) * rx * nz, math.sin(th) * math.sin(ph) * ry * nz, math.cos(th) * rz)))
            head_weight(bm, dl, v, group)
            row.append(v)
        verts.append(row)
    bot = bm.verts.new(centre + Vector((0, 0, -rz)))
    head_weight(bm, dl, bot, group)
    for k in range(seg):
        j = (k + 1) % seg
        bm.faces.new([top, verts[0][j], verts[0][k]])
        for i in range(len(verts) - 1):
            bm.faces.new([verts[i][k], verts[i][j], verts[i + 1][j], verts[i + 1][k]])
        bm.faces.new([bot, verts[-1][k], verts[-1][j]])


def smoothstep(a, b, x):
    if a == b:
        return 1.0 if x >= b else 0.0
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def vnoise(p, f):
    import garmentlib
    return garmentlib.hash_noise(p, f)


# ---------------------------------------------------------------------------------------------------- recipes (each edits a bmesh of the cap)
def recipe_plain(bm, dl, group, sex):
    pass


def inflate(bm, amount, bump=0.0, freq=40.0, top_only=False):
    bm.verts.ensure_lookup_table()
    for v in bm.verts:
        v.normal_update()
    zc = 1.70 + sx_val
    for v in bm.verts:
        n = v.normal.copy()
        # hair grows outward from the head centre, not along the cap's own (almost horizontal) rim normals
        c = Vector((0, 0.017, 1.70 + sx_val))
        rad = (v.co - c).normalized()
        d = (n * 0.4 + rad * 0.6).normalized()
        h = smoothstep(zc - 0.045, zc + 0.05, v.co.z) if top_only else 1.0
        a = amount * h + bump * vnoise(v.co, freq) * h
        v.co += d * a


sx_val = 0.0
HAT = False          # building the variant that goes under a hat: no volume on top (afro, quiff, bun), what hangs below stays


def recipe_afro(bm, dl, group, sex):
    if HAT:
        return
    inflate(bm, 0.056, bump=0.01, freq=48.0, top_only=True)
    # a rounder skull: lift the crown
    for v in bm.verts:
        v.co.z += 0.02 * smoothstep(1.72 + sx_val, 1.82 + sx_val, v.co.z)


def recipe_curls(bm, dl, group, sex):
    if HAT:
        return
    inflate(bm, 0.02, bump=0.013, freq=70.0, top_only=True)


def recipe_swept(bm, dl, group, sex):
    if HAT:
        return
    for v in bm.verts:
        v.normal_update()
    for v in bm.verts:
        front = smoothstep(0.035, -0.06, v.co.y)        # more volume at the front and top, swept back
        top = smoothstep(1.74 + sx_val, 1.81 + sx_val, v.co.z)
        v.co.z += 0.045 * front * top
        v.co.y += 0.03 * top * (1 - front) + 0.018 * front * top
        v.co += v.normal * (0.016 * top + 0.008 * vnoise(v.co, 50.0) * top)


def recipe_buzz(bm, dl, group, sex):
    # a short, receding cut: the front hairline moves up and the sides stay close
    cut = [f for f in bm.faces if (f.calc_center_median().y < -0.045 and f.calc_center_median().z < 1.78 + sx_val)]
    bmesh.ops.delete(bm, geom=cut, context="FACES")
    for v in bm.verts:
        if v.is_valid and not v.link_faces:
            bm.verts.remove(v)


def recipe_ponytail(bm, dl, group, sex):
    inflate(bm, 0.004, bump=0.003, freq=60.0)
    r0 = Vector((0.0, 0.092, 1.745 + sx_val))
    ctrl = Vector((0.0, 0.2, 1.7 + sx_val))
    end = Vector((0.0, 0.15, 1.46 + sx_val))
    path = []
    radii = []
    n = 12
    for i in range(n):
        t = i / (n - 1)
        p = (1 - t) ** 2 * r0 + 2 * (1 - t) * t * ctrl + t ** 2 * end
        path.append(p)
        radii.append(0.03 * (1 - 0.55 * t) * (1.0 + 0.25 * math.sin(math.pi * t)))
    ring_tube(bm, dl, group, path, radii, sides=8, flat=1.0, bumps=lambda i, k: 0.12 * math.sin(i * 1.7 + k * 2.0))
    # the band
    ring_tube(bm, dl, group, [r0 + Vector((0, -0.004, 0.012)), r0 + Vector((0, 0.012, -0.006))], [0.037, 0.037], sides=8, cap=False)


def recipe_braids(bm, dl, group, sex):
    inflate(bm, 0.003, bump=0.002, freq=60.0)
    for sg in (1.0, -1.0):
        r0 = Vector((0.07 * sg, 0.04, 1.69 + sx_val))
        path = []
        radii = []
        n = 16
        for i in range(n):
            t = i / (n - 1)
            path.append(r0 + Vector((0.025 * sg * math.sin(t * 2.2), 0.08 * t + 0.02 * math.sin(t * 5), -0.3 * t)))
            radii.append(0.017 * (1 - 0.35 * t))
        ring_tube(bm, dl, group, path, radii, sides=6, flat=0.9, bumps=lambda i, k: 0.28 * math.sin(i * 2.4 + k * 0.0))


def recipe_bun(bm, dl, group, sex):
    inflate(bm, 0.004, bump=0.002, freq=60.0)
    if HAT:
        return
    uv_sphere(bm, dl, group, Vector((0.0, 0.052, 1.797 + sx_val)), 0.048, 0.048, 0.042, seg=10, rings=6, noise=0.05)


def recipe_bob(bm, dl, group, sex):
    """The pack's long hair cut off at the chin (a blunt bob)."""
    geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
    bmesh.ops.bisect_plane(bm, geom=geom, plane_co=Vector((0, 0, 1.585)), plane_no=Vector((0, 0, 1)), dist=1e-5, clear_inner=True)
    for v in bm.verts[:]:
        if v.is_valid and not v.link_faces:
            bm.verts.remove(v)


def recipe_long_m(bm, dl, group, sex):
    """The pack's long hair on the man's head: wider and higher by the difference of the two heads."""
    for v in bm.verts:
        v.co.z += 0.043
        v.co.x *= 1.05
        v.co.y += 0.004


RECIPES = {"plain": recipe_plain, "afro": recipe_afro, "curls": recipe_curls, "swept": recipe_swept, "buzz": recipe_buzz, "ponytail": recipe_ponytail,
           "braids": recipe_braids, "bun": recipe_bun, "bob": recipe_bob, "long_m": recipe_long_m}


# pack meshes with volume on top are replaced by the plain cap under a hat
HAT_BASE = {("m", "side"): "Buzzed", ("f", "bun"): "BuzzedFemale"}


# ---------------------------------------------------------------------------------------------------- hat fit
# ---------------------------------------------------------------------------------------------------- the build
_TEMPLATES = {}


def _template(base):
    """The pack's hair mesh as a bmesh (kept outside Blender's data so that it survives a scene reset)."""
    if base in _TEMPLATES:
        return _TEMPLATES[base]
    H.reset()
    objs = H.import_gltf(os.path.join(paths.HAIR_DIR, "Hair_%s.gltf" % base))
    m = [o for o in objs if o.type == "MESH" and not o.name.startswith("Icosphere") and not o.name.startswith("Eyebrows")]
    src = max(m, key=lambda o: len(o.data.vertices))
    matname = src.data.materials[0].name if src.data.materials else "MI_Hair_1"
    bm = bmesh.new()
    bm.from_mesh(src.data)
    _TEMPLATES[base] = {"bm": bm, "groups": [g.name for g in src.vertex_groups], "tex": "hair_2" if "2" in matname else "hair_1"}
    return _TEMPLATES[base]


def _make_mesh(name, sex, base, recipe, hat):
    """A new mesh object of the style (pack mesh plus recipe) in the current scene; returns (object, texture name)."""
    global sx_val, HAT
    sx_val = sex_shift(sex)
    HAT = hat
    t = _template(base)
    bm = t["bm"].copy()
    group = t["groups"].index("Head") if "Head" in t["groups"] else 0
    dl = bm.verts.layers.deform.verify()
    uv_layer = bm.loops.layers.uv.active
    n_before = len(bm.faces)
    RECIPES[recipe](bm, dl, group, sex)
    if uv_layer is not None:      # faces added by the recipe get a mapping into the strand part of the pack's hair map
        for f in bm.faces[n_before:]:
            for loop in f.loops:
                p = loop.vert.co
                loop[uv_layer].uv = (0.52 + 0.22 * math.atan2(p.x, p.y) / math.pi, 0.62 + 0.8 * (p.z - 1.4 - sx_val) / 0.5)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new("hair_" + name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("src", me)
    H.link(o)
    for gname in t["groups"]:
        o.vertex_groups.new(name=gname)
    return o, t["tex"]


def build_style(name, sex, arm, base, recipe):
    src, tex = _make_mesh(name, sex, base, recipe, False)
    hobj, tex2 = _make_mesh(name, sex, HAT_BASE.get((sex, name), base), recipe, True)
    out = []
    for hat, obj, tx in ((False, src, tex), (True, hobj, tex2)):
        for lod in (0, 1, 2):
            o = H.copy_mesh_object(obj, "lod%d%s" % (lod, "h" if hat else ""))
            if lod > 0:
                H.decimate_to(o, HAIR_LOD_TRIS[lod])
            o.data.materials.clear(); o.data.materials.append(H.make_material(tx))
            o.parent = arm
            H.add_armature_modifier(o, arm)
            out.append(o)
    print("hair", name, sex, "tris", [H.tri_count(o) for o in out], tex, flush=True)
    bpy.data.objects.remove(src)
    bpy.data.objects.remove(hobj)
    H.export_glb(os.path.join(paths.OUT, "hair_%s_%s.glb" % (name, sex)), [arm] + out)
    for o in out:
        bpy.data.objects.remove(o)


def build_hair_styles(sex):
    bases = set()
    for name, (base, recipe) in STYLES[sex].items():
        bases.add(base)
        bases.add(HAT_BASE.get((sex, name), base))
    for b in sorted(bases):
        _template(b)
    H.reset()
    objs = H.import_gltf(os.path.join(paths.HAIR_DIR, "Hair_%s.gltf" % BASE[sex]))
    arm = next(o for o in objs if o.type == "ARMATURE")
    for o in objs:
        if o.type == "MESH":
            bpy.data.objects.remove(o)
    for name, (base, recipe) in STYLES[sex].items():
        build_style(name, sex, arm, base, recipe)

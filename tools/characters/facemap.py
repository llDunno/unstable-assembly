"""Blender script (run with -b): measures the faces of the two bodies for the face pipeline (faces.py and the runtime).
    blender -b -P tools/characters/facemap.py

Writes, for each body:
  tools/characters/data/facemap_<m|f>.npz   a position map of the head in the layout of the skin texture: for every texel of the head's UV
                                            island the 3D point (Blender space, rest pose) of the skin, plus the island rectangle (u0, v0, u1, v1)
  game/assets/humans/landmarks_<m|f>.json   landmark points of the face in glTF/Godot space of the body arrays (x right, y up, z forward):
                                            eye_l, eye_r, nose_tip, nose_bridge, mouth, chin, jaw_l, jaw_r, cheek_l, cheek_r, brow_l, brow_r, forehead,
                                            temple_l, temple_r, ear_l, ear_r, skull_top
"""
import bpy, bmesh, sys, os, json, math
import numpy as np
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import paths
import humanlib as H

SIZE = 1024
os.makedirs(os.path.join(HERE, "data"), exist_ok=True)

for sex in ("m", "f"):
    H.reset()
    objs = H.import_gltf(os.path.join(paths.BODY_DIR, paths.SEXES[sex]))
    arm = next(o for o in objs if o.type == "ARMATURE")
    meshes = [o for o in objs if o.type == "MESH" and not o.name.startswith("Icosphere")]
    body = max(meshes, key=lambda o: len(o.data.vertices))
    eyes = next(o for o in meshes if o.name.startswith("Eyes"))
    brows = next(o for o in meshes if o.name.startswith("Eyebrows"))
    me = body.data
    names = {g.index: g.name for g in body.vertex_groups}
    headw = []
    for v in me.vertices:
        w = {}
        for ge in v.groups:
            w[names[ge.group]] = ge.weight
        headw.append(w.get("Head", 0.0) / max(sum(w.values()), 1e-6))
    uv = me.uv_layers.active.data
    # head faces: the Head bone has most of the weight on every corner
    tris = []
    for p in me.polygons:
        if all(headw[i] > 0.6 for i in p.vertices) and all(me.vertices[i].co.y < -0.035 for i in p.vertices):
            idx = list(p.loop_indices)
            vs = list(p.vertices)
            for k in range(1, len(vs) - 1):
                tris.append(((vs[0], vs[k], vs[k + 1]), (idx[0], idx[k], idx[k + 1])))
    # keep the biggest UV island (triangles that share UV corners)
    parent = list(range(len(tris)))
    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a
    owner = {}
    for ti, (_, ls) in enumerate(tris):
        for l in ls:
            k = (round(uv[l].uv[0] * 1e5), round(uv[l].uv[1] * 1e5))
            if k in owner:
                parent[find(ti)] = find(owner[k])
            else:
                owner[k] = ti
    counts = {}
    for ti in range(len(tris)):
        counts[find(ti)] = counts.get(find(ti), 0) + 1
    best = max(counts, key=counts.get)
    tris = [t for ti, t in enumerate(tris) if find(ti) == best]
    allu = [uv[l].uv[0] for _, ls in tris for l in ls]
    allv = [1.0 - uv[l].uv[1] for _, ls in tris for l in ls]
    u0, u1 = min(allu), max(allu)
    v0, v1 = min(allv), max(allv)
    print(sex, "head UV rect", round(u0, 3), round(v0, 3), round(u1, 3), round(v1, 3), "triangles", len(tris))
    x0, y0 = int(u0 * SIZE) - 1, int(v0 * SIZE) - 1
    x1, y1 = int(u1 * SIZE) + 2, int(v1 * SIZE) + 2
    w, h = x1 - x0, y1 - y0
    pos = np.zeros((h, w, 3), np.float32)
    mask = np.zeros((h, w), bool)
    for vs, ls in tris:
        P = [np.array([uv[l].uv[0] * SIZE - x0, (1.0 - uv[l].uv[1]) * SIZE - y0]) for l in ls]
        Q = [np.array(me.vertices[i].co) for i in vs]
        minx, maxx = int(math.floor(min(p[0] for p in P))), int(math.ceil(max(p[0] for p in P)))
        miny, maxy = int(math.floor(min(p[1] for p in P))), int(math.ceil(max(p[1] for p in P)))
        d = (P[1][1] - P[2][1]) * (P[0][0] - P[2][0]) + (P[2][0] - P[1][0]) * (P[0][1] - P[2][1])
        if abs(d) < 1e-9:
            continue
        for y in range(max(miny, 0), min(maxy, h - 1) + 1):
            for x in range(max(minx, 0), min(maxx, w - 1) + 1):
                px, py = x + 0.5, y + 0.5
                a = ((P[1][1] - P[2][1]) * (px - P[2][0]) + (P[2][0] - P[1][0]) * (py - P[2][1])) / d
                b = ((P[2][1] - P[0][1]) * (px - P[2][0]) + (P[0][0] - P[2][0]) * (py - P[2][1])) / d
                c = 1.0 - a - b
                if a >= -0.02 and b >= -0.02 and c >= -0.02:
                    pos[y, x] = a * Q[0] + b * Q[1] + c * Q[2]
                    mask[y, x] = True
    np.savez_compressed(os.path.join(HERE, "data", "facemap_%s.npz" % sex), pos=pos, mask=mask, rect=np.array([x0, y0, x1, y1]), size=SIZE)
    print(sex, "map", w, "x", h, "texels", int(mask.sum()))

    # landmarks
    hv = [me.vertices[i].co.copy() for i in range(len(me.vertices)) if headw[i] > 0.6 and me.vertices[i].co.y < 0.03]
    ec = lambda o, sg: Vector(np.mean([np.array(v.co) for v in o.data.vertices if v.co.x * sg > 0], axis=0))
    eye_l, eye_r = ec(eyes, 1), ec(eyes, -1)
    brow_l, brow_r = ec(brows, 1), ec(brows, -1)
    ze = (eye_l.z + eye_r.z) / 2
    front = lambda x, z, tol=0.012, dx=0.012: min([v for v in hv if abs(v.x - x) < dx and abs(v.z - z) < tol], key=lambda v: v.y, default=Vector((x, -0.1, z)))
    nose_tip = min([v for v in hv if abs(v.x) < 0.008 and ze - 0.06 < v.z < ze + 0.0], key=lambda v: v.y)
    chin = min([v for v in hv if abs(v.x) < 0.012 and v.y < -0.03], key=lambda v: v.z)
    mouth_z = nose_tip.z - 0.028
    lm = {
        "eye_l": eye_l, "eye_r": eye_r, "brow_l": brow_l, "brow_r": brow_r,
        "nose_tip": nose_tip, "nose_bridge": front(0.0, ze + 0.004),
        "mouth": front(0.0, mouth_z), "chin": chin,
        "jaw_l": Vector((max([v.x for v in hv if abs(v.z - (chin.z + 0.04)) < 0.01]), 0.0, chin.z + 0.04)),
        "cheek_l": front(0.048, ze - 0.03, 0.012, 0.012), "forehead": front(0.0, ze + 0.055),
        "temple_l": front(0.062, ze + 0.02, 0.012, 0.01),
        "ear_l": Vector((max(v.x for v in hv), 0.03, ze - 0.005)),
        "skull_top": Vector((0.0, 0.017, max(v.z for v in hv))),
    }
    jl = lm["jaw_l"]
    lm["jaw_l"] = front(jl.x - 0.006, jl.z, 0.012, 0.008)
    out = {}
    g = lambda p: [round(p.x, 4), round(p.z, 4), round(-p.y, 4)]      # Blender -> glTF (x, z, -y)
    for k, v in lm.items():
        out[k] = g(v)
        if k.endswith("_l"):
            m = Vector((-v.x, v.y, v.z))
            out[k[:-2] + "_r"] = g(m) if k not in ("eye_l", "brow_l") else g({"eye_l": eye_r, "brow_l": brow_r}[k])
    out["eye_l"] = g(eye_l); out["eye_r"] = g(eye_r); out["brow_l"] = g(brow_l); out["brow_r"] = g(brow_r)
    json.dump(out, open(os.path.join(paths.OUT, "landmarks_%s.json" % sex), "w"), indent=1)
    print(sex, "landmarks", json.dumps(out))
print("DONE")

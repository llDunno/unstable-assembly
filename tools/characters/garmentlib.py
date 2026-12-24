"""Garment generator v2 of the human pipeline (Blender side; imported by humanlib.build_sex).

A garment is described by tools/characters/garments/<id>.json (see README.md section 5 and the spec keys below) and made from the surface of the
body, for every body and level of detail:

    cover      [{region, cut?, cuts?, exclude_bones?}]   body faces the garment is made of; a cut is a plane (bone-relative, see cut_planes), so hems,
                                                         sleeve ends and trouser ends are straight lines, not the zigzag of the body triangles
    ease       {region: metres} (+ "default")            how far the cloth stands off the skin
    round      {region: 0..1}                            1 = the cloth is a round tube around the bone (loose legs and sleeves), 0 = follows the body
    flare      {region: [from, to]}                      extra ease growing along the bone of the region (bootcut, wide sleeves)
    smooth     iterations of Laplace smoothing, min_gap the least distance to the skin
    bands      {loop: {len, ease, role, fade}}           what the last `len` metres at an open edge ("arm" sleeve end or wrist, "waist", "neck", "leg", "hem",
                                                         "fingers") look like: a tight rib cuff, a waistband (another ease and another colour region)
    collar     {type: stand|fold|hood, h, flare, ...}    real geometry lofted from the neck opening (rib, turned-down collar, hood lying on the back)
    skirt      {len, flare, loop: "hem", ...}            a lofted tube from the hem loop (skirts, coat tails)
    patches    [{ref, dx, dz, w, h, rise, role, face, mirror, chamfer}]  raised patches on the cloth: pockets, plackets, knee pads, straps
    folds      {drape, noise, creases}                    cloth displacement: hanging folds, noise and creases at elbows, knees and hips
    wsmooth    iterations that smooth the skin weights of the cloth so that joints hold when it is loose
    roles/rules/palette  colour regions as in the foundation (README)

Everything is deterministic (no random numbers except a fixed hash noise).
"""
import bpy, bmesh, math, os
from mathutils import Vector, kdtree

import humanlib as H
from humanlib import REGIONS, ROLE_NAMES, weld_key, bone_segments, make_material, add_plain_key, add_armature_modifier, link

# ------------------------------------------------------------------------------------------------------ small helpers
def smoothstep(a, b, x):
    if b == a:
        return 1.0 if x >= b else 0.0
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def hash_noise(p, freq):
    """Cheap smooth value noise in [-1, 1], deterministic."""
    def h(i, j, k):
        n = (i * 73856093) ^ (j * 19349663) ^ (k * 83492791)
        n = (n << 13) ^ n
        return 1.0 - ((n * (n * n * 15731 + 789221) + 1376312589) & 0x7fffffff) / 1073741824.0
    x, y, z = p.x * freq, p.y * freq, p.z * freq
    ix, iy, iz = math.floor(x), math.floor(y), math.floor(z)
    fx, fy, fz = x - ix, y - iy, z - iz
    fx, fy, fz = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy), fz * fz * (3 - 2 * fz)
    out = 0.0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                w = (fx if dx else 1 - fx) * (fy if dy else 1 - fy) * (fz if dz else 1 - fz)
                out += w * h(ix + dx, iy + dy, iz + dz)
    return out


def cut_planes(cut, arm):
    """A cut as planes (co, no, side) in Blender space (side +1 left, -1 right, 0 centre: a sided plane only applies to its own half of the body); the garment keeps the side where (p - co).no >= 0.
    cut: {ref: bone (without _l/_r for a pair), axis: z | x_abs | bone, d: offset metres, at: fraction along the bone, keep: ...}
      axis z      plane z = ref.head.z + d,               keep above | below
      axis x_abs  plane |x| = |ref.head.x| + d (both sides), keep inner (toward the body centre line) | outer
      axis bone   plane through ref.head + at * (tail - head), normal along the bone, keep prox (shoulder side) | dist"""
    B = arm.data.bones
    ref = cut["ref"]
    sides = [""] if ref in B else ["_l", "_r"]
    sdv = lambda sd: 0.0 if sd == "" else (1.0 if sd == "_l" else -1.0)
    axis = cut.get("axis", "z")
    keep = cut.get("keep", "above")
    out = []
    for sd in sides:
        b = B[ref + sd]
        sg = 1.0 if sd != "_r" else -1.0
        if axis == "z":
            co = Vector((0, 0, b.head_local.z + cut.get("d", 0.0)))
            out.append((co, Vector((0, 0, 1.0 if keep == "above" else -1.0)), sdv(sd)))
        elif axis == "tilt":      # a plane tilted about the x axis: lower at the front (necklines), s = rise per metre towards the back
            sl = float(cut.get("slope", 0.4))
            co = Vector((0, b.head_local.y, b.head_local.z + cut.get("d", 0.0)))
            no = Vector((0, -sl, 1.0)).normalized()
            out.append((co, no if keep == "above" else -no, sdv(sd)))
        elif axis == "x_abs":
            x = (abs(b.head_local.x) + cut.get("d", 0.0)) * sg
            no = Vector((-sg if keep == "inner" else sg, 0, 0))
            out.append((Vector((x, b.head_local.y, b.head_local.z)), no, sdv(sd)))
        else:
            ax = b.tail_local - b.head_local
            L = ax.length
            ax.normalize()
            co = b.head_local + ax * (cut.get("at", 0.5) * L + cut.get("d", 0.0))
            out.append((co, -ax if keep == "prox" else ax, sdv(sd)))
    return out


def _hole_planes(h, arm):
    """A polygonal opening (neckline) in the cloth: vertical planes around an ellipse, outward normals. Faces inside all planes and above zmin
    are not part of the garment."""
    b = arm.data.bones[h["ref"]]
    cx, cy = h.get("cx", 0.0), b.head_local.y + h.get("cy", 0.0)
    rx, ry = float(h["rx"]), float(h["ry"])
    n = int(h.get("n", 10))
    pl = []
    for k in range(n):
        a = 2 * math.pi * (k + 0.5) / n
        p = Vector((cx + rx * math.cos(a), cy + ry * math.sin(a), 0))
        no = Vector((math.cos(a) / rx, math.sin(a) / ry, 0)).normalized()
        pl.append((p, no))
    zmin = b.head_local.z + float(h.get("dz", -0.12))
    return {"planes": pl, "zmin": zmin, "centre": Vector((cx, cy, b.head_local.z)), "reach": max(rx, ry) + 0.22}


def godot_plane(co, no):
    """Plane (co, no) of Blender space as [nx, ny, nz, d] of the glTF/Godot space of the body arrays: n.p + d >= 0 on the keep side."""
    n = Vector((no.x, no.z, -no.y))
    c = Vector((co.x, co.z, -co.y))
    return [round(n.x, 5), round(n.y, 5), round(n.z, 5), round(-n.dot(c), 5)]


# ------------------------------------------------------------------------------------------------------ loops
def boundary_loops(bm):
    """Ordered vertex cycles of the open edges, in the direction of the faces (the cloth lies to the left of the edge)."""
    nxt = {}
    for e in bm.edges:
        if not e.is_boundary:
            continue
        l = e.link_loops[0]
        nxt.setdefault(l.vert, []).append(l.link_loop_next.vert)
    loops = []
    seen = set()
    for a in list(nxt):
        if a in seen:
            continue
        cyc = [a]
        seen.add(a)
        cur = a
        closed = False
        while True:
            opts = [x for x in nxt.get(cur, []) if x not in seen]
            if not opts:
                closed = a in nxt.get(cur, [])
                break
            cur = opts[0]
            cyc.append(cur)
            seen.add(cur)
        loops.append((cyc, closed))
    return loops


def label_loop(c, arm):
    """Names an open edge by where it is (rest pose): neck, waist, hem, arm (sleeve end, wrist), fingers, leg (trouser end, ankle)."""
    B = arm.data.bones
    ax = abs(c.x)
    if ax > abs(B["hand_l"].head_local.x) + 0.05:       # (beyond the wrist; a sleeve that ends at the wrist is an "arm" edge)
        return "fingers"
    if ax > 0.1 and c.z > B["pelvis"].head_local.z + 0.3:
        return "arm"
    if ax < 0.1:
        if c.z > B["spine_03"].head_local.z + 0.05:
            return "neck"
        if c.z > B["pelvis"].head_local.z - 0.11:
            return "waist"
        return "hem"
    return "leg"


# ------------------------------------------------------------------------------------------------------ the generator
def make_garment(spec, lods, arm, fem):
    """lods: {lod: body mesh object (triangulated, region material slots)}. Returns ({lod: garment object}, hide) where hide is
    {region: [[nx, ny, nz, d], ...]}: the body triangles of a region that are not drawn under this garment (all three corners inside every plane)."""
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
    hide = {}
    for lod, body in sorted(lods.items()):
        res = _build_lod(spec, lod, body, arm, fem, segs, bone_names, chain_len)
        if res is None:
            continue
        out[lod] = res["obj"]
        if lod == 0:
            hide = res["hide"]
    return out, hide


def _build_lod(spec, lod, body, arm, fem, segs, bone_names, chain_len):
    B = arm.data.bones
    gname = {g.index: g.name for g in body.vertex_groups}
    bm0 = bmesh.new()
    bm0.from_mesh(body.data)
    dl0 = bm0.verts.layers.deform.verify()

    # ---- cover entries and their planes
    cover = {}
    all_planes = []
    hole_cuts = []
    for ent in spec["cover"]:
        cuts = list(ent.get("cuts", []))
        if "cut" in ent:
            cuts.append(ent["cut"])
        pl = []
        for c in cuts:
            pl += cut_planes(c, arm)
        regs = ent["region"] if isinstance(ent["region"], list) else [ent["region"]]
        hole = _hole_planes(ent["hole"], arm) if "hole" in ent else None
        for rg in regs:
            cover[rg] = {"planes": pl, "exclude": ent.get("exclude_bones", []), "hole": hole, "keep_faces": ent.get("keep_faces")}
        all_planes += pl
        if hole:
            hole_cuts.append(hole)
    # the planes that make the open edges, by name of the edge: bands (cuffs, waistbands) end on a plane parallel to the edge, so their
    # colour and ease change along a straight line
    edge_planes = {}
    for co, no, sd in all_planes:
        edge_planes.setdefault(label_loop(co, arm), []).append((co, no, sd))
    band_cut = []
    for lab, bd in spec.get("bands", {}).items():
        if lab in edge_planes and lod <= 1:
            for co, no, sd in edge_planes[lab]:
                band_cut.append((co + no * float(bd.get("len", 0.04)), no, sd))

    slice_cut = []
    for sl in (spec.get("slices", []) if (lod == 0 or (lod == 1 and spec.get("slices_lod1"))) else []):       # extra cuts that only make colour edges straight: {"z": v} or {"x": v} (both sides)
        if "z" in sl:
            slice_cut.append((Vector((0, 0, float(sl["z"]) + float(sl.get("offset", -0.0095)))), Vector((0, 0, 1)), 0.0))
        if "x" in sl:
            for sg in (1.0, -1.0):
                slice_cut.append((Vector((float(sl["x"]) * sg, 0, 0)), Vector((1, 0, 0)), 0.0))
    for co, no, _sd in all_planes:
        geom = bm0.verts[:] + bm0.edges[:] + bm0.faces[:]
        bmesh.ops.bisect_plane(bm0, geom=geom, plane_co=co, plane_no=no, dist=1e-5)
    bmesh.ops.triangulate(bm0, faces=bm0.faces[:])
    bm0.verts.ensure_lookup_table()
    bm0.faces.ensure_lookup_table()
    bm0.normal_update()

    def wts_of(v):
        d = sorted(((gname[g], w) for g, w in v[dl0].items() if w > 1e-4), key=lambda t: -t[1])[:4]
        s = sum(w for _, w in d) or 1.0
        return {n: w / s for n, w in d}

    nsum = {}
    for f in bm0.faces:
        n = f.normal * f.calc_area()
        for v in f.verts:
            k = weld_key(v.co)
            nsum[k] = nsum.get(k, Vector((0, 0, 0))) + n

    # ---- the cloth: outer vertices of the covered faces
    bm = bmesh.new()
    dl = bm.verts.layers.deform.verify()
    regL = bm.faces.layers.int.new("reg")
    roleL = bm.faces.layers.int.new("role")
    info = {}
    welded = {}

    def vert(v0, reg):
        k = weld_key(v0.co)
        if k in welded:
            return welded[k]
        n = nsum[k].normalized() if nsum[k].length > 1e-9 else Vector((0, 0, 1))
        w = wts_of(v0)
        nv = bm.verts.new(v0.co.copy())
        for bn, x in w.items():
            nv[dl][bone_names.index(bn)] = x
        info[nv] = {"in": v0.co.copy(), "n": n, "w": w, "regs": {}}
        welded[k] = nv
        return nv

    def passes(f, reg):
        """Does the body face f, taken as belonging to region `reg`, belong to the garment?"""
        ent = cover.get(reg)
        if ent is None:
            return False
        c = f.calc_center_median()
        if any((c - co).dot(no) < -1e-7 for co, no, sd in ent["planes"] if sd == 0 or sd * c.x >= 0):
            return False
        kf = ent.get("keep_faces")
        if kf:
            ok = False
            for r in kf:
                if "normal_z_below" in r and not f.normal.z < r["normal_z_below"]:
                    continue
                if "normal_z_above" in r and not f.normal.z > r["normal_z_above"]:
                    continue
                if "z_below" in r and not c.z < r["z_below"]:
                    continue
                if "z_above" in r and not c.z > r["z_above"]:
                    continue
                if "y_between" in r and not r["y_between"][0] <= c.y <= r["y_between"][1]:
                    continue
                ok = True
                break
            if not ok:
                return False
        hl = ent.get("hole")
        if hl and c.z >= hl["zmin"] and all((c - co).dot(no) < 1e-7 for co, no in hl["planes"]):
            return False
        if ent["exclude"]:
            acc = {}
            for v in f.verts:
                for bn, x in wts_of(v).items():
                    acc[bn] = acc.get(bn, 0.0) + x
            dom = max(acc, key=acc.get) if acc else ""
            if any(dom.startswith(p) for p in ent["exclude"]):
                return False
        return True

    sel = {}
    for f in bm0.faces:
        reg = REGIONS[f.material_index]
        if passes(f, reg):
            sel[f] = reg
    # the regions of the thinned body are noisy (single faces of another region inside the cloth): holes are closed when the
    # cloth around them says so (two neighbours inside, and the face passes the tests of that region)
    for _ in range(8):
        add = {}
        for f in bm0.faces:
            if f in sel:
                continue
            nb = [o for e in f.edges for o in e.link_faces if o is not f]
            regs = [sel[o] for o in nb if o in sel]
            if len(regs) < 2:
                continue
            reg = max(set(regs), key=regs.count)
            if passes(f, reg):
                add[f] = reg
        if not add:
            break
        sel.update(add)
    for f, reg in sel.items():
        vs = [vert(v, reg) for v in f.verts]
        if len(set(vs)) < 3:
            continue
        try:
            nf = bm.faces.new(vs)
        except ValueError:
            continue
        nf[regL] = REGIONS.index(reg)
        nf[roleL] = -1
        for v in vs:
            info[v]["regs"][reg] = info[v]["regs"].get(reg, 0) + 1
    bm0.free()
    if not bm.faces:
        bm.free()
        return None
    if lod <= 1 and not str(spec.get("id", "")).startswith("undead"):
        _trim_ears(bm, info)
    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()
    outers = list(bm.verts)

    # ---- open edges
    loops = boundary_loops(bm)
    loop_label = {}
    loop_info = []
    for cyc, closed in loops:
        c = sum((info[v]["in"] for v in cyc), Vector()) / len(cyc)
        lab = label_loop(c, arm)
        loop_info.append({"verts": cyc, "closed": closed, "label": lab, "c": c})
        for v in cyc:
            info[v]["loop"] = lab
    kds = {}
    labs = {}
    for li in loop_info:
        labs.setdefault(li["label"], []).extend(li["verts"])
    for lab, vs in labs.items():
        kd = kdtree.KDTree(len(vs))
        for i, v in enumerate(vs):
            kd.insert(info[v]["in"], i)
        kd.balance()
        kds[lab] = (kd, vs)

    def edge_dist(lab, p):
        """Distance of a point from the open edge `lab`: along the normal of the cut plane when there is one, else to the nearest edge vertex."""
        if lab in edge_planes and lod <= 1:
            best = 1e9
            for co, no, sd in edge_planes[lab]:
                if sd != 0 and sd * p.x < 0:
                    continue
                d = (p - co).dot(no)
                if d >= -1e-4 and d < best:
                    best = d
            if best < 1e8:
                return best
        return kds[lab][0].find(p)[2] if lab in kds else 1e9

    thick = spec.get("ease", {})
    dthick = float(thick.get("default", 0.012))
    lodk = {0: 1.0, 1: float(spec.get("lod1_ease", 0.65)), 2: float(spec.get("lod2_ease", 0.45))}[lod]
    rnd = spec.get("round", {})
    flare = spec.get("flare", {})
    bands = spec.get("bands", {})
    gap = float(spec.get("min_gap", 0.006))

    # ring radii for the round (tube) mode
    def frame(p, w):
        """(bone name, a, b, t, centre point on the axis) of the dominant limb bone of a vertex, or None for the torso."""
        bn = max(w, key=w.get)
        key = bn[:-2] if bn.endswith(("_l", "_r")) else bn
        if key not in ("upperarm", "lowerarm", "thigh", "calf"):
            return None
        a, b = segs[bn]
        ab = b - a
        t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
        return bn, a, b, t, a + ab * t

    ring = {}
    for v in outers:
        fr = frame(info[v]["in"], info[v]["w"])
        info[v]["fr"] = fr
        if fr:
            bn, a, b, t, c = fr
            L = (b - a).length
            ring.setdefault((bn, int(t * L / 0.012)), []).append((info[v]["in"] - c).length)
    ringR = {}
    for k, lst in ring.items():
        lst.sort()
        ringR[k] = lst[min(len(lst) - 1, int(len(lst) * 0.85))]

    def ring_radius(bn, t, L):
        i = int(t * L / 0.012)
        vals = [ringR.get((bn, j)) for j in range(i - 2, i + 3)]
        vals = [x for x in vals if x is not None]
        return sum(vals) / len(vals) if vals else None

    rim_depth = float(spec.get("rim", 0.005))
    # relax: loose clothes do not follow every muscle: the cloth is made from a low-passed copy of the skin (Taubin smoothing, no shrinking), and the
    # minimum distance from the real skin below still holds
    sp, sn = {}, {}
    nrelax = int(spec.get("relax", 0)) if lod == 0 else 0
    if nrelax > 0:
        fixed = set()
        for li in loop_info:
            fixed.update(li["verts"])
        pos = {v: info[v]["in"].copy() for v in outers}
        for it in range(nrelax * 2):
            lam = 0.5 if it % 2 == 0 else -0.53
            new_pos = {}
            for v in outers:
                if v in fixed:
                    new_pos[v] = pos[v]
                    continue
                nb = [e.other_vert(v) for e in v.link_edges if e.other_vert(v) in pos]
                if not nb:
                    new_pos[v] = pos[v]
                    continue
                avg = sum((pos[o] for o in nb), Vector()) / len(nb)
                new_pos[v] = pos[v] + (avg - pos[v]) * lam
            pos = new_pos
        acc = {v: Vector((0, 0, 0)) for v in outers}
        for f in bm.faces:
            vs_ = [v for v in f.verts if v in pos]
            if len(vs_) == 3:
                nrm = (pos[vs_[1]] - pos[vs_[0]]).cross(pos[vs_[2]] - pos[vs_[0]])
                for v in vs_:
                    acc[v] += nrm
        for v in outers:
            sp[v] = pos[v]
            sn[v] = acc[v].normalized() if acc[v].length > 1e-12 else info[v]["n"]
            if sn[v].dot(info[v]["n"]) < 0.2:
                sn[v] = info[v]["n"]
    for v in outers:
        inf = info[v]
        regs = inf["regs"]
        tot = sum(regs.values()) or 1
        t = sum(float(thick.get(r, dthick)) * c for r, c in regs.items()) / tot
        rk = sum(float(rnd.get(r, 0.0)) * c for r, c in regs.items()) / tot
        fl = 0.0
        fr = inf["fr"]
        for r, c in regs.items():
            if r in flare and fr:
                a0, a1 = flare[r]
                fl += (a0 + (a1 - a0) * fr[3]) * c / tot
        t += fl
        # bands at open edges (cuffs, waistbands): another ease over the last `len` metres
        for lab, bd in bands.items():
            if lab not in kds and lab not in edge_planes:
                continue
            d = edge_dist(lab, inf["in"])
            ln = float(bd.get("len", 0.04)); fd = float(bd.get("fade", 0.02))
            if "ease" in bd and d < ln + fd:
                wgt = 1.0 if d < ln else 1.0 - smoothstep(ln, ln + fd, d)
                t = t + (float(bd["ease"]) - t) * wgt
            if "add" in bd and d < ln:
                t += float(bd["add"])
        t *= lodk
        inf["t"] = t
        n = sn.get(v, inf["n"])
        p = sp.get(v, inf["in"])
        d = n
        base = p
        if rk > 0 and fr and lod == 0:
            bn, a, b, tt, c = fr
            R = ring_radius(bn, tt, (b - a).length)
            rad = p - c
            rl = rad.length
            if R is not None and rl > 1e-6:
                rdir = rad / rl
                fade = smoothstep(0.12, 0.4, tt) if bn.startswith(("thigh", "upperarm")) else 1.0
                rl2 = rl + min(max(R, rl) - rl, float(spec.get("round_max", 0.014))) * rk * fade
                base = c + rdir * rl2
                d = (n * (1 - rk) + rdir * rk).normalized()
        # the cloth stands off sideways (round the limb or the trunk), not up or down: hems and colour edges stay level and straight
        ax = Vector((0, 0, 1))
        if fr:
            ax = (fr[2] - fr[1]).normalized()
        dn = d.dot(ax)
        kk = float(spec.get("axial", 0.85)) * (1.0 - smoothstep(0.55, 0.9, abs(dn)))
        d = (d - ax * (dn * kk)).normalized()
        inf["base"] = base
        inf["dir"] = d
        v.co = base + d * t
        if "floor_z" in spec:
            v.co.z = max(v.co.z, float(spec["floor_z"]))
    # smoothing: the border loops keep their position (crisp hems), the inside relaxes towards them
    bset = set()
    for li in loop_info:
        bset.update(li["verts"])
    inner_vs = [v for v in outers if v not in bset]
    sm = int(spec.get("smooth", 12)) if lod == 0 else 2
    bpos = {v: v.co.copy() for v in bset}
    # the offset of a closed hem from the skin is smoothed along the loop: the body's normals are noisy at the cut, and a hem that follows them is ragged
    for li in loop_info:
        cyc = [v for v in li["verts"] if v.is_valid]
        n = len(cyc)
        if not li["closed"] or n < 6:
            continue
        offs = [bpos[v] - info[v]["in"] for v in cyc]
        for _ in range(int(spec.get("hem_smooth", 8)) if lod == 0 else 2):
            offs = [(offs[i - 1] + offs[i] * 2 + offs[(i + 1) % n]) * 0.25 for i in range(n)]
        for v, o in zip(cyc, offs):
            bpos[v] = info[v]["in"] + o
            v.co = bpos[v]
    for _ in range(sm):
        if inner_vs:
            bmesh.ops.smooth_vert(bm, verts=inner_vs, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)

    # ---- folds: hanging folds, noise, creases at the joints
    folds = spec.get("folds", {})
    if lod == 0 and folds:
        drape = float(folds.get("drape", 0.0))
        noise = float(folds.get("noise", 0.0))
        for v in outers:
            inf = info[v]
            if v in bset and not folds.get("edges", False):
                continue
            n = inf["dir"]
            dsp = 0.0
            if noise:
                dsp += noise * hash_noise(inf["in"], 14.0)
            fr = inf["fr"]
            if drape:
                if fr:
                    bn, a, b, t, c = fr
                    rad = inf["in"] - c
                    ax = (b - a).normalized()
                    ref = Vector((0, -1, 0)) if abs(ax.y) < 0.9 else Vector((1, 0, 0))
                    ref = (ref - ax * ref.dot(ax)).normalized()
                    th = math.atan2(rad.dot(ax.cross(ref)), rad.dot(ref))
                    dsp += drape * math.sin(th * float(folds.get("count", 5)) + 3.0 * t + 0.8 * hash_noise(inf["in"], 6.0))
                else:
                    p = inf["in"]
                    th = math.atan2(p.x, -p.y)
                    dsp += drape * math.sin(th * float(folds.get("count_torso", 7)) + p.z * 9.0) * smoothstep(0.0, 0.1, abs(p.x) + 0.05)
            for cr in folds.get("creases", []):
                bone = B[cr["bone"] + ("_l" if inf["in"].x > 0 else "_r")] if (cr["bone"] + "_l") in B else B[cr["bone"]]
                jp = bone.head_local
                dist = (inf["in"] - jp).length
                width = float(cr.get("width", 0.06))
                if dist < width:
                    bend = Vector(cr.get("bend", (0, -1, 0)))
                    side = max(0.0, n.dot(bend))
                    dsp += float(cr.get("amp", 0.004)) * math.cos(dist / width * math.pi * float(cr.get("count", 2.5))) * (1 - dist / width) * (0.3 + side)
            v.co += n * dsp
    # restore the border (hem line), then enforce the minimum distance from the skin along the body normal
    for v in bset:
        v.co = bpos[v]
    for v in outers:
        inf = info[v]
        if v in bset:
            continue
        n = inf["n"]
        dd = (v.co - inf["in"]).dot(n)
        g = max(gap * (1.0 if lod == 0 else 0.7), inf["t"] * float(spec.get("keep", 0.75)))
        if dd < g:
            v.co += n * (g - dd)
        if "floor_z" in spec:
            v.co.z = max(v.co.z, float(spec["floor_z"]))

    if os.environ.get('EASEDBG') and lod == 0:
        import statistics
        for rg in ('thigh', 'calf', 'torso_u', 'arm_u'):
            ds = [(v.co - info[v]['in']).length for v in outers if v.is_valid and info[v]['regs'].get(rg)]
            ts = [info[v]['t'] for v in outers if v.is_valid and info[v]['regs'].get(rg)]
            if ds:
                print('EASEDBG', spec['id'], rg, 'n', len(ds), 'median dist', round(statistics.median(ds), 4), 'median t', round(statistics.median(ts), 4))
    # ---- hems that come from a cut plane lie exactly in that plane (straight hems, sleeve ends, necklines)
    for li in loop_info:
        if not li["closed"]:
            continue
        for co, no, _sd in all_planes:
            dev = sorted(abs((info[v]["in"] - co).dot(no)) for v in li["verts"])
            # (a few vertices of a noisy body region can stand off the plane as spikes: the loop counts as lying on the plane when most of it does)
            if dev[-1] < 4e-4 or (dev[int(len(dev) * 0.85)] < 4e-4 and dev[-1] < 0.03):
                for v in li["verts"]:
                    v.co -= no * (v.co - co).dot(no)
                    info[v]["in"] = info[v]["in"] - no * (info[v]["in"] - co).dot(no)
                break
        else:
            _flatten_outliers(li["verts"], info)

    # ---- hems are made clean curves
    if lod <= 1 and not spec.get("no_regularize"):
        _regularize_hems(bm, loop_info, info, spec, lod)

    # ---- the weights along a hem are smoothed along the hem (the body's weights are noisy there: a hem that follows them is wavy in every pose)
    if lod <= 1 and not spec.get("no_hem_weights"):
        _smooth_hem_weights(loop_info, dl, int(spec.get("hem_wsmooth", 14)) if lod == 0 else 6)

    # ---- shape details of shoes (before the colour cuts, so that the sole line is cut into the finished shape)
    shoe_flat = set()
    if "shoe" in spec and lod < 2 and (spec["shoe"].get("cap", True) or spec["shoe"].get("sandal")):
        pass          # closed shoes are lofted below (after the hems, the foot piece replaces the foot region of the shell)
    elif "shoe" in spec and lod < 2:
        _shoe_shape(spec["shoe"], outers, info, arm, lod)

    if "shoe" in spec and lod < 2 and (spec["shoe"].get("cap", True) or spec["shoe"].get("sandal")):
        _shoe_loft(dict(spec["shoe"], ease=float(spec.get("ease", {}).get("foot", 0.016))), spec, bm, dl, regL, roleL, outers, info, arm, lod, bone_names, shoe_flat)
        bm.verts.ensure_lookup_table()
        bm.faces.ensure_lookup_table()

    # ---- colour edges (bands, stripes, soles) are cut into the finished cloth, so they are straight lines on it
    if lod <= 1 and (band_cut or slice_cut):
        for co, no, _sd in band_cut + slice_cut:
            geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
            bmesh.ops.bisect_plane(bm, geom=geom, plane_co=co, plane_no=no, dist=1e-5)
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        for v in list(bm.verts):
            if v not in info:       # a vertex made by a cut: the body data of a neighbour, moved with it
                src = next((e.other_vert(v) for e in v.link_edges if e.other_vert(v) in info), None)
                if src is not None:
                    inf = dict(info[src])
                    inf["in"] = info[src]["in"] + (v.co - src.co)
                    info[v] = inf
        bm.verts.ensure_lookup_table()
        bm.faces.ensure_lookup_table()

    # ---- rim walls at the open edges (near level only): the hem turns in and runs back inside the cloth as a lining (a second layer under the first,
    # facing inward). Single-sided cloth has no inside: of an open tube (sleeve, boot) only the near wall could be seen and the far rim hung in the air
    # like a wire ring; a lining one ring (about 2 cm) deep on tubes closes that, 9 mm elsewhere gives the edge a thickness
    walls = {}
    inner_dup = {}
    if lod == 0 and spec.get("inner_shell"):
        # a second skin on the inside of the shaft (a boot, a wellington): single-sided cloth shows the ground through its far wall
        bm.normal_update()
        src_faces = [f for f in bm.faces if f[regL] == REGIONS.index("calf") and f[roleL] != -2]
        if src_faces:
            ztop = max(v.co.z for f in src_faces for v in f.verts)
            hin = float(spec.get("inner_h", 0.13))
            src_faces = [f for f in src_faces if max(v.co.z for v in f.verts) > ztop - hin]
        inset = float(spec.get("inner_inset", 0.004))
        for f in src_faces:
            for v in f.verts:
                if v not in inner_dup:
                    nv = bm.verts.new(v.co - v.normal * inset)
                    for g, w in v[dl].items():
                        nv[dl][g] = w
                    info[nv] = dict(info[v]); info[nv]["wall"] = True; info[nv]["nolip"] = True
                    inner_dup[v] = nv
        for f in src_faces:
            vs = [inner_dup[v] for v in f.verts]
            try:
                nf = bm.faces.new(vs[::-1])
            except ValueError:
                continue
            nf[regL] = f[regL]
            nf[roleL] = -2
            walls[nf] = f
    loops = boundary_loops(bm)     # same loops, now as live edges
    if lod == 0:
        lip_len = {"arm": 1, "leg": 1, "fingers": 1}      # open tubes (sleeves, trouser legs, boots, cuffs): a lining one ring of cloth deep, so that the far inside wall is not missing
        lip_def = float(spec.get("lip", 0.009))
        din = {}
        for e in [e for e in bm.edges if e.is_boundary]:
            for v in e.verts:
                if v in din:
                    continue
                acc = Vector((0, 0, 0))
                for f in v.link_faces:
                    acc += f.calc_center_median() - v.co
                nn = info[v]["n"]
                t = acc - nn * acc.dot(nn)
                nb = [e.other_vert(v) for e in v.link_edges if e.is_boundary]
                if len(nb) == 2:          # across the edge, not along it
                    te = nb[0].co - nb[1].co
                    if te.length > 1e-9:
                        te.normalize()
                        t -= te * t.dot(te)
                din[v] = t.normalized() if t.length > 1e-6 else Vector((0, 0, 0))
        # the direction a lip turns in is smoothed along the loop: at a sharp corner of an open edge (neckline meeting an armhole) the raw direction flips
        # from triangle to triangle and the lip stood out as a spike
        for li in loop_info:
            cyc = [v for v in li["verts"] if v.is_valid and v in din]
            n_ = len(cyc)
            if n_ < 5:
                continue
            for _ in range(5):
                new_d = {}
                for i, v in enumerate(cyc):
                    a_ = din[cyc[i - 1]]
                    c_ = din[cyc[(i + 1) % n_]] if (li["closed"] or i + 1 < n_) else din[v]
                    if not li["closed"] and i == 0:
                        a_ = din[v]
                    m_ = a_ * 0.25 + din[v] * 0.5 + c_ * 0.25
                    new_d[v] = m_.normalized() if m_.length > 1e-6 else din[v]
                din.update(new_d)
        axis_of = {}     # per vertex of a closed loop: (centre, axis) of that loop, to keep a lining inside the hem's circle
        for li in loop_info:
            cyc = [v for v in li["verts"] if v.is_valid]
            if not li["closed"] or len(cyc) < 6:
                continue
            c = sum((v.co for v in cyc), Vector()) / len(cyc)
            nrm = Vector((0, 0, 0))
            for i in range(len(cyc)):
                nrm += (cyc[i].co - c).cross(cyc[(i + 1) % len(cyc)].co - c)
            if nrm.length > 1e-12:
                nrm.normalize()
                for v in cyc:
                    axis_of[v] = (c, nrm)
        # sleeve ends have no lining: the arm is inside and the lining was seen as grey slivers standing off the cuff when the elbow bends
        # (the material is drawn on both sides now, so no lining is needed to close a tube; a lining on thin hems only made a wire-like double line)
        lip_off = spec.get("lip_off", () if str(spec.get("id", "")).startswith("undead") else ("arm", "waist", "leg"))
        # planar hems (a cut plane, nearly always) get one uniform lip: the same depth and lean all along the loop, so the edge is a clean double line
        lip_cache = {}
        unif = {}
        depths = {"hem": 0.012, "waist": 0.012, "neck": 0.01, "arm": 0.02, "leg": 0.02, "fingers": 0.012}
        for li in loop_info:
            cyc = [v for v in li["verts"] if v.is_valid and v in din]
            if not li["closed"] or len(cyc) < 10 or len(cyc) < 0.8 * len(li["verts"]) or li["label"] not in depths or "lip" in spec:
                continue
            c = sum((v.co for v in cyc), Vector()) / len(cyc)
            nrm = Vector((0, 0, 0))
            for i in range(len(cyc)):
                nrm += (cyc[i].co - c).cross(cyc[(i + 1) % len(cyc)].co - c)
            if nrm.length < 1e-12:
                continue
            nrm.normalize()
            rms = math.sqrt(sum(((v.co - c).dot(nrm)) ** 2 for v in cyc) / len(cyc))
            if rms > 0.01:
                continue
            if sum(din[v].dot(nrm) for v in cyc) < 0:
                nrm = -nrm
            dp = float(spec.get("lip_depth", {}).get(li["label"], depths[li["label"]]))
            for v in cyc:
                rv = (v.co - c) - nrm * (v.co - c).dot(nrm)
                rd = rv.normalized() if rv.length > 1e-6 else Vector((0, 0, 0))
                unif[v] = v.co + nrm * dp - rd * (0.003 + dp * 0.5)
        for e in [e for e in bm.edges if e.is_boundary]:
            l = e.link_loops[0]
            a, b = l.vert, l.link_loop_next.vert
            src = l.face
            if info[a].get("nolip") and info[b].get("nolip"):
                continue
            if info[a].get("loop", "") in lip_off and info[b].get("loop", "") in lip_off:
                continue

            def inner_of(v):
                """(position, source vertex of the weights): tubes follow the cloth one ring in (a lining), other edges turn in 9 mm."""
                nn = info[v]["n"]
                dd = (v.co - info[v]["in"]).dot(nn)
                lab = info[v].get("loop", "")
                if v in inner_dup:
                    return inner_dup[v].co.copy(), inner_dup[v]
                if v in unif:
                    return unif[v], v
                if ("lip" not in spec) and lab in lip_len:
                    best, bd = None, 0.0
                    for e2 in v.link_edges:
                        o = e2.other_vert(v)
                        if o.is_boundary or o not in info or info[o].get("wall"):
                            continue
                        dv = (o.co - v.co).dot(din[v])
                        if dv > bd:
                            best, bd = o, dv
                    if best is not None and bd > 0.006:
                        ddo = (best.co - info[best]["in"]).dot(info[best]["n"])
                        pos = best.co - info[best]["n"] * max(0.0, min(rim_depth, ddo - 0.0012))
                        if v in axis_of:      # not wider than the hem itself (a cuff that widens inwards would show the lining past its edge)
                            c, ax = axis_of[v]
                            rv = (v.co - c) - ax * (v.co - c).dot(ax)
                            rp = (pos - c) - ax * (pos - c).dot(ax)
                            lim = max(0.0, rv.length - rim_depth)
                            if rp.length > lim > 1e-6:
                                pos = pos - rp + rp * (lim / rp.length)
                        dv2 = pos - v.co
                        if dv2.length < 0.04 and dv2.dot(din[v]) > 0.8 * dv2.length:       # (a vertex whose neighbour lies off to the side keeps the short lip)
                            return pos, best
                ln = float(spec["lip"]) if "lip" in spec else lip_def
                return v.co + din[v] * ln - nn * max(0.0, min(rim_depth, dd - 0.0012)), v
            (pa, sa), (pb, sb) = inner_of(a), inner_of(b)
            def lipv(rim, pos, srcv):
                if srcv in inner_dup.values():
                    return srcv
                if rim not in lip_cache:
                    lip_cache[rim] = bm.verts.new(pos)
                return lip_cache[rim]
            ia = lipv(a, pa, sa)
            ib = lipv(b, pb, sb)
            for src_v, dst, wv in ((a, ia, sa), (b, ib, sb)):
                for gi, wgt in wv[dl].items():
                    dst[dl][gi] = wgt
                info[dst] = {"in": info[src_v]["in"], "n": info[src_v]["n"], "w": info[src_v]["w"], "fr": None, "regs": {}, "t": 0.0, "dir": info[src_v]["n"], "base": info[src_v]["in"], "wall": True}
            try:
                f = bm.faces.new([a, ia, ib, b])
                f[regL] = src[regL]
                f[roleL] = -2
                walls[f] = src
            except ValueError:
                pass

    # ---- real geometry: collar, skirt, patches
    flat_faces = set(walls) | shoe_flat
    if lod == 0:
        if "collar" in spec:
            _loft_collar(bm, dl, regL, roleL, spec["collar"], loop_info, info, bone_names, arm, flat_faces)
        if "skirt" in spec:
            _loft_skirt(bm, dl, regL, roleL, spec["skirt"], loop_info, info, bone_names, arm, flat_faces)
        for pa in spec.get("patches", []):
            _patch(bm, dl, regL, roleL, pa, info, arm, flat_faces, bone_names)
    elif lod == 1 and "skirt" in spec:
        _loft_skirt(bm, dl, regL, roleL, dict(spec["skirt"], rings=3), loop_info, info, bone_names, arm, flat_faces)

    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()

    # ---- weights: copied from the body, then smoothed over the cloth so loose cloth holds at the joints
    ws = int(spec.get("wsmooth", 0))
    if ws and lod == 0:
        _smooth_weights(bm, dl, ws)
    elif lod > 0 and spec.get("wsmooth", 0):
        _smooth_weights(bm, dl, max(1, ws // 2))

    # ---- colour regions per face
    kd_edge = {}
    for lab, vs in labs.items():
        pts = [v for v in vs if v.is_valid]
        kd = kdtree.KDTree(max(1, len(pts)))
        for i, v in enumerate(pts):
            kd.insert(v.co, i)
        kd.balance()
        kd_edge[lab] = kd
    roles = spec.get("roles", {})
    rules = spec.get("rules", [])
    for f in bm.faces:
        r = f[roleL]
        if r >= 0:
            f.material_index = r
            continue
        if r == -2:   # rim wall: the role of the cloth it closes (second pass)
            continue
        reg = REGIONS[f[regL]] if 0 <= f[regL] < len(REGIONS) else "torso_u"
        role = roles.get(reg, "main")
        c = f.calc_center_median()
        # (the centroid of the finished cloth: colour edges lie on the cut planes of that cloth)
        for lab, bd in bands.items():
            if "role" not in bd:
                continue
            ln = float(bd.get("len", 0.04))
            if lod <= 1 and edge_planes.get(lab):
                # a band that ends on a cut plane is the cloth between the edge plane and a parallel plane `len` further in: a straight colour edge
                # (the distance to the nearest edge vertex gave teeth wherever the cloth curves, on hips and shoulders)
                inb = any((c - co).dot(no) < ln + 1e-4 for co, no, sd in edge_planes[lab] if sd == 0 or sd * c.x >= 0)
            else:
                inb = edge_dist(lab, c) < ln + 1e-4
            if inb:
                role = bd["role"]
        for rl in rules:
            if "region" in rl and rl["region"] != reg:
                continue
            if "below_z" in rl and not c.z < rl["below_z"]:
                continue
            if "above_z" in rl and not c.z > rl["above_z"]:
                continue
            if "x_abs_below" in rl and not abs(c.x) < rl["x_abs_below"]:
                continue
            if "x_abs_above" in rl and not abs(c.x) > rl["x_abs_above"]:
                continue
            if "front" in rl and not ((f.normal.y < -0.2) == bool(rl["front"])):
                continue
            if "near_edge" in rl and edge_dist(rl.get("loop", "arm"), c) > rl["near_edge"]:
                continue
            role = rl["role"]
        f.material_index = ROLE_NAMES.index(role)
    for f, src in walls.items():
        if f.is_valid:
            f.material_index = src.material_index if src.is_valid else 0
    # walls and patch sides stay flat shaded (crisp edges)
    for f in bm.faces:
        f.smooth = f not in flat_faces
    if lod == 0:
        pass

    # ---- pattern coordinates (UV0) and colour role (UV1)
    uv = bm.loops.layers.uv.new("UVMap")
    uv2 = bm.loops.layers.uv.new("Role")
    for f in bm.faces:
        ang0 = None
        for loop in f.loops:
            vv = loop.vert
            w = {bone_names[g]: x for g, x in vv[dl].items()}
            bn = max(w, key=w.get) if w else "pelvis"
            a, b = segs_of(arm, bn)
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
            # along the body: the weighted mean of the distances along every bone that holds the vertex (the dominant bone alone made the stripes
            # jump where the dominant bone changes: jagged colour edges); around the body: the angle about the dominant bone
            vsum = 0.0
            wsum = 0.0
            for bn2, wt in w.items():
                a2, b2 = segs_of(arm, bn2)
                ax2 = b2 - a2
                ax2 = ax2 / max(ax2.length, 1e-6)
                vsum += wt * (chain_len(bn2) + (vv.co - a2).dot(ax2))
                wsum += wt
            loop[uv].uv = (ang * 0.09, vsum / wsum if wsum > 0 else chain_len(bn) + s)
            loop[uv2].uv = (float(f.material_index), 0.0)
    hide_spec = _hide_planes(spec, cover, loop_info, info, arm, list(bm.verts)) if lod == 0 else ({}, {})
    if lod == 0:
        zs = [v.co.z for v in bm.verts]
        print("  %s lod0 z %.3f..%.3f loops %s" % (spec["id"], min(zs), max(zs), [(li["label"], len(li["verts"]), li["closed"], round(li["c"].z, 3)) for li in loop_info]))
    for v in [v for v in bm.verts if not v.link_faces]:
        bm.verts.remove(v)
    me2 = bpy.data.meshes.new("garment_%s_lod%d" % (spec["id"], lod))
    bm.faces.index_update()
    lining = sorted(set([f.index for f in walls if f.is_valid] + [f.index for f in _DARK_FACES if f.is_valid]))
    _DARK_FACES.clear()
    bm.to_mesh(me2)
    bm.free()
    if lining:
        # the inside of a hem is in shadow: the lining is shaded as if it faced down (a bright inner wall made open boots and sleeves look like rings)
        cn = [Vector(n.vector) for n in me2.corner_normals]
        for pi in lining:
            poly = me2.polygons[pi]
            for li_ in poly.loop_indices:
                cn[li_] = (cn[li_] * 0.3 + Vector((0, 0, -1)) * 0.7).normalized()
        me2.normals_split_custom_set(cn)
    for r in ROLE_NAMES:
        me2.materials.append(make_material("role_" + r))
    o = bpy.data.objects.new("lod%d" % lod, me2)
    link(o)
    for bn in bone_names:
        o.vertex_groups.new(name=bn)
    o.parent = arm
    add_armature_modifier(o, arm)
    add_plain_key(o, segs, fem)

    return {"obj": o, "hide": hide_spec}


_SEGS_CACHE = {}


def segs_of(arm, bn):
    key = id(arm)
    if key not in _SEGS_CACHE:
        _SEGS_CACHE[key] = bone_segments(arm)
    return _SEGS_CACHE[key].get(bn, (Vector((0, 0, 0)), Vector((0, 0, 1))))


# ------------------------------------------------------------------------------------------------------ hidden body triangles
def _hide_planes(spec, cover, loop_info, info, arm, verts=()):
    """Planes (rest pose) that say which body triangles lie under the cloth and need not be drawn: the region itself, its cuts, and a margin
    away from every open edge so that the skin can be seen through a loose sleeve or collar opening. A body triangle is hidden when all
    three corners are inside every plane of one cell; the result is {region: [cell, ...]} with a cell a list of [nx, ny, nz, d] (n.p + d >= 0
    inside). Sided planes (left or right arm, leg) make one cell per side."""
    if spec.get("no_hide"):
        return {}, {}
    margins = spec.get("hide_margin", {})
    extra = []
    for li in loop_info:
        if not li["closed"] or len(li["verts"]) < 8:
            continue
        lab = li["label"]
        m = float(margins.get(lab, margins.get("default", 0.03)))
        if m <= 0:
            continue
        c = li["c"]
        sd = 0.0 if abs(c.x) < 0.05 else (1.0 if c.x > 0 else -1.0)
        if lab in ("arm", "fingers"):
            cloth = Vector((_cloth_side(li, info, 0), 0, 0))
            co = Vector((c.x, 0, 0)) + cloth * m
        else:
            cloth = Vector((0, 0, _cloth_side(li, info, 2)))
            co = Vector((0, 0, c.z)) + cloth * m
        extra.append((co, cloth, sd))
    # the volume of each covered region (for garments that lie under this one): its cells together with the box of the cloth of that region
    boxes = {}
    for v in verts:
        if v.is_valid and v in info and info[v].get("regs"):
            reg = max(info[v]["regs"], key=info[v]["regs"].get)
            for key in ((reg, 0), (reg, 1 if v.co.x > 0 else -1)):         # the box of the whole region, and of its left or right part
                b = boxes.setdefault(key, [Vector(v.co), Vector(v.co)])
                for k in range(3):
                    b[0][k] = min(b[0][k], v.co[k]); b[1][k] = max(b[1][k], v.co[k])
    vol = {}
    out = {}

    def make_cells(ent, base_planes):
        """[(side, cell)]: side 0 for a cell of the whole body, +1 / -1 for the left or right half."""
        sided = any(p[2] != 0 for p in base_planes)
        cells = []
        for side in ((1.0, -1.0) if sided else (0.0,)):
            pl = [godot_plane(co, no) for co, no, sd in base_planes if sd == 0 or side == 0 or sd == side]
            if side != 0:       # a sided cell is only its own half of the body: without this plane the cell of the left arm also swallowed the whole right arm
                pl.append(godot_plane(Vector((0, 0, 0)), Vector((side, 0, 0))))
            hl = ent.get("hole")
            if hl:      # outside the opening: below it, or beyond one of its planes (one cell each)
                cells.append((side, pl + [godot_plane(Vector((0, 0, hl["zmin"])), Vector((0, 0, -1)))]))
                for co, no in hl["planes"]:
                    cells.append((side, pl + [godot_plane(co, no)]))
            else:
                cells.append((side, pl))
        return cells

    for reg, ent in cover.items():
        out[reg] = [c for _sd, c in make_cells(ent, list(ent["planes"]) + extra)]           # skin: with the margin of skin kept at every opening
        # layers: the cloth under this garment is cut away exactly on the planes of its cuts (hem, sleeve end, neckline), no margin: the
        # lower cloth is split on those planes at build time in the game (GarmentClip), so it ends on a straight line where this hem is
        cells = make_cells(ent, list(ent["planes"]))
        if cells:
            vc = []
            for side, c in cells:
                bb = boxes.get((reg, int(side)), boxes.get((reg, 0)))      # (a left glove's volume is not the span from the chest to the left hand)
                if bb is None or not c:
                    continue
                lo, hi = bb
                m = 0.02
                bx = []
                for k in range(3):
                    n1 = Vector((0, 0, 0)); n1[k] = 1.0
                    bx.append(godot_plane(Vector((lo[0] - m, lo[1] - m, lo[2] - m)), n1))
                    n2 = Vector((0, 0, 0)); n2[k] = -1.0
                    bx.append(godot_plane(Vector((hi[0] + m, hi[1] + m, hi[2] + m)), n2))
                vc.append(c + bx)
            if vc:
                vol[reg] = vc
    return out, vol


def _cloth_side(li, info, axis):
    """+1 when the cloth lies on the larger side of the open edge loop along the axis (0 = x, 2 = z), else -1."""
    vs = set(li["verts"])
    z0 = sum(info[v]["in"][axis] for v in li["verts"]) / len(li["verts"])
    up = 0
    dn = 0
    for v in li["verts"]:
        for e in v.link_edges:
            o = e.other_vert(v)
            if o in info and o not in vs and not info[o].get("wall"):
                if info[o]["in"][axis] > z0:
                    up += 1
                else:
                    dn += 1
    return 1.0 if up >= dn else -1.0


# ------------------------------------------------------------------------------------------------------ weights
def _smooth_weights(bm, dl, iterations):
    for _ in range(iterations):
        new = {}
        for v in bm.verts:
            nb = [e.other_vert(v) for e in v.link_edges]
            if not nb:
                continue
            acc = {}
            for g, w in v[dl].items():
                acc[g] = acc.get(g, 0.0) + w * 2.0
            for o in nb:
                for g, w in o[dl].items():
                    acc[g] = acc.get(g, 0.0) + w / len(nb) * 2.0
            top = sorted(acc.items(), key=lambda t: -t[1])[:4]
            s = sum(w for _, w in top) or 1.0
            new[v] = {g: w / s for g, w in top}
        for v, d in new.items():
            for g in list(v[dl].keys()):
                del v[dl][g]
            for g, w in d.items():
                v[dl][g] = w


def _copy_w(src, dst, dl, scale=1.0):
    for g, w in src[dl].items():
        dst[dl][g] = w * scale


# ------------------------------------------------------------------------------------------------------ shoes
def _toe_cap(sh, outers, info, arm, lod):
    """The body's foot has toes: a shell made from it shows five bumps. In front of the ball of the foot every cross-section (a slice across the
    foot, 6 mm long) is made a smooth rounded box (a superellipse through the extents of that slice, extents smoothed along the foot), and the
    end of the foot is closed in a blunt round tip. Vertices keep their place along the foot; their normals become those of the new section."""
    B = arm.data.bones
    ball_y = B["ball_l"].head_local.y
    p = float(sh.get("cap_p", 2.6))
    dy = 0.006
    floor = -0.0095
    for sg in (1.0, -1.0):
        vs = [v for v in outers if v.co.x * sg > 0.03 and v.co.z < 0.1 and v.co.y < ball_y + 0.07]
        if len(vs) < 20:
            continue
        y_tip = min(v.co.y for v in vs)
        nb = int((ball_y + 0.07 - y_tip) / dy) + 2
        ext = [None] * nb
        for v in vs:
            k = int((v.co.y - y_tip) / dy)
            e = ext[k]
            if e is None:
                ext[k] = [v.co.x, v.co.x, v.co.z]
            else:
                e[0] = min(e[0], v.co.x); e[1] = max(e[1], v.co.x); e[2] = max(e[2], v.co.z)
        # fill empty slices from their neighbours, then smooth along the foot
        for k in range(nb):
            if ext[k] is None:
                near = [ext[j] for j in (k - 1, k + 1, k - 2, k + 2) if 0 <= j < nb and ext[j] is not None]
                ext[k] = [sum(e[i] for e in near) / len(near) for i in range(3)] if near else None
        sm = []
        for k in range(nb):
            win = [ext[j] for j in range(max(0, k - 2), min(nb, k + 3)) if ext[j] is not None]
            sm.append([sum(e[i] for e in win) / len(win) for i in range(3)] if win else None)
        # the envelope may not shrink inwards behind the front (instep): take the running maximum width from the ball forwards
        tipL = float(sh.get("tip_len", 0.03))
        for v in vs:
            k = int((v.co.y - y_tip) / dy)
            e = sm[k]
            if e is None:
                continue
            xmin, xmax, ztop = e
            wgt = smoothstep(ball_y + 0.07, ball_y + 0.02, v.co.y)
            ts = 1.0
            if v.co.y < y_tip + tipL:
                q = 1.0 - (y_tip + tipL - v.co.y) / tipL
                ts = max(float(sh.get("tip_min", 0.4)), math.sqrt(max(0.0, 1.0 - (1.0 - q) ** 2)))
            cx = (xmin + xmax) * 0.5
            a = max(0.012, (xmax - xmin) * 0.5) * ts
            zb = floor
            cz = (zb + max(ztop, zb + 0.02) ) * 0.5
            b = max(0.01, (max(ztop, zb + 0.02) - zb) * 0.5) * ts
            cz_t = cz if ts >= 0.999 else (zb + b)
            u = (v.co.x - cx) / a
            w = (v.co.z - cz_t) / b
            r = (abs(u) ** p + abs(w) ** p) ** (1.0 / p)
            if r < 0.05:
                continue
            f = min(1.0 / r, 2.2)
            nu, nw = u * f, w * f
            tx = cx + nu * a
            tz = cz_t + nw * b
            v.co.x += (tx - v.co.x) * wgt
            v.co.z += (tz - v.co.z) * wgt
            # normal of the section (and a forward part at the tip)
            nx = math.copysign(abs(nu) ** (p - 1.0), nu) / a
            nz = math.copysign(abs(nw) ** (p - 1.0), nw) / b
            ny = -(1.0 - min(1.0, ts)) * 0.9 * max(abs(nx), abs(nz))
            nn = Vector((nx, ny, nz))
            if nn.length > 1e-9:
                info[v]["n"] = (info[v]["n"] * (1.0 - wgt) + nn.normalized() * wgt).normalized()


def loop_lowpass(pts, K, closed=True):
    """Band-limited copy of a closed polyline: the first K harmonics of x, y and z along the arc length (a ragged hem becomes a clean curve)."""
    n = len(pts)
    seg = [(pts[(i + 1) % n] - pts[i]).length for i in range(n)]
    tot = sum(seg)
    if n < 2 * K + 2 or tot < 1e-6:
        return [p.copy() for p in pts]
    ts = []
    acc = 0.0
    for i in range(n):
        ts.append(2 * math.pi * (acc + seg[i] * 0.5 * 0.0) / tot)
        acc += seg[i]
    # weights: half of the two neighbouring segments (uneven sampling)
    wt = [(seg[i - 1] + seg[i]) * 0.5 / tot for i in range(n)]
    out = [Vector((0, 0, 0)) for _ in range(n)]
    mean = sum((pts[i] * wt[i] for i in range(n)), Vector())
    for i in range(n):
        out[i] = mean.copy()
    for k in range(1, K + 1):
        ac = Vector((0, 0, 0)); bs = Vector((0, 0, 0))
        for i in range(n):
            ac += pts[i] * (math.cos(k * ts[i]) * wt[i] * 2.0)
            bs += pts[i] * (math.sin(k * ts[i]) * wt[i] * 2.0)
        for i in range(n):
            out[i] += ac * math.cos(k * ts[i]) + bs * math.sin(k * ts[i])
    return out

def _trim_ears(bm, info, min_angle=62.0, rounds=10):
    """Sharp slivers at the open edges (the horns where a neckline plane meets an armhole plane, one-triangle spikes of a noisy body region) are cut off:
    a boundary vertex whose faces together span less than `min_angle` degrees (the cloth ends in a point there) goes with its faces. Repeated, so a spike is eaten away."""
    lim = math.radians(min_angle)
    for _ in range(rounds):
        kill = []
        for v in bm.verts:
            if not v.is_valid or not v.is_boundary or not v.link_faces:
                continue
            tot = 0.0
            for f in v.link_faces:
                others = [x for x in f.verts if x is not v]
                if len(others) != 2:
                    continue
                a, b = (o.co - v.co for o in others)
                if a.length < 1e-9 or b.length < 1e-9:
                    continue
                tot += a.angle(b)
            if tot < lim:
                kill.extend(v.link_faces)
        if not kill:
            break
        kill = list(dict.fromkeys(kill))
        bmesh.ops.delete(bm, geom=kill, context="FACES")
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")


def _regularize_hems(bm, loop_info, info, spec, lod):
    """Hems, sleeve ends, trouser ends and necklines follow the noisy triangles of the thinned body: a ragged line. Every closed loop is made a band-limited
    curve (the first harmonics only), and the cloth next to it follows a little (three rings, fading), so that the hem is a clean line and the cloth is not torn."""
    harm = {"hem": 7, "waist": 8, "arm": 5, "leg": 5, "neck": 6, "fingers": 3}
    harm.update(spec.get("hem_harm", {}))
    bset = set()
    for li in loop_info:
        bset.update(v for v in li["verts"] if v.is_valid)
    for li in loop_info:
        if not li["closed"]:
            continue
        cyc = [v for v in li["verts"] if v.is_valid]
        n = len(cyc)
        k = int(harm.get(li["label"], 5))
        if lod > 0:
            k = max(2, k - 2)
        if n < max(10, 2 * k + 2) or k <= 0:
            continue
        pts = [v.co.copy() for v in cyc]
        sm = [p.copy() for p in pts]
        for it in range(int(spec.get("hem_iters", 14)) * 2):
            lam = 0.5 if it % 2 == 0 else -0.53
            sm = [sm[i] + ((sm[i - 1] + sm[(i + 1) % n]) * 0.5 - sm[i]) * lam for i in range(n)]
        disp = {}
        for i, v in enumerate(cyc):
            d = sm[i] - pts[i]
            if d.length > 0.02:
                d = d * (0.02 / d.length)
            disp[v] = d
        if os.environ.get('HEMDBG') and lod == 0:
            print('HEMDBG', spec['id'], li['label'], n, 'k', k, 'max disp', round(max(d.length for d in disp.values()), 4), 'mean', round(sum(d.length for d in disp.values()) / n, 4))
        for v in cyc:
            v.co = v.co + disp[v]
        frontier = list(cyc)
        seen = set(cyc)
        for w in (0.6, 0.35, 0.15) if lod == 0 else (0.5,):
            nxt = []
            for v in frontier:
                for e in v.link_edges:
                    o = e.other_vert(v)
                    if o in seen or o in bset or o not in info or info[o].get("wall"):
                        continue
                    seen.add(o)
                    o.co = o.co + disp[v] * w
                    disp[o] = disp[v]
                    nxt.append(o)
            frontier = nxt

def _smooth_hem_weights(loop_info, dl, iterations):
    for li in loop_info:
        if not li["closed"]:
            continue
        cyc = [v for v in li["verts"] if v.is_valid]
        n = len(cyc)
        if n < 8:
            continue
        for _ in range(iterations):
            new = []
            for i in range(n):
                acc = {}
                for v, w in ((cyc[i - 1], 0.25), (cyc[i], 0.5), (cyc[(i + 1) % n], 0.25)):
                    for g, x in v[dl].items():
                        acc[g] = acc.get(g, 0.0) + x * w
                top = sorted(acc.items(), key=lambda t: -t[1])[:4]
                tot = sum(x for _, x in top) or 1.0
                new.append({g: x / tot for g, x in top})
            for v, d in zip(cyc, new):
                for g in list(v[dl].keys()):
                    del v[dl][g]
                for g, x in d.items():
                    v[dl][g] = x


def _taubin(vs, iters):
    """Taubin smoothing (no shrinking) of the vertices `vs` over their own mesh neighbours; every other vertex stays."""
    vset = set(vs)
    for it in range(iters * 2):
        lam = 0.5 if it % 2 == 0 else -0.53
        new = {}
        for v in vs:
            nb = [e.other_vert(v) for e in v.link_edges]
            if nb:
                avg = sum((o.co for o in nb), Vector()) / len(nb)
                new[v] = v.co + (avg - v.co) * lam
        for v, c in new.items():
            v.co = c


def _foot_profile(sh, fverts, ring, info, arm, sg):
    """Smooth plan and height profile of one foot, from the skin vertices of its region: {y_tip, y_heel, cx(y), hw(y), H(y)} as callables."""
    B = arm.data.bones
    ball_y = B["ball_l"].head_local.y
    pts = [info[v]["in"] for v in fverts]
    y_tip = min(p.y for p in pts)
    y_heel = max(p.y for p in pts)
    dy = 0.01
    nb = int((y_heel - y_tip) / dy) + 1
    ext = [None] * nb
    for p in pts:
        k = min(nb - 1, int((p.y - y_tip) / dy))
        e = ext[k]
        if e is None:
            ext[k] = [p.x, p.x, p.z]
        else:
            e[0] = min(e[0], p.x); e[1] = max(e[1], p.x); e[2] = max(e[2], p.z)
    for k in range(nb):
        if ext[k] is None:
            near = [ext[j] for j in (k - 1, k + 1, k - 2, k + 2) if 0 <= j < nb and ext[j] is not None]
            ext[k] = [sum(e[i] for e in near) / len(near) for i in range(3)] if near else [0.0, 0.0, 0.05]
    ease = float(sh.get("ease", 0.016))
    ex = [[(e[0] + e[1]) * 0.5, (e[1] - e[0]) * 0.5 + ease, e[2] + ease] for e in ext]      # centre x, half width, top
    ys = [y_tip + (k + 0.5) * dy for k in range(nb)]
    # the shaft's bottom ring must lie inside the plan of the foot
    for v in ring:
        k = min(nb - 1, max(0, int((v.co.y - y_tip) / dy)))
        for j in (k - 1, k, k + 1):
            if 0 <= j < nb:
                ex[j][1] = max(ex[j][1], abs(v.co.x - ex[j][0]) + 0.006)
    # forefoot: the toes splay, the shoe's toe box is a smooth rounded blunt shape from the ball to the tip
    toe_room = float(sh.get("toe_room", 0.012))
    y_tip_s = y_tip - toe_room
    ball_k = min(nb - 1, max(0, int((ball_y - y_tip) / dy)))
    win = [ex[j] for j in range(max(0, ball_k - 1), min(nb, ball_k + 3))]
    hwb = max(w[1] for w in win)
    Hb = sum(w[2] for w in win) / len(win)
    cxb = sum(w[0] for w in win) / len(win)
    pw = float(sh.get("toe_p", 2.3))
    for k in range(nb):
        if ys[k] < ball_y:
            u = max(0.0, min(1.0, (ball_y - ys[k]) / max(ball_y - y_tip_s, 1e-3)))
            ex[k][1] = hwb * (1.0 - u ** pw) ** 0.5
            ex[k][2] = Hb * (1.0 - 0.28 * u ** 2) + float(sh.get("toe_up", 0.01)) * 0.5 * u
            ex[k][0] = cxb + (ex[k][0] - cxb) * (1 - u)
    # smooth along the foot
    for _ in range(int(sh.get('prof_smooth', 16))):
        ex = [[sum(ex[max(0, min(nb - 1, k + d))][i] * w for d, w in ((-1, 1), (0, 2), (1, 1))) / 4.0 for i in range(3)] for k in range(nb)]
    # the foot piece rises to the shaft: its height and width cover the shaft's bottom ring (no tall skirt between the ring and the instep)
    env = [None] * nb
    for v in ring:
        k = min(nb - 1, max(0, int((v.co.y - y_tip) / dy)))
        for j in (k - 1, k, k + 1):
            if 0 <= j < nb:
                env[j] = v.co.z if env[j] is None else max(env[j], v.co.z)
    ringk = [k for k in range(nb) if env[k] is not None]
    if ringk:
        for k in range(nb):
            if env[k] is None:
                near = min(ringk, key=lambda j: abs(j - k))
                fall = max(0.0, 1.0 - abs(near - k) * dy / 0.05)
                e = env[near] * fall + (-1.0) * (1 - fall)
            else:
                e = env[k]
            ex[k][2] = max(ex[k][2], e - float(sh.get("ring_sink", 0.012)))
        for v in ring:
            k = min(nb - 1, max(0, int((v.co.y - y_tip) / dy)))
            for j in (k - 1, k, k + 1):
                if 0 <= j < nb:
                    ex[j][1] = max(ex[j][1], abs(v.co.x - ex[j][0]) + 0.008)
        for _ in range(6):
            ex = [[max(ex[k][i], sum(ex[max(0, min(nb - 1, k + d))][i] * w for d, w in ((-1, 1), (0, 2), (1, 1))) / 4.0) if i > 0 else sum(ex[max(0, min(nb - 1, k + d))][i] * w for d, w in ((-1, 1), (0, 2), (1, 1))) / 4.0 for i in range(3)] for k in range(nb)]
    heel_s = y_heel + ease
    for v in ring:
        heel_s = max(heel_s, v.co.y + 0.008)

    def at(y):
        t = (y - ys[0]) / dy
        k = max(0, min(nb - 2, int(math.floor(t))))
        f = max(0.0, min(1.0, t - k)) if 0 <= t <= nb - 1 else (0.0 if t < 0 else 1.0)
        a, b = ex[k], ex[k + 1]
        return [a[i] + (b[i] - a[i]) * f for i in range(3)]
    return {"y_tip": y_tip_s, "y_heel": heel_s, "at": at, "sg": sg}


def _foot_shape(prof, y, sh):
    """(centre x, half width, height) of the shoe at y including the rounded toe and heel caps."""
    cx, hw, H = prof["at"](y)
    tip, heel = prof["y_tip"], prof["y_heel"]
    cap_t = float(sh.get("cap_len", 0.03))
    cap_h = float(sh.get("heel_len", 0.028))
    s = 1.0
    if y < tip + cap_t:
        w = 1.0 - (y - tip) / cap_t
        s = math.sqrt(max(0.0, 1.0 - w * w))
    elif y > heel - cap_h:
        w = (y - (heel - cap_h)) / cap_h
        s = math.sqrt(max(0.0, 1.0 - w * w))
    s = max(s, float(sh.get("min_cap", 0.3)))
    return cx, hw * s, H * (0.35 + 0.65 * s) if s < 1.0 else H, s


def _sec_points(hw, top, zb, sole_h, sole_out, p, n_arc):
    """Cross-section of the shoe from the left sole edge over the top to the right sole edge, in (x, z) (absolute z); the first two segments and the
    last two are the sole (wall and ledge)."""
    zs = zb + sole_h
    pts = [(-(hw + sole_out), zb), (-(hw + sole_out), zs), (-hw, zs)]
    top = max(top, zs + 0.004)
    for i in range(n_arc + 1):
        a = math.pi * i / n_arc
        c, s_ = math.cos(a), math.sin(a)
        x = hw * math.copysign(abs(c) ** (2.0 / p), c)
        pts.append((-x, zs + (top - zs) * (abs(s_) ** (2.0 / p))))
    pts += [(hw, zs), (hw + sole_out, zs), (hw + sole_out, zb)]
    return pts


def _shoe_loft(sh, spec, bm, dl, regL, roleL, outers, info, arm, lod, bone_names, flat_faces):
    """Closed shoes are made as new clean geometry, not as the body's foot with its toes: the foot piece is a loft of cross-sections (a rounded
    box with a sole ledge) along the foot, closed at toe and heel, and the shaft (the calf part of the shell) is carried down to its surface."""
    FI = REGIONS.index("foot")
    gi = {bn: i for i, bn in enumerate(bone_names)}
    ball_names = [i for bn, i in gi.items() if bn.startswith(("ball_", "toe", "big_toe", "index_toe", "mid_toe", "ring_toe", "pinky_toe"))]
    floor = float(spec.get("floor_z", -0.0095))
    sole_h = float(sh.get("sole_h", 0.03)) + floor * -1.0 * 0.0
    sole_out = float(sh.get("sole_out", 0.006))
    p = float(sh.get("sec_p", 2.7))
    n_arc = 8 if lod == 0 else 4
    ny = 15 if lod == 0 else 7
    ring_role = ROLE_NAMES.index(spec.get("roles", {}).get("foot", "main"))
    sole_role = ROLE_NAMES.index(sh.get("sole_role", "second"))
    toe_role = ROLE_NAMES.index(sh["toe_role"]) if "toe_role" in sh else None
    toe_len = float(sh.get("toe_len", 0.08))
    for sg in (1.0, -1.0):
        ff = [f for f in bm.faces if f[regL] == FI and f.calc_center_median().x * sg > 0.02]
        if not ff:
            continue
        fverts = set(v for f in ff for v in f.verts)
        fv_list = sorted(fverts, key=lambda v: v.index)
        # the shaft's bottom ring: boundary vertices that are shared with calf faces
        keep_faces = [f for f in bm.faces if f[regL] != FI and f.calc_center_median().x * sg > 0.02]
        calf_verts = set(v for f in keep_faces for v in f.verts)
        ring_set = [v for v in fv_list if v in calf_verts]
        # skin weights of the foot: by nearest body vertex, toes folded into the ball bone
        kd = kdtree.KDTree(len(fv_list))
        for i, v in enumerate(fv_list):
            kd.insert(info[v]["in"], i)
        kd.balance()
        wsrc = {}
        for v in fv_list:
            wsrc[v] = {g: w for g, w in v[dl].items()}
        # ring order (the loop of the shaft's bottom)
        bmesh.ops.delete(bm, geom=ff, context="FACES_ONLY")
        loops = boundary_loops(bm)
        ringloop = None
        for cyc, closed in loops:
            cyc = [v for v in cyc if v.is_valid]
            if not closed or len(cyc) < 6:
                continue
            c = sum((v.co for v in cyc), Vector()) / len(cyc)
            if c.x * sg < 0.02 or c.z > 0.2:
                continue
            if ringloop is None or c.z < ringloop[1]:
                ringloop = (cyc, c.z)
        sandal = bool(sh.get("sandal"))
        if ringloop is None and not sandal:
            continue
        ring = [] if sandal else ringloop[0]
        if ring:
            sm = loop_lowpass([v.co.copy() for v in ring], int(sh.get("ring_harm", 3)))
            for v, q in zip(ring, sm):
                v.co = q
        prof = _foot_profile(dict(sh, ease=float(spec.get("ease", {}).get("foot", 0.016)), toe_up=sh.get("toe_up", 0.01)), fv_list, ring, info, arm, sg)
        y0, y1 = prof["y_tip"], prof["y_heel"]
        if os.environ.get('SHOEDBG') and lod == 0 and spec['id'] == 'shoe_work':
            print('DBG sg', sg, 'tip', round(y0, 3), 'heel', round(y1, 3), 'ring', [(round(v.co.x, 3), round(v.co.y, 3), round(v.co.z, 3)) for v in ring[::4]])
            for yy in [y0 + (y1 - y0) * q / 24 for q in range(25)]:
                print('DBG', round(yy, 3), [round(t, 3) for t in _foot_shape(prof, yy, dict(sh))])
        # rows: dense at the ends (the caps), even between
        ys = []
        for k in range(ny + 1):
            t = k / ny
            ys.append(y0 + (y1 - y0) * (0.5 - 0.5 * math.cos(math.pi * t)))
        rows = []
        for y in ys:
            cx, hw, H, s = _foot_shape(prof, y, dict(sh))
            hw = max(hw, 0.0005)
            if sandal:
                H = floor + sole_h + 0.002
            pts = _sec_points(hw, H, floor, sole_h, sole_out * (0.4 + 0.6 * s), p, 3 if sandal else n_arc)
            rows.append([(cx + x, y, z) for x, z in pts])
        nsec = len(rows[0])
        ids = []
        weight_of = {}

        def wts_at(pos):
            _co, i, _d = kd.find(pos)
            src = wsrc[fv_list[i]]
            out = {}
            for g, w in src.items():
                gg = g
                if g in ball_names:
                    gg = gi.get("ball_l" if sg > 0 else "ball_r", g)
                out[gg] = out.get(gg, 0.0) + w
            tot = sum(out.values()) or 1.0
            top = sorted(out.items(), key=lambda t: -t[1])[:4]
            tt = sum(w for _, w in top) or 1.0
            return {g: w / tt for g, w in top}
        grid = []
        for k, row in enumerate(rows):
            line = []
            for j, (x, y, z) in enumerate(row):
                nv = bm.verts.new(Vector((x, y, z)))
                w = wts_at(nv.co)
                for g, wt in w.items():
                    nv[dl][g] = wt
                info[nv] = {"in": nv.co.copy(), "n": Vector((0, 0, 1)), "w": {}, "fr": None, "regs": {"foot": 1}, "t": 0.0, "dir": Vector((0, 0, 1)), "base": nv.co.copy()}
                line.append(nv)
            grid.append(line)
        piece = []

        def mkface(vs, role, flat=False):
            vs2 = []
            for v in vs:
                if not vs2 or vs2[-1] is not v:
                    vs2.append(v)
            if len(vs2) > 1 and vs2[0] is vs2[-1]:
                vs2.pop()
            if len(vs2) < 3 or len(set(vs2)) < 3:
                return None
            try:
                f = bm.faces.new(vs2)
            except ValueError:
                return None
            f[regL] = FI
            f[roleL] = role
            if flat:
                flat_faces.add(f)
            piece.append(f)
            return f
        for k in range(ny):
            a, b = grid[k], grid[k + 1]
            yc = (ys[k] + ys[k + 1]) * 0.5
            for j in range(nsec - 1):
                is_sole = j < 2 or j >= nsec - 3
                role = sole_role if is_sole else ring_role
                if toe_role is not None and not is_sole and yc < prof["y_tip"] + toe_len:
                    role = toe_role
                mkface([a[j], b[j], b[j + 1], a[j + 1]], role, flat=(j == 1 or j == nsec - 4))
            mkface([a[0], a[nsec - 1], b[nsec - 1], b[0]], sole_role, True)
        for g in (grid[0], grid[-1]):          # the blunt ends: a flat face each (the sole's part and the upper's part)
            mkface([g[0], g[1], g[nsec - 2], g[nsec - 1]], sole_role, True)
            mkface(g[1:nsec - 1], ring_role)
        bmesh.ops.recalc_face_normals(bm, faces=piece)
        if sandal:
            strap_role = ring_role
            for yc in sh.get("strap_ys", [-0.03, 0.05, 0.085]):
                if not (prof["y_tip"] + 0.02 < yc < prof["y_heel"] - 0.01):
                    continue
                wy = float(sh.get("strap_w", 0.014)) * 0.5
                cx, hw, H, s = _foot_shape(prof, yc, dict(sh))
                zs = floor + sole_h
                top = max(H, zs + 0.01)
                na = 8 if lod == 0 else 5
                shells = []
                for off_w, off_h in ((0.005, 0.005), (-0.002, -0.002)):        # outer and inner surface of the strap
                    arc = []
                    for i in range(na + 1):
                        a_ = math.pi * i / na
                        c_, s_ = math.cos(a_), math.sin(a_)
                        x_ = (hw + off_w) * math.copysign(abs(c_) ** (2.0 / p), c_)
                        z_ = zs + (top + off_h - zs) * (abs(s_) ** (2.0 / p))
                        arc.append((-x_, z_))
                    rowsv = []
                    for y_ in (yc - wy, yc + wy):
                        rv = []
                        for x_, z_ in arc:
                            nv = bm.verts.new(Vector((cx + x_, y_, z_)))
                            for g_, wt in wts_at(nv.co).items():
                                nv[dl][g_] = wt
                            info[nv] = {"in": nv.co.copy(), "n": Vector((0, 0, 1)), "w": {}, "fr": None, "regs": {"foot": 1}, "t": 0.0, "dir": Vector((0, 0, 1)), "base": nv.co.copy()}
                            rv.append(nv)
                        rowsv.append(rv)
                    shells.append(rowsv)
                sf = []

                def sface(vs):
                    try:
                        f_ = bm.faces.new(vs)
                    except ValueError:
                        return
                    f_[regL] = FI
                    f_[roleL] = strap_role
                    sf.append(f_)
                for sh_ in shells:
                    for i in range(na):
                        sface([sh_[0][i], sh_[0][i + 1], sh_[1][i + 1], sh_[1][i]])
                (o0, o1), (i0, i1) = shells
                for i in range(na):
                    sface([o0[i], i0[i], i0[i + 1], o0[i + 1]])
                    sface([o1[i], o1[i + 1], i1[i + 1], i1[i]])
                for rr in (0, na):
                    sface([o0[rr], o1[rr], i1[rr], i0[rr]])
                bmesh.ops.recalc_face_normals(bm, faces=sf)
            continue
        # the shaft is carried down to the surface of the foot piece (a seam inside the piece)
        def zt(x, y):
            cx, hw, H, s = _foot_shape(prof, y, dict(sh))
            q = abs(x - cx) / max(hw, 1e-4)
            zs = floor + sole_h
            if q >= 0.98:
                return zs + 0.004
            return zs + (max(H, zs + 0.004) - zs) * (1.0 - q ** p) ** (1.0 / p)
        low = []
        for v in ring:
            cxl = _foot_shape(prof, v.co.y, dict(sh))[0]
            xl = cxl + (v.co.x - cxl) * float(sh.get("seam_in", 0.8))
            zz = zt(xl, v.co.y) - float(sh.get("seam_sink", 0.02))
            nv = bm.verts.new(Vector((xl, v.co.y, min(v.co.z - 0.004, zz))))
            for g, wt in v[dl].items():
                nv[dl][g] = wt
            info[nv] = dict(info[v]); info[nv]["wall"] = True; info[nv]["nolip"] = True
            low.append(nv)
        n = len(ring)
        for i in range(n):
            j = (i + 1) % n
            try:
                f = bm.faces.new([ring[j], ring[i], low[i], low[j]])
                f[regL] = 8
                f[roleL] = ring_role
            except ValueError:
                pass
        for v in ring:
            info[v]["nolip"] = True
        # the lower shaft is smoothed (the body's ankle is bumpy); the top and the seam keep their place
        zr = sum(v.co.z for v in ring) / len(ring)
        sm_vs = [v for v in calf_verts if v.is_valid and v not in ring and not v.is_boundary and v.co.z < zr + float(sh.get("shaft_smooth_h", 0.09))]
        _taubin(sm_vs, int(sh.get("shaft_smooth", 10)))
        # (the seam of the ring is no hem: nothing is added there)


def _flatten_outliers(cyc, info):
    """An open edge that follows a border of the body's regions (sleeve end at the wrist, ankle) is a flat ring in the body; the noise of the thinned
    body leaves a few vertices standing off it as spikes and slivers. The ring's own plane (Newell normal) takes them back."""
    cyc = [v for v in cyc if v.is_valid]
    n = len(cyc)
    if n < 8:
        return
    c = sum((info[v]["in"] for v in cyc), Vector()) / n
    nrm = Vector((0, 0, 0))
    for i in range(n):
        a, b = info[cyc[i]]["in"] - c, info[cyc[(i + 1) % n]]["in"] - c
        nrm += a.cross(b)
    if nrm.length < 1e-9:
        return
    nrm.normalize()
    dev = sorted(abs((info[v]["in"] - c).dot(nrm)) for v in cyc)
    if dev[int(n * 0.7)] > 0.003:
        return          # not a flat ring: leave it
    for v in cyc:
        d = (info[v]["in"] - c).dot(nrm)
        if abs(d) > 0.004:
            v.co -= nrm * (v.co - c).dot(nrm)
            info[v]["in"] = info[v]["in"] - nrm * d


def _shoe_shape(sh, outers, info, arm, lod):
    """Sole ledge, toe box and ankle padding on the foot shell (a plain shell looks like a sock)."""
    B = arm.data.bones
    if sh.get("cap", True) and lod < 2:
        _toe_cap(sh, outers, info, arm, lod)
    foot_z = B["foot_l"].head_local.z
    ball_y = B["ball_l"].head_local.y
    sole_h = float(sh.get("sole_h", 0.026))
    sole_out = float(sh.get("sole_out", 0.004))
    toe_up = float(sh.get("toe_up", 0.008))
    toe_out = float(sh.get("toe_out", 0.006))
    for v in outers:
        inf = info[v]
        p = v.co
        n = inf["n"]
        h = max(p.z + 0.0095, 0.0)
        if h < sole_h:
            k = 1.0 - h / sole_h * 0.5
            hor = Vector((n.x, n.y, 0.0))
            if hor.length > 1e-6:
                v.co += hor.normalized() * sole_out * k
        # toe box: the front of the foot is higher and rounder
        if p.y < ball_y + 0.03 and n.z > 0.25:
            f = smoothstep(ball_y + 0.03, ball_y - 0.03, p.y)
            v.co.z += toe_up * f
        if p.y < ball_y + 0.02:
            f = smoothstep(ball_y + 0.02, ball_y - 0.05, p.y)
            hor = Vector((n.x, n.y, 0.0))
            if hor.length > 1e-6:
                v.co += hor.normalized() * toe_out * f
        v.co.z = max(v.co.z, -0.0095)


# ------------------------------------------------------------------------------------------------------ lofts
def _ordered_loop(loop_info, label, pick="largest"):
    best = None
    for li in loop_info:
        if li["label"] == label and li["closed"] and len(li["verts"]) >= 6:
            if best is None:
                best = li
            elif pick == "lowest" and li["c"].z < best["c"].z:
                best = li
            elif pick != "lowest" and len(li["verts"]) > len(best["verts"]):
                best = li
    return best


def _loft(bm, dl, regL, roleL, cyc, positions, role, flat_faces, weight_fn=None, close_back=None):
    """Strips of quads continuing the cloth beyond the open edge `cyc` (ordered as the faces run): positions[k][i] is the place of vertex i
    in ring k (k = 1..K); weights come from the loop vertices. Returns the rings."""
    rings = [cyc]
    n = len(cyc)
    for k, pos in enumerate(positions):
        ring = []
        for i in range(n):
            nv = bm.verts.new(pos[i])
            _copy_w(cyc[i], nv, dl)
            if weight_fn:
                weight_fn(nv, k + 1, i)
            ring.append(nv)
        rings.append(ring)
    for k in range(len(rings) - 1):
        r0, r1 = rings[k], rings[k + 1]
        for i in range(n):
            j = (i + 1) % n
            try:
                f = bm.faces.new([r0[j], r0[i], r1[i], r1[j]])
                f[regL] = 2
                f[roleL] = role
            except ValueError:
                pass
    return rings


def _register(info, v, src, pos):
    info[v] = {"in": src["in"], "n": src["n"], "w": src["w"], "fr": None, "regs": {}, "t": 0.0, "dir": src["n"], "base": src["in"]}


def _resample(cyc, info, dl, m):
    """m points evenly spaced along the closed loop `cyc`: [(position, normal, {group index: weight})]."""
    pts = [v.co.copy() for v in cyc]
    n = len(pts)
    seg = [(pts[(i + 1) % n] - pts[i]).length for i in range(n)]
    total = sum(seg) or 1.0
    out = []
    i = 0
    acc = 0.0
    for k in range(m):
        target = total * k / m
        while acc + seg[i] < target and i < n - 1:
            acc += seg[i]
            i += 1
        t = (target - acc) / max(seg[i], 1e-9)
        a, b = cyc[i], cyc[(i + 1) % n]
        pos = pts[i].lerp(pts[(i + 1) % n], t)
        nrm = (info[a]["n"] * (1 - t) + info[b]["n"] * t).normalized()
        src = a if t < 0.5 else b
        out.append((pos, nrm, {g: w for g, w in src[dl].items()}))
    return out


_DARK_FACES = set()


def _loft_collar(bm, dl, regL, roleL, cd, loop_info, info, bone_names, arm, flat_faces):
    li = _ordered_loop(loop_info, "neck")
    if li is None:
        return
    cyc = [v for v in li["verts"] if v.is_valid]
    pts = _resample(cyc, info, dl, int(cd.get("n", 36)))
    n = len(pts)
    # smooth the ragged neckline (the body triangles make it jagged): the collar rim must be a clean curve
    for _ in range(int(cd.get("relax", 4))):
        pts = [((pts[i - 1][0] + pts[i][0] * 2 + pts[(i + 1) % n][0]) / 4.0, pts[i][1], pts[i][2]) for i in range(n)]
    c0 = sum((p[0] for p in pts), Vector()) / n
    role = ROLE_NAMES.index(cd.get("role", "trim"))
    kind = cd.get("type", "stand")
    h = float(cd.get("h", 0.025))
    fl = float(cd.get("flare", 0.0))
    back_h = float(cd.get("back_h", h))
    back_out = float(cd.get("back_out", 0.0))
    drop = float(cd.get("drop", 0.0))
    back_drop = float(cd.get("back_drop", drop))
    thick = float(cd.get("thick", 0.004))
    sink = float(cd.get("sink", 0.01))
    lift = float(cd.get("lift", 0.004))
    K = int(cd.get("rings", 2))

    def ring_pos(i, t):
        pos, nrm, _w = pts[i]
        rad = Vector((pos.x - c0.x, pos.y - c0.y, 0))
        rl = rad.length
        rdir = rad / rl if rl > 1e-6 else Vector((0, -1, 0))
        wb = max(0.0, rdir.y)
        hh = h + (back_h - h) * wb
        dd = drop + (back_drop - drop) * wb
        oo = fl + back_out * wb
        if kind == "fold":
            z = hh * math.sin(math.pi * t * 0.92) - dd * t * t
            r = oo * t
        elif kind == "hood":
            z = hh * math.sin(math.pi * t * 0.8) - dd * t ** 1.6
            r = oo * (t ** 0.8)
        else:
            z = hh * t
            r = oo * t
        base = pos + nrm * lift
        return base + Vector((rdir.x * r, rdir.y * r, z - sink * (1 - t)))

    def mk(posv, i):
        nv = bm.verts.new(posv)
        for g, w in pts[i][2].items():
            nv[dl][g] = w
        return nv

    rings = []
    for k in range(K + 1):
        t = k / K
        rings.append([mk(ring_pos(i, t), i) for i in range(n)])
    # lip: the top edge turns inward and runs back down inside, so nothing is hollow from outside
    top = rings[-1]

    def radial(i):
        rad = Vector((top[i].co.x - c0.x, top[i].co.y - c0.y, 0))
        rl = rad.length
        return rad / rl if rl > 1e-6 else Vector((0, -1, 0))
    # a rolled top edge (outer wall, round cap, turned-in lip, inside) instead of a flat ribbon: seen edge-on it was a wire-thin ring
    cap = [mk(top[i].co - radial(i) * thick * 0.5 + Vector((0, 0, thick * 0.45)), i) for i in range(n)]
    lin = [mk(top[i].co - radial(i) * thick - Vector((0, 0, thick * 0.5)), i) for i in range(n)]
    inner = [mk(lin[i].co - radial(i) * thick * 0.3 - Vector((0, 0, h * 0.8)), i) for i in range(n)]
    strips = rings + [cap, lin, inner]
    for k in range(len(strips) - 1):
        r0, r1 = strips[k], strips[k + 1]
        for i in range(n):
            j = (i + 1) % n
            # rings run in the direction of the cloth faces; the strip continues them
            try:
                f = bm.faces.new([r0[j], r0[i], r1[i], r1[j]])
                f[regL] = 2
                f[roleL] = role
                if k > K:           # the turned-in lip and the inside: shaded as the inside of a hem (dark and even, not light and dark ticks)
                    _DARK_FACES.add(f)
            except ValueError:
                pass


def _hull2d(pts):
    """Convex hull (indices, counter-clockwise seen from +z) of 2D points, monotone chain."""
    idx = sorted(range(len(pts)), key=lambda i: pts[i])

    def cross(o, a, b):
        return (pts[a][0] - pts[o][0]) * (pts[b][1] - pts[o][1]) - (pts[a][1] - pts[o][1]) * (pts[b][0] - pts[o][0])
    lower, upper = [], []
    for i in idx:
        while len(lower) >= 2 and cross(lower[-2], lower[-1], i) <= 0:
            lower.pop()
        lower.append(i)
    for i in reversed(idx):
        while len(upper) >= 2 and cross(upper[-2], upper[-1], i) <= 0:
            upper.pop()
        upper.append(i)
    return lower[:-1] + upper[:-1]


def _skirt_ring(bm, dl, loop_info, info, label, m=56):
    """When the hem plane lies below the crotch it cuts the two thighs apart and the hem is two loops, one per leg: a skirt must hang from one ring
    around both. The convex hull of the loops, resampled to `m` points evenly, as new vertices (weights and normals from the nearest loop vertex)."""
    loops = [li for li in loop_info if li["label"] == label and li["closed"] and len(li["verts"]) >= 6]
    vs = [v for li in loops for v in li["verts"] if v.is_valid]
    pts = [(v.co.x, v.co.y) for v in vs]
    hull = _hull2d(pts)
    # orientation of the cloth's own loop (the quads of the loft must run the same way): the signed area of one loop about its centre
    ref = loops[0]["verts"]
    ar = 0.0
    for i in range(len(ref)):
        a, b = ref[i].co, ref[(i + 1) % len(ref)].co
        ar += a.x * b.y - b.x * a.y
    if ar < 0:
        hull = hull[::-1]
    seg = []
    for k in range(len(hull)):
        a, b = pts[hull[k]], pts[hull[(k + 1) % len(hull)]]
        seg.append(math.hypot(b[0] - a[0], b[1] - a[1]))
    total = sum(seg) or 1.0
    z = sum(v.co.z for v in vs) / len(vs)
    ring = []
    k = 0
    acc = 0.0
    for q in range(m):
        target = total * q / m
        while acc + seg[k] < target and k < len(hull) - 1:
            acc += seg[k]
            k += 1
        t = (target - acc) / max(seg[k], 1e-9)
        a, b = pts[hull[k]], pts[hull[(k + 1) % len(hull)]]
        x, y = a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t
        near = min(vs, key=lambda v: (v.co.x - x) ** 2 + (v.co.y - y) ** 2)
        nv = bm.verts.new(Vector((x, y, z)))
        for g, w in near[dl].items():
            nv[dl][g] = w
        info[nv] = {"in": info[near]["in"], "n": info[near]["n"], "w": info[near]["w"], "fr": None, "regs": {}, "t": 0.0, "dir": info[near]["n"], "base": info[near]["in"]}
        ring.append(nv)
    return ring


def _loft_skirt(bm, dl, regL, roleL, sd, loop_info, info, bone_names, arm, flat_faces):
    loops = [li for li in loop_info if li["label"] == sd.get("loop", "hem") and li["closed"] and len(li["verts"]) >= 6]
    if len(loops) > 1 and sd.get("hull", True):
        cyc = _skirt_ring(bm, dl, loop_info, info, sd.get("loop", "hem"), int(sd.get("ring_n", 56)))
        li = {"verts": cyc}
    else:
        li = _ordered_loop(loop_info, sd.get("loop", "hem"), sd.get("pick", "largest"))
    if li is None:
        return
    cyc = [v for v in li["verts"] if v.is_valid]
    n = len(cyc)
    c0 = sum((v.co for v in cyc), Vector()) / n
    L = float(sd.get("len", 0.3))
    fl = float(sd.get("flare", 0.08))
    K = int(sd.get("rings", 6))
    role = ROLE_NAMES.index(sd.get("role", "main"))
    thigh_mix = float(sd.get("thigh_mix", 0.5))
    fp = float(sd.get("flare_pow", 1.4))
    pos = []
    for k in range(1, K + 1):
        t = k / K
        row = []
        for v in cyc:
            rad = Vector((v.co.x - c0.x, v.co.y - c0.y, 0))
            rl = rad.length
            rdir = rad / rl if rl > 1e-6 else Vector((0, -1, 0))
            row.append(v.co + Vector((rdir.x * fl * t ** fp, rdir.y * fl * t ** fp, -L * t)))
        pos.append(row)
    gi = {bn: i for i, bn in enumerate(bone_names)}

    def wfn(nv, k, i):
        t = k / K
        x = nv.co.x
        # the cloth at the centre front and back follows both thighs alike (little swing), the sides follow their own thigh
        sl = smoothstep(-0.14, 0.14, x)
        mix = thigh_mix * t
        for g in list(nv[dl].keys()):
            nv[dl][g] = nv[dl][g] * (1 - mix)
        nv[dl][gi["thigh_l"]] = nv[dl].get(gi["thigh_l"], 0.0) + mix * sl
        nv[dl][gi["thigh_r"]] = nv[dl].get(gi["thigh_r"], 0.0) + mix * (1 - sl)

    _loft(bm, dl, regL, roleL, cyc, pos, -1 if sd.get("role") is None else role, flat_faces, wfn)
    # fix: faces created with role -1 use the region rules (region 2 is not in REGIONS' torso use): fall back to main
    for f in bm.faces:
        if f[roleL] == -1 and f[regL] == 2:
            f[roleL] = ROLE_NAMES.index(sd.get("role", "main"))


# ------------------------------------------------------------------------------------------------------ patches
def _patch(bm, dl, regL, roleL, pa, info, arm, flat_faces, bone_names):
    """A raised, crisp-edged patch on the cloth (pocket, placket, knee pad, flap). The cloth is cut along the outline first, then the
    faces inside are extruded outward. pa: ref bone, dx/dz (centre relative to the bone head; abs_x = dx is the x position itself), w/h size,
    face: front | back | side (outer side of a limb or the body) | top, rise, role, chamfer (cut corners), mirror."""
    B = arm.data.bones
    sides = [1.0, -1.0] if pa.get("mirror", False) else [1.0]
    face = pa.get("face", "front")
    for sg in sides:
        rn = pa["ref"]
        bone = B[rn] if rn in B else B[rn + ("_l" if sg > 0 else "_r")]
        cx = pa.get("dx", 0.0) * sg + (0.0 if pa.get("abs_x", False) else bone.head_local.x)
        cz = bone.head_local.z + pa.get("dz", 0.0)
        cy = bone.head_local.y + pa.get("dy", 0.0)
        w = pa["w"] / 2.0
        h = pa["h"] / 2.0
        ch = float(pa.get("chamfer", 0.0))
        s2 = math.sqrt(0.5)
        if face in ("front", "back"):
            ndir = Vector((0, -1, 0)) if face == "front" else Vector((0, 1, 0))
            pu = lambda c: (c.x - cx, c.z - cz)
            ax_u, ax_v = Vector((1, 0, 0)), Vector((0, 0, 1))
            cen = Vector((cx, 0, cz))
        elif face == "side":
            ndir = Vector((sg, 0, 0))
            pu = lambda c: (c.y - cy, c.z - cz)
            ax_u, ax_v = Vector((0, 1, 0)), Vector((0, 0, 1))
            cen = Vector((0, cy, cz))
        else:
            ndir = Vector((0, 0, 1))
            pu = lambda c: (c.x - cx, c.y - cy)
            ax_u, ax_v = Vector((1, 0, 0)), Vector((0, 1, 0))
            cen = Vector((cx, cy, 0))
        planes = [(cen - ax_u * w, ax_u), (cen + ax_u * w, -ax_u), (cen - ax_v * h, ax_v), (cen + ax_v * h, -ax_v)]
        chp = []
        if ch > 0:
            for au, av in ((-1, -1), (1, -1), (-1, 1), (1, 1)):
                corner = cen + ax_u * (au * w) + ax_v * (av * h)
                nrm = -(ax_u * au + ax_v * av) * s2
                chp.append((corner + nrm * ch * s2 * 1.0, nrm))
        def near(f):
            u, v = pu(f.calc_center_median())
            return abs(u) < w + 0.03 and abs(v) < h + 0.03 and f.normal.dot(ndir) > -0.1
        cand = [f for f in bm.faces if f[roleL] == -1 and f[regL] not in (4, 5, 6) and near(f)]
        geom = dict.fromkeys(cand)          # ordered, so that two builds give the same bytes
        for f in cand:
            geom.update(dict.fromkeys(f.edges)); geom.update(dict.fromkeys(f.verts))
        for co, no in planes + chp:
            g = [x for x in geom if x.is_valid]
            res = bmesh.ops.bisect_plane(bm, geom=g, plane_co=co, plane_no=no, dist=1e-5)
            for x in res["geom"]:
                geom[x] = None
            for x in list(geom):
                if x.is_valid and isinstance(x, bmesh.types.BMEdge):
                    geom.update(dict.fromkeys(x.link_faces))
        bm.faces.ensure_lookup_table()
        if os.environ.get("PATCHDBG"):
            print("PATCHDBG", pa.get("ref"), face, sg, "cand", len(cand), "cen", tuple(round(x, 3) for x in cen), "w", w, "h", h, "faces", len(bm.faces), "roles", sorted(set(f[roleL] for f in bm.faces)))
        sel = []
        for f in bm.faces:
            if f[roleL] != -1 or f[regL] in (4, 5, 6) or f.normal.dot(ndir) < 0.3:
                continue
            c = f.calc_center_median()
            u, v = pu(c)
            if not (abs(u) < w - 1e-4 and abs(v) < h - 1e-4):
                continue
            if chp and not all((c - co).dot(no) > -1e-4 for co, no in chp):
                continue
            if face == "side" and c.x * sg < 0.04:
                continue
            sel.append(f)
        if not sel:
            print("   patch found no faces:", pa.get("ref"), face, sg)
            continue
        if not pa.get("relief", False):
            # painted on: the faces inside the outline take the patch's colour, the cloth stays one smooth surface (an extruded patch broke into
            # shards with light cracks between them wherever the cloth curves: knees, belly pouches)
            for f in sel:
                f[roleL] = ROLE_NAMES.index(pa.get("role", "second"))
            continue
        res = bmesh.ops.extrude_face_region(bm, geom=sel)
        newv = [x for x in res["geom"] if isinstance(x, bmesh.types.BMVert)]
        newf = [x for x in res["geom"] if isinstance(x, bmesh.types.BMFace)]
        bmesh.ops.delete(bm, geom=sel, context="FACES")
        rise = float(pa.get("rise", 0.005))
        role = ROLE_NAMES.index(pa.get("role", "second"))
        topset = set(newf)
        for v in newv:
            nrm = Vector((0, 0, 0))
            for f in v.link_faces:
                if f in topset:
                    nrm += f.normal
            if nrm.length > 1e-6:
                v.co += nrm.normalized() * rise
        for f in newf:
            f[roleL] = role
            flat_faces.add(f)
        for v in newv:
            for f in v.link_faces:
                if f[roleL] == -1:       # side walls of the patch
                    f[roleL] = role
                    flat_faces.add(f)

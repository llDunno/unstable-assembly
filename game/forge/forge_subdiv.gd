class_name ForgeSubdiv
extends RefCounted
## Subdivision surfacing (our own Catmull-Clark with semi-sharp creases), thicken and patch.
## A cage is a control mesh: vertices, polygon faces and creases [a, b, sharpness]. A closed cage becomes a solid; an open one is a
## surface that Thicken turns into a solid. Limits keep the result below MAX_QUADS so a worker thread stays quick.
const MAX_QUADS := 30000
const MAX_VERTS := 600
const MAX_FACES := 800

static func _key(a: int, b: int) -> int: return (mini(a, b) << 20) | maxi(a, b)

## One Catmull-Clark step. faces: Array of PackedInt32Array. creases: Dictionary edge key -> sharpness. Returns {verts, faces, creases}.
static func step(verts: PackedVector3Array, faces: Array, creases: Dictionary) -> Dictionary:
	var nv := verts.size()
	var fpts := PackedVector3Array()
	for f: PackedInt32Array in faces:
		var c := Vector3.ZERO
		for v in f: c += verts[v]
		fpts.append(c / f.size())
	var edge_faces := {}   # key -> Array of face ids
	var vert_edges := []; vert_edges.resize(nv)
	var vert_faces := []; vert_faces.resize(nv)
	for i in nv: vert_edges[i] = []; vert_faces[i] = []
	for fi in faces.size():
		var f: PackedInt32Array = faces[fi]
		for i in f.size():
			var a := f[i]; var b := f[(i + 1) % f.size()]
			var k := _key(a, b)
			if not edge_faces.has(k):
				edge_faces[k] = []
				vert_edges[a].append(k); vert_edges[b].append(k)
			edge_faces[k].append(fi)
			vert_faces[a].append(fi)
	var epts := {}; var eidx := {}
	var out_verts := verts.duplicate()
	for fp in fpts: out_verts.append(fp)               # nv .. nv+nf-1: face points
	var edge_sharp := {}
	for k: int in edge_faces:
		var a := k >> 20; var b := k & 0xFFFFF
		var fl: Array = edge_faces[k]
		var mid := (verts[a] + verts[b]) * 0.5
		var s: float = creases.get(k, 0.0)
		if fl.size() != 2: s = 100.0                    # boundary edge: infinitely sharp
		edge_sharp[k] = s
		var smooth := mid if fl.size() != 2 else (verts[a] + verts[b] + fpts[fl[0]] + fpts[fl[1]]) * 0.25
		var pt := smooth.lerp(mid, clampf(s, 0.0, 1.0))
		eidx[k] = out_verts.size(); out_verts.append(pt)
	for v in nv:
		var P := verts[v]
		var ek: Array = vert_edges[v]
		var n: int = ek.size()
		var sharp_edges := []
		for k: int in ek: if edge_sharp[k] > 0.0: sharp_edges.append(k)
		var smooth := P
		var fcount: int = vert_faces[v].size()
		if fcount > 0 and n >= 3:
			var Q := Vector3.ZERO; var R := Vector3.ZERO
			for fi: int in vert_faces[v]: Q += fpts[fi]
			Q /= fcount
			for k: int in ek: R += (verts[k >> 20] + verts[k & 0xFFFFF]) * 0.5
			R /= n
			smooth = (Q + 2.0 * R + float(n - 3) * P) / float(n)
		var result := smooth
		if sharp_edges.size() >= 3:
			var avg := 0.0
			for k: int in sharp_edges: avg += minf(edge_sharp[k], 1.0)
			result = smooth.lerp(P, clampf(avg / sharp_edges.size(), 0.0, 1.0))
		elif sharp_edges.size() == 2:
			var o1: int = (sharp_edges[0] >> 20) if (sharp_edges[0] >> 20) != v else (sharp_edges[0] & 0xFFFFF)
			var o2: int = (sharp_edges[1] >> 20) if (sharp_edges[1] >> 20) != v else (sharp_edges[1] & 0xFFFFF)
			var crease := (6.0 * P + verts[o1] + verts[o2]) / 8.0
			result = smooth.lerp(crease, clampf(minf(edge_sharp[sharp_edges[0]], edge_sharp[sharp_edges[1]]), 0.0, 1.0))
		elif n < 3 and fcount > 0:
			result = P
		out_verts[v] = result
	var nfaces := []
	var new_creases := {}
	for fi in faces.size():
		var f: PackedInt32Array = faces[fi]
		var m := f.size()
		for i in m:
			var v := f[i]; var vp := f[(i + m - 1) % m]; var vn := f[(i + 1) % m]
			var e_next: int = eidx[_key(v, vn)]; var e_prev: int = eidx[_key(vp, v)]
			nfaces.append(PackedInt32Array([v, e_next, nv + fi, e_prev]))
	# a crease carries to both halves of its edge, one level weaker (boundary edges stay boundaries by themselves)
	for k: int in edge_sharp:
		var sh: float = edge_sharp[k]
		if sh > 1.0 and sh < 100.0:
			var m: int = eidx[k]
			new_creases[_key(k >> 20, m)] = sh - 1.0; new_creases[_key(m, k & 0xFFFFF)] = sh - 1.0
	return {"verts": out_verts, "faces": nfaces, "creases": new_creases}

static func subdivide(verts: PackedVector3Array, faces: Array, creases_list: Array, levels: int) -> Dictionary:
	var creases := {}
	for c: Array in creases_list: creases[_key(int(c[0]), int(c[1]))] = float(c[2])
	var v := verts; var f := faces
	for l in levels:
		var quads := 0
		for fc: PackedInt32Array in f: quads += fc.size()
		if quads > MAX_QUADS / 4: break
		var r := step(v, f, creases)
		v = r.verts; f = r.faces; creases = r.creases
	return {"verts": v, "faces": f}

## Parses the feature parameters; returns {verts, faces, creases} or an error string.
static func _read(ev: ForgeEval, p: Dictionary) -> Variant:
	var pts: Array = p.verts
	if pts.size() < 4 or pts.size() > MAX_VERTS: return "the cage needs 4 to %d points" % MAX_VERTS
	var verts := PackedVector3Array()
	for q: Array in pts: verts.append(Vector3(ev.eval_any(q[0]), ev.eval_any(q[1]), ev.eval_any(q[2])))
	var faces := []
	if p.faces.size() < 1 or p.faces.size() > MAX_FACES: return "the cage needs 1 to %d faces" % MAX_FACES
	for fc: Array in p.faces:
		var pf := PackedInt32Array()
		for i in fc: if i >= verts.size(): return "a face uses a point that does not exist"
		for i in fc: pf.append(i)
		faces.append(pf)
	return {"verts": verts, "faces": faces, "creases": p.creases}

static func _is_closed(faces: Array) -> bool:
	var counts := {}
	for f: PackedInt32Array in faces:
		for i in f.size():
			var k := _key(f[i], f[(i + 1) % f.size()])
			counts[k] = counts.get(k, 0) + 1
	for k in counts: if counts[k] != 2: return false
	return true

static func _tris(faces: Array) -> PackedInt32Array:
	var idx := PackedInt32Array()
	for f: PackedInt32Array in faces:
		for i in range(1, f.size() - 1): idx.append_array([f[0], f[i], f[i + 1]])
	return idx

static func _volume(verts: PackedVector3Array, idx: PackedInt32Array) -> float:
	var v := 0.0
	for t in range(0, idx.size(), 3): v += verts[idx[t]].dot(verts[idx[t + 1]].cross(verts[idx[t + 2]])) / 6.0
	return v

static func cage(ev: ForgeEval, p: Dictionary, body: ForgeSolid) -> Dictionary:
	var c: Variant = _read(ev, p)
	if c is String: return ev._fail(c)
	if ev._err != "": return {}
	var sub := subdivide(c.verts, c.faces, c.creases, int(p.levels))
	var verts: PackedVector3Array = sub.verts
	var idx := _tris(sub.faces)
	if idx.size() / 3 > 60000: return ev._fail("the cage is too dense at this detail level")
	if not _is_closed(c.faces):
		return {"nop": true, "surf": {"verts": verts, "faces": sub.faces}}
	if _volume(verts, idx) < 0.0:
		for t in range(0, idx.size(), 3): var tmp := idx[t + 1]; idx[t + 1] = idx[t + 2]; idx[t + 2] = tmp
	var s := ForgeSolid.from_mesh(verts, idx)
	if not s.is_valid(): return ev._fail("the cage does not make a clean solid: " + s.get_error())
	return ev._combine(body, s, p.op)

## Offsets an open surface along its normals and closes the rim, giving a solid.
static func thicken(ev: ForgeEval, p: Dictionary, body: ForgeSolid) -> Dictionary:
	var sid := int(p.get("src", 0))
	if not ev._surfaces.has(sid): return ev._fail("choose an open cage or a patch earlier in the history")
	var surf: Dictionary = ev._surfaces[sid]
	var t := ev._n(p, "t", 0.004, 0.5)
	if ev._err != "": return {}
	var verts: PackedVector3Array = surf.verts; var faces: Array = surf.faces
	var normals := PackedVector3Array(); normals.resize(verts.size())
	for f: PackedInt32Array in faces:
		var n := (verts[f[1]] - verts[f[0]]).cross(verts[f[f.size() - 1]] - verts[f[0]])
		for v in f: normals[v] += n
	for i in normals.size(): normals[i] = normals[i].normalized() if normals[i].length() > 1e-12 else Vector3.UP
	var up := t * 0.5; var down := t * 0.5
	match p.dir:
		"out": up = t; down = 0.0
		"in": up = 0.0; down = t
	var nv := verts.size()
	var all := PackedVector3Array()
	for i in nv: all.append(verts[i] + normals[i] * up)
	for i in nv: all.append(verts[i] - normals[i] * down)
	var idx := PackedInt32Array()
	for f: PackedInt32Array in faces:
		for i in range(1, f.size() - 1): idx.append_array([f[0], f[i], f[i + 1]])
		for i in range(1, f.size() - 1): idx.append_array([f[0] + nv, f[i + 1] + nv, f[i] + nv])
	var edge_count := {}
	for f: PackedInt32Array in faces:
		for i in f.size():
			var a := f[i]; var b := f[(i + 1) % f.size()]
			var k := _key(a, b)
			if edge_count.has(k): edge_count[k] = null
			else: edge_count[k] = [a, b]
	for k in edge_count:
		if edge_count[k] == null: continue
		var a: int = edge_count[k][0]; var b: int = edge_count[k][1]
		idx.append_array([a, a + nv, b + nv, a, b + nv, b])
	if _volume(all, idx) < 0.0:
		for t2 in range(0, idx.size(), 3): var tmp := idx[t2 + 1]; idx[t2 + 1] = idx[t2 + 2]; idx[t2 + 2] = tmp
	var s := ForgeSolid.from_mesh(all, idx)
	if not s.is_valid(): return ev._fail("could not thicken: " + s.get_error() + " (is the surface folded over itself?)")
	return ev._combine(body, s, "add")

## Fills a closed loop of points with a relaxed (membrane-like) surface.
static func patch(ev: ForgeEval, p: Dictionary, _body: ForgeSolid) -> Dictionary:
	var loop: Array = p.loop
	if loop.size() < 3 or loop.size() > 200: return ev._fail("a patch needs a closed loop of 3 to 200 points")
	var pts := PackedVector3Array()
	for q: Array in loop: pts.append(Vector3(ev.eval_any(q[0]), ev.eval_any(q[1]), ev.eval_any(q[2])))
	var n := Vector3.ZERO
	for i in pts.size(): n += pts[i].cross(pts[(i + 1) % pts.size()])
	if n.length() < 1e-9: return ev._fail("the loop is flat on a line")
	n = n.normalized()
	var u := (pts[1] - pts[0]).normalized(); u = (u - n * u.dot(n)).normalized(); var v := n.cross(u)
	var p2 := PackedVector2Array()
	for q in pts: p2.append(Vector2((q - pts[0]).dot(u), (q - pts[0]).dot(v)))
	var tri := Geometry2D.triangulate_polygon(p2)
	if tri.is_empty(): return ev._fail("the loop crosses itself")
	var verts := pts.duplicate()
	var tris: Array = []
	for t in range(0, tri.size(), 3): tris.append([tri[t], tri[t + 1], tri[t + 2]])
	for level in 3:
		var mid := {}
		var nt: Array = []
		for t: Array in tris:
			var m: Array = []
			for k in 3:
				var a: int = t[k]; var b: int = t[(k + 1) % 3]
				var key := _key(a, b)
				if not mid.has(key): mid[key] = verts.size(); verts.append((verts[a] + verts[b]) * 0.5)
				m.append(mid[key])
			nt.append([t[0], m[0], m[2]]); nt.append([m[0], t[1], m[1]]); nt.append([m[2], m[1], t[2]]); nt.append([m[0], m[1], m[2]])
		tris = nt
	var boundary := {}
	for i in pts.size(): boundary[i] = true
	var key_boundary := {}
	var adj := []; adj.resize(verts.size())
	for i in verts.size(): adj[i] = {}
	for t: Array in tris:
		for k in 3:
			adj[t[k]][t[(k + 1) % 3]] = true; adj[t[(k + 1) % 3]][t[k]] = true
	for it in 40:
		var nv2 := verts.duplicate()
		for i in verts.size():
			if boundary.has(i): continue
			var c := Vector3.ZERO
			for j: int in adj[i]: c += verts[j]
			nv2[i] = c / adj[i].size()
		verts = nv2
	var faces := []
	for t: Array in tris: faces.append(PackedInt32Array([t[0], t[1], t[2]]))
	return {"nop": true, "surf": {"verts": verts, "faces": faces}}

# ---- presets for the UI -----------------------------------------------------------------------------------------------------------------------
static func preset(kind: String, size := 0.4) -> Dictionary:
	var h := size * 0.5
	match kind:
		"box":
			var v := []
			for z in [-1, 1]: for y in [-1, 1]: for x in [-1, 1]: v.append([x * h, y * h + h, z * h])
			return {"verts": v, "faces": [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]}
		"plane":
			var v2 := []
			for z in 3: for x in 3: v2.append([(x - 1) * h, h, (z - 1) * h])
			var f := []
			for z in 2: for x in 2: f.append([z * 3 + x, (z + 1) * 3 + x, (z + 1) * 3 + x + 1, z * 3 + x + 1])
			return {"verts": v2, "faces": f}
	return {"verts": [], "faces": []}

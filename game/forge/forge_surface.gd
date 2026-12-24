class_name ForgeSurface
extends RefCounted
## Rounds, bevels, shells, offsets, sweeps, lofts. Each function takes the evaluator (for parameters and references), the feature
## parameters and the running body, and returns the same dictionaries as ForgeEval._apply.
##
## How the hard ones work with a mesh kernel (and what they cannot do):
##  * Round / bevel on chosen edges: a cutter is built from the 2D corner profile (tangent arc or chamfer line) and either extruded
##    along a straight edge or revolved around a circular rim, then subtracted (convex edge) or added (concave edge).
##    It needs flat faces beside straight edges, and circular rims. Other edges are refused with a message, never guessed.
##  * Round without edges: Minkowski opening/closing with a sphere of the round's radius (all convex and/or concave edges).
##  * Shell and offset: Minkowski sum/difference with a sphere; open faces are cut through with a prism over the face outline.
##  * Loft and sweep: rings of equal point counts are stitched into a closed mesh and handed to the kernel for validation.
const MAX_RING := 96

# ---- round, offset, shell ---------------------------------------------------------------------------------------------------------
static func round_body(ev: ForgeEval, p: Dictionary, body: ForgeSolid) -> Dictionary:
	if body == null or body.is_empty(): return ev._fail("nothing to round")
	var r := ev._n(p, "r", 0.002, 0.5)
	if ev._err != "": return {}
	if not p.edges.is_empty(): return _edge_cut(ev, p.edges, body, r, "round", int(p.seg))
	var bb := body.bounds()
	if r * 2.0 > minf(bb.size.x, minf(bb.size.y, bb.size.z)) * 1.0001: return ev._fail("the round (%.0f mm) is larger than the thinnest part of the shape" % (r * 1000.0))
	if p.mode == "ball":
		var ball := ForgeSolid.sphere(r, maxi(int(p.seg), 6))
		var eroded := body.minkowski_diff(ball)
		if eroded.is_empty(): return ev._fail("the round is larger than the part")
		return {"body": eroded.minkowski_sum(ball)}
	return _round_all(ev, body, r, int(p.seg), p.mode)

## Rounds every sharp straight edge and circular rim at once: one cutter per edge, all taken away (or added) in a single boolean.
static func _round_all(ev: ForgeEval, body: ForgeSolid, r: float, seg: int, mode: String) -> Dictionary:
	var take: Array = []; var add: Array = []
	var skipped := 0
	var edges := ev.edges_of(body).filter(func(e): return absf(e.angle) >= 20.0 and (e.straight or e.closed))
	if edges.size() > 160: return ev._fail("too many edges (%d) to round at once; pick the edges you want" % edges.size())
	for e: Dictionary in edges:
		var convex: bool = e.angle > 0.0
		if (convex and mode == "concave") or (not convex and mode == "convex"): continue
		var prev := ev._err; ev._err = ""
		var c := _edge_cutter(ev, body, e, r, "round", seg)
		ev._err = prev
		if c == null: skipped += 1; continue
		if convex: take.append(c)
		else: add.append(c)
	if take.is_empty() and add.is_empty(): return ev._fail("no edges could be rounded (%d were skipped: curved or too shallow)" % skipped)
	var out: ForgeSolid = body
	if not take.is_empty(): out = out.subtract(ForgeSolid.unite_all(take))
	if not add.is_empty(): out = out.unite(ForgeSolid.unite_all(add))
	return {"body": out}

static func offset(ev: ForgeEval, p: Dictionary, body: ForgeSolid) -> Dictionary:
	if body == null or body.is_empty(): return ev._fail("nothing to offset")
	var d := ev._n(p, "d", -0.5, 0.5)
	if ev._err != "": return {}
	if absf(d) < 0.0005: return {"body": body}
	var ball := ForgeSolid.sphere(absf(d), 8)
	var thin := body.simplified(0.0002)
	return {"body": thin.minkowski_sum(ball) if d > 0 else thin.minkowski_diff(ball)}

static func shell(ev: ForgeEval, p: Dictionary, body: ForgeSolid) -> Dictionary:
	if body == null or body.is_empty(): return ev._fail("nothing to hollow out")
	var t := ev._n(p, "t", 0.004, 1.0)
	if ev._err != "": return {}
	var inner := body.simplified(0.0002).minkowski_diff(ForgeSolid.sphere(t, 8))
	if inner.is_empty(): return ev._fail("the walls (%.0f mm) are too thick for this shape" % (t * 1000.0))
	var cutter: ForgeSolid = inner
	for ref: Dictionary in p.open:
		var i := ForgeEval.resolve_patch(ev.patches_of(body).patches, ref, body)
		if i < 0: return ev._fail("an open face is gone")
		var prism := ev.patch_prism(body, i, t, t + 0.002, 0.004)
		if not prism.is_valid(): return ev._fail(prism.get_error())
		cutter = cutter.unite(prism)
	return {"body": body.subtract(cutter)}

# ---- bevel and edge rounds --------------------------------------------------------------------------------------------------------
static func bevel(ev: ForgeEval, p: Dictionary, body: ForgeSolid) -> Dictionary:
	if body == null or body.is_empty(): return ev._fail("nothing to bevel")
	var w := ev._n(p, "w", 0.002, 0.5)
	if ev._err != "": return {}
	if p.edges.is_empty(): return ev._fail("pick the edges to bevel")
	return _edge_cut(ev, p.edges, body, w, "bevel", 0)

static func _resolve_edge(ev: ForgeEval, body: ForgeSolid, ref: Dictionary) -> Dictionary:
	var best := {}; var best_d := 1e9
	var a := Vector3(ref.a[0], ref.a[1], ref.a[2]); var b := Vector3(ref.b[0], ref.b[1], ref.b[2]) if ref.has("b") else a
	var bb := body.bounds()
	var tol := maxf(0.03, 0.25 * minf(bb.size.x, minf(bb.size.y, bb.size.z)))
	for e: Dictionary in ev.edges_of(body):
		var pts: PackedVector3Array = e.points
		var pa := pts[0]; var pb := pts[pts.size() - 1]
		var d := minf(pa.distance_to(a) + pb.distance_to(b), pa.distance_to(b) + pb.distance_to(a))
		if e.closed and ref.has("c"):
			var c := Vector3.ZERO
			for q in pts: c += q
			c /= pts.size()
			d = c.distance_to(Vector3(ref.c[0], ref.c[1], ref.c[2])) + absf(pa.distance_to(a) - 0.0) * 0.0
		if d < best_d: best_d = d; best = e
	return best if best_d <= tol * 2.0 else {}

## Cross-section of a corner in the plane of two face tangents: returns the polygon in (t1, t2-perpendicular) coordinates.
static func _corner_poly(alpha: float, size: float, kind: String, seg: int) -> PackedVector2Array:
	var pts := PackedVector2Array([Vector2.ZERO])
	if kind == "bevel":
		pts.append(Vector2(size, 0)); pts.append(Vector2(size * cos(alpha), size * sin(alpha)))
		return pts
	var d := size / tan(alpha * 0.5)
	var t1 := Vector2(d, 0); var t2 := Vector2(d * cos(alpha), d * sin(alpha))
	var c := Vector2(cos(alpha * 0.5), sin(alpha * 0.5)) * (size / sin(alpha * 0.5))
	var a1 := (t1 - c).angle(); var a2 := (t2 - c).angle()
	var sweep := wrapf(a2 - a1, -PI, PI)
	pts.append(t1)
	var n := maxi(seg, 4)
	for k in range(1, n): var a := a1 + sweep * float(k) / n; pts.append(c + Vector2(cos(a), sin(a)) * size)
	pts.append(t2)
	return pts

static func _poly_area(p: PackedVector2Array) -> float:
	var s := 0.0
	for i in p.size(): var a := p[i]; var b := p[(i + 1) % p.size()]; s += a.x * b.y - b.x * a.y
	return s * 0.5

static func _edge_cut(ev: ForgeEval, refs: Array, body: ForgeSolid, size: float, kind: String, seg: int) -> Dictionary:
	var out: ForgeSolid = body
	var done := 0
	for ref: Dictionary in refs:
		if not ref.has("a"): continue
		var e := _resolve_edge(ev, out, ref)
		if e.is_empty(): return ev._fail("an edge is gone (the shape changed)")
		var cutter := _edge_cutter(ev, body, e, size, kind, seg)
		if cutter == null: return {}
		var convex: bool = e.angle > 0.0
		out = out.subtract(cutter) if convex else out.unite(cutter)
		if not out.is_valid(): return ev._fail(out.get_error())
		done += 1
	if done == 0: return ev._fail("pick the edges first")
	return {"body": out}

static func _edge_cutter(ev: ForgeEval, body: ForgeSolid, e: Dictionary, size: float, kind: String, seg: int) -> ForgeSolid:
	var pts: PackedVector3Array = e.points
	var p0 := pts[0]
	var na: Vector3 = e.na; var nb: Vector3 = e.nb
	var convex: bool = e.angle > 0.0
	var tang: Vector3 = (pts[1] - pts[0]).normalized()
	if absf(e.angle) < 20.0 or absf(e.angle) > 160.0: ev._fail("this edge is nearly flat or a knife edge, so it cannot be rounded"); return null
	var t1 := tang.cross(na).normalized(); var t2 := tang.cross(nb).normalized()
	# tangents along each face, pointing away from the edge: into the solid for a convex edge, into the air for a concave one
	var want := -1.0 if convex else 1.0
	if t1.dot(nb) * want < 0.0: t1 = -t1
	if t2.dot(na) * want < 0.0: t2 = -t2
	var alpha := t1.angle_to(t2)
	if alpha < 0.2 or alpha > PI - 0.05: ev._fail("this corner is too sharp or too flat to round"); return null
	var b1 := t1; var b2 := (t2 - t1 * t1.dot(t2)).normalized()
	var poly := _corner_poly(alpha, size, kind, seg)
	if e.straight:
		var p1 := pts[pts.size() - 1]
		var length := p0.distance_to(p1)
		var planar: PackedInt32Array = ev.patches_of(body).patches.planar
		if planar[e.a] == 0 or planar[e.b] == 0: ev._fail("rounding straight edges needs flat faces on both sides"); return null
		var z := b1.cross(b2)
		var eps := 0.0002
		var base := p0 if z.dot(p1 - p0) > 0.0 else p1
		var poly2 := poly
		if _poly_area(poly2) < 0.0: poly2 = poly2.duplicate(); poly2.reverse()
		var s := ForgeSolid.extrude([poly2], length + 2.0 * eps)
		if not s.is_valid(): ev._fail(s.get_error()); return null
		return s.transformed(Transform3D(Basis(b1, b2, z), base - z * eps))
	if e.closed:
		return _rim_cutter(ev, pts, b1, b2, poly, tang)
	ev._fail("only straight edges and circular rims can be rounded; use the whole-body round for other edges")
	return null

## A circular rim: revolve the corner profile around the rim's axis.
static func _rim_cutter(ev: ForgeEval, pts: PackedVector3Array, b1: Vector3, b2: Vector3, poly: PackedVector2Array, tang: Vector3) -> ForgeSolid:
	var n := pts.size() - 1
	if n < 6: ev._fail("this rim is too coarse"); return null
	var c := Vector3.ZERO
	for i in n: c += pts[i]
	c /= n
	var normal := Vector3.ZERO
	for i in n: normal += (pts[i] - c).cross(pts[(i + 1) % n] - c)
	if normal.length() < 1e-9: ev._fail("this rim is not round"); return null
	var axis := normal.normalized()
	var rsum := 0.0
	for i in n: rsum += (pts[i] - c - axis * (pts[i] - c).dot(axis)).length()
	var radius := rsum / n
	for i in n:
		var rr := (pts[i] - c - axis * (pts[i] - c).dot(axis)).length()
		if absf(rr - radius) > 0.03 * radius or absf((pts[i] - c).dot(axis) - (pts[0] - c).dot(axis)) > 0.01 * radius + 0.001:
			ev._fail("only circular rims can be rounded; use the whole-body round for other edges"); return null
	var origin := c + axis * (pts[0] - c).dot(axis)
	var radial := (pts[0] - origin).normalized()
	var prof := PackedVector2Array()
	for q in poly:
		var v := b1 * q.x + b2 * q.y
		var rho := radius + v.dot(radial)
		if rho < -1e-6: ev._fail("the round is larger than the part"); return null
		prof.append(Vector2(maxf(rho, 0.0), v.dot(axis)))
	if _poly_area(prof) < 0.0: prof.reverse()
	var s := ForgeSolid.revolve([prof], 64, 360.0)
	if not s.is_valid(): ev._fail(s.get_error()); return null
	return s.transformed(Transform3D(Basis(radial, axis.cross(radial), axis), origin))

# ---- loft and sweep ------------------------------------------------------------------------------------------------------------------
static func _outer_ring(sk_entry: Dictionary) -> PackedVector3Array:
	var regions: Array = sk_entry.regions
	if regions.is_empty(): return PackedVector3Array()
	var xf := ForgeSketch.frame_transform(sk_entry.frame)
	var out := PackedVector3Array()
	for q: Vector2 in regions[0].outer: out.append(xf * Vector3(q.x, q.y, 0))
	return out

static func _resample(ring: PackedVector3Array, n: int, ref: Vector3) -> PackedVector3Array:
	var c := Vector3.ZERO
	for q in ring: c += q
	c /= ring.size()
	var total := 0.0
	var lens: Array[float] = []
	for i in ring.size(): var l := ring[i].distance_to(ring[(i + 1) % ring.size()]); lens.append(l); total += l
	var start := 0; var best := -1e9
	for i in ring.size(): var d := (ring[i] - c).dot(ref); if d > best: best = d; start = i
	var out := PackedVector3Array()
	var idx := start; var acc := 0.0
	var step := total / n
	var cur := ring[start]; var seg_i := start; var seg_t := 0.0
	for k in n:
		var target := step * k
		var walked := 0.0
		var i2 := start
		while true:
			var l2: float = lens[i2 % ring.size()]
			if walked + l2 >= target or walked > total: break
			walked += l2; i2 += 1
			if i2 - start > ring.size() * 2: break
		var a := ring[i2 % ring.size()]; var b := ring[(i2 + 1) % ring.size()]
		var f := (target - walked) / maxf(lens[i2 % ring.size()], 1e-9)
		out.append(a.lerp(b, clampf(f, 0.0, 1.0)))
	return out

static func _newell(ring: PackedVector3Array) -> Vector3:
	var n := Vector3.ZERO
	for i in ring.size(): n += ring[i].cross(ring[(i + 1) % ring.size()])
	return n

## Stitches rings of equal size into a closed solid. `closed_loop` joins the last ring to the first (no caps).
static func stitch(rings: Array, closed_loop := false) -> ForgeSolid:
	var n: int = rings[0].size()
	var verts := PackedVector3Array(); var idx := PackedInt32Array()
	for r: PackedVector3Array in rings: verts.append_array(r)
	var nr := rings.size()
	var last := nr if closed_loop else nr - 1
	for k in last:
		var k2 := (k + 1) % nr
		for j in n:
			var j2 := (j + 1) % n
			var a := k * n + j; var b := k * n + j2; var c := k2 * n + j2; var d := k2 * n + j
			idx.append_array([a, b, c, a, c, d])
	if not closed_loop:
		var ring0: PackedVector3Array = rings[0]; var ringn: PackedVector3Array = rings[nr - 1]
		for cap in [0, nr - 1]:
			var ring: PackedVector3Array = rings[cap]
			var nrm := _newell(ring).normalized()
			var u := (ring[1] - ring[0]).normalized(); var v := nrm.cross(u)
			var p2 := PackedVector2Array()
			for q in ring: p2.append(Vector2((q - ring[0]).dot(u), (q - ring[0]).dot(v)))
			var tri := Geometry2D.triangulate_polygon(p2)
			if tri.is_empty(): return ForgeSolid.invalid("the section cannot be capped (self-crossing outline?)")
			for t in range(0, tri.size(), 3):
				if cap == 0: idx.append_array([cap * n + tri[t], cap * n + tri[t + 2], cap * n + tri[t + 1]])
				else: idx.append_array([cap * n + tri[t], cap * n + tri[t + 1], cap * n + tri[t + 2]])
		if ring0.is_empty() or ringn.is_empty(): return ForgeSolid.invalid("empty section")
	# orient outward: a negative signed volume means everything is inside out
	var vol := 0.0
	for t in range(0, idx.size(), 3): vol += verts[idx[t]].dot(verts[idx[t + 1]].cross(verts[idx[t + 2]])) / 6.0
	if vol < 0.0:
		for t in range(0, idx.size(), 3): var tmp := idx[t + 1]; idx[t + 1] = idx[t + 2]; idx[t + 2] = tmp
	return ForgeSolid.from_mesh(verts, idx)

static func loft(ev: ForgeEval, p: Dictionary, body: ForgeSolid) -> Dictionary:
	var ids: Array = p.sketches
	var rings: Array = []
	var ref := Vector3(1.0, 0.31, 0.17).normalized()
	for id in ids:
		if not ev._sketches.has(int(id)): continue
		var ring := _outer_ring(ev._sketches[int(id)])
		if ring.size() < 3: return ev._fail("every loft section needs a closed outline")
		rings.append(ring)
	if rings.size() < 2: return ev._fail("a loft needs at least two sketches")
	var n := clampi(48, 12, MAX_RING)
	var dirv := Vector3.ZERO
	var cs: Array[Vector3] = []
	for r: PackedVector3Array in rings: var c := Vector3.ZERO; for q in r: c += q; cs.append(c / r.size())
	dirv = (cs[cs.size() - 1] - cs[0]).normalized()
	if cs[0].distance_to(cs[cs.size() - 1]) < 1e-4: return ev._fail("the sketches are on top of each other")
	var out: Array = []
	for r: PackedVector3Array in rings:
		var rr := r
		if _newell(rr).dot(dirv) < 0.0: rr = rr.duplicate(); rr.reverse()
		var rs := _resample(rr, n, ref - dirv * ref.dot(dirv))
		out.append(rs)
	var s := stitch(out, false)
	if not s.is_valid(): return ev._fail(s.get_error())
	return ev._combine(body, s, p.op)

static func sweep(ev: ForgeEval, p: Dictionary, body: ForgeSolid) -> Dictionary:
	var sid := int(p.sketch); var pid := int(p.path)
	if not ev._sketches.has(sid) or not ev._sketches.has(pid): return ev._fail("choose a profile sketch and a path sketch (both earlier in the history)")
	var prof := _outer_ring(ev._sketches[sid])
	if prof.size() < 3: return ev._fail("the profile needs a closed outline")
	var path_s: Dictionary = ev._sketches[pid]
	var path2 := ForgeSketch.open_path(path_s.sk)
	if path2.size() < 2: return ev._fail("the path sketch needs one open line or curve")
	var xf := ForgeSketch.frame_transform(path_s.frame)
	var path3 := PackedVector3Array()
	for q in path2: path3.append(xf * Vector3(q.x, q.y, 0))
	var n := clampi(int(p.seg), 4, MAX_RING)
	var pts := _resample_path(path3, n)
	var twist := deg_to_rad(ev._n(p, "twist", -720.0, 720.0))
	if ev._err != "": return {}
	var o: Vector3 = ev._sketches[sid].frame.o
	var tang0 := (pts[1] - pts[0]).normalized()
	var rings: Array = []
	var q_acc := Quaternion.IDENTITY
	var rsmp := PackedVector3Array()
	var m := mini(prof.size(), MAX_RING)
	rsmp = _resample(prof, m, Vector3(1.0, 0.31, 0.17).normalized())
	var prev := tang0
	for k in pts.size():
		var tk := ((pts[mini(k + 1, pts.size() - 1)] - pts[maxi(k - 1, 0)])).normalized()
		if k > 0 and prev.dot(tk) < 0.9999: q_acc = Quaternion(prev, tk) * q_acc
		prev = tk
		var spin := Quaternion(tk, twist * float(k) / maxi(pts.size() - 1, 1))
		var ring := PackedVector3Array()
		for q in rsmp: ring.append((spin * q_acc) * (q - o) + o + (pts[k] - pts[0]))
		rings.append(ring)
	var s := stitch(rings, false)
	if not s.is_valid(): return ev._fail(s.get_error() + " (the swept shape crosses itself?)")
	return ev._combine(body, s, p.op)

static func _resample_path(path: PackedVector3Array, n: int) -> PackedVector3Array:
	var total := 0.0
	for i in path.size() - 1: total += path[i].distance_to(path[i + 1])
	var out := PackedVector3Array()
	for k in n:
		var target := total * float(k) / (n - 1)
		var walked := 0.0
		for i in path.size() - 1:
			var l := path[i].distance_to(path[i + 1])
			if walked + l >= target - 1e-9 or i == path.size() - 2:
				out.append(path[i].lerp(path[i + 1], clampf((target - walked) / maxf(l, 1e-9), 0.0, 1.0))); break
			walked += l
	return out

# ---- subdivision surfaces (filled in by ForgeSubdiv) ------------------------------------------------------------------------------------
static func cage(ev: ForgeEval, p: Dictionary, body: ForgeSolid) -> Dictionary: return ForgeSubdiv.cage(ev, p, body)
static func thicken(ev: ForgeEval, p: Dictionary, body: ForgeSolid) -> Dictionary: return ForgeSubdiv.thicken(ev, p, body)
static func patch(ev: ForgeEval, p: Dictionary, body: ForgeSolid) -> Dictionary: return ForgeSubdiv.patch(ev, p, body)

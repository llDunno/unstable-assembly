class_name ForgeSketch
extends RefCounted
## A 2D sketch: points, entities (line, arc, circle, spline) and constraints. solve() runs the native ForgeSolver;
## profiles() turns closed loops into regions (outer contour plus holes) for extrude and revolve.
const ARC_STEP := 7.5          ## degrees per segment when an arc is flattened
const CIRCLE_SEGS := 48
const SPLINE_SAMPLES := 8
const EPS := 1e-5

# ---- construction helpers (used by the UI and by tests) ---------------------------------------
static func empty(plane := {"k": "xz", "off": 0.0}) -> Dictionary:
	return {"plane": plane, "pts": [], "ents": [], "cons": []}

static func add_point(sk: Dictionary, x: float, y: float) -> int:
	sk.pts.append([x, y]); return sk.pts.size() - 1

static func add_line(sk: Dictionary, a: int, b: int, construction := false) -> int:
	sk.ents.append({"t": "line", "a": a, "b": b, "c": 1 if construction else 0}); return sk.ents.size() - 1

static func add_circle(sk: Dictionary, center: int, r: float) -> int:
	sk.ents.append({"t": "circle", "m": center, "r": r, "c": 0}); return sk.ents.size() - 1

static func add_arc(sk: Dictionary, center: int, a: int, b: int) -> int:
	var c: Array = sk.pts[center]; var pa: Array = sk.pts[a]
	sk.ents.append({"t": "arc", "m": center, "a": a, "b": b, "r": Vector2(pa[0] - c[0], pa[1] - c[1]).length(), "c": 0}); return sk.ents.size() - 1

static func add_con(sk: Dictionary, t: String, p := [], e := [], v: Variant = null) -> int:
	var c := {"t": t, "p": p, "e": e}
	if v != null: c["v"] = v
	sk.cons.append(c); return sk.cons.size() - 1

## Four lines forming a rectangle with horizontal/vertical constraints. Returns the line entity ids.
static func add_rect(sk: Dictionary, x0: float, y0: float, x1: float, y1: float) -> Array:
	var p0 := add_point(sk, x0, y0); var p1 := add_point(sk, x1, y0); var p2 := add_point(sk, x1, y1); var p3 := add_point(sk, x0, y1)
	var l := [add_line(sk, p0, p1), add_line(sk, p1, p2), add_line(sk, p2, p3), add_line(sk, p3, p0)]
	add_con(sk, "horizontal", [], [l[0]]); add_con(sk, "vertical", [], [l[1]]); add_con(sk, "horizontal", [], [l[2]]); add_con(sk, "vertical", [], [l[3]])
	return l

static func add_polygon(sk: Dictionary, pts: Array) -> Array:
	var ids := []
	for q: Vector2 in pts: ids.append(add_point(sk, q.x, q.y))
	var ls := []
	for i in ids.size(): ls.append(add_line(sk, ids[i], ids[(i + 1) % ids.size()]))
	return ls

# ---- plane ------------------------------------------------------------------------------------
## Returns {o: Vector3, x: Vector3, y: Vector3, n: Vector3} in model space. `resolved` may carry the plane of a face reference.
static func plane_frame(plane: Dictionary, vars: Dictionary, resolved := {}) -> Dictionary:
	var off := ForgeExpr.eval(plane.get("off", 0.0), vars)
	if is_nan(off): off = 0.0
	var o := Vector3.ZERO; var x := Vector3.RIGHT; var n := Vector3.UP
	match plane.get("k", "xz"):
		"xy": n = Vector3.BACK; x = Vector3.RIGHT; o = n * off
		"yz": n = Vector3.RIGHT; x = Vector3.BACK; o = n * off          # sketch x runs along model z
		"xz": n = Vector3.UP; x = Vector3.RIGHT; o = n * off
		_:
			if not resolved.is_empty(): o = resolved.o; n = resolved.n; x = resolved.x
			else:
				o = _v(plane.get("o", [0, 0, 0])); x = _v(plane.get("x", [1, 0, 0])); n = _v(plane.get("n", [0, 1, 0]))
			o += n.normalized() * off
	n = n.normalized() if n.length() > 1e-6 else Vector3.UP
	x = (x - n * x.dot(n))
	x = x.normalized() if x.length() > 1e-6 else (Vector3.RIGHT if absf(n.x) < 0.9 else Vector3.BACK)
	return {"o": o, "x": x, "y": n.cross(x), "n": n}

static func _v(a: Variant) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))

static func frame_transform(fr: Dictionary) -> Transform3D:
	return Transform3D(Basis(fr.x, fr.y, fr.n), fr.o)

# ---- solving ----------------------------------------------------------------------------------
## Solves the sketch in place. Returns {ok, dof, free: [bool per point], conflicts, redundant, error, residual}.
static func solve(sk: Dictionary, vars := {}, drags := [], max_ms := 100) -> Dictionary:
	var np: int = sk.pts.size()
	var rslot := {}   # entity index -> radius slot
	var n := np * 2
	for i in sk.ents.size():
		var e: Dictionary = sk.ents[i]
		if e.t == "circle" or e.t == "arc": rslot[i] = n; n += 1
	var u := PackedFloat64Array(); u.resize(n)
	for i in np: u[i * 2] = sk.pts[i][0]; u[i * 2 + 1] = sk.pts[i][1]
	for i: int in rslot: u[rslot[i]] = float(sk.ents[i].r)
	var cons := []
	var map_idx := []     # solver constraint index -> sketch constraint index (-1 implicit)
	for i in sk.ents.size():
		if sk.ents[i].t == "arc":
			var e: Dictionary = sk.ents[i]
			for end in [e.a, e.b]:
				cons.append([ForgeSolver.POINT_ON_CIRCLE, PackedInt32Array([end * 2, end * 2 + 1, e.m * 2, e.m * 2 + 1, rslot[i]]), 0.0]); map_idx.append(-1)
	for ci in sk.cons.size():
		var c: Dictionary = sk.cons[ci]
		var sc := _map(c, sk, rslot, vars, u)
		if sc.is_empty(): return {"ok": false, "error": "bad constraint %d (%s)" % [ci, c.t], "conflicts": [ci], "redundant": [], "dof": -1, "free": []}
		for s in sc: cons.append(s); map_idx.append(ci)
	var dr := []
	for d in drags: dr.append([int(d[0]) * 2, float(d[1])]); dr.append([int(d[0]) * 2 + 1, float(d[2])])
	var res: Dictionary = ForgeSolver.new().solve(u, cons, dr, max_ms)
	if res.has("error"): return {"ok": false, "error": res.error, "conflicts": [], "redundant": [], "dof": -1, "free": []}
	var out: PackedFloat64Array = res.u
	var finite := true
	for v in out: if not is_finite(v): finite = false
	if finite and (res.ok or drags.size() > 0):
		for i in np: sk.pts[i] = [out[i * 2], out[i * 2 + 1]]
		for i: int in rslot: sk.ents[i].r = absf(out[rslot[i]])
	var free := []
	var fb: PackedByteArray = res.free
	for i in np: free.append(fb[i * 2] == 1 or fb[i * 2 + 1] == 1)
	var conf := []; var red := []
	for ci in res.conflicts: var m: int = map_idx[ci]; if m >= 0 and not conf.has(m): conf.append(m)
	for ci in res.redundant: var m2: int = map_idx[ci]; if m2 >= 0 and not red.has(m2): red.append(m2)
	return {"ok": res.ok, "dof": res.dof, "free": free, "conflicts": conf, "redundant": red, "residual": res.residual, "error": "" if res.ok else "constraints conflict"}

static func _line_slots(sk: Dictionary, e: int) -> Array:
	var l: Dictionary = sk.ents[e]
	if l.t != "line": return []
	return [l.a * 2, l.a * 2 + 1, l.b * 2, l.b * 2 + 1]

static func _p(i: int) -> Array: return [i * 2, i * 2 + 1]

static func _val(c: Dictionary, vars: Dictionary) -> float:
	var v := ForgeExpr.eval(c.get("v", 0.0), vars)
	return v

static func _map(c: Dictionary, sk: Dictionary, rslot: Dictionary, vars: Dictionary, u: PackedFloat64Array) -> Array:
	var P: Array = c.p; var E: Array = c.e
	var S := ForgeSolver
	match c.t:
		"coincident": return [[S.COINCIDENT, PackedInt32Array(_p(P[0]) + _p(P[1])), 0.0]]
		"horizontal":
			var s := _line_slots(sk, E[0]); if s.is_empty(): return []
			return [[S.HORIZONTAL, PackedInt32Array(s), 0.0]]
		"vertical":
			var s2 := _line_slots(sk, E[0]); if s2.is_empty(): return []
			return [[S.VERTICAL, PackedInt32Array(s2), 0.0]]
		"horizontal2": return [[S.HORIZONTAL, PackedInt32Array(_p(P[0]) + _p(P[1])), 0.0]]
		"vertical2": return [[S.VERTICAL, PackedInt32Array(_p(P[0]) + _p(P[1])), 0.0]]
		"parallel", "perpendicular", "equal", "angle":
			var a := _line_slots(sk, E[0]); var b := _line_slots(sk, E[1])
			if c.t == "equal" and a.is_empty() and rslot.has(E[0]) and rslot.has(E[1]):
				return [[S.EQUAL_SLOTS, PackedInt32Array([rslot[E[0]], rslot[E[1]]]), 0.0]]
			if a.is_empty() or b.is_empty(): return []
			var t: int = {"parallel": S.PARALLEL, "perpendicular": S.PERPENDICULAR, "equal": S.EQUAL_LENGTH, "angle": S.ANGLE}[c.t]
			var v := _val(c, vars) if c.t == "angle" else 0.0
			if is_nan(v): return []
			return [[t, PackedInt32Array(a + b), v]]
		"tangent":
			var l0 := _line_slots(sk, E[0]); var l1 := _line_slots(sk, E[1])
			if not l0.is_empty() and rslot.has(E[1]): return [_tan_lc(sk, l0, E[1], rslot)]
			if not l1.is_empty() and rslot.has(E[0]): return [_tan_lc(sk, l1, E[0], rslot)]
			if rslot.has(E[0]) and rslot.has(E[1]):
				var m0: int = sk.ents[E[0]].m; var m1: int = sk.ents[E[1]].m
				var d := Vector2(u[m0 * 2] - u[m1 * 2], u[m0 * 2 + 1] - u[m1 * 2 + 1]).length()
				var internal := 1.0 if absf(d - absf(u[rslot[E[0]]] - u[rslot[E[1]]])) < absf(d - (u[rslot[E[0]]] + u[rslot[E[1]]])) else 0.0
				return [[S.TANGENT_CIRCLES, PackedInt32Array([m0 * 2, m0 * 2 + 1, rslot[E[0]], m1 * 2, m1 * 2 + 1, rslot[E[1]]]), internal]]
			return []
		"pt_on":
			var ls := _line_slots(sk, E[0])
			if not ls.is_empty(): return [[S.POINT_ON_LINE, PackedInt32Array(_p(P[0]) + [ls[0], ls[1], ls[2], ls[3]]), 0.0]]
			if rslot.has(E[0]):
				var m: int = sk.ents[E[0]].m
				return [[S.POINT_ON_CIRCLE, PackedInt32Array(_p(P[0]) + _p(m) + [rslot[E[0]]]), 0.0]]
			return []
		"midpoint":
			var ls2 := _line_slots(sk, E[0]); if ls2.is_empty(): return []
			return [[S.MIDPOINT, PackedInt32Array(_p(P[0]) + [ls2[0], ls2[1], ls2[2], ls2[3]]), 0.0]]
		"symmetric":
			var ls3 := _line_slots(sk, E[0]); if ls3.is_empty(): return []
			return [[S.SYMMETRIC, PackedInt32Array(_p(P[0]) + _p(P[1]) + ls3), 0.0]]
		"fixed":
			var q: int = P[0]
			return [[S.VALUE, PackedInt32Array([q * 2]), u[q * 2]], [S.VALUE, PackedInt32Array([q * 2 + 1]), u[q * 2 + 1]]]
		"distance", "hdist", "vdist":
			var v2 := _val(c, vars); if is_nan(v2): return []
			var t2: int = {"distance": S.DISTANCE, "hdist": S.HDIST, "vdist": S.VDIST}[c.t]
			return [[t2, PackedInt32Array(_p(P[0]) + _p(P[1])), v2]]
		"distance_e":
			var ls4 := _line_slots(sk, E[0]); var v3 := _val(c, vars)
			if ls4.is_empty() or is_nan(v3): return []
			return [[S.DISTANCE, PackedInt32Array(ls4), v3]]
		"radius", "diameter":
			if not rslot.has(E[0]): return []
			var v4 := _val(c, vars); if is_nan(v4): return []
			return [[S.VALUE, PackedInt32Array([rslot[E[0]]]), v4 * (0.5 if c.t == "diameter" else 1.0)]]
		"angle_x":
			var ls5 := _line_slots(sk, E[0]); var v5 := _val(c, vars)
			if ls5.is_empty() or is_nan(v5): return []
			return [[S.ANGLE_X, PackedInt32Array(ls5), v5]]
		"pt_line_dist":
			var ls6 := _line_slots(sk, E[0]); var v6 := _val(c, vars)
			if ls6.is_empty() or is_nan(v6): return []
			return [[S.POINT_LINE_DIST, PackedInt32Array(_p(P[0]) + [ls6[0], ls6[1], ls6[2], ls6[3]]), v6]]
	return []

static func _tan_lc(sk: Dictionary, l: Array, circ: int, rslot: Dictionary) -> Array:
	var m: int = sk.ents[circ].m
	return [ForgeSolver.TANGENT_LINE_CIRCLE, PackedInt32Array(l + _p(m) + [rslot[circ]]), 0.0]

# ---- profiles ---------------------------------------------------------------------------------
static func _arc_points(c: Vector2, a: Vector2, b: Vector2) -> PackedVector2Array:
	var r := a.distance_to(c)
	var a0 := (a - c).angle(); var a1 := (b - c).angle()
	while a1 <= a0: a1 += TAU
	var span := a1 - a0
	var n := clampi(ceili(rad_to_deg(span) / ARC_STEP), 2, 48)
	var out := PackedVector2Array()
	for i in n + 1:
		var t := a0 + span * float(i) / n
		out.append(c + Vector2(cos(t), sin(t)) * r)
	out[0] = a; out[n] = b
	return out

static func _spline_points(pts: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := pts.size()
	for i in n - 1:
		var p0: Vector2 = pts[maxi(i - 1, 0)]; var p1: Vector2 = pts[i]; var p2: Vector2 = pts[i + 1]; var p3: Vector2 = pts[mini(i + 2, n - 1)]
		for s in SPLINE_SAMPLES:
			var t := float(s) / SPLINE_SAMPLES
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t * t * t))
	out.append(pts[n - 1])
	return out

static func entity_polyline(sk: Dictionary, i: int) -> PackedVector2Array:
	var e: Dictionary = sk.ents[i]
	var pt := func(k: int) -> Vector2: return Vector2(sk.pts[k][0], sk.pts[k][1])
	match e.t:
		"line": return PackedVector2Array([pt.call(e.a), pt.call(e.b)])
		"arc": return _arc_points(pt.call(e.m), pt.call(e.a), pt.call(e.b))
		"circle":
			var out := PackedVector2Array(); var c: Vector2 = pt.call(e.m)
			for k in CIRCLE_SEGS: var t := TAU * k / CIRCLE_SEGS; out.append(c + Vector2(cos(t), sin(t)) * float(e.r))
			return out
		"spline": return _spline_points((e.pts as Array).map(func(k): return pt.call(k)))
	return PackedVector2Array()

static func _area(p: PackedVector2Array) -> float:
	var s := 0.0
	for i in p.size(): var a := p[i]; var b := p[(i + 1) % p.size()]; s += a.x * b.y - b.x * a.y
	return s * 0.5

## Returns {regions: [{outer, holes}], open: int (non-closing entities), error}.
static func profiles(sk: Dictionary) -> Dictionary:
	var loops: Array[PackedVector2Array] = []
	var edges := []     # {pts, ka, kb}
	var key := func(p: Vector2) -> String: return "%d,%d" % [roundi(p.x * 10000.0), roundi(p.y * 10000.0)]
	for i in sk.ents.size():
		var e: Dictionary = sk.ents[i]
		if e.get("c", 0) == 1: continue
		var pl := entity_polyline(sk, i)
		if pl.size() < 2: continue
		if e.t == "circle": loops.append(pl); continue
		edges.append({"pts": pl, "ka": key.call(pl[0]), "kb": key.call(pl[pl.size() - 1]), "used": false})
	var at := {}
	for ei in edges.size():
		for k in [edges[ei].ka, edges[ei].kb]:
			if not at.has(k): at[k] = []
			at[k].append(ei)
	var open := 0
	var branched := false
	for s in edges.size():
		if edges[s].used: continue
		var chain := PackedVector2Array()
		var cur: int = s
		var start_key: String = edges[s].ka
		var head: String = start_key
		var closed := false
		while true:
			var ed: Dictionary = edges[cur]; ed.used = true
			var pts: PackedVector2Array = ed.pts
			if ed.ka != head: pts = pts.duplicate(); pts.reverse()
			var next_key: String = ed.kb if ed.ka == head else ed.ka
			for k in pts.size() - 1: chain.append(pts[k])
			head = next_key
			if head == start_key: closed = true; break
			var nbrs: Array = at[head]
			if nbrs.size() > 2: branched = true
			var nxt := -1
			for cand: int in nbrs: if not edges[cand].used: nxt = cand; break
			if nxt < 0: break
			cur = nxt
		if closed and chain.size() >= 3: loops.append(chain)
		else: open += 1
	if branched: return {"regions": [], "open": open, "error": "profile branches (a point joins three or more edges)"}
	var regions := regions_from_loops(loops)
	return {"regions": regions, "open": open, "error": "" if (not regions.is_empty() or open == 0) else "no closed profile"}

## Outer contours (counter-clockwise) with their holes (clockwise), by containment depth.
static func regions_from_loops(loops: Array) -> Array:
	var n := loops.size()
	var areas: Array[float] = []
	for l in loops: areas.append(absf(_area(l)))
	var depth: Array[int] = []; var parent: Array[int] = []
	for i in n:
		var d := 0; var par := -1
		for j in n:
			if i != j and areas[j] > areas[i] and Geometry2D.is_point_in_polygon(loops[i][0], loops[j]):
				d += 1
				if par < 0 or areas[j] < areas[par]: par = j
		depth.append(d); parent.append(par)
	var regions := []
	var index := {}
	for i in n:
		if depth[i] % 2 == 0:
			var o: PackedVector2Array = loops[i]
			if _area(o) < 0: o = o.duplicate(); o.reverse()
			index[i] = regions.size(); regions.append({"outer": o, "holes": []})
	for i in n:
		if depth[i] % 2 == 1 and index.has(parent[i]):
			var h: PackedVector2Array = loops[i]
			if _area(h) > 0: h = h.duplicate(); h.reverse()
			regions[index[parent[i]]].holes.append(h)
	return regions

## The first open chain of non-construction entities as one polyline (for sweep paths); empty when there is none.
static func open_path(sk: Dictionary) -> PackedVector2Array:
	var edges := []
	var key := func(p: Vector2) -> String: return "%d,%d" % [roundi(p.x * 10000.0), roundi(p.y * 10000.0)]
	for i in sk.ents.size():
		if sk.ents[i].get("c", 0) == 1 or sk.ents[i].t == "circle": continue
		var pl := entity_polyline(sk, i)
		if pl.size() >= 2: edges.append({"pts": pl, "ka": key.call(pl[0]), "kb": key.call(pl[pl.size() - 1]), "used": false})
	var deg := {}
	for e in edges: deg[e.ka] = deg.get(e.ka, 0) + 1; deg[e.kb] = deg.get(e.kb, 0) + 1
	var start := ""
	for k: String in deg: if deg[k] == 1: start = k; break
	if start == "": return PackedVector2Array()
	var out := PackedVector2Array()
	var head := start
	var end_pt := Vector2.ZERO
	while true:
		var nxt := -1
		for i in edges.size(): if not edges[i].used and (edges[i].ka == head or edges[i].kb == head): nxt = i; break
		if nxt < 0: break
		var e: Dictionary = edges[nxt]; e.used = true
		var pts: PackedVector2Array = e.pts
		if e.ka != head: pts = pts.duplicate(); pts.reverse()
		for q in pts.size() - 1: out.append(pts[q])
		end_pt = pts[pts.size() - 1]
		head = e.kb if e.ka == head else e.ka
	if not out.is_empty(): out.append(end_pt)
	return out

## Contours of all regions for ForgeSolid.extrude: outer counter-clockwise, holes clockwise.
static func contours(regions: Array) -> Array:
	var out := []
	for r in regions:
		out.append(r.outer)
		for h in r.holes: out.append(h)
	return out

class_name RaceRibbon
extends RefCounted
## Team P2. A race track as a ribbon: control points [x, y, z, width, bank degrees, flags] are smoothed into samples every ~2 m
## (Catmull-Rom), and every sample pair becomes a convex slab with collision (smooth slopes, banking and jumps: blocks cannot do
## that) plus a mesh with vertex colours: asphalt, dashes, kerbs and barrier walls. Flags: "open" (no barriers), "gap" (the
## stretch from this point to the next is not built: a jump). The same data digs the road bed into the voxel terrain (carve).
## Server and clients build the same collision from the same data; meshes only where there is a screen.
const STEP := 2.0
const THICK := 1.2
const WALL_H := 1.1
const WALL_T := 0.5
const LIFT := 0.07               ## the road lies this far above the control points, so it never fights the terrain's top faces

class Sample:
	var pos := Vector3.ZERO
	var tan := Vector3.FORWARD
	var right := Vector3.RIGHT      ## banked: its y is negative on the lowered edge
	var width := 10.0
	var open := false
	var gap := false
	var s := 0.0                    ## metres from the start
	var seg := 0                    ## index of the control point the sample follows

static func _cr(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var t2 := t * t; var t3 := t2 * t
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)

## Smoothed samples of the control points. A closed loop wraps around; an open track extends its ends straight.
static func samples(ctrl: Array, closed: bool) -> Array[Sample]:
	var n := ctrl.size()
	var out: Array[Sample] = []
	var pt := func(i: int) -> Vector3:
		if closed: i = posmod(i, n)
		elif i < 0: return _v(ctrl[0]) + (_v(ctrl[0]) - _v(ctrl[1]))
		elif i >= n: return _v(ctrl[n - 1]) + (_v(ctrl[n - 1]) - _v(ctrl[n - 2]))
		return _v(ctrl[i])
	var last := n if closed else n - 1
	var dist := 0.0
	for i in last:
		var a: Vector3 = pt.call(i); var b: Vector3 = pt.call(i + 1)
		var steps := maxi(2, ceili(a.distance_to(b) / STEP))
		var ca: Array = ctrl[i]; var cb: Array = ctrl[posmod(i + 1, n)]
		for k in steps:
			var t := float(k) / float(steps)
			var sm := Sample.new()
			sm.pos = _cr(pt.call(i - 1), a, b, pt.call(i + 2), t) + Vector3.UP * LIFT
			sm.width = lerpf(float(ca[3]), float(cb[3]), t)
			var bank := deg_to_rad(lerpf(float(ca[4]), float(cb[4]), t))
			var fl: String = str(ca[5]) if ca.size() > 5 else ""
			sm.open = fl.contains("open"); sm.gap = fl.contains("gap")
			sm.seg = i
			sm.right = Vector3(bank, 0, 0)   # carries the bank until the tangent is known
			out.append(sm)
	if not closed:
		var e := Sample.new(); e.pos = _v(ctrl[n - 1]) + Vector3.UP * LIFT; e.width = float(ctrl[n - 1][3]); e.seg = n - 1; e.right = Vector3(deg_to_rad(float(ctrl[n - 1][4])), 0, 0)
		out.append(e)
	for i in out.size():
		var nx := out[(i + 1) % out.size()] if (closed or i + 1 < out.size()) else out[i]
		var pv := out[(i - 1 + out.size()) % out.size()] if (closed or i > 0) else out[i]
		var tn := (nx.pos - pv.pos)
		out[i].tan = tn.normalized() if tn.length() > 0.001 else Vector3.FORWARD
		if i > 0: dist += out[i].pos.distance_to(out[i - 1].pos)
		out[i].s = dist
		var flat := Vector3(-out[i].tan.z, 0, out[i].tan.x).normalized()
		var b: float = out[i].right.x
		out[i].right = (flat * cos(b) - Vector3.UP * sin(b)).normalized()
	return out

static func _v(c: Array) -> Vector3: return Vector3(float(c[0]), float(c[1]), float(c[2]))

static func edge(s: Sample, side: float, extra := 0.0) -> Vector3: return s.pos + s.right * side * (s.width * 0.5 + extra)

## True when the slab between sample i and i + 1 exists (not a gap, not the wrap of an open track).
static func built(sm: Array[Sample], i: int, closed: bool) -> bool:
	return (closed or i + 1 < sm.size()) and not sm[i].gap

## Builds collision (always) and meshes (when `visuals`) as children of `parent`. Returns the body.
static func build(parent: Node3D, sm: Array[Sample], closed: bool, visuals: bool, palette: Dictionary) -> StaticBody3D:
	var body := StaticBody3D.new(); body.name = "TrackBody"
	body.collision_layer = Layers.WORLD; body.collision_mask = 0
	body.set_meta("kind", "decor")
	parent.add_child(body)
	var st := SurfaceTool.new()
	if visuals: st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := sm.size()
	var segs := 0
	for i in n:
		if not built(sm, i, closed): continue
		var a := sm[i]; var b := sm[(i + 1) % n]
		var la := edge(a, -1.0); var ra := edge(a, 1.0); var lb := edge(b, -1.0); var rb := edge(b, 1.0)
		_slab(body, [la, ra, lb, rb], THICK)
		if visuals:
			var tone := 0.0 if (segs / 3) % 2 == 0 else 1.0
			var road: Color = (palette.road as Color).lerp(palette.road2, tone * 0.35)
			_quad(st, la, ra, rb, lb, road)
			var dash: bool = (segs % 6) < 3
			if dash and a.width > 7.0: _quad(st, a.pos - a.right * 0.18 + Vector3.UP * 0.02, a.pos + a.right * 0.18 + Vector3.UP * 0.02, b.pos + b.right * 0.18 + Vector3.UP * 0.02, b.pos - b.right * 0.18 + Vector3.UP * 0.02, palette.line)
			var kerb: Color = palette.kerb_a if (segs / 2) % 2 == 0 else palette.kerb_b
			for side: float in [-1.0, 1.0]:
				_quad(st, edge(a, side, -0.7 if side < 0 else 0.0) + Vector3.UP * 0.03, edge(a, side, 0.0 if side < 0 else -0.7) + Vector3.UP * 0.03, edge(b, side, 0.0 if side < 0 else -0.7) + Vector3.UP * 0.03, edge(b, side, -0.7 if side < 0 else 0.0) + Vector3.UP * 0.03, kerb)
			var sk: Color = palette.skirt
			_quad(st, la, lb, lb + Vector3.DOWN * 1.6, la + Vector3.DOWN * 1.6, sk)
			_quad(st, rb, ra, ra + Vector3.DOWN * 1.6, rb + Vector3.DOWN * 1.6, sk)
		if not (a.open or b.open):
			for side: float in [-1.0, 1.0]:
				var ina := edge(a, side, 0.15); var inb := edge(b, side, 0.15)
				var oa := edge(a, side, WALL_T + 0.15); var ob := edge(b, side, WALL_T + 0.15)
				var h := Vector3.UP * WALL_H
				_slab_pts(body, [ina, inb, oa, ob], WALL_H, 0.0)
				if visuals:
					var wc: Color = palette.wall_a if (segs / 2) % 2 == 0 else palette.wall_b
					_quad(st, ina, inb, inb + h, ina + h, wc); _quad(st, ob, oa, oa + h, ob + h, wc)
					_quad(st, ina + h, inb + h, ob + h, oa + h, wc.lightened(0.15))
		segs += 1
	if visuals:
		st.generate_normals()
		var mi := MeshInstance3D.new(); mi.mesh = st.commit(); mi.name = "TrackMesh"
		var mat := StandardMaterial3D.new(); mat.vertex_color_use_as_albedo = true; mat.roughness = 0.92; mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mi.material_override = mat
		parent.add_child(mi)
	return body

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	st.set_color(col)
	for v: Vector3 in [a, b, c, a, c, d]: st.add_vertex(v)

## A convex slab: the four top points of a quad and the same points `depth` lower.
static func _slab(body: StaticBody3D, p: Array, depth: float) -> void:
	_slab_pts(body, [p[0], p[1], p[2], p[3]], 0.0, depth)

static func _slab_pts(body: StaticBody3D, p: Array, up: float, depth: float) -> void:
	var pts := PackedVector3Array()
	for v: Vector3 in p:
		pts.append(v + Vector3.UP * up); pts.append(v - Vector3.UP * depth)
	var sh := ConvexPolygonShape3D.new(); sh.points = pts
	var cs := CollisionShape3D.new(); cs.shape = sh
	body.add_child(cs)

## Per column (x, z) of the voxel terrain: the highest solid cell the road bed needs there (just under the road surface at that
## distance from the centre, banking included). Cells within the width plus `shoulder` of the ribbon. Returns {Vector2i: int}.
static func bed(sm: Array[Sample], closed: bool, shoulder := 2.0) -> Dictionary:
	var out := {}
	var best := {}
	var n := sm.size()
	for i in n:
		if not built(sm, i, closed) and not (i > 0 and built(sm, i - 1, closed)): continue
		var a := sm[i]
		var b := sm[(i + 1) % n] if (closed or i + 1 < n) else a
		for sub in 3:   # three look-ups per slab: columns are 1 m wide, samples 2 m apart
			var f := float(sub) / 3.0
			var pos := a.pos.lerp(b.pos, f)
			var rt := a.right.lerp(b.right, f)
			var width := lerpf(a.width, b.width, f)
			var flat := Vector3(rt.x, 0, rt.z)
			var hl := maxf(0.1, flat.length()); flat = flat.normalized()
			var slope := rt.y / hl
			var reach := width * 0.5 + shoulder
			for k in range(-ceili(reach), ceili(reach) + 1):
				var lat := absf(float(k))
				if lat > reach: continue
				var p := pos + flat * float(k)
				var key := Vector2i(floori(p.x), floori(p.z))
				if not best.has(key) or lat < float(best[key]):
					best[key] = lat
					out[key] = floori(pos.y + slope * clampf(float(k), -width * 0.5, width * 0.5)) - 1
	return out

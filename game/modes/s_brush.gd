class_name SBrush
extends RefCounted
## OWNER S. One convex solid for the surf mover: a list of outward planes. The mover traces the centre of its
## upright hull (0.7 x 1.8 x 0.7 m) against the planes pushed out by the hull's reach (Quake style), so contacts use the
## stored plane normals and never the physics engine's. Ramps that share a plane are one surface to the mover.
const HX := 0.35
const HY := 0.9
const HZ := 0.35
const EPS := 0.015625     ## 1/64 m: the hull is kept this far from a surface
const KEEP := 0.002       ## a hull this close to (or inside) a surface is lifted back to EPS

var nx := PackedFloat64Array()
var ny := PackedFloat64Array()
var nz := PackedFloat64Array()
var dd := PackedFloat64Array()      ## plane distances for the hull's feet position (already pushed out)
var lo := Vector3.ZERO              ## bounds of the pushed-out solid, in feet coordinates
var hi := Vector3.ZERO
var count := 0

## Oriented box: `basis` columns are the box axes, `centre` its middle, `half` the half sizes along those axes.
static func from_box(centre: Vector3, basis: Basis, half: Vector3) -> SBrush:
	var axes: Array[Vector3] = [basis.x.normalized(), basis.y.normalized(), basis.z.normalized()]
	var verts: Array[Vector3] = []
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				verts.append(centre + basis.x * half.x * sx + basis.y * half.y * sy + basis.z * half.z * sz)
	return from_points(verts, axes, axes)

## Prism under a flat convex polygon (3 or more coplanar points in order): the surface, extruded `thick` below it. The
## surface normal must face up-ish (it is flipped when it does not).
static func from_polygon(poly: PackedVector3Array, thick: float) -> SBrush:
	var n := Vector3.ZERO
	for i in poly.size():
		var u := poly[i]; var v := poly[(i + 1) % poly.size()]
		n += Vector3((u.y - v.y) * (u.z + v.z), (u.z - v.z) * (u.x + v.x), (u.x - v.x) * (u.y + v.y))
	n = n.normalized()
	if n.y < 0.0: n = -n
	var verts: Array[Vector3] = []
	for v in poly: verts.append(v)
	for v in poly: verts.append(v - n * thick)
	var faces: Array[Vector3] = [n]
	var edges: Array[Vector3] = [n]
	var mid := Vector3.ZERO
	for v in poly: mid += v
	mid /= poly.size()
	for i in poly.size():
		var u := poly[i]; var w := poly[(i + 1) % poly.size()]
		var dir := (w - u).normalized()
		edges.append(dir)
		var s := dir.cross(n)
		if s.dot(u - mid) < 0.0: s = -s
		faces.append(s.normalized())
	return from_points(verts, faces, edges)

## Convex solid from its corner points. `faces` are its face normals, `edges` its edge directions (any order). The planes are
## the exact outline of the solid swept by the hull: its own faces, the hull's faces (axis planes) and the edge crossings,
## so sliding past an oblique edge does not snag on phantom corners.
static func from_points(verts: Array[Vector3], faces: Array[Vector3], edges: Array[Vector3]) -> SBrush:
	var b := SBrush.new()
	var world: Array[Vector3] = [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
	var normals: Array[Vector3] = []
	for f in faces: normals.append(f); normals.append(-f)
	for w in world: normals.append(w); normals.append(-w)
	for e in edges:
		for w in world:
			var c := e.cross(w)
			if c.length() > 0.02: normals.append(c.normalized()); normals.append(-c.normalized())
	var used: Array[Vector3] = []
	for m in normals:
		var dup := false
		for u in used: if u.dot(m) > 0.99995: dup = true; break
		if dup: continue
		used.append(m)
		var support := -INF
		for v in verts: support = maxf(support, m.dot(v))
		b._add(m, support)
	var mn := Vector3(INF, INF, INF); var mx := -mn
	for v in verts: mn = mn.min(v); mx = mx.max(v)
	b.lo = mn - Vector3(HX + 0.1, HY * 2.0 + 0.1, HZ + 0.1)
	b.hi = mx + Vector3(HX + 0.1, 0.1, HZ + 0.1)
	return b

func _add(n: Vector3, d: float) -> void:
	# hull centre c = feet + (0, HY, 0) must satisfy n.c <= d + reach to touch the solid
	var reach := absf(n.x) * HX + absf(n.y) * HY + absf(n.z) * HZ
	nx.append(n.x); ny.append(n.y); nz.append(n.z)
	dd.append(d + reach - n.y * HY)
	count += 1

func overlaps(a: Vector3, b: Vector3) -> bool:
	return not (maxf(a.x, b.x) < lo.x or minf(a.x, b.x) > hi.x or maxf(a.y, b.y) < lo.y or minf(a.y, b.y) > hi.y
		or maxf(a.z, b.z) < lo.z or minf(a.z, b.z) > hi.z)

## Sweeps the feet point from a to b. Returns [fraction, normal, allsolid]; fraction 1 = no hit. A face counts only when the
## sweep really crosses it; the stop point is then EPS in front of it. So sliding along one surface never snags on the skin
## of a neighbouring face (the mover keeps resting contact by clipping its velocity, see SurfMove).
func trace(a: Vector3, b: Vector3, best: float) -> Array:
	var enter := -1.0; var leave := 1.0
	var hit := Vector3.UP
	var report := 0.0
	var start_out := false; var get_out := false
	for i in count:
		var d1 := nx[i] * a.x + ny[i] * a.y + nz[i] * a.z - dd[i]
		var d2 := nx[i] * b.x + ny[i] * b.y + nz[i] * b.z - dd[i]
		if d1 > 0.0:
			start_out = true
			if d2 > 0.0: return [best, hit, false]
			var f0 := d1 / (d1 - d2)
			if f0 > enter: enter = f0; hit = Vector3(nx[i], ny[i], nz[i]); report = maxf((d1 - EPS) / (d1 - d2), 0.0)
		elif d2 > 0.0:
			get_out = true
			var f1 := d1 / (d1 - d2)
			if f1 < leave: leave = f1
	if not start_out: return [best, hit, not get_out]
	if enter > -1.0 and enter < leave and report < best: return [report, hit, false]
	return [best, hit, false]

## True when the feet point is inside the pushed-out solid.
func contains(p: Vector3) -> bool:
	for i in count:
		if nx[i] * p.x + ny[i] * p.y + nz[i] * p.z - dd[i] > 0.0: return false
	return true

## When the feet point is closer than KEEP to the solid (or inside it), the offset that lifts it to EPS in front of the nearest
## face; else zero.
func push_out(p: Vector3) -> Vector3:
	var best := -INF
	var bi := -1
	for i in count:
		var d := nx[i] * p.x + ny[i] * p.y + nz[i] * p.z - dd[i]
		if d >= KEEP: return Vector3.ZERO
		if d > best: best = d; bi = i
	return Vector3(nx[bi], ny[bi], nz[bi]) * (EPS - best)

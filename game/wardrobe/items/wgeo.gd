class_name WGeo
extends RefCounted
## Plain-data mesh accumulator for characters and wearables (no Mesh objects, so dedicated servers can count triangles
## and measure boxes). Every vertex carries a colour region (see REG_*), a shade, a pattern coordinate and up to four
## bone weights. Primitives are built here from a JSON-friendly recipe dictionary.

const REG_SKIN := 10
const REG_HAIR := 11
const REG_TEAM := 12
const REG_FIXED := 100   ## 100 + palette index: a colour the player cannot recolour

var v := PackedVector3Array()
var n := PackedVector3Array()
var reg := PackedInt32Array()
var shade := PackedFloat32Array()
var pat := PackedVector2Array()
var bones := PackedInt32Array()      ## 4 per vertex
var weights := PackedFloat32Array()  ## 4 per vertex
var idx := PackedInt32Array()
var col := PackedColorArray()        ## filled by paint()
var pinfo := PackedVector2Array()    ## per vertex (pattern id, second palette colour) from paint()

func tris() -> int:
	return idx.size() / 3

func vertex_count() -> int:
	return v.size()

## Adds one vertex bound to up to two bones.
func add(p: Vector3, nrm: Vector3, region: int, sh: float = 1.0, b0: int = 0, w0: float = 1.0, b1: int = 0, w1: float = 0.0, uv: Vector2 = Vector2.ZERO) -> int:
	v.append(p); n.append(nrm); reg.append(region); shade.append(sh); pat.append(uv)
	bones.append(b0); bones.append(b1); bones.append(0); bones.append(0)
	weights.append(w0); weights.append(w1); weights.append(0.0); weights.append(0.0)
	return v.size() - 1

## Adds a triangle whose front side faces `want` (Godot front faces are clockwise).
func tri(a: int, b: int, c: int, want: Vector3) -> void:
	var cr := (v[b] - v[a]).cross(v[c] - v[a])
	if cr.length_squared() < 1e-14: return
	if cr.dot(want) > 0.0:
		idx.append(a); idx.append(c); idx.append(b)
	else:
		idx.append(a); idx.append(b); idx.append(c)

## Quad a-b-c-d (in order around the outline) facing `want`.
func quad(a: int, b: int, c: int, d: int, want: Vector3) -> void:
	tri(a, b, c, want); tri(a, c, d, want)

## Copies `o` into this mesh, moved by `xf`. Bone indices are replaced when `bone >= 0` (rigid attach).
func append(o: WGeo, xf: Transform3D, bone: int = -1) -> void:
	var base := v.size()
	var bs := xf.basis
	for i in o.v.size():
		v.append(xf * o.v[i])
		n.append((bs * o.n[i]).normalized())
	reg.append_array(o.reg); shade.append_array(o.shade); pat.append_array(o.pat)
	if o.col.size() == o.v.size():
		col.append_array(o.col); pinfo.append_array(o.pinfo)
	else:
		for i in o.v.size(): col.append(Color.WHITE); pinfo.append(Vector2.ZERO)
	if bone >= 0:
		for i in o.v.size():
			bones.append(bone); bones.append(0); bones.append(0); bones.append(0)
			weights.append(1.0); weights.append(0.0); weights.append(0.0); weights.append(0.0)
	else:
		bones.append_array(o.bones); weights.append_array(o.weights)
	for i in o.idx: idx.append(i + base)

## Resolves regions to colours: `map` region -> Color. Region 0 (the pattern region) gets pattern `pattern` with the
## second colour `c2` (palette index).
func paint(map: Dictionary, pattern: int = 0, c2: int = 0) -> void:
	col.resize(v.size()); pinfo.resize(v.size())
	for i in v.size():
		var r := reg[i]
		var c: Color
		if r >= REG_FIXED: c = WardrobePalette.color(r - REG_FIXED)
		else: c = map.get(r, Color.MAGENTA)
		c = c.srgb_to_linear()
		var sh := shade[i]
		col[i] = Color(c.r * sh, c.g * sh, c.b * sh, sh)
		pinfo[i] = Vector2(float(pattern), float(c2)) if (r == 0 and pattern > 0) else Vector2.ZERO

func aabb() -> AABB:
	if v.is_empty(): return AABB()
	var lo := v[0]; var hi := v[0]
	for p in v:
		lo = lo.min(p); hi = hi.max(p)
	return AABB(lo, hi - lo)

## Content digest used by tests and by servers to compare what two machines built.
func digest() -> int:
	var h := 0
	for p in v: h = (h * 31 + int(p.x * 10000.0) * 7 + int(p.y * 10000.0) * 13 + int(p.z * 10000.0) * 17) & 0x7fffffff
	return (h * 31 + idx.size()) & 0x7fffffff

# ----------------------------------------------------------------------------------------------- primitives

## Builds one recipe primitive: {t, p, s, r, c, k, n, ...} and appends it. `lod` 0 full, 1 reduced (25% of the
## curved segments, `fine` details dropped).
func add_prim(d: Dictionary, lod: int = 0) -> void:
	if lod > 0 and d.get("fine", false): return
	var region: int = REG_FIXED + int(d["k"]) if d.has("k") else int(d.get("c", 0))
	var sh: float = float(d.get("sh", 1.0))
	var pos := _vec(d.get("p", [0, 0, 0]))
	var rot := _vec(d.get("r", [0, 0, 0]))
	var xf := Transform3D(Basis.from_euler(rot * (PI / 180.0), EULER_ORDER_YXZ), pos)
	var g := WGeo.new()
	var s := _vec(d.get("s", [0.1, 0.1, 0.1]))
	var seg: int = int(d.get("n", 8))
	if lod > 0: seg = maxi(3, int(round(seg * 0.5)))
	match String(d["t"]):
		"box": g._box(s, region, sh, float(d.get("tx", 1.0)), float(d.get("tz", 1.0)))
		"cyl": g._cyl(s, region, sh, seg, float(d.get("tp", 1.0)), int(d.get("cap", 1)))
		"sph": g._sph(s, region, sh, seg, float(d.get("a0", 0.0)), float(d.get("a1", 1.0)))
		"torus": g._torus(s.x, s.y, region, sh, seg, maxi(3, seg / 2), float(d.get("a0", 0.0)), float(d.get("a1", 1.0)))
		"wedge": g._wedge(s, region, sh)
		_: push_error("unknown primitive " + String(d["t"]))
	var bone: int = int(d.get("bone", -1))
	append(g, xf, bone)

static func _vec(a: Variant) -> Vector3:
	var arr: Array = a
	return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))

func _box(s: Vector3, region: int, sh: float, tx: float, tz: float) -> void:
	var h := s * 0.5
	# bottom ring then top ring (top scaled by tx, tz)
	var bot: Array[Vector3] = [Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, -h.y, h.z), Vector3(-h.x, -h.y, h.z)]
	var top: Array[Vector3] = []
	for p in bot: top.append(Vector3(p.x * tx, h.y, p.z * tz))
	for i in 4:
		var j := (i + 1) % 4
		var a := bot[i]; var b := bot[j]; var c := top[j]; var d := top[i]
		var nn := (b - a).cross(d - a).normalized()
		if nn.dot(Vector3((a.x + b.x), 0, (a.z + b.z))) < 0: nn = -nn
		var q := PackedInt32Array([add(a, nn, region, sh * 0.92), add(b, nn, region, sh * 0.92), add(c, nn, region, sh), add(d, nn, region, sh)])
		quad(q[0], q[1], q[2], q[3], nn)
	for k in 2:
		var ring: Array[Vector3] = top if k == 1 else bot
		var nn := Vector3.UP if k == 1 else Vector3.DOWN
		var f := 1.0 if k == 1 else 0.7
		var q := PackedInt32Array([add(ring[0], nn, region, sh * f), add(ring[1], nn, region, sh * f), add(ring[2], nn, region, sh * f), add(ring[3], nn, region, sh * f)])
		quad(q[0], q[1], q[2], q[3], nn)

## Frustum on the Y axis: s = (diameter x, height, diameter z); `tp` scales the top; `cap` 0 none, 1 both, 2 top only.
func _cyl(s: Vector3, region: int, sh: float, seg: int, tp: float, cap: int) -> void:
	var rx := s.x * 0.5; var rz := s.z * 0.5; var hy := s.y * 0.5
	var bot := PackedInt32Array(); var top := PackedInt32Array()
	var slope := (rx * (1.0 - tp)) / maxf(s.y, 0.001)
	for i in seg:
		var a := TAU * i / seg
		var c := cos(a); var sn := sin(a)
		var nn := Vector3(c, slope, sn).normalized()
		bot.append(add(Vector3(c * rx, -hy, sn * rz), nn, region, sh * 0.9))
		top.append(add(Vector3(c * rx * tp, hy, sn * rz * tp), nn, region, sh))
	for i in seg:
		var j := (i + 1) % seg
		var mid := (v[bot[i]] + v[bot[j]]); mid.y = 0
		quad(bot[i], bot[j], top[j], top[i], mid.normalized())
	if cap == 0: return
	for k in 2:
		if k == 0 and cap == 2: continue
		var nn := Vector3.UP if k == 1 else Vector3.DOWN
		var y := hy if k == 1 else -hy
		var f := (tp if k == 1 else 1.0)
		var ctr := add(Vector3(0, y, 0), nn, region, sh)
		var ring := PackedInt32Array()
		for i in seg:
			var a := TAU * i / seg
			ring.append(add(Vector3(cos(a) * rx * f, y, sin(a) * rz * f), nn, region, sh * (1.0 if k == 1 else 0.7)))
		for i in seg: tri(ctr, ring[i], ring[(i + 1) % seg], nn)

## Ellipsoid (diameters s). a0..a1 select the latitude band from the top (0) to the bottom (1); an open band is a dome.
func _sph(s: Vector3, region: int, sh: float, seg: int, a0: float, a1: float) -> void:
	var rows := maxi(2, int(ceil(seg * 0.5 * (a1 - a0))))
	var r := Vector3(s.x, s.y, s.z) * 0.5
	var grid: Array[PackedInt32Array] = []
	for j in rows + 1:
		var lat := lerpf(a0, a1, float(j) / rows) * PI   # 0 top .. PI bottom
		var ring := PackedInt32Array()
		var sl := sin(lat); var cl := cos(lat)
		for i in seg:
			var a := TAU * i / seg
			var dir := Vector3(cos(a) * sl, cl, sin(a) * sl)
			var nn := Vector3(dir.x / r.x, dir.y / r.y, dir.z / r.z).normalized()
			ring.append(add(dir * r, nn, region, sh * lerpf(1.0, 0.8, clampf(0.5 - cl * 0.5, 0.0, 1.0))))
		grid.append(ring)
	for j in rows:
		for i in seg:
			var k := (i + 1) % seg
			var q0 := grid[j][i]; var q1 := grid[j][k]; var q2 := grid[j + 1][k]; var q3 := grid[j + 1][i]
			quad(q0, q1, q2, q3, n[q0] + n[q2])

func _torus(big: float, small: float, region: int, sh: float, seg: int, sides: int, a0: float, a1: float) -> void:
	var grid: Array[PackedInt32Array] = []
	var closed := a1 - a0 >= 0.999
	var steps := seg if closed else maxi(2, int(ceil(seg * (a1 - a0))))
	for i in (steps if closed else steps + 1):
		var a := TAU * lerpf(a0, a1, float(i) / steps)
		var ring := PackedInt32Array()
		for j in sides:
			var b := TAU * j / sides
			var c := Vector3(cos(a), 0, sin(a))
			var nn := c * cos(b) + Vector3.UP * sin(b)
			ring.append(add(c * big + nn * small, nn, region, sh))
		grid.append(ring)
	for i in (steps if closed else steps):
		var k := (i + 1) % grid.size()
		for j in sides:
			var m := (j + 1) % sides
			var q0 := grid[i][j]; var q1 := grid[k][j]; var q2 := grid[k][m]; var q3 := grid[i][m]
			quad(q0, q1, q2, q3, n[q0] + n[q2])

## Triangular prism: full height at the back (-Z), sloping down to nothing at the front (+Z).
func _wedge(s: Vector3, region: int, sh: float) -> void:
	var h := s * 0.5
	var a := Vector3(-h.x, -h.y, -h.z); var b := Vector3(h.x, -h.y, -h.z)
	var c := Vector3(h.x, h.y, -h.z); var d := Vector3(-h.x, h.y, -h.z)
	var e := Vector3(-h.x, -h.y, h.z); var f := Vector3(h.x, -h.y, h.z)
	var slope := Vector3(0, h.z, h.y).normalized()
	var faces: Array = [[[a, b, c, d], Vector3(0, 0, -1)], [[a, e, f, b], Vector3.DOWN], [[d, c, f, e], slope]]
	for fc: Array in faces:
		var pts: Array = fc[0]; var nn: Vector3 = fc[1]
		var q := PackedInt32Array()
		for p: Vector3 in pts: q.append(add(p, nn, region, sh))
		quad(q[0], q[1], q[2], q[3], nn)
	for sd in 2:
		var x := h.x if sd == 1 else -h.x
		var nn := Vector3(1 if sd == 1 else -1, 0, 0)
		var p0 := add(Vector3(x, -h.y, -h.z), nn, region, sh * 0.9); var p1 := add(Vector3(x, h.y, -h.z), nn, region, sh * 0.9)
		var p2 := add(Vector3(x, -h.y, h.z), nn, region, sh * 0.9)
		tri(p0, p1, p2, nn)

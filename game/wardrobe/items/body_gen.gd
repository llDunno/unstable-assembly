class_name BodyGen
extends RefCounted
## Skinned geometry for the adult bodies: the base body (skin and a plain undersuit that cannot be removed) and the
## clothing shells of the slots top, bottom, shoes, gloves and outerwear. Shells are the same lofted tubes as the body,
## a little wider, so they bend with it. Everything is plain WGeo data weighted to the BodyRig skeleton.

const UNDER := WGeo.REG_FIXED + 25   ## palette colour of the undersuit
const SIDES := [[14, 10], [8, 6], [6, 5]]   ## [torso, limb] ring sides for detail levels 0, 1 and 2

## A lofted tube along a polyline with a table of cross-sections and a bone weight rule.
class Chain extends RefCounted:
	var pts := PackedVector3Array()
	var cum := PackedFloat32Array()
	var st: Array = []        ## [s, side radius, front radius, front offset]
	var bones := PackedInt32Array()
	var joints: Array = []    ## [s, half width] between bones[k] and bones[k + 1]
	var length := 0.0

	func setup(points: PackedVector3Array) -> void:
		pts = points
		cum.clear(); cum.append(0.0)
		for i in range(1, pts.size()): cum.append(cum[i - 1] + pts[i].distance_to(pts[i - 1]))
		length = cum[cum.size() - 1]

	func at(s: float) -> Array:
		s = clampf(s, 0.0, length)
		var i := 0
		while i < pts.size() - 2 and s > cum[i + 1]: i += 1
		var seg := maxf(cum[i + 1] - cum[i], 0.0001)
		var t := (s - cum[i]) / seg
		var dir := (pts[i + 1] - pts[i]) / seg
		return [pts[i].lerp(pts[i + 1], t), dir]

	func radii(s: float) -> Vector3:
		if s <= st[0][0]: return Vector3(st[0][1], st[0][2], st[0][3])
		for i in range(1, st.size()):
			if s <= st[i][0]:
				var a: Array = st[i - 1]; var b: Array = st[i]
				var span: float = maxf(b[0] - a[0], 0.00001)
				var t: float = (s - a[0]) / span
				return Vector3(lerpf(a[1], b[1], t), lerpf(a[2], b[2], t), lerpf(a[3], b[3], t))
		var l: Array = st[st.size() - 1]
		return Vector3(l[1], l[2], l[3])

	func weights(s: float) -> Array:
		for j in joints.size():
			var js: float = joints[j][0]; var hw: float = joints[j][1]
			if s < js - hw: return [bones[j], 1.0, bones[j], 0.0]
			if s <= js + hw:
				var t := smoothstep(js - hw, js + hw, s)
				return [bones[j], 1.0 - t, bones[j + 1], t]
		var last := bones[bones.size() - 1]
		return [last, 1.0, last, 0.0]

static func _b(sk: Skeleton3D, name: String) -> int:
	return sk.find_bone(name)

static func _w(sk: Skeleton3D, name: String) -> Vector3:
	return sk.get_bone_global_rest(sk.find_bone(name)).origin

## Torso, leg, arm and neck chains of the current skeleton.
static func chain(sk: Skeleton3D, build: int, kind: String, side: float = 1.0) -> Chain:
	var c := Chain.new()
	var bd: Dictionary = BodyRig.BUILDS[clampi(build, 0, 1)]
	var hy := _w(sk, "hips").y
	var sfx := ".l" if side > 0.0 else ".r"
	match kind:
		"torso":
			c.setup(PackedVector3Array([Vector3(0, hy - 0.06, 0), Vector3(0, hy + 0.60, 0)]))
			var hip: float = bd["hip"]; var wa: float = bd["waist"]; var ch: float = bd["chest"]
			c.st = [[0.0, 0.158 * hip, 0.104, 0.0], [0.08, 0.172 * hip, 0.112, 0.0], [0.18, 0.150 * wa, 0.098, 0.0],
				[0.30, 0.160 * wa, 0.103, 0.004], [0.42, 0.184 * ch, 0.112, 0.008], [0.52, 0.200 * ch, 0.108, 0.004],
				[0.585, 0.205 * ch, 0.096, -0.004], [0.625, 0.130, 0.080, 0.0], [0.665, 0.078, 0.070, 0.0]]
			c.bones = PackedInt32Array([_b(sk, "hips"), _b(sk, "spine"), _b(sk, "chest")])
			c.joints = [[0.18, 0.07], [0.40, 0.07]]
		"neck":
			c.setup(PackedVector3Array([_w(sk, "chest") + Vector3(0, 0.17, 0), _w(sk, "head") + Vector3(0, 0.07, 0.006)]))
			c.st = [[0.0, 0.06, 0.058, 0.0], [c.length, 0.056, 0.055, 0.003]]
			c.bones = PackedInt32Array([_b(sk, "chest"), _b(sk, "head")])
			c.joints = [[0.07, 0.06]]
		"arm":
			var tip := _w(sk, "handslot" + sfx) + (_w(sk, "handslot" + sfx) - _w(sk, "hand" + sfx)).normalized() * 0.065
			c.setup(PackedVector3Array([_w(sk, "upperarm" + sfx), _w(sk, "lowerarm" + sfx), _w(sk, "wrist" + sfx), _w(sk, "hand" + sfx), tip]))
			c.st = [[0.0, 0.070, 0.068, 0.0], [0.08, 0.064, 0.062, 0.0], [0.17, 0.057, 0.055, 0.0], [0.29, 0.048, 0.048, 0.0],
				[0.40, 0.047, 0.047, 0.0], [0.51, 0.037, 0.037, 0.0], [0.555, 0.033, 0.033, 0.0], [0.60, 0.027, 0.052, 0.0],
				[0.68, 0.023, 0.045, 0.0], [0.745, 0.015, 0.028, 0.0], [0.77, 0.006, 0.012, 0.0]]
			c.bones = PackedInt32Array([_b(sk, "upperarm" + sfx), _b(sk, "lowerarm" + sfx), _b(sk, "hand" + sfx)])
			c.joints = [[0.29, 0.07], [0.575, 0.04]]
		"leg":
			var hip := _w(sk, "upperleg" + sfx); var knee := _w(sk, "lowerleg" + sfx); var ank := _w(sk, "foot" + sfx)
			c.setup(PackedVector3Array([hip, knee, ank, ank + (ank - knee).normalized() * 0.03]))
			var k := hip.distance_to(knee)
			c.st = [[0.0, 0.098, 0.102, 0.0], [0.10, 0.093, 0.098, 0.0], [0.24, 0.080, 0.084, 0.0], [k - 0.04, 0.062, 0.064, 0.0],
				[k, 0.058, 0.062, 0.0], [k + 0.10, 0.056, 0.066, -0.004], [k + 0.26, 0.046, 0.054, 0.0], [c.length - 0.03, 0.039, 0.044, 0.0], [c.length, 0.038, 0.043, 0.0]]
			c.bones = PackedInt32Array([_b(sk, "upperleg" + sfx), _b(sk, "lowerleg" + sfx), _b(sk, "foot" + sfx)])
			c.joints = [[k, 0.08], [c.length - 0.03, 0.025]]
	return c

## Lofts rings along `c`. Each ring: {s, g (growth in metres), c (region)}; consecutive rings are joined, so two rings
## at the same s with different regions make a hard colour edge.
static func loft(g: WGeo, c: Chain, rings: Array, sides: int, cap0: bool = false, cap1: bool = false, pat_scale: float = 1.0) -> void:
	var grid: Array[PackedInt32Array] = []
	for r: Dictionary in rings:
		var s: float = r["s"]; var grow: float = r.get("g", 0.0)
		var pd := c.at(s)
		var pos: Vector3 = pd[0]; var dir: Vector3 = pd[1]
		var rad := c.radii(s)
		var front := (Vector3(0, 0, 1) - dir * dir.z).normalized()
		var side := dir.cross(front).normalized()
		pos += front * rad.z
		var rs := rad.x + grow; var rf := rad.y + grow
		var w := c.weights(s)
		var ring := PackedInt32Array()
		for i in sides:
			var a := TAU * i / sides
			var ca := cos(a); var sa := sin(a)
			var nn := (side * (ca / rs) + front * (sa / rf)).normalized()
			ring.append(g.add(pos + side * (ca * rs) + front * (sa * rf), nn, int(r["c"]), 1.0, w[0], w[1], w[2], w[3], Vector2(a * (rs + rf) * 0.5 * pat_scale, s * pat_scale)))
		grid.append(ring)
	for j in range(grid.size() - 1):
		for i in sides:
			var k := (i + 1) % sides
			var q0 := grid[j][i]; var q1 := grid[j][k]; var q2 := grid[j + 1][k]; var q3 := grid[j + 1][i]
			g.quad(q0, q1, q2, q3, g.n[q0] + g.n[q2])
	for e in 2:
		if (e == 0 and not cap0) or (e == 1 and not cap1): continue
		var ring: PackedInt32Array = grid[0] if e == 0 else grid[grid.size() - 1]
		var rd: Dictionary = rings[0] if e == 0 else rings[rings.size() - 1]
		var pd := c.at(float(rd["s"]))
		var dir: Vector3 = pd[1]
		var nn := -dir if e == 0 else dir
		var ctr := Vector3.ZERO
		for i in ring: ctr += g.v[i]
		ctr /= sides
		var w := c.weights(float(rd["s"]))
		var ci := g.add(ctr, nn, int(rd["c"]), 1.0, w[0], w[1], w[2], w[3])
		for i in sides: g.tri(ci, ring[i], ring[(i + 1) % sides], nn)

static func _rings_between(c: Chain, s0: float, s1: float, reg: int, grow: float, hem: bool) -> Array:
	var out: Array = []
	if hem: out.append({"s": s0, "g": 0.0, "c": reg})
	out.append({"s": s0, "g": grow, "c": reg})
	for e: Array in c.st:
		if e[0] > s0 + 0.012 and e[0] < s1 - 0.012: out.append({"s": e[0], "g": grow, "c": reg})
	out.append({"s": s1, "g": grow, "c": reg})
	if hem: out.append({"s": s1, "g": 0.0, "c": reg})
	return out

# ----------------------------------------------------------------------------------------------------- base body

static func base(sk: Skeleton3D, build: int, lod: int) -> WGeo:
	var g := WGeo.new()
	var ts: int = SIDES[lod][0]; var ls: int = SIDES[lod][1]
	var hy := _w(sk, "hips").y
	for sd in [1.0, -1.0]:   # shoulder balls hide the gap between torso and arm
		var ball := WGeo.new()
		ball._sph(Vector3(0.144, 0.138, 0.138), WGeo.REG_SKIN, 1.0, ls, 0.0, 1.0)
		g.append(ball, Transform3D(Basis.IDENTITY, _w(sk, "upperarm" + (".l" if sd > 0.0 else ".r")) + Vector3(-0.012 * sd, 0, 0)), _b(sk, "upperarm" + (".l" if sd > 0.0 else ".r")))
	# torso: undersuit up to the collar, skin above
	var torso := chain(sk, build, "torso")
	loft(g, torso, [{"s": 0.0, "c": UNDER}, {"s": 0.08, "c": UNDER}, {"s": 0.18, "c": UNDER}, {"s": 0.30, "c": UNDER}, {"s": 0.42, "c": UNDER},
		{"s": 0.52, "c": UNDER}, {"s": 0.56, "c": UNDER}, {"s": 0.56, "c": WGeo.REG_SKIN}, {"s": 0.585, "c": WGeo.REG_SKIN},
		{"s": 0.62, "c": WGeo.REG_SKIN}, {"s": 0.66, "c": WGeo.REG_SKIN}], ts, true, true)
	var neck := chain(sk, build, "neck")
	loft(g, neck, [{"s": 0.0, "c": WGeo.REG_SKIN}, {"s": neck.length, "c": WGeo.REG_SKIN}], ls)
	for sd in [1.0, -1.0]:
		var arm := chain(sk, build, "arm", sd)
		var rings: Array = []
		for e: Array in arm.st: rings.append({"s": e[0], "c": WGeo.REG_SKIN})
		loft(g, arm, rings, ls, false, true)
		var leg := chain(sk, build, "leg", sd)
		var lr: Array = [{"s": 0.0, "c": UNDER}]
		for e: Array in leg.st:
			if e[0] < 0.19: lr.append({"s": e[0], "c": UNDER})
		lr.append({"s": 0.19, "c": UNDER}); lr.append({"s": 0.19, "c": WGeo.REG_SKIN})
		for e: Array in leg.st:
			if e[0] > 0.19: lr.append({"s": e[0], "c": WGeo.REG_SKIN})
		loft(g, leg, lr, ls, true, false)
		_thumb(g, sk, sd, ls)
		_foot(g, sk, sd, ls, WGeo.REG_SKIN, 0.0, 0)
	_head(g, sk, lod)
	return g

static func _thumb(g: WGeo, sk: Skeleton3D, sd: float, sides: int) -> void:
	var sfx := ".l" if sd > 0.0 else ".r"
	var hs := _w(sk, "handslot" + sfx)
	var t := WGeo.new()
	t._sph(Vector3(0.022, 0.024, 0.052), WGeo.REG_SKIN, 1.0, maxi(5, sides), 0.0, 1.0)
	g.append(t, Transform3D(Basis.from_euler(Vector3(0.0, 0.5 * sd, 0.0)), hs + Vector3(0.0 * sd, -0.004, 0.044)), _b(sk, "hand" + sfx))

## Foot of the base body or of a shoe: an elongated lump that follows the foot bone and bends at the toes.
static func _foot(g: WGeo, sk: Skeleton3D, sd: float, sides: int, region: int, grow: float, kind: int) -> void:
	var sfx := ".l" if sd > 0.0 else ".r"
	var ankle := _w(sk, "foot" + sfx)
	var toe := _w(sk, "toes" + sfx)
	var fb := _b(sk, "foot" + sfx); var tb := _b(sk, "toes" + sfx)
	var t := WGeo.new()
	var base_y := 0.0
	t._sph(Vector3(0.1 + grow * 2.0, 0.086 + grow * 2.0, 0.285 + grow * 2.0), region, 1.0, maxi(6, sides), 0.0, 1.0)
	var xf := Transform3D(Basis.IDENTITY, Vector3(ankle.x, 0.034 + base_y, ankle.z + 0.075))
	var first := g.v.size()
	g.append(t, xf, fb)
	for i in range(first, g.v.size()):
		var z := g.v[i].z - toe.z
		var wt := smoothstep(-0.03, 0.04, z)
		g.bones[i * 4] = fb; g.bones[i * 4 + 1] = tb
		g.weights[i * 4] = 1.0 - wt; g.weights[i * 4 + 1] = wt

static func _head(g: WGeo, sk: Skeleton3D, lod: int) -> void:
	var head := _w(sk, "head")
	var hb := _b(sk, "head")
	var seg: int = [14, 10, 7][lod]
	var h := WGeo.new()
	h._sph(Vector3(0.2, 0.285, 0.228), WGeo.REG_SKIN, 1.0, seg, 0.0, 1.0)
	for i in h.v.size():   # tapered jaw and chin
		var p := h.v[i]
		var t := clampf(-p.y / 0.1425, 0.0, 1.0)
		var k := 1.0 - 0.26 * t * t
		h.v[i] = Vector3(p.x * k, p.y, p.z * k + (0.012 * t * t if p.z > 0.0 else 0.0))
	g.append(h, Transform3D(Basis.IDENTITY, head + Vector3(0, 0.18, 0.008)), hb)
	if lod > 1: return
	for sd in [1.0, -1.0]:
		var e := WGeo.new()
		e._sph(Vector3(0.022, 0.058, 0.04), WGeo.REG_SKIN, 0.95, 6, 0.0, 1.0)
		g.append(e, Transform3D(Basis.from_euler(Vector3(0, 0, 0.15 * sd)), head + Vector3(0.092 * sd, 0.172, 0.0)), hb)
	var nose := WGeo.new()
	nose._sph(Vector3(0.028, 0.05, 0.05), WGeo.REG_SKIN, 1.0, 6, 0.0, 1.0)
	g.append(nose, Transform3D(Basis.from_euler(Vector3(-0.35, 0, 0)), head + Vector3(0, 0.158, 0.113)), hb)

# ------------------------------------------------------------------------------------------------- clothing shells

## A clothing slot item: `cover` pieces are tube sections {ch, a, b, g, c, hem?, side?}, `prims` bone-bound primitives.
static func shell(sk: Skeleton3D, build: int, spec: Dictionary, lod: int) -> WGeo:
	var g := WGeo.new()
	var ts: int = SIDES[lod][0]; var ls: int = SIDES[lod][1]
	for pc: Dictionary in spec.get("cover", []):
		var kind: String = pc["ch"]
		var sides_list: Array = [1.0] if kind in ["torso", "neck"] else [1.0, -1.0]
		for sd: float in sides_list:
			var c := chain(sk, build, kind, sd)
			var s0: float = pc["a"]; var s1: float = pc["b"]
			if kind == "leg" or kind == "arm":
				s0 = pc["a"]; s1 = minf(pc["b"], c.length)
			var rings := _rings_between(c, s0, s1, int(pc.get("c", 0)), float(pc.get("g", 0.012)), bool(pc.get("hem", true)))
			loft(g, c, rings, ts if kind == "torso" else ls, false, false, 1.0)
	for pc: Dictionary in spec.get("cover", []):   # a sleeve that starts at the shoulder also covers the shoulder ball
		if pc["ch"] != "arm" or float(pc["a"]) > 0.001 or float(pc.get("g", 0.012)) < 0.0: continue
		for sd in [1.0, -1.0]:
			var cap := WGeo.new()
			var gr := float(pc.get("g", 0.012))
			cap._sph(Vector3(0.144 + gr * 2.0, 0.138 + gr * 2.0, 0.138 + gr * 2.0), int(pc.get("c", 0)), 1.0, ls, 0.0, 1.0)
			var nm := "upperarm" + (".l" if sd > 0.0 else ".r")
			g.append(cap, Transform3D(Basis.IDENTITY, _w(sk, nm) + Vector3(-0.012 * sd, 0, 0)), _b(sk, nm))
	for pr: Dictionary in spec.get("prims", []):
		_bound_prim(g, sk, pr, lod)
	for ft: Dictionary in spec.get("feet", []):
		for sd in [1.0, -1.0]: _foot(g, sk, sd, ls, int(ft.get("c", 0)), float(ft.get("g", 0.012)), 0)
	return g

## Anchor (world rest position) in which bone-bound shell primitives are specified; x is mirrored per side.
static func anchor(sk: Skeleton3D, bone: String, sd: float) -> Vector3:
	match bone:
		"foot": return Vector3(_w(sk, "foot" + (".l" if sd > 0.0 else ".r")).x, 0.0, _w(sk, "foot.l").z)
		"hand": return _w(sk, "handslot" + (".l" if sd > 0.0 else ".r"))
		"head": return _w(sk, "head") + Vector3(0, 0.178, 0.008)
		"chest": return Vector3(0, _w(sk, "chest").y + 0.07, 0)
		"spine": return Vector3(0, _w(sk, "spine").y, 0)
		"hips": return Vector3(0, _w(sk, "hips").y, 0)
		"upperarm": return _w(sk, "upperarm" + (".l" if sd > 0.0 else ".r"))
		"upperleg": return _w(sk, "upperleg" + (".l" if sd > 0.0 else ".r"))
		"lowerleg": return _w(sk, "lowerleg" + (".l" if sd > 0.0 else ".r"))
	return Vector3.ZERO

static func _bound_prim(g: WGeo, sk: Skeleton3D, pr: Dictionary, lod: int) -> void:
	var bone: String = pr["bone"]
	var mirror: bool = pr.get("mirror", false)
	var sides_list: Array = [1.0, -1.0] if mirror else [1.0]
	for sd: float in sides_list:
		var d := pr.duplicate()
		d.erase("bone")
		var p: Array = d["p"]
		var px := float(p[0]) * (sd if mirror else 1.0)
		var a := anchor(sk, bone, sd)
		var piece := WGeo.new()
		d["p"] = [0.0, 0.0, 0.0]
		if mirror and sd < 0.0 and d.has("r"):
			var r: Array = d["r"]; d["r"] = [r[0], -float(r[1]), -float(r[2])]
		piece.add_prim(d, lod)
		var bname: String = {"foot": "foot", "hand": "hand", "head": "head", "chest": "chest", "spine": "spine", "hips": "hips",
			"upperarm": "upperarm", "upperleg": "upperleg", "lowerleg": "lowerleg"}[bone]
		var full: String = bname + (".l" if sd > 0.0 else ".r") if bname in ["foot", "hand", "upperarm", "upperleg", "lowerleg"] else bname
		var first := g.v.size()
		g.append(piece, Transform3D(Basis.IDENTITY, a + Vector3(px, float(p[1]), float(p[2]))), _b(sk, full))
		if bone == "foot":
			var toe := _w(sk, "toes" + (".l" if sd > 0.0 else ".r"))
			var tb := _b(sk, "toes" + (".l" if sd > 0.0 else ".r"))
			for i in range(first, g.v.size()):
				var wt := smoothstep(-0.03, 0.04, g.v[i].z - toe.z)
				g.bones[i * 4 + 1] = tb
				g.weights[i * 4] = 1.0 - wt; g.weights[i * 4 + 1] = wt

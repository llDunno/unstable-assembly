class_name ForgeEval
extends RefCounted
## Turns a recipe into a solid. Each feature runs under its own time budget; a feature that fails, is too slow or refers to a
## face that is gone is flagged and skipped, and the last good shape stays. Results are cached by a hash chain, so editing step k
## only recomputes steps k..n. Safe to run on a worker thread (touches no scene tree).
const PATCH_DEG := 12.0
const MAX_MODEL_TRIS := 150000
const SERVER := {"per_feature_ms": 250, "total_ms": 2000}
const CLIENT := {"per_feature_ms": 1500, "total_ms": 8000}
const CACHE_MAX := 48

var _vars := {}
var _max_tris := MAX_MODEL_TRIS
var _err := ""
var _res: ForgeResult
var _tools := {}          # feature id -> {tool: ForgeSolid, op: String}
var _sketches := {}       # feature id -> {sk, frame, regions}
var _surfaces := {}       # feature id -> {verts, faces}: open cages and patches waiting for Thicken
var _patch_cache := {}    # solid instance id -> {patches, edges, raw}

## opts: per_feature_ms, total_ms, max_model_tris, cache (Dictionary, shared between calls), upto (feature index, -1 = all)
static func build(recipe: Dictionary, opts := {}) -> ForgeResult:
	var e := ForgeEval.new()
	return e._build(recipe, opts)

func _build(recipe: Dictionary, opts: Dictionary) -> ForgeResult:
	var t_start := Time.get_ticks_usec()
	var r := ForgeResult.new()
	_res = r
	_max_tris = int(opts.get("max_model_tris", MAX_MODEL_TRIS))
	r.mat = int(recipe.get("mat", 2)); r.base = int(recipe.get("base", 0))
	var rv := ForgeExpr.resolve(recipe.get("vars", {}))
	_vars = rv.values; r.var_values = rv.values; r.var_errors = rv.errors
	var per_ms: int = opts.get("per_feature_ms", SERVER.per_feature_ms)
	var total_ms: int = opts.get("total_ms", SERVER.total_ms)
	var cache: Dictionary = opts.get("cache", {})
	var upto: int = opts.get("upto", -1)
	var chain := JSON.stringify(rv.values).md5_text()
	var body: ForgeSolid = null
	var feats: Array = recipe.get("features", [])
	for i in feats.size():
		var f: Dictionary = feats[i]
		if upto >= 0 and i > upto: break
		chain = (chain + JSON.stringify(f)).md5_text()
		if f.get("sup", false): continue
		if (Time.get_ticks_usec() - t_start) / 1000.0 > total_ms:
			r.errors[f.id] = "rebuild time budget used up"; r.truncated = true; continue
		var ent: Variant = cache.get(chain)
		if ent != null:
			r.cached += 1
			_adopt(f, ent)
			if ent.has("err"): r.errors[f.id] = ent.err
			else: body = ent.body if ent.has("body") else body
			continue
		var t0 := Time.get_ticks_usec()
		_err = ""
		ForgeSolid.begin_budget(per_ms)
		var out := _apply(f, body)
		ForgeSolid.end_budget()
		var ms := (Time.get_ticks_usec() - t0) / 1000.0
		r.timings[f.id] = ms; r.computed += 1
		var new_ent := {}
		if _err != "" or out.is_empty():
			new_ent = {"err": _err if _err != "" else "no result"}
			r.errors[f.id] = new_ent.err
		else:
			if out.has("body"):
				var nb: ForgeSolid = out.body
				if nb == null or not nb.is_valid(): new_ent = {"err": nb.get_error() if nb != null else "empty result"}
				elif nb.is_empty() and body != null and not body.is_empty(): new_ent = {"err": "nothing is left (is the size too large for this shape?)"}
				elif nb.tri_count() > _max_tris: new_ent = {"err": "too detailed (%d triangles)" % nb.tri_count()}
				else: new_ent = {"body": nb}
				if new_ent.has("err"): r.errors[f.id] = new_ent.err
			else: new_ent = {}
			for k in ["tool", "op", "sk", "surf"]: if out.has(k): new_ent[k] = out[k]
		if cache.size() > CACHE_MAX: cache.erase(cache.keys()[0])
		cache[chain] = new_ent
		_adopt(f, new_ent)
		if new_ent.has("body"): body = new_ent.body
	r.solid = body
	r.tri_count = body.tri_count() if body != null and body.is_valid() else 0
	r.recipe_hash = chain
	r.sketches = _sketches
	r.total_ms = (Time.get_ticks_usec() - t_start) / 1000.0
	return r

func _adopt(f: Dictionary, ent: Dictionary) -> void:
	if ent.has("tool"): _tools[f.id] = {"tool": ent.tool, "op": ent.get("op", "add")}
	if ent.has("sk"): _sketches[f.id] = ent.sk
	if ent.has("surf"): _surfaces[f.id] = ent.surf
	if f.type == "paint" and not ent.has("err"): _res.paints.append({"ref": f.p.face, "c": f.p.c})
	if f.type == "tag" and not ent.has("err"): _res.tags.append({"ref": f.p.face, "kind": f.p.kind})

func _fail(msg: String) -> Dictionary:
	if _err == "": _err = msg
	return {}

# ---- parameter access --------------------------------------------------------------------------
func _n(p: Dictionary, k: String, lo := -1e9, hi := 1e9) -> float:
	var e := ForgeExpr.new()
	var v := e.run(str(p[k]), _vars) if p[k] is String else (float(p[k]) if is_finite(float(p[k])) else NAN)
	if is_nan(v):
		if _err == "": _err = "'%s': %s" % [k, e.error if e.error != "" else "not a number"]
		return 0.0
	return clampf(v, lo, hi)

## A number-or-expression value that is not a named parameter (cage points, patch loops).
func eval_any(v: Variant) -> float:
	var x := ForgeExpr.eval(v, _vars)
	if is_nan(x):
		if _err == "": _err = "a point is not a number"
		return 0.0
	return clampf(x, -ForgeSchema.MAX_COORD, ForgeSchema.MAX_COORD)

func _v3(p: Dictionary, k: String, lo := -1e9, hi := 1e9) -> Vector3:
	var a: Array = p[k]
	var out := Vector3.ZERO
	for i in 3:
		var v := ForgeExpr.new()
		var x := v.run(str(a[i]), _vars) if a[i] is String else (float(a[i]) if is_finite(float(a[i])) else NAN)
		if is_nan(x):
			if _err == "": _err = "'%s': %s" % [k, v.error if v.error != "" else "not a number"]
			return Vector3.ZERO
		out[i] = clampf(x, lo, hi)
	return out

static func euler_basis(rot_deg: Vector3) -> Basis:
	return Basis.from_euler(Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z)), EULER_ORDER_YXZ)

# ---- feature dispatch --------------------------------------------------------------------------
func _apply(f: Dictionary, body: ForgeSolid) -> Dictionary:
	var p: Dictionary = f.p
	match f.type:
		"box", "cylinder", "cone", "sphere", "torus", "wedge":
			var tool := _primitive(f.type, p)
			if tool == null or _err != "": return _fail("could not build the shape")
			return _combine(body, tool, p.op)
		"sketch": return _do_sketch(f, body)
		"extrude": return _do_extrude(p, body)
		"revolve": return _do_revolve(p, body)
		"sweep": return ForgeSurface.sweep(self, p, body)
		"loft": return ForgeSurface.loft(self, p, body)
		"hole": return _do_hole(p, body)
		"mirror": return _do_mirror(p, body)
		"pattern": return _do_pattern(p, body)
		"round": return ForgeSurface.round_body(self, p, body)
		"bevel": return ForgeSurface.bevel(self, p, body)
		"shell": return ForgeSurface.shell(self, p, body)
		"offset": return ForgeSurface.offset(self, p, body)
		"move": return _do_move(p, body)
		"push_pull": return _do_push_pull(p, body)
		"paint": return {"nop": true} if body != null else _fail("nothing to paint")
		"tag": return {"nop": true} if body != null else _fail("nothing to tag")
		"cage": return ForgeSurface.cage(self, p, body)
		"thicken": return ForgeSurface.thicken(self, p, body)
		"patch": return ForgeSurface.patch(self, p, body)
	return _fail("unknown feature")

func _combine(body: ForgeSolid, tool: ForgeSolid, op: String) -> Dictionary:
	if tool == null or not tool.is_valid(): return _fail(tool.get_error() if tool != null else "no tool")
	if body == null or body.is_empty():
		if op == "add": return {"body": tool, "tool": tool, "op": op}
		return _fail("nothing to %s yet" % ("cut" if op == "cut" else "intersect"))
	var out: ForgeSolid
	match op:
		"cut": out = body.subtract(tool)
		"and": out = body.intersect(tool)
		_: out = body.unite(tool)
	return {"body": out, "tool": tool, "op": op}

func _primitive(type: String, p: Dictionary) -> ForgeSolid:
	var pos := _v3(p, "pos", -ForgeSchema.MAX_COORD, ForgeSchema.MAX_COORD)
	var rot := _v3(p, "rot", -3600.0, 3600.0)
	var size := _v3(p, "size", ForgeSchema.MIN_SIZE, ForgeSchema.MAX_SIZE)
	if _err != "": return null
	var rb := euler_basis(rot)
	var up := Basis(Vector3.RIGHT, -PI / 2.0)    # kernel solids have their axis on z; ours stand on y
	var unit: ForgeSolid
	var scaled := Basis.from_scale(size)
	var local := Basis.IDENTITY
	match type:
		"box": unit = ForgeSolid.box(Vector3.ONE, true)
		"cylinder":
			unit = ForgeSolid.cylinder(1.0, 0.5, 0.5 * _n(p, "taper", 0.0, 2.0), int(p.seg), true); local = up
		"cone": unit = ForgeSolid.cylinder(1.0, 0.5, 0.0, int(p.seg), true); local = up
		"sphere": unit = ForgeSolid.sphere(0.5, int(p.seg))
		"wedge":
			unit = ForgeSolid.extrude([PackedVector2Array([Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(-0.5, 0.5)])], 1.0).transformed(Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.5)))
		"torus":
			var big := maxf(size.x, size.z)
			var tube := minf(size.y, big * 0.98)
			var major := (big - tube) * 0.5
			var pts := PackedVector2Array()
			var n := maxi(8, int(p.seg) / 2)
			for i in n:
				var a := TAU * i / n
				pts.append(Vector2(major + tube * 0.5 * cos(a), tube * 0.5 * sin(a)))
			unit = ForgeSolid.revolve([pts], int(p.seg), 360.0)
			return unit.transformed(Transform3D(rb * up, pos))
	return unit.transformed(Transform3D(rb * scaled * local, pos)) if unit != null else null

# ---- sketches and sketch features --------------------------------------------------------------
func _do_sketch(f: Dictionary, body: ForgeSolid) -> Dictionary:
	var sk: Dictionary = f.p.duplicate(true)
	var resolved := {}
	if sk.plane.get("k", "") == "face" and sk.plane.has("ref") and body != null and not body.is_empty():
		var pl := _plane_of_ref(body, sk.plane.ref)
		if not pl.is_empty(): resolved = pl
		else: return _fail("the face this sketch sits on is gone")
	var status := ForgeSketch.solve(sk, _vars)
	var fr := ForgeSketch.plane_frame(sk.plane, _vars, resolved)
	var pr := ForgeSketch.profiles(sk)
	return {"sk": {"sk": sk, "frame": fr, "regions": pr.regions, "open": pr.open, "profile_error": pr.error, "status": status}}

func _sketch_of(p: Dictionary) -> Dictionary:
	var id := int(p.sketch)
	if not _sketches.has(id): _fail("choose a sketch (it must come earlier in the history)"); return {}
	var s: Dictionary = _sketches[id]
	if s.regions.is_empty(): _fail(s.profile_error if s.profile_error != "" else "the sketch has no closed profile"); return {}
	return s

func _do_extrude(p: Dictionary, body: ForgeSolid) -> Dictionary:
	var s := _sketch_of(p)
	if s.is_empty(): return {}
	var h := _n(p, "h", -ForgeSchema.MAX_SIZE, ForgeSchema.MAX_SIZE); var h2 := _n(p, "h2", -ForgeSchema.MAX_SIZE, ForgeSchema.MAX_SIZE)
	var draft := _n(p, "taper", -45.0, 45.0)
	if _err != "": return {}
	if absf(h) < 1e-4 and absf(h2) < 1e-4: return _fail("extrude distance is zero")
	var contours := ForgeSketch.contours(s.regions)
	var parts: Array = []
	var dirs: Array = [[h, 0.0]]
	if p.sym: dirs = [[h * 0.5, -h * 0.5]]
	elif absf(h2) > 1e-4: dirs.append([-h2, 0.0])
	var xf := ForgeSketch.frame_transform(s.frame)
	for d in dirs:
		var height: float = d[0]
		var piece := _extrude_drafted(contours, height, draft, s.regions)
		if not piece.is_valid(): return _fail(piece.get_error())
		parts.append(piece.transformed(Transform3D(Basis.IDENTITY, Vector3(0, 0, d[1]))))
	var tool: ForgeSolid = parts[0] if parts.size() == 1 else ForgeSolid.unite_all(parts)
	return _combine(body, tool.transformed(xf), p.op)

func _extrude_drafted(contours: Array, height: float, draft_deg: float, regions: Array) -> ForgeSolid:
	if absf(draft_deg) < 0.01: return ForgeSolid.extrude(contours, height)
	var bb := Rect2()
	var first := true
	for r in regions:
		for q: Vector2 in r.outer: bb = Rect2(q, Vector2.ZERO) if first else bb.expand(q); first = false
	var half := maxf(0.5 * minf(bb.size.x, bb.size.y), 0.01)
	var scale_top := clampf(1.0 - absf(height) * tan(deg_to_rad(draft_deg)) / half, 0.02, 4.0)
	var c := bb.get_center()
	var shifted := []
	for ct: PackedVector2Array in contours:
		var q := PackedVector2Array(); for v in ct: q.append(v - c)
		shifted.append(q)
	var s := ForgeSolid.extrude(shifted, height, 0, 0.0, Vector2(scale_top, scale_top))
	return s.transformed(Transform3D(Basis.IDENTITY, Vector3(c.x, c.y, 0)))

func _do_revolve(p: Dictionary, body: ForgeSolid) -> Dictionary:
	var s := _sketch_of(p)
	if s.is_empty(): return {}
	var angle := _n(p, "angle", 1.0, 360.0)
	if _err != "": return {}
	var about_y: bool = p.axis == "y"
	var contours := []
	for ct: PackedVector2Array in ForgeSketch.contours(s.regions):
		var q := PackedVector2Array()
		for v in ct:
			var a := v if about_y else Vector2(v.y, v.x)
			if a.x < -1e-6: return _fail("the profile crosses the revolve axis")
			q.append(Vector2(maxf(a.x, 0.0), a.y))
		if not about_y: q.reverse()
		contours.append(q)
	var solid := ForgeSolid.revolve(contours, int(p.seg), angle)
	if not solid.is_valid(): return _fail(solid.get_error())
	var fr: Dictionary = s.frame
	var b := Basis(fr.x, -fr.n, fr.y) if about_y else Basis(fr.y, fr.n, fr.x)
	return _combine(body, solid.transformed(Transform3D(b, fr.o)), p.op)

# ---- hole, mirror, pattern, move ---------------------------------------------------------------
static func cyl_between(a: Vector3, b: Vector3, r1: float, r2: float, seg := 32) -> ForgeSolid:
	var d := b - a
	var h := d.length()
	if h < 1e-5: return ForgeSolid.invalid("zero length")
	var y := d / h
	var q := Quaternion(Vector3.UP, y) if y.dot(Vector3.UP) > -0.9999 else Quaternion(Vector3.RIGHT, PI)
	var up := Basis(Vector3.RIGHT, -PI / 2.0)
	var s := ForgeSolid.cylinder(h, maxf(r1, 0.0), maxf(r2, 0.0), seg, false)
	return s.transformed(Transform3D(Basis(q) * up, a))

func _do_hole(p: Dictionary, body: ForgeSolid) -> Dictionary:
	if body == null or body.is_empty(): return _fail("nothing to drill")
	var pos := _v3(p, "pos", -ForgeSchema.MAX_COORD, ForgeSchema.MAX_COORD)
	var dir := _v3(p, "dir", -1.0, 1.0)
	var d := _n(p, "d", 0.004, ForgeSchema.MAX_SIZE); var depth := _n(p, "depth", 0.004, ForgeSchema.MAX_SIZE)
	var d2 := _n(p, "d2", 0.004, ForgeSchema.MAX_SIZE); var depth2 := _n(p, "depth2", 0.002, ForgeSchema.MAX_SIZE)
	if _err != "": return {}
	if dir.length() < 0.1: return _fail("hole direction is zero")
	var into := -dir.normalized()
	var parts: Array = [cyl_between(pos - into * 0.003, pos + into * depth, d * 0.5, d * 0.5)]
	match p.kind:
		"cbore": parts.append(cyl_between(pos - into * 0.003, pos + into * depth2, d2 * 0.5, d2 * 0.5))
		"csink": parts.append(cyl_between(pos - into * 0.003, pos + into * depth2, d2 * 0.5 + 0.003 * (d2 - d) / maxf(depth2, 0.001), d * 0.5))
	var tool: ForgeSolid = ForgeSolid.unite_all(parts) if parts.size() > 1 else parts[0]
	return _combine(body, tool, "cut")

func _do_mirror(p: Dictionary, body: ForgeSolid) -> Dictionary:
	if body == null or body.is_empty(): return _fail("nothing to mirror")
	var off := _n(p, "offset", -ForgeSchema.MAX_COORD, ForgeSchema.MAX_COORD)
	var axis := {"x": Vector3.RIGHT, "y": Vector3.UP, "z": Vector3.BACK}[p.plane] as Vector3
	var shift := Transform3D(Basis.IDENTITY, axis * off)
	var m := body.transformed(shift.affine_inverse()).mirrored(axis).transformed(shift)
	return _combine(body, m, "add")

func _do_pattern(p: Dictionary, body: ForgeSolid) -> Dictionary:
	var src := int(p.src)
	if not _tools.has(src): return _fail("choose the feature to repeat (it must come earlier)")
	var t: Dictionary = _tools[src]
	var count := clampi(int(p.count), 2, ForgeSchema.MAX_PATTERN)
	var copies: Array = [t.tool]
	if p.kind == "linear":
		var step := _v3(p, "step", -ForgeSchema.MAX_COORD, ForgeSchema.MAX_COORD)
		for i in range(1, count): copies.append(t.tool.transformed(Transform3D(Basis.IDENTITY, step * i)))
	else:
		var c := _v3(p, "center", -ForgeSchema.MAX_COORD, ForgeSchema.MAX_COORD)
		var ang := _n(p, "angle", -360.0, 360.0)
		var axis := {"x": Vector3.RIGHT, "y": Vector3.UP, "z": Vector3.BACK}[p.axis] as Vector3
		var full := absf(absf(ang) - 360.0) < 0.01
		for i in range(1, count):
			var a := deg_to_rad(ang) * i / (count if full else maxi(count - 1, 1))
			var xf := Transform3D(Basis(axis, a), c) * Transform3D(Basis.IDENTITY, -c)
			copies.append(t.tool.transformed(xf))
	if _err != "": return {}
	var all := ForgeSolid.unite_all(copies)
	return _combine(body, all, t.op)

func _do_move(p: Dictionary, body: ForgeSolid) -> Dictionary:
	if body == null or body.is_empty(): return _fail("nothing to move")
	var pos := _v3(p, "pos", -ForgeSchema.MAX_COORD, ForgeSchema.MAX_COORD); var rot := _v3(p, "rot", -3600.0, 3600.0)
	var sc := _v3(p, "scale", 0.05, 20.0)
	if _err != "": return {}
	return {"body": body.transformed(Transform3D(euler_basis(rot) * Basis.from_scale(sc), pos))}

# ---- faces and edges -----------------------------------------------------------------------------
func patches_of(body: ForgeSolid) -> Dictionary:
	var k := body.get_instance_id()
	if not _patch_cache.has(k):
		var pt := body.patches(PATCH_DEG)
		_patch_cache[k] = {"patches": pt, "edges": null, "raw": null, "body": body}
	return _patch_cache[k]

func edges_of(body: ForgeSolid) -> Array:
	var c := patches_of(body)
	if c.edges == null: c.edges = body.patch_edges(PATCH_DEG)
	return c.edges

func raw_of(body: ForgeSolid) -> Dictionary:
	var c := patches_of(body)
	if c.raw == null: c.raw = body.raw_mesh()
	return c.raw

## Finds the patch a reference points at. -1 when it is gone. The match is by normal and plane distance, so a face that
## moved a little with a parameter change is still found, while a face that vanished or became ambiguous is flagged.
static func resolve_patch(patches: Dictionary, ref: Dictionary, body: ForgeSolid) -> int:
	if patches.is_empty() or not ref.has("n"): return -1
	var n: Vector3 = Vector3(ref.n[0], ref.n[1], ref.n[2]).normalized()
	var c: Vector3 = Vector3(ref.c[0], ref.c[1], ref.c[2]) if ref.has("c") else Vector3.ZERO
	var bb := body.bounds() if body != null else AABB(Vector3.ZERO, Vector3.ONE)
	var tol := maxf(0.02, 0.35 * maxf(bb.size.x, maxf(bb.size.y, bb.size.z)))
	var normals: PackedVector3Array = patches.normals; var centers: PackedVector3Array = patches.centers
	var planar: PackedInt32Array = patches.planar; var areas: PackedFloat32Array = patches.areas
	var best := -1; var best_score := 1e9
	var want_planar: bool = ref.get("p", true)
	for i in normals.size():
		var dn := normals[i].dot(n)
		if want_planar:
			if planar[i] == 0 or dn < 0.98: continue
			if ref.has("ar") and not _area_matches(float(areas[i]), float(ref.ar)): continue
			var dist := absf(normals[i].dot(c - centers[i]))
			var lateral := (c - centers[i]).length() * 0.05
			var s := dist + lateral
			if dist <= tol and s < best_score: best_score = s; best = i
		else:
			if dn < 0.2: continue
			var s2 := (c - centers[i]).length()
			if s2 <= tol * 2.0 and s2 < best_score: best_score = s2; best = i
	return best

## A face that changed its area by more than 5x (or to a fifth) is a different face, not the same one that moved.
static func _area_matches(a: float, ref_area: float) -> bool:
	return a <= ref_area * 5.0 and a >= ref_area * 0.2

func _plane_of_ref(body: ForgeSolid, ref: Dictionary) -> Dictionary:
	var pt: Dictionary = patches_of(body).patches
	var i := resolve_patch(pt, ref, body)
	if i < 0: return {}
	var n: Vector3 = pt.normals[i]; var o: Vector3 = pt.centers[i]
	var x := Vector3.RIGHT if absf(n.dot(Vector3.RIGHT)) < 0.9 else Vector3.BACK
	x = (x - n * x.dot(n)).normalized()
	return {"o": o, "n": n, "x": x}

## Boundary loops (3D) of one patch, outer and holes mixed.
func patch_loops(body: ForgeSolid, patch: int) -> Array:
	var pt: Dictionary = patches_of(body).patches
	var raw := raw_of(body)
	var tg: PackedInt32Array = pt.tri_group
	var idx: PackedInt32Array = raw.indices; var vs: PackedVector3Array = raw.vertices
	var dir := {}
	for t in tg.size():
		if tg[t] != patch: continue
		for k in 3: dir[Vector2i(idx[t * 3 + k], idx[t * 3 + (k + 1) % 3])] = true
	var nxt := {}
	for e: Vector2i in dir: if not dir.has(Vector2i(e.y, e.x)): if not nxt.has(e.x): nxt[e.x] = []; nxt[e.x].append(e.y)
	var loops := []
	var used := {}
	for start: int in nxt:
		if used.has(start): continue
		var loop := PackedVector3Array(); var cur: int = start
		var guard := 0
		while guard < 100000:
			guard += 1
			used[cur] = true; loop.append(vs[cur])
			if not nxt.has(cur): break
			var cand: int = -1
			for c: int in nxt[cur]: if c == start or not used.has(c): cand = c; break
			if cand < 0 or cand == start: break
			cur = cand
		if loop.size() >= 3: loops.append(loop)
	return loops

## Prism over a patch: its boundary regions (optionally inset), extruded `depth_out` along the face normal and `depth_in` the other way.
func patch_prism(body: ForgeSolid, patch: int, inset: float, depth_in: float, depth_out: float) -> ForgeSolid:
	var pt: Dictionary = patches_of(body).patches
	var n: Vector3 = pt.normals[patch]; var o: Vector3 = pt.centers[patch]
	var x := Vector3.RIGHT if absf(n.dot(Vector3.RIGHT)) < 0.9 else Vector3.BACK
	x = (x - n * x.dot(n)).normalized()
	var y := n.cross(x)
	var loops2: Array = []
	for l: PackedVector3Array in patch_loops(body, patch):
		var q := PackedVector2Array()
		for v in l: q.append(Vector2((v - o).dot(x), (v - o).dot(y)))
		loops2.append(q)
	var regions := ForgeSketch.regions_from_loops(loops2)
	if regions.is_empty(): return ForgeSolid.invalid("face outline not closed")
	var contours := []
	for r in regions:
		if absf(inset) < 1e-6:
			contours.append(r.outer); for h in r.holes: contours.append(h)
		else:
			var grown: Array = Geometry2D.offset_polygon(r.outer, -inset, Geometry2D.JOIN_MITER)
			for g: PackedVector2Array in grown:
				contours.append(g)
			for h: PackedVector2Array in r.holes:
				var hs: Array = Geometry2D.offset_polygon(h, inset, Geometry2D.JOIN_MITER)
				for g2: PackedVector2Array in hs: contours.append(g2)
	if contours.is_empty(): return ForgeSolid.invalid("wall too thick for this face")
	contours = _orient(contours)
	var prism := ForgeSolid.extrude(contours, depth_in + depth_out)
	return prism.transformed(Transform3D(Basis(x, y, n), o - n * depth_in))

static func _orient(contours: Array) -> Array:
	return ForgeSketch.contours(ForgeSketch.regions_from_loops(contours))

func _do_push_pull(p: Dictionary, body: ForgeSolid) -> Dictionary:
	if body == null or body.is_empty(): return _fail("nothing to push or pull")
	var d := _n(p, "d", -ForgeSchema.MAX_SIZE, ForgeSchema.MAX_SIZE)
	if _err != "": return {}
	if absf(d) < 1e-4: return {"body": body}
	var i := resolve_patch(patches_of(body).patches, p.face, body)
	if i < 0: return _fail("the face is gone")
	if patches_of(body).patches.planar[i] == 0: return _fail("push/pull needs a flat face")
	var prism: ForgeSolid = patch_prism(body, i, 0.0, 0.0005, d) if d > 0.0 else patch_prism(body, i, 0.0, -d, 0.0005)
	if not prism.is_valid(): return _fail(prism.get_error())
	return {"body": body.unite(prism) if d > 0.0 else body.subtract(prism)}

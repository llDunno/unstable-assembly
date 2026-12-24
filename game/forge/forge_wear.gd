class_name ForgeWear
extends RefCounted
## The Forge's baker for wearables, installed with Wardrobe.set_baker (through ItemBaker). A recipe marked `fg` (made in the Forge)
## is rebuilt by ForgeEval under the wardrobe's budgets, simplified when it has too many triangles, split into at most three
## colour regions by the colours it was painted with, and handed to the character builder as plain WGeo data. Recipes without
## `fg` are the original primitive items; they keep the built-in baker (WardrobeBake), so their ids, shapes and counts never change.
##
## Equal results on every machine: the baker itself is a pure function of the recipe. Because floating point and the time
## budgets can differ between machines, a client also compares `hash` (triangle count, regions, bounds to the millimetre, volume)
## with the server's (BakeSync) and takes the server's mesh when they differ. See docs/MODELER.md section 13.
const PATCH_DEG := 12.0
const SERVER_BUDGET := {"per_feature_ms": 150, "total_ms": 2000}
const CLIENT_BUDGET := {"per_feature_ms": 1500, "total_ms": 8000}
const MODEL_TRIS := 60000          ## the largest result of one feature (the Forge itself allows 150,000)
const MAX_COST := 300000           ## estimated triangles over the whole recipe before anything is built
const MAX_REGIONS := Wardrobe.ITEM_REGIONS
const SIMPLIFY_MAX := 0.03         ## simplifying may move the surface by at most this fraction of the longest side
const SIMPLIFY_ROUNDS := 3         ## coarser rebuilds (fewer segments) tried after simplifying has done what it can
const PACK_MAGIC := 0x46570001
const MAX_PACK_VERTS := 6000
const MAX_PACK_BYTES := 36000       ## twelve chunks of the sharing code

## True for a recipe made in the Forge.
static func is_forge(recipe: Dictionary) -> bool:
	var v: Variant = recipe.get("fg")
	return (v is int or v is float) and int(v) == 1

## Wardrobe.set_baker target: fn(recipe, limits) -> {ok, mesh, geo, tris, aabb, regions, reason, hash, ...}. Never throws; hostile
## recipes come back as {ok: false, reason}. Use ItemBaker.bake for the cached form.
static func bake(recipe: Dictionary, limits: Dictionary = {}) -> Dictionary:
	if not is_forge(recipe): return WardrobeBake.bake_sample(recipe, limits)
	return bake_forge(recipe, limits)

## A refusal because the machine was too slow is not about the recipe: it is never kept as the final answer (ItemBaker) and never
## counts against the player who shared the item. Its reason always holds this phrase.
const SLOW_MARK := "ran out of time"
const WARN_FEATURE_MS := 75          ## a feature that takes more than this (half the server's 150 ms) is worth a warning to its author

static func is_slow(reason: String) -> bool: return SLOW_MARK in reason

static func _fail(reason: String) -> Dictionary:
	return {"ok": false, "mesh": null, "geo": null, "shapes": [], "tris": 0, "aabb": AABB(), "regions": 0, "reason": reason, "hash": "", "forge": true,
		"slow": is_slow(reason)}

# --- budgets and cost ---------------------------------------------------------------------------------------------------
static func budget_for(limits: Dictionary) -> Dictionary:
	var b: Dictionary = (SERVER_BUDGET if str(limits.get("budget", "server")) == "server" else CLIENT_BUDGET).duplicate()
	if limits.has("per_feature_ms"): b.per_feature_ms = int(limits.per_feature_ms)
	if limits.has("total_ms"): b.total_ms = int(limits.total_ms)
	if Config.args.has("bake-ms"): b.total_ms = int(Config.args["bake-ms"])     ## tests: a machine too slow for the budget (0 = the first feature only)
	return b

static func _num(v: Variant, fallback: float) -> float:
	return float(v) if (v is float or v is int) and is_finite(float(v)) else fallback

## Rough number of triangles a recipe may produce along the way (every feature, patterns times their source). A recipe above
## MAX_COST is refused before it is built: this bounds memory without depending on how fast the machine is.
static func cost(recipe: Dictionary) -> int:
	var per := {}
	var running := 0
	var total := 0
	var sketch_pts := {}
	for f: Dictionary in recipe.get("features", []):
		if f.get("sup", false): continue
		var p: Dictionary = f.get("p", {})
		var n := 0
		match str(f.type):
			"box", "wedge": n = 24
			"cylinder", "cone": n = int(_num(p.get("seg"), 32.0)) * 4
			"sphere": n = int(_num(p.get("seg"), 32.0)) * int(_num(p.get("seg"), 32.0))
			"torus": n = int(_num(p.get("seg"), 40.0)) * maxi(6, int(_num(p.get("seg"), 40.0)) / 2) * 2
			"sketch": sketch_pts[int(f.id)] = (p.get("pts", []) as Array).size() + 4
			"extrude": n = 4 * int(sketch_pts.get(int(_num(p.get("sketch"), 0.0)), 8)) + 8
			"revolve": n = int(_num(p.get("seg"), 48.0)) * 2 * int(sketch_pts.get(int(_num(p.get("sketch"), 0.0)), 8))
			"sweep": n = int(_num(p.get("seg"), 24.0)) * 2 * int(sketch_pts.get(int(_num(p.get("sketch"), 0.0)), 8))
			"loft": n = 2 * 12 * 24 * (p.get("sketches", []) as Array).size()
			"hole": n = 200
			"mirror": n = running
			"pattern": n = int(_num(p.get("count"), 3.0)) * int(per.get(int(_num(p.get("src"), 0.0)), 200))
			"round", "bevel": n = (p.get("edges", []) as Array).size() * 200 + running / 2 + 400
			"shell", "offset": n = running * 2 + 400
			"push_pull": n = 50
			"cage":
				var faces := (p.get("faces", []) as Array).size()
				n = faces * int(pow(4.0, clampf(_num(p.get("levels"), 2.0), 0.0, 4.0)))
			"thicken", "patch": n = running + 400
		per[int(f.id)] = n
		running = maxi(running, n) if str(f.type) in ["mirror", "pattern"] else running + n
		total += n
		if total > MAX_COST * 4: return total
	return mini(running + total / 4, MAX_COST * 4)

# --- the recipe as the evaluator wants it ------------------------------------------------------------------------------------
## Splits off a trailing `move` (the placement the wear panel edits): it is applied to the finished mesh, so paint is resolved
## on the shape as it was modelled. Returns {recipe, xf} or an empty dictionary.
static func _split(recipe: Dictionary) -> Dictionary:
	var rec := ForgeSchema.sanitize_recipe({"vars": recipe.get("vars", {}), "mat": recipe.get("mat", 2), "base": recipe.get("base", 0), "features": recipe.get("features", [])})
	if rec.is_empty() or (rec.features as Array).is_empty(): return {}
	var xf := Transform3D.IDENTITY
	var feats: Array = rec.features
	var last := feats.size() - 1
	while last >= 0 and feats[last].sup: last -= 1
	if last >= 0 and feats[last].type == "move":
		var vars: Dictionary = ForgeExpr.resolve(rec.vars).values
		var p: Dictionary = feats[last].p
		var pos := Vector3(); var rot := Vector3(); var sc := Vector3()
		for i in 3:
			pos[i] = clampf(ForgeExpr.eval(p.pos[i], vars), -ForgeSchema.MAX_COORD, ForgeSchema.MAX_COORD)
			rot[i] = clampf(ForgeExpr.eval(p.rot[i], vars), -3600.0, 3600.0)
			sc[i] = clampf(ForgeExpr.eval(p.scale[i], vars), 0.05, 20.0)
		if is_nan(pos.x + pos.y + pos.z + rot.x + rot.y + rot.z + sc.x + sc.y + sc.z): return {"error": "the placement of the shape is not a number"}
		xf = Transform3D(ForgeEval.euler_basis(rot) * Basis.from_scale(sc), pos)
		feats = feats.slice(0, last)
		rec["features"] = feats
	if feats.is_empty(): return {}
	return {"recipe": rec, "xf": xf}

static func _type_of(recipe: Dictionary, id: int) -> String:
	for f: Dictionary in recipe.features: if int(f.id) == id: return str(f.type)
	return "feature"

## A rebuild with fewer segments: `step` 1, 2, 3 scale every `seg` by 0.6, 0.36, 0.22 (never below the schema's minimum) and
## take one subdivision level off cages. Deterministic, so every machine ends on the same shape.
static func coarser(rec: Dictionary, step: int) -> Dictionary:
	var out := rec.duplicate(true)
	var k := pow(0.6, step)
	for f: Dictionary in out.features:
		var spec: Dictionary = ForgeSchema.SPECS.get(f.type, {})
		var p: Dictionary = f.p
		if p.has("seg") and spec.has("seg"): p["seg"] = clampi(int(roundf(float(p.seg) * k)), int(spec.seg[2]), int(spec.seg[3]))
		if f.type == "cage" and p.has("levels"): p["levels"] = maxi(int(p.levels) - 1, 0)
	return out

# --- the bake ------------------------------------------------------------------------------------------------------------------
static func bake_forge(recipe: Dictionary, limits: Dictionary = {}) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	var max_tris := int(limits.get("max_tris", Wardrobe.ITEM_TRIS))
	var sp := _split(recipe)
	if sp.is_empty(): return _fail("the recipe has no shape")
	if sp.has("error"): return _fail(str(sp.error))
	var rec: Dictionary = sp.recipe
	if int(Config.args.get("bake-skew", 0)) > 0: rec = coarser(rec, int(Config.args["bake-skew"]))   ## tests: a machine whose bake differs from the server's
	var xf: Transform3D = sp.xf
	if (rec.features as Array).size() > WardrobeItem.MAX_FEATURES: return _fail("more than %d features" % WardrobeItem.MAX_FEATURES)
	var c := cost(rec)
	if c > MAX_COST: return _fail("too heavy to build: about %d triangles along the way, the limit is %d (use fewer segments or a smaller pattern)" % [c, MAX_COST])
	var b := budget_for(limits)
	var deadline_ms := Time.get_ticks_msec() + int(b.total_ms) * 3
	var built := _build(rec, b)
	if not built.ok: return _fail(built.reason)
	var res: ForgeResult = built.res
	var body: ForgeSolid = res.solid
	var raw_tris := body.tri_count()
	var original := body
	var simplified_from := 0
	var round_i := 0
	while body.tri_count() > max_tris:
		if simplified_from == 0: simplified_from = _mesh_tris(original)   ## counted as the mesh that would be drawn, the number the limit is about
		var s := _simplify(body, max_tris, b)
		if s.tri_count() < body.tri_count(): body = s
		if body.tri_count() <= max_tris: break
		round_i += 1
		if round_i > SIMPLIFY_ROUNDS or Time.get_ticks_msec() > deadline_ms:
			return _fail("%d triangles, the limit is %d, and it could not be simplified further without losing the shape" % [raw_tris, max_tris])
		var rb := _build(coarser(rec, round_i), b)
		if not rb.ok: return _fail(rb.reason)
		res = rb.res; body = res.solid
	var size := body.bounds().size
	if body.volume() < 1e-9 or minf(size.x, minf(size.y, size.z)) < 0.002: return _fail("too thin to be a solid")
	if maxf(size.x, maxf(size.y, size.z)) > 16.0: return _fail("too big: the longest side is %.1f m" % maxf(size.x, maxf(size.y, size.z)))
	return _finish(res, body, xf, recipe, limits, raw_tris, simplified_from, t0)

static func _mesh_tris(body: ForgeSolid) -> int:
	return (body.raw_mesh().get("indices", PackedInt32Array()) as PackedInt32Array).size() / 3

static func _build(rec: Dictionary, b: Dictionary) -> Dictionary:
	var res := ForgeEval.build(rec, {"per_feature_ms": int(b.per_feature_ms), "total_ms": int(b.total_ms), "max_model_tris": MODEL_TRIS})
	if res.truncated: return {"ok": false, "reason": "building %s (the limit is %.1f s)" % [SLOW_MARK, float(b.total_ms) / 1000.0]}
	for id: int in res.errors.keys():
		if "time budget" in str(res.errors[id]):
			return {"ok": false, "reason": "the %s feature %s (more than %d ms for one step; use fewer segments or a smaller pattern)" % [_type_of(rec, id), SLOW_MARK, int(b.per_feature_ms)]}
	if not res.errors.is_empty():
		var id: int = res.errors.keys()[0]
		return {"ok": false, "reason": "the %s feature has a problem: %s" % [_type_of(rec, id), str(res.errors[id]).left(120)]}
	if res.solid == null or not res.solid.is_valid() or res.solid.is_empty(): return {"ok": false, "reason": "the model is empty"}
	return {"ok": true, "res": res}

## Manifold's own simplify with a growing tolerance (from the original shape each time) until the count fits.
static func _simplify(body: ForgeSolid, max_tris: int, b: Dictionary) -> ForgeSolid:
	var size := body.bounds().size
	var longest := maxf(size.x, maxf(size.y, size.z))
	var tol := maxf(longest * 2.0e-4, 1.0e-5)
	var best := body
	while tol <= longest * SIMPLIFY_MAX:
		ForgeSolid.begin_budget(int(b.per_feature_ms) * 2)
		var s := body.simplified(tol)
		ForgeSolid.end_budget()
		if s.is_valid() and not s.is_empty() and s.tri_count() < best.tri_count(): best = s
		if best.tri_count() <= max_tris: break
		tol *= 1.7
	return best

## Colour regions, the mesh in WGeo form, bounds, and the hash.
static func _finish(res: ForgeResult, body: ForgeSolid, xf: Transform3D, recipe: Dictionary, limits: Dictionary, raw_tris: int, simplified_from: int, t0: int) -> Dictionary:
	var patches := body.patches(PATCH_DEG)
	res.solid = body
	var ids := res.patch_ids(patches)
	var used := {}
	for v in ids: used[int(v)] = true
	var pal: Array = used.keys()
	pal.sort()
	var region_of := {}
	for i in pal.size(): region_of[pal[i]] = mini(i, MAX_REGIONS - 1)
	var colours := PackedColorArray()
	for g in ids.size(): colours.append(Color(float(region_of[int(ids[g])]) / 255.0, 0, 0, 1))
	var arr := body.mesh_arrays(PATCH_DEG, colours)
	if arr.is_empty(): return _fail("the shape has no surface")
	var geo := WGeo.new()
	var verts: PackedVector3Array = arr.vertices
	var norms: PackedVector3Array = arr.normals
	var cols: PackedColorArray = arr.colors
	var nb := xf.basis.inverse().transposed()
	for i in verts.size():
		geo.add(xf * verts[i], (nb * norms[i]).normalized(), clampi(int(roundf(cols[i].r * 255.0)), 0, MAX_REGIONS - 1))
	geo.idx = arr.indices
	if xf.basis.determinant() < 0.0:
		for t in geo.idx.size() / 3:
			var k := geo.idx[t * 3 + 1]; geo.idx[t * 3 + 1] = geo.idx[t * 3 + 2]; geo.idx[t * 3 + 2] = k
	var tris := geo.tris()
	if tris > int(limits.get("max_tris", Wardrobe.ITEM_TRIS)): return _fail("%d triangles, the limit is %d" % [tris, int(limits.get("max_tris", Wardrobe.ITEM_TRIS))])
	if tris < 1: return _fail("the shape has no triangles")
	var box := geo.aabb()
	var regions := mini(pal.size(), MAX_REGIONS)
	var volume := body.volume() * absf(xf.basis.determinant())
	var out := {"ok": true, "mesh": null, "geo": geo, "tris": tris, "aabb": box, "regions": regions, "reason": "", "forge": true,
		"palette": pal, "hash": hash_of(tris, regions, box, volume, geo), "raw_tris": raw_tris, "simplified_from": simplified_from,
		"volume": volume, "max_feature_ms": _max_ms(res.timings), "ms": (Time.get_ticks_usec() - t0) / 1000.0, "features": (recipe.get("features", []) as Array).size()}
	return out

## What two machines compare after baking the same recipe: triangle count, region count, bounds to the millimetre and volume to
## ten cubic centimetres. Rounding means tiny floating point differences usually do not matter; when they do, the client takes
## the server's mesh.
static func hash_of(tris: int, regions: int, box: AABB, volume: float, geo: WGeo = null) -> String:
	var q := PackedInt32Array()
	for v: Vector3 in [box.position, box.end]:
		q.append(roundi(v.x * 1000.0)); q.append(roundi(v.y * 1000.0)); q.append(roundi(v.z * 1000.0))
	var base := "%d|%d|%s|%d" % [tris, regions, ",".join(Array(q).map(func(x): return str(x))), roundi(volume * 100000.0)]
	if geo != null: base += "|" + region_digest(geo)
	return base.sha256_text().left(32)

## Which colour region each part of the surface belongs to, as numbers two machines can compare: for every region its surface area
## (to half a square centimetre) and where the middle of that area lies (to a centimetre). Painting that lands on another face on
## one machine gives other numbers, so the hashes differ and the server's mesh is taken.
static func region_digest(geo: WGeo) -> String:
	var area := PackedFloat64Array(); area.resize(MAX_REGIONS)
	var sum := PackedVector3Array(); sum.resize(MAX_REGIONS)
	for t in geo.idx.size() / 3:
		var a := geo.idx[t * 3]; var b := geo.idx[t * 3 + 1]; var c := geo.idx[t * 3 + 2]
		var r := clampi(geo.reg[a], 0, MAX_REGIONS - 1)
		var ar := (geo.v[b] - geo.v[a]).cross(geo.v[c] - geo.v[a]).length() * 0.5
		area[r] += ar
		sum[r] += (geo.v[a] + geo.v[b] + geo.v[c]) / 3.0 * ar
	var parts: Array[String] = []
	for r in MAX_REGIONS:
		if area[r] <= 0.0: continue
		var m: Vector3 = sum[r] / area[r]
		parts.append("%d:%d:%d,%d,%d" % [r, roundi(area[r] * 20000.0), roundi(m.x * 100.0), roundi(m.y * 100.0), roundi(m.z * 100.0)])
	return ";".join(parts)

static func _max_ms(timings: Dictionary) -> float:
	var m := 0.0
	for k: Variant in timings.keys(): m = maxf(m, float(timings[k]))
	return m

# --- mesh as drawn ------------------------------------------------------------------------------------------------------------
## The ArrayMesh of a result painted with `roles` (the item's role names), for the store and previews. Main thread only.
static func mesh_of(r: Dictionary, roles: Array = []) -> ArrayMesh:
	var geo: WGeo = r.get("geo")
	if geo == null: return null
	var painted := WGeo.new()
	painted.append(geo, Transform3D.IDENTITY)
	painted.paint(WardrobeBake.preview_colours({}, roles), 0, 0)
	return CharLook.to_mesh(painted, false)

## A copy of `g` mirrored across the x (right shoulder) or z (waist back) plane, as the catalogue's own items are.
static func mirrored(g: WGeo, axis: String) -> WGeo:
	var out := WGeo.new()
	var s := Vector3(-1, 1, 1) if axis == "x" else Vector3(1, 1, -1)
	out.append(g, Transform3D(Basis.from_scale(s), Vector3.ZERO))
	for t in out.idx.size() / 3:
		var k := out.idx[t * 3 + 1]; out.idx[t * 3 + 1] = out.idx[t * 3 + 2]; out.idx[t * 3 + 2] = k
	return out

# --- compact form for the server to send (positions 16 bits in the bounds, normals 8 bits, regions, 16-bit indices) ------------
static func pack(r: Dictionary) -> PackedByteArray:
	var g: WGeo = r.get("geo")
	if g == null or g.v.size() > MAX_PACK_VERTS: return PackedByteArray()
	var box: AABB = r.aabb
	var raw := PackedByteArray()
	raw.resize(4 + 4 + 4 + 24)
	raw.encode_u32(0, PACK_MAGIC); raw.encode_u32(4, g.v.size()); raw.encode_u32(8, g.idx.size() / 3)
	for i in 3: raw.encode_float(12 + i * 4, box.position[i]); raw.encode_float(24 + i * 4, box.size[i])
	var o := raw.size()
	raw.resize(o + g.v.size() * 10 + g.idx.size() * 2)
	for i in g.v.size():
		for k in 3:
			var q := 0 if box.size[k] < 1e-9 else clampi(roundi((g.v[i][k] - box.position[k]) / box.size[k] * 65535.0), 0, 65535)
			raw.encode_u16(o, q); o += 2
		for k in 3:
			raw.encode_s8(o, clampi(roundi(g.n[i][k] * 127.0), -127, 127)); o += 1
		raw.encode_u8(o, g.reg[i]); o += 1
	for i in g.idx.size(): raw.encode_u16(o, g.idx[i]); o += 2
	var out := PackedByteArray()
	out.resize(4)
	out.encode_u32(0, raw.size())
	out.append_array(raw.compress(FileAccess.COMPRESSION_ZSTD))
	return out

## Reads what pack() wrote. Hostile bytes only ever give {ok: false}.
static func unpack(bytes: PackedByteArray, tri_limit: int) -> Dictionary:
	if bytes.size() < 12 or bytes.size() > 65536: return _fail("the mesh data has the wrong size")
	var raw_size := bytes.decode_u32(0)
	if raw_size < 36 or raw_size > 36 + MAX_PACK_VERTS * 10 + 6 * 2000 * 2: return _fail("the mesh data has the wrong size")
	var raw := bytes.slice(4).decompress(raw_size, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != raw_size or raw.decode_u32(0) != PACK_MAGIC: return _fail("the mesh data is damaged")
	var nv := raw.decode_u32(4)
	var nt := raw.decode_u32(8)
	if nv < 3 or nv > MAX_PACK_VERTS or nt < 1 or nt > tri_limit or raw.size() != 36 + nv * 10 + nt * 6: return _fail("the mesh data does not fit its header")
	var lo := Vector3(); var sz := Vector3()
	for i in 3:
		lo[i] = raw.decode_float(12 + i * 4); sz[i] = raw.decode_float(24 + i * 4)
		if not is_finite(lo[i]) or not is_finite(sz[i]) or sz[i] < 0.0 or absf(lo[i]) > 100.0 or sz[i] > 100.0: return _fail("the mesh data is out of range")
	var geo := WGeo.new()
	var o := 36
	for i in nv:
		var p := Vector3()
		for k in 3: p[k] = lo[k] + sz[k] * float(raw.decode_u16(o)) / 65535.0; o += 2
		var n := Vector3()
		for k in 3: n[k] = float(raw.decode_s8(o)) / 127.0; o += 1
		var reg := raw.decode_u8(o); o += 1
		if reg >= MAX_REGIONS: return _fail("the mesh data names a colour region that does not exist")
		geo.add(p, n.normalized() if n.length() > 0.01 else Vector3.UP, reg)
	for i in nt * 3:
		var ix := raw.decode_u16(o); o += 2
		if ix >= nv: return _fail("the mesh data points past its vertices")
		geo.idx.append(ix)
	var box := geo.aabb()
	var regions := 0
	for r in geo.reg: regions = maxi(regions, r + 1)
	return {"ok": true, "mesh": null, "geo": geo, "tris": nt, "aabb": box, "regions": regions, "reason": "", "forge": true, "hash": "", "source": "server"}

# --- shape signature for block lists ---------------------------------------------------------------------------------------
## 16x16x16 occupancy (512 bytes) of the baked mesh in the same frame as ItemMesh.occupancy: fitted to the item's own bounds with one
## scale, so moving or resizing it as a whole changes nothing. Filled by casting a ray along z through the middle of each column.
static func occupancy(geo: WGeo) -> PackedByteArray:
	var grid := ItemMesh.GRID
	var out := PackedByteArray(); out.resize(grid * grid * grid / 8)
	if geo == null or geo.v.is_empty(): return out
	var box := geo.aabb()
	var span := maxf(box.size.x, maxf(box.size.y, box.size.z))
	if not span > 0.0001: return out
	var cell := span / (grid - 1)
	var origin := box.get_center() - Vector3.ONE * cell * ((grid - 1) * 0.5)
	var hits: Array = []     ## per column, a plain Array of z values (Packed arrays are copied on every cast)
	hits.resize(grid * grid)
	for i in hits.size(): hits[i] = []
	for t in geo.idx.size() / 3:
		var a := geo.v[geo.idx[t * 3]]; var b := geo.v[geo.idx[t * 3 + 1]]; var c := geo.v[geo.idx[t * 3 + 2]]
		var x0 := maxi(0, int(floorf((minf(a.x, minf(b.x, c.x)) - origin.x) / cell - 0.5)))
		var x1 := mini(grid - 1, int(ceilf((maxf(a.x, maxf(b.x, c.x)) - origin.x) / cell - 0.5)))
		var y0 := maxi(0, int(floorf((minf(a.y, minf(b.y, c.y)) - origin.y) / cell - 0.5)))
		var y1 := mini(grid - 1, int(ceilf((maxf(a.y, maxf(b.y, c.y)) - origin.y) / cell - 0.5)))
		var det := (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
		if absf(det) < 1e-12: continue
		for ix in range(x0, x1 + 1):
			for iy in range(y0, y1 + 1):
				var px := origin.x + (ix + 0.5 + 0.0137) * cell     # a hair off the cell middle so a ray never runs along a shared edge
				var py := origin.y + (iy + 0.5 + 0.0213) * cell
				var u := ((px - a.x) * (c.y - a.y) - (py - a.y) * (c.x - a.x)) / det
				var v := ((b.x - a.x) * (py - a.y) - (b.y - a.y) * (px - a.x)) / det
				if u < 0.0 or v < 0.0 or u + v > 1.0: continue
				(hits[ix * grid + iy] as Array).append(a.z + u * (b.z - a.z) + v * (c.z - a.z))
	for ix in grid:
		for iy in grid:
			var sorted: Array = hits[ix * grid + iy]
			if sorted.size() < 2: continue
			sorted.sort()
			for k in range(0, sorted.size() - 1, 2):
				var z0 := maxi(0, int(floorf((sorted[k] - origin.z) / cell - 0.5)) + 1)
				var z1 := mini(grid - 1, int(floorf((sorted[k + 1] - origin.z) / cell - 0.5)))
				for iz in range(z0, z1 + 1):
					var bit := (ix * grid + iy) * grid + iz
					out[bit >> 3] |= 1 << (bit & 7)
	for p in geo.v:
		var q := ((p - origin) / cell).round().clamp(Vector3.ZERO, Vector3.ONE * (grid - 1))
		var bit := (int(q.x) * grid + int(q.y)) * grid + int(q.z)
		out[bit >> 3] |= 1 << (bit & 7)
	return out

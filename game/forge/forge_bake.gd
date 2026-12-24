class_name ForgeBake
extends RefCounted
## "Make it real": turns a recipe into a custom prop definition (visual mesh with a lower detail level, convex hulls, mass).
## Pure computation; the server runs it on a worker thread and the result goes into Registry through ForgeManager.
const MAX_TRIS := 20000
const MAX_DIM := 8.0
const MAX_HULLS := 8
const MAX_HULL_VERTS := 32
const MIN_MASS := 0.2
const MAX_MASS := 5000.0
const MAX_MESH_BYTES := 262144

## opts: max_tris, max_dim, max_hulls, budget (ForgeEval opts), hull_ms, author (peer id), author_name, cache
## Returns {ok, err, def, mesh (zstd), lod (zstd), ids, res}. `def` is shaped like a props.json entry plus forge fields.
static func bake(recipe: Dictionary, opts := {}) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	var res := ForgeEval.build(recipe, opts.get("eval", ForgeEval.SERVER))
	if not res.errors.is_empty():
		var first = res.errors.values()[0]
		return _fail("a feature has a problem: %s" % first, res)
	if not res.ok(): return _fail("the model is empty", res)
	return bake_solid(res.solid, recipe, res, opts, t0)

## The second half of a bake, shared with imported files: limits, centring, mass, hulls, mesh.
static func bake_solid(body: ForgeSolid, recipe: Dictionary, res: ForgeResult, opts: Dictionary, start_us := 0) -> Dictionary:
	var t0 := start_us if start_us != 0 else Time.get_ticks_usec()
	var bb := body.bounds()
	var max_dim: float = opts.get("max_dim", MAX_DIM)
	if maxf(bb.size.x, maxf(bb.size.y, bb.size.z)) > max_dim: return _fail("too big: the longest side is %.1f m, the limit is %.1f m" % [maxf(bb.size.x, maxf(bb.size.y, bb.size.z)), max_dim], res)
	if body.volume() < 1e-7 or minf(bb.size.x, minf(bb.size.y, bb.size.z)) < 0.002: return _fail("too thin to be a solid", res)
	var max_tris: int = opts.get("max_tris", MAX_TRIS)
	if body.tri_count() > max_tris:
		body = body.decimated(max_tris)
		if not body.is_valid() or body.tri_count() > max_tris: return _fail("too detailed: %d triangles after simplifying, the limit is %d" % [body.tri_count(), max_tris], res)
	var centre := bb.get_center()
	var shifted := body.transformed(Transform3D(Basis.IDENTITY, -centre))
	if not shifted.is_valid(): return _fail(shifted.get_error(), res)
	var mat: int = int(recipe.get("mat", 2))
	var density: float = ForgeSchema.MATERIALS[mat].density
	var mp := shifted.mass_properties(density)
	if mp.is_empty() or mp.mass <= 0.0: return _fail("could not compute the mass", res)
	var mass := clampf(mp.mass, MIN_MASS, MAX_MASS)
	var size := bb.size
	var maxd := maxf(size.x, maxf(size.y, size.z))
	var coll: String = recipe.get("coll", "auto")
	var hulls := _hulls(shifted, coll, size, maxd, opts)
	if hulls.is_empty(): return _fail("could not build collision shapes", res)
	var mesh := shifted.pack_mesh()
	var lod_solid := shifted.decimated(maxi(300, shifted.tri_count() / 4)) if shifted.tri_count() > 1200 else shifted
	var lod := lod_solid.pack_mesh() if lod_solid.is_valid() else mesh
	var mz := mesh.compress(FileAccess.COMPRESSION_ZSTD)
	if mz.size() > MAX_MESH_BYTES: return _fail("the baked mesh is too large (%d KB)" % (mz.size() / 1024), res)
	var patches := shifted.patches(ForgeEval.PATCH_DEG)
	var ids := _ids_for(res, patches, shifted, centre)
	var parts := ForgeParts.resolve(res, shifted, patches, centre) if not res.tags.is_empty() else {"ok": true, "err": "", "list": []}
	if not parts.ok: return _fail(parts.err, res)
	var def_hash := (JSON.stringify(recipe) + str(mz.size()) + str(shifted.content_hash())).sha256_text()
	var id := "forge_" + def_hash.substr(0, 12)
	var flat: Array = []
	for h: PackedVector3Array in hulls:
		var a := []
		for v in h: a.append_array([snappedf(v.x, 0.0001), snappedf(v.y, 0.0001), snappedf(v.z, 0.0001)])
		flat.append(a)
	var def := {"id": id, "name": opts.get("name", "Forged object"), "cat": "Forge", "forge": "object", "scale": 1.0, "center": [0.0, 0.0, 0.0],
		"size": [size.x, size.y, size.z], "mass": snappedf(mass, 0.001), "hulls": flat, "mat": mat, "tris": shifted.tri_count(),
		"volume": snappedf(mp.volume, 0.000001), "com": [mp.com.x, mp.com.y, mp.com.z], "author": int(opts.get("author", 0)),
		"author_name": opts.get("author_name", ""), "created": int(Time.get_unix_time_from_system()), "hash": def_hash.substr(0, 16),
		"mesh_size": mz.size(), "mesh_raw": mesh.size()}
	if not (parts.list as Array).is_empty(): def["parts"] = parts.list
	return {"ok": true, "err": "", "def": def, "mesh": mz, "lod": lod.compress(FileAccess.COMPRESSION_ZSTD), "ids": ids, "res": res, "recipe": recipe,
		"ms": (Time.get_ticks_usec() - t0) / 1000.0}

static func _fail(msg: String, res: ForgeResult) -> Dictionary:
	return {"ok": false, "err": msg, "def": {}, "res": res}

## Colours are resolved against the shape before it was centred, then indexed by patch of the centred (identical) shape.
static func _ids_for(res: ForgeResult, _patches: Dictionary, shifted: ForgeSolid, _centre: Vector3) -> PackedByteArray:
	if res.paints.is_empty():
		var n: int = _patches.get("count", 0)
		var ids := PackedByteArray(); ids.resize(n); ids.fill(res.base)
		return ids
	var shifted_res := ForgeResult.new()
	shifted_res.solid = shifted; shifted_res.base = res.base; shifted_res.mat = res.mat
	for d in res.paints:
		var r: Dictionary = d.ref.duplicate(true)
		if r.has("c"): r.c = [r.c[0] - _centre.x, r.c[1] - _centre.y, r.c[2] - _centre.z]
		shifted_res.paints.append({"ref": r, "c": d.c})
	return shifted_res.patch_ids(_patches)

static func _box_points(size: Vector3) -> PackedVector3Array:
	var h := size * 0.5
	var out := PackedVector3Array()
	for x in [-1, 1]: for y in [-1, 1]: for z in [-1, 1]: out.append(Vector3(h.x * x, h.y * y, h.z * z))
	return out

static func _hulls(shifted: ForgeSolid, coll: String, size: Vector3, maxd: float, opts: Dictionary) -> Array:
	var out: Array = []
	match coll:
		"box": out.append(_box_points(size))
		"sphere":
			var r := (size.x + size.y + size.z) / 6.0
			var s := ForgeSolid.sphere(r, 16)
			for h in s.convex_hulls(1, 32, 1000, 100): out.append(h)
		"cylinder":
			var c := ForgeSolid.cylinder(size.y, minf(size.x, size.z) * 0.5, -1.0, 24, true)
			var pts := PackedVector3Array()
			for v in c.raw_mesh().vertices: pts.append(Vector3(v.x, v.z, v.y))
			out.append(pts)
	if not out.is_empty(): return out
	var max_hulls: int = opts.get("max_hulls", MAX_HULLS) if maxd >= 0.3 else 1
	var res_vox := 40000 if maxd >= 0.3 else 8000
	for h in shifted.convex_hulls(max_hulls, MAX_HULL_VERTS, res_vox, int(opts.get("hull_ms", 4000))): out.append(h)
	return out

## Registers a baked result's binary parts so visuals can show it (server and client).
static func store(def: Dictionary, mesh_z: PackedByteArray, ids: PackedByteArray) -> void:
	var raw := mesh_z.decompress(int(def.mesh_raw), FileAccess.COMPRESSION_ZSTD)
	ForgeStore.put(def.id, {"mesh": raw, "ids": ids, "mat": def.mat})

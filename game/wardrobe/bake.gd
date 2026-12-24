class_name WardrobeBake
extends RefCounted
## Turns an item recipe into a mesh and checks it against the rules. The built-in baker handles recipes made of box, cylinder,
## cone and sphere features and a final `move`; the Forge replaces it through Wardrobe.set_baker for everything else.
const BUDGET_MSEC := 2000
const SAMPLE_TYPES := ["box", "cylinder", "cone", "sphere"]

## Returns {ok, mesh, geo, tris, aabb, regions, reason}. Never trusts the recipe: numbers are clamped, unknown parts refused.
## The geometry is built by WGeo, the same code that draws the characters, so what the server counts is what players see.
static func bake_sample(recipe: Dictionary, limits: Dictionary = {}) -> Dictionary:
	var s := shapes_of(recipe, int(limits.get("max_tris", Wardrobe.ITEM_TRIS)))
	if not s.ok: return s
	var geo := WGeo.new()
	for sh: Dictionary in s.shapes: geo.add_prim(prim_of(sh), 0)
	var tris := geo.tris()
	var max_tris := int(limits.get("max_tris", Wardrobe.ITEM_TRIS))
	if tris > max_tris: return _fail("%d triangles, the limit is %d" % [tris, max_tris])
	if tris < 1: return _fail("the shape has no triangles")
	var with_mesh: bool = limits.get("mesh", not Config.is_dedicated())
	var mesh: ArrayMesh = null
	if with_mesh:
		var painted := WGeo.new()
		painted.append(geo, Transform3D.IDENTITY)
		painted.paint(preview_colours(recipe, limits.get("roles", [])), 0, 0)
		mesh = CharLook.to_mesh(painted, false)
	return {"ok": true, "mesh": mesh, "geo": geo, "tris": tris, "aabb": geo.aabb(), "regions": int(s.regions), "reason": ""}

## The drawable shapes of a recipe with the final `move` already applied: {ok, shapes, regions, reason}. Each shape is
## {prim: box|cyl|cone|sphere, pos, size, rot (degrees), region}.
static func shapes_of(recipe: Dictionary, _max_tris := 0) -> Dictionary:
	var t0 := Time.get_ticks_msec()
	var feats: Variant = recipe.get("features")
	if not feats is Array or (feats as Array).is_empty(): return _fail("the recipe has no features")
	var shapes: Array = []
	var move := Transform3D.IDENTITY
	for fv in feats:
		if not fv is Dictionary: return _fail("a feature is not valid")
		var f: Dictionary = fv
		var sup: Variant = f.get("sup", false)
		if sup is bool and sup: continue
		var type := str(f.get("type", ""))
		var p: Variant = f.get("p", {})
		if not p is Dictionary: return _fail("feature '%s' has no parameters" % type)
		if type == "move":
			move = _move_of(p)
			continue
		if type not in SAMPLE_TYPES: return _fail("the built-in baker cannot do '%s' features; the Forge can" % type.left(16))
		var op: Variant = p.get("op", "add")
		if not (op is String and op == "add"): return _fail("only 'add' is supported by the built-in baker")
		var size := _v3(p.get("size"), Vector3.ONE * 0.5, 0.004, 16.0)
		shapes.append({"prim": {"box": "box", "cylinder": "cyl", "cone": "cone", "sphere": "sphere"}[type],
			"pos": _v3(p.get("pos"), Vector3.ZERO, -16.0, 16.0), "size": size, "rot": _v3(p.get("rot"), Vector3.ZERO, -360.0, 360.0),
			"region": clampi(_int_of(p.get("c", 1), 1) - 1, 0, Wardrobe.ITEM_REGIONS - 1)})
		if Time.get_ticks_msec() - t0 > BUDGET_MSEC: return _fail("baking took too long")
	if shapes.is_empty(): return _fail("nothing to show")
	if not move.is_equal_approx(Transform3D.IDENTITY): shapes = _apply_move(shapes, move)
	var regions := 1
	for sh: Dictionary in shapes: regions = maxi(regions, int(sh.region) + 1)
	return {"ok": true, "shapes": shapes, "regions": regions, "reason": ""}

## One shape as a WGeo primitive (a cone is a cylinder that narrows to a point).
static func prim_of(sh: Dictionary) -> Dictionary:
	var kind := str(sh.prim)
	var d := {"p": [sh.pos.x, sh.pos.y, sh.pos.z], "s": [sh.size.x, sh.size.y, sh.size.z], "r": [sh.rot.x, sh.rot.y, sh.rot.z], "c": int(sh.region), "n": 12}
	match kind:
		"box": d["t"] = "box"
		"sphere": d["t"] = "sph"
		"cone": d["t"] = "cyl"; d["tp"] = 0.0
		_: d["t"] = "cyl"
	return d

## Region colours for a preview that has no outfit: the item's own roles in a neutral palette.
static func preview_colours(recipe: Dictionary, roles: Array = []) -> Dictionary:
	var out := {}
	var names: Array = roles if not roles.is_empty() else ["main", "second", "trim"]
	var defaults := {"skin": 3, "hair": 14, "main": 49, "second": 24, "trim": 26, "team": 56}
	for i in Wardrobe.ITEM_REGIONS:
		out[i] = WardrobePalette.color(int(defaults.get(str(names[mini(i, names.size() - 1)]), 49)))
	out[WGeo.REG_SKIN] = WardrobePalette.color(3); out[WGeo.REG_HAIR] = WardrobePalette.color(14); out[WGeo.REG_TEAM] = WardrobePalette.color(56)
	return out

static func _apply_move(shapes: Array, move: Transform3D) -> Array:
	var out: Array = []
	for s: Dictionary in shapes:
		var o := s.duplicate()
		var local := Transform3D(Basis.from_euler(Vector3(deg_to_rad(s.rot.x), deg_to_rad(s.rot.y), deg_to_rad(s.rot.z))), s.pos)
		var g := move * local
		o.pos = g.origin
		var sc := g.basis.get_scale()
		o.size = (s.size as Vector3) * sc
		o.rot = (g.basis.orthonormalized().get_euler() * 180.0 / PI)
		out.append(o)
	return out

static func _move_of(p: Dictionary) -> Transform3D:
	var pos := _v3(p.get("pos"), Vector3.ZERO, -4.0, 4.0)
	var rot := _v3(p.get("rot"), Vector3.ZERO, -360.0, 360.0)
	var sc := _v3(p.get("scale"), Vector3.ONE, 0.05, 20.0)
	return Transform3D(Basis.from_euler(Vector3(deg_to_rad(rot.x), deg_to_rad(rot.y), deg_to_rad(rot.z))).scaled(sc), pos)

static func _int_of(v: Variant, fallback: int) -> int:
	if (v is int) or (v is float and is_finite(v)): return int(v)
	return fallback

static func _v3(v: Variant, fallback: Vector3, lo: float, hi: float) -> Vector3:
	if not v is Array or (v as Array).size() != 3: return fallback
	var out := Vector3()
	for i in 3:
		var x: Variant = v[i]
		if not (x is float or x is int) or not is_finite(float(x)): return fallback
		out[i] = clampf(float(x), lo, hi)
	return out

static func _fail(reason: String) -> Dictionary:
	return {"ok": false, "mesh": null, "geo": null, "shapes": [], "tris": 0, "aabb": AABB(), "regions": 0, "reason": reason}

## Full check of a player-made item. `box_scale` shrinks the size boxes (team modes use 0.6 for back and shoulders).
## Returns {ok, reason, tris, aabb, mesh, regions}; the reason names the check that failed.
static func validate_item(item: Dictionary, box_scale := 1.0) -> Dictionary:
	var why := []
	var clean := WardrobeItem.sanitize(item, why)
	if clean.is_empty(): return _fail(str(why[0]) if not why.is_empty() else "not an item")
	var r := Wardrobe.bake(clean.recipe, {"max_tris": Wardrobe.ITEM_TRIS})
	if not r.get("ok", false): return _fail(str(r.get("reason", "could not be built")))
	var box: AABB = r.aabb
	var point: String = clean.point
	var limit: Vector3 = (Wardrobe.BOX[point] as Vector3) * box_scale
	var half := limit * 0.5
	var lo := box.position; var hi := box.end
	var tol := 0.005
	if lo.x < -half.x - tol or hi.x > half.x + tol or lo.y < -half.y - tol or hi.y > half.y + tol or lo.z < -half.z - tol or hi.z > half.z + tol:
		return _fail("too big for the %s box (%.2f x %.2f x %.2f m): the item needs %.2f x %.2f x %.2f m around the point" % [
			Wardrobe.POINT_TITLES[point].to_lower(), limit.x, limit.y, limit.z, maxf(-lo.x, hi.x) * 2.0, maxf(-lo.y, hi.y) * 2.0, maxf(-lo.z, hi.z) * 2.0])
	r["reason"] = ""
	return r

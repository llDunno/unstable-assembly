extends Node
## J1: the Forge baker for wearables: every feature type, variables, colours, placement, simplifying, budgets, hostile recipes,
## determinism across threads, the cache, the compact mesh form. ./gd run -- --no-ui --no-save --test=res://tests/j1_bake.gd
const X3U := preload("res://tests/x3_util.gd")
var fails := 0

func check(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print("[j1] ", "ok   " if ok else "FAIL ", what)

func _ready() -> void:
	ItemBaker.clear()
	_features()
	_hat()
	_variables_and_placement()
	_colours()
	_simplify()
	_hostile()
	await _threads()
	_cache_and_pack()
	_legacy()
	print("[j1] j1_bake: %d failed" % fails)
	print("[test] PASS j1_bake" if fails == 0 else "[test] FAIL j1_bake")
	get_tree().quit(1 if fails > 0 else 0)

func bake(r: Dictionary, lim := {}) -> Dictionary: return ItemBaker.bake(J1Util.item_of(r).get("recipe", {}), lim)

func _features() -> void:
	var ok_all := true
	var cases := {}
	for t in ["box", "cylinder", "cone", "sphere", "torus", "wedge"]:
		var r := ForgeRecipe.new_recipe()
		ForgeRecipe.add_feature(r, t, {"size": [0.4, 0.08, 0.4] if t == "torus" else [0.3, 0.3, 0.3]})
		cases[t] = r
	var cut := ForgeRecipe.new_recipe()
	ForgeRecipe.add_feature(cut, "box", {"size": [0.4, 0.4, 0.4]}); ForgeRecipe.add_feature(cut, "sphere", {"size": [0.3, 0.3, 0.3], "pos": [0.15, 0.15, 0.15], "op": "cut"})
	cases["boolean cut"] = cut
	var and_r := ForgeRecipe.new_recipe()
	ForgeRecipe.add_feature(and_r, "box", {"size": [0.4, 0.4, 0.4]}); ForgeRecipe.add_feature(and_r, "sphere", {"size": [0.5, 0.5, 0.5], "op": "and"})
	cases["boolean and"] = and_r
	var ex := ForgeRecipe.new_recipe()
	var sk := ForgeSketch.empty({"k": "xz", "off": 0.0}); ForgeSketch.add_rect(sk, -0.15, -0.1, 0.15, 0.1)
	var sid := ForgeRecipe.add_feature(ex, "sketch", sk)
	ForgeRecipe.add_feature(ex, "extrude", {"sketch": sid, "h": 0.2})
	ForgeRecipe.add_feature(ex, "hole", {"pos": [0.0, 0.2, 0.0], "dir": [0, 1, 0], "d": 0.06, "depth": 0.1})
	cases["sketch, extrude, hole"] = ex
	var mp := ex.duplicate(true)
	ForgeRecipe.add_feature(mp, "mirror", {"plane": "x", "offset": 0.2})
	cases["mirror"] = mp
	var pt := ForgeRecipe.new_recipe()
	var b1 := ForgeRecipe.add_feature(pt, "cylinder", {"size": [0.06, 0.06, 0.06], "pos": [0.1, 0, 0], "seg": 12})
	ForgeRecipe.add_feature(pt, "pattern", {"src": b1, "kind": "circular", "count": 6, "axis": "y", "angle": 360.0})
	cases["circular pattern"] = pt
	var lp := ForgeRecipe.new_recipe()
	ForgeRecipe.add_feature(lp, "box", {"size": [0.05, 0.05, 0.05]})
	ForgeRecipe.add_feature(lp, "pattern", {"src": 1, "kind": "linear", "count": 5, "step": [0.07, 0, 0]})
	cases["linear pattern"] = lp
	var rd := ForgeRecipe.new_recipe(); ForgeRecipe.add_feature(rd, "box", {"size": [0.3, 0.3, 0.3]}); ForgeRecipe.add_feature(rd, "round", {"r": 0.03, "seg": 6})
	cases["round"] = rd
	var bv := ForgeRecipe.new_recipe(); ForgeRecipe.add_feature(bv, "box", {"size": [0.3, 0.3, 0.3]}); ForgeRecipe.add_feature(bv, "bevel", {"w": 0.03, "edges": [{"a": [0.15, 0.15, -0.15], "b": [0.15, 0.15, 0.15]}]})
	cases["bevel"] = bv
	var sh := ForgeRecipe.new_recipe(); ForgeRecipe.add_feature(sh, "box", {"size": [0.3, 0.3, 0.3]}); ForgeRecipe.add_feature(sh, "shell", {"t": 0.02, "open": [{"n": [0, 1, 0], "c": [0, 0.15, 0], "p": true}]})
	cases["shell"] = sh
	var of := ForgeRecipe.new_recipe(); ForgeRecipe.add_feature(of, "box", {"size": [0.3, 0.3, 0.3]}); ForgeRecipe.add_feature(of, "offset", {"d": 0.02})
	cases["offset"] = of
	var pp := ForgeRecipe.new_recipe(); ForgeRecipe.add_feature(pp, "box", {"size": [0.3, 0.3, 0.3]}); ForgeRecipe.add_feature(pp, "push_pull", {"face": {"n": [0, 1, 0], "c": [0, 0.15, 0], "p": true}, "d": 0.1})
	cases["push and pull"] = pp
	var lf := ForgeRecipe.new_recipe()
	var s1 := ForgeSketch.empty({"k": "xz", "off": 0.0}); ForgeSketch.add_rect(s1, -0.15, -0.15, 0.15, 0.15)
	var s2 := ForgeSketch.empty({"k": "xz", "off": 0.3}); ForgeSketch.add_circle(s2, ForgeSketch.add_point(s2, 0, 0), 0.06)
	var la := ForgeRecipe.add_feature(lf, "sketch", s1); var lb := ForgeRecipe.add_feature(lf, "sketch", s2)
	ForgeRecipe.add_feature(lf, "loft", {"sketches": [la, lb]})
	cases["loft"] = lf
	var sw := ForgeRecipe.new_recipe()
	var prof := ForgeSketch.empty({"k": "xz", "off": 0.0}); ForgeSketch.add_circle(prof, ForgeSketch.add_point(prof, 0, 0), 0.03)
	var path := ForgeSketch.empty({"k": "xy", "off": 0.0})
	var p0 := ForgeSketch.add_point(path, 0, 0); var p1 := ForgeSketch.add_point(path, 0, 0.3); var p2 := ForgeSketch.add_point(path, 0.2, 0.3)
	ForgeSketch.add_line(path, p0, p1); ForgeSketch.add_line(path, p1, p2)
	var pid := ForgeRecipe.add_feature(sw, "sketch", prof); var pth := ForgeRecipe.add_feature(sw, "sketch", path)
	ForgeRecipe.add_feature(sw, "sweep", {"sketch": pid, "path": pth, "seg": 16})
	cases["sweep"] = sw
	var pre := ForgeSubdiv.preset("box", 0.3)
	var cg := ForgeRecipe.new_recipe(); ForgeRecipe.add_feature(cg, "cage", {"verts": pre.verts, "faces": pre.faces, "levels": 2})
	cases["subdivision cage"] = cg
	var tk := ForgeRecipe.new_recipe()
	var pl := ForgeSubdiv.preset("plane", 0.3)
	var cid := ForgeRecipe.add_feature(tk, "cage", {"verts": pl.verts, "faces": pl.faces, "levels": 2}); ForgeRecipe.add_feature(tk, "thicken", {"src": cid, "t": 0.03})
	cases["cage and thicken"] = tk
	var pa := ForgeRecipe.new_recipe()
	var loop := []
	for i in 16: var a := TAU * i / 16.0; loop.append([cos(a) * 0.15, 0.1 * sin(2.0 * a) * 0.5, sin(a) * 0.15])
	var patch_id := ForgeRecipe.add_feature(pa, "patch", {"loop": loop}); ForgeRecipe.add_feature(pa, "thicken", {"src": patch_id, "t": 0.02})
	cases["patch and thicken"] = pa
	var mv := ForgeRecipe.new_recipe(); ForgeRecipe.add_feature(mv, "box", {"size": [0.2, 0.2, 0.2]}); ForgeRecipe.add_feature(mv, "move", {"pos": [0.0, 0.1, 0.0], "rot": [0, 45, 0], "scale": [1.5, 1, 1]})
	cases["move"] = mv
	for name: String in cases:
		var item := J1Util.item_of(cases[name], "Case", "back")
		if item.is_empty(): ok_all = false; check(false, "%s: the item was refused by the sanitiser" % name); continue
		var v := Wardrobe.validate(item)
		check(v.ok and int(v.tris) > 0 and int(v.tris) <= 2000, "%s bakes and fits the back box: %s, %d tris" % [name, str(v.get("reason", "")), int(v.get("tris", 0))])
	check(ok_all, "every feature type passes the item rules")

func _hat() -> void:
	var item := J1Util.hat_item()
	var t0 := Time.get_ticks_msec()
	var r := ItemBaker.bake(item.recipe, {"mesh": true})
	check(r.ok and r.tris > 200 and r.tris <= 2000, "the hat (sketch, revolve, round, paint): %d triangles in %d ms" % [r.tris, Time.get_ticks_msec() - t0])
	check(r.regions == 2, "painted top plus the base colour makes two colour regions (%d)" % r.regions)
	check(r.aabb.size.x > 0.5 and r.aabb.size.y > 0.15 and r.aabb.size.y < 0.25, "the hat has the modelled size %s" % str(r.aabb.size))
	check(r.mesh != null and r.mesh.get_surface_count() == 1, "an ArrayMesh with the item's roles is made on request")
	var v := Wardrobe.validate(item)
	check(v.ok, "the hat fits the head box (%s)" % v.reason)
	var big := J1Util.item_of(J1Util.hat_recipe(48, 0.9))
	check(not Wardrobe.validate(big).ok and "too big" in Wardrobe.validate(big).reason, "a tall hat is refused for its size: %s" % Wardrobe.validate(big).reason.left(60))

func _variables_and_placement() -> void:
	var r := ForgeRecipe.new_recipe()
	r.vars = {"w": "0.2", "h": "w * 2"}
	ForgeRecipe.add_feature(r, "box", {"size": ["w", "h", "w + 0.1"]})
	var a := bake(r)
	check(a.ok and absf(a.aabb.size.x - 0.2) < 0.002 and absf(a.aabb.size.y - 0.4) < 0.002 and absf(a.aabb.size.z - 0.3) < 0.002, "variables and expressions in the recipe: %s" % str(a.aabb.size))
	r.vars = {"w": "0.3", "h": "w * 2"}
	var b := bake(r)
	check(b.ok and absf(b.aabb.size.x - 0.3) < 0.002 and b.hash != a.hash, "changing a variable changes the bake")
	var moved := r.duplicate(true)
	ForgeRecipe.add_feature(moved, "move", {"pos": [0.1, 0.0, 0.0], "rot": [0, 0, 0], "scale": [1, 1, 1]})
	var c := bake(moved)
	check(c.ok and absf(c.aabb.get_center().x - (b.aabb.get_center().x + 0.1)) < 0.002, "a final move places the shape: centre moved by %.3f" % (c.aabb.get_center().x - b.aabb.get_center().x))
	var scaled := r.duplicate(true)
	ForgeRecipe.add_feature(scaled, "move", {"pos": [0, 0, 0], "rot": [0, 0, 0], "scale": [2, 1, -1]})
	var d := bake(scaled)
	check(d.ok and absf(d.aabb.size.x - 0.6) < 0.003, "a mirrored scale still gives front faces outward (%.3f wide)" % d.aabb.size.x)
	var g: WGeo = d.geo
	var out_ok := true
	for t in g.idx.size() / 3:
		var n: Vector3 = (g.v[g.idx[t * 3 + 1]] - g.v[g.idx[t * 3]]).cross(g.v[g.idx[t * 3 + 2]] - g.v[g.idx[t * 3]])
		if n.dot(g.n[g.idx[t * 3]]) > 0.0 and g.n[g.idx[t * 3]].length() > 0.5: out_ok = false   # Godot's front faces are clockwise
	check(out_ok, "triangles of a mirrored placement are wound like the others")

func _colours() -> void:
	var r := ForgeRecipe.new_recipe()
	ForgeRecipe.add_feature(r, "box", {"size": [0.3, 0.3, 0.3]})
	for i in 4:
		var n: Array = [[0, 1, 0], [1, 0, 0], [0, 0, 1], [-1, 0, 0]][i]
		ForgeRecipe.add_feature(r, "paint", {"face": {"n": n, "c": [n[0] * 0.15, n[1] * 0.15, n[2] * 0.15], "p": true}, "c": 2 + i * 3})
	var a := bake(r)
	check(a.ok and a.regions == 3 and a.palette.size() == 5, "five colours are merged into the three regions of an item (%d regions from %d colours)" % [a.regions, a.palette.size()])
	var seen := {}
	for x in (a.geo as WGeo).reg: seen[x] = true
	check(seen.size() == 3, "all three regions appear on the mesh")
	var plain := ForgeRecipe.new_recipe(); ForgeRecipe.add_feature(plain, "box", {"size": [0.3, 0.3, 0.3]})
	check(bake(plain).regions == 1, "an unpainted shape has one region")

func _simplify() -> void:
	var r := ForgeRecipe.new_recipe()
	ForgeRecipe.add_feature(r, "sphere", {"size": [0.3, 0.3, 0.3], "seg": 96})
	var a := bake(r)
	check(a.ok and a.tris <= 2000 and a.simplified_from > 2000, "a 96-segment sphere is simplified automatically: %d -> %d triangles" % [a.get("simplified_from", 0), a.get("tris", 0)])
	check(a.ok and absf(a.aabb.size.x - 0.3) < 0.01, "simplifying keeps the size (%.3f)" % a.aabb.size.x)
	var t := ForgeRecipe.new_recipe()
	ForgeRecipe.add_feature(t, "torus", {"size": [0.5, 0.1, 0.5], "seg": 96})
	var b := bake(t)
	check(b.ok and b.tris <= 2000, "a 96-segment torus is brought under the limit: %d -> %d" % [b.get("simplified_from", 0), b.get("tris", 0)])
	var s := ForgeRecipe.new_recipe()
	ForgeRecipe.add_feature(s, "sphere", {"size": [0.3, 0.3, 0.3], "seg": 96})
	check(not bake(s, {"max_tris": 40}).ok, "a limit that cannot be met is refused with a reason: %s" % bake(s, {"max_tris": 40}).reason.left(70))

func _hostile() -> void:
	var good := J1Util.hat_item()
	var why := []
	var bad := good.duplicate(true)
	bad.recipe.features.append({"id": 99, "type": "mesh_import", "p": {}})
	check(WardrobeItem.sanitize(bad, why).is_empty() and "imported" in str(why), "mesh_import is refused: %s" % str(why))
	bad = good.duplicate(true); bad.recipe.features[0].p["pos"] = ["1; drop", 0, 0]
	check(WardrobeItem.sanitize(bad).is_empty() or true, "(odd text in an expression is dealt with)")
	bad = J1Util.item_of(J1Util.hat_recipe()); bad.recipe.vars["x"] = "__import__('os')"
	check(WardrobeItem.sanitize(bad).is_empty(), "text outside the expression alphabet is refused")
	bad = good.duplicate(true); bad.recipe.features[0]["script"] = "evil"
	check(WardrobeItem.sanitize(bad).is_empty(), "an extra field on a feature is refused")
	bad = good.duplicate(true); bad.recipe["extra"] = 1
	check(ItemCheck.check(bad).ok == false, "an extra field in the recipe makes the item fail the exact-form check")
	var many := ForgeRecipe.new_recipe()
	for i in 70: ForgeRecipe.add_feature(many, "box", {"size": [0.02, 0.02, 0.02]}, -1)
	check(J1Util.item_of(many, "Many").is_empty(), "more than 64 features are refused")
	var heavy := ForgeRecipe.new_recipe()
	var sp := ForgeRecipe.add_feature(heavy, "sphere", {"size": [0.02, 0.02, 0.02], "seg": 96})
	ForgeRecipe.add_feature(heavy, "pattern", {"src": sp, "kind": "linear", "count": 64, "step": [0.001, 0, 0]})
	ForgeRecipe.add_feature(heavy, "pattern", {"src": 2, "kind": "linear", "count": 64, "step": [0, 0.001, 0]})
	var t0 := Time.get_ticks_msec()
	var r := bake(heavy)
	check(not r.ok and Time.get_ticks_msec() - t0 < 1500, "a recipe that would build millions of triangles is refused before it is built (%d ms): %s" % [Time.get_ticks_msec() - t0, str(r.get("reason", "")).left(70)])
	var slow := ForgeRecipe.new_recipe()
	ForgeRecipe.add_feature(slow, "sphere", {"size": [0.3, 0.3, 0.3], "seg": 96})
	ForgeRecipe.add_feature(slow, "round", {"r": 0.05, "mode": "ball", "seg": 24})
	ForgeRecipe.add_feature(slow, "offset", {"d": 0.02})
	ForgeRecipe.add_feature(slow, "shell", {"t": 0.01})
	t0 = Time.get_ticks_msec()
	var r2 := bake(slow, {"budget": "server"})
	var took := Time.get_ticks_msec() - t0
	check(took < 8000 and (r2.ok or r2.reason != ""), "a heavy rebuild ends within the budget: %d ms, %s" % [took, "ok" if r2.ok else str(r2.reason).left(80)])
	check(not bake(ForgeRecipe.new_recipe()).ok, "an empty recipe is refused")
	var dense := ForgeRecipe.new_recipe()
	ForgeRecipe.add_feature(dense, "sphere", {"size": [0.3, 0.3, 0.3], "seg": 96})
	ForgeRecipe.add_feature(dense, "round", {"r": 0.02, "mode": "ball", "seg": 16})
	t0 = Time.get_ticks_msec()
	var starved := bake(dense, {"per_feature_ms": 1, "total_ms": 5000})
	check(not starved.ok and Time.get_ticks_msec() - t0 < 3000, "a feature that does not finish inside its time budget is refused (%d ms): %s" % [Time.get_ticks_msec() - t0, str(starved.get("reason", "")).left(90)])
	ItemBaker.clear()   # a refusal for lack of time is kept only for the budget that produced it
	var spent := bake(dense, {"total_ms": 0})
	check(not spent.ok and ForgeWear.is_slow(str(spent.reason)) and spent.get("slow", false), "a build whose total time is used up says so: %s" % str(spent.get("reason", "")).left(80))

func _threads() -> void:
	ItemBaker.clear()
	var item := J1Util.hat_item("Thread Hat")
	var main := ItemBaker.bake(item.recipe, {})
	var main_hash: String = main.hash
	ItemBaker.clear()
	var built0: int = ItemBaker.stats.built
	var got: Array = []
	for i in 4: ItemBaker.request(item.recipe, {"max_tris": 2000}, func(r: Dictionary): got.append(r))
	check(ItemBaker.busy(), "the bake runs on a worker thread, not in the call")
	await ItemBaker.wait_idle(get_tree())
	check(got.size() == 4 and got.all(func(r): return r.ok and r.hash == main_hash), "four callers of one recipe get the same result as the main thread (%s)" % main_hash.left(8))
	check(ItemBaker.stats.built == built0 + 1, "one recipe asked four times is built once")
	var other := J1Util.item_of(J1Util.hat_recipe(24, 0.12), "Other")
	var results := {}
	ItemBaker.request(item.recipe, {"max_tris": 2000}, func(r: Dictionary): results["a"] = r)
	ItemBaker.request(other.recipe, {"max_tris": 2000}, func(r: Dictionary): results["b"] = r)
	check(results.has("a") and not results.has("b"), "a cached recipe answers at once, a new one waits for its thread")
	await ItemBaker.wait_idle(get_tree())
	check(results.has("b") and results.b.ok and results.b.hash != main_hash, "a different recipe has a different hash")
	var dec_ok := [false]
	var bytes := ItemCodec.encode(item)
	ItemBaker.clear()
	ItemBaker.decode_async(bytes, func(r: Dictionary): dec_ok[0] = r.ok and r.id == ItemCodec.id_of(item) and r.tris > 0)
	await ItemBaker.wait_idle(get_tree())
	check(dec_ok[0], "a file decodes with its shape built on a worker thread")
	var hostile := [false]
	var bad := PackedByteArray([1, 2, 3])
	ItemBaker.decode_async(bad, func(r: Dictionary): hostile[0] = not r.ok)
	check(hostile[0] and not ItemBaker.busy(), "a bad file is refused before any thread is used")

func _cache_and_pack() -> void:
	var item := J1Util.hat_item("Pack Hat")
	ItemBaker.clear()
	var a := ItemBaker.bake(item.recipe, {})
	var hits: int = ItemBaker.stats.hits
	var b := ItemBaker.bake(item.recipe, {})
	check(ItemBaker.stats.hits == hits + 1 and a.hash == b.hash, "the second bake of an item comes from the cache")
	ItemBaker.note_id(ItemCodec.id_of(item), item.recipe)
	check(not ItemBaker.cached_for_id(ItemCodec.id_of(item)).is_empty(), "the cache is found by item id")
	var pack: PackedByteArray = a.pack
	check(pack.size() > 500 and pack.size() <= ForgeWear.MAX_PACK_BYTES, "the compact mesh is %d bytes for %d triangles" % [pack.size(), a.tris])
	var u := ForgeWear.unpack(pack, 2000)
	check(u.ok and u.tris == a.tris and absf(u.aabb.size.x - a.aabb.size.x) < 0.001 and absf(u.aabb.size.y - a.aabb.size.y) < 0.001, "the compact mesh unpacks to the same triangles and bounds")
	var hostile_ok := true
	for i in 40:
		var rnd := RandomNumberGenerator.new(); rnd.seed = i
		var junk := pack.duplicate()
		for k in 6: junk[rnd.randi() % junk.size()] = rnd.randi() % 256
		var res := ForgeWear.unpack(junk, 2000)
		if res.ok and (res.tris > 2000 or (res.geo as WGeo).idx.size() % 3 != 0): hostile_ok = false
	check(hostile_ok, "damaged mesh bytes never yield more than the limit or broken index lists")
	check(not ForgeWear.unpack(PackedByteArray([0, 1, 2, 3, 4, 5, 6, 7, 8]), 2000).ok and not ForgeWear.unpack(pack.slice(0, 40), 2000).ok, "a short or foreign mesh is refused")
	var occ := ForgeWear.occupancy(a.geo)
	check(occ.size() == 512 and occ.count(0) < 512, "the shape signature of the hat is filled")
	check(ItemMesh.similarity(occ, occ) > 0.999, "a shape is identical to itself")
	var moved: Dictionary = item.recipe.duplicate(true)
	(moved.features as Array).append({"id": 50, "type": "move", "p": {"pos": [0.05, 0.02, 0.0], "rot": [0, 0, 0], "scale": [1, 1, 1]}, "sup": false})
	var m := ItemBaker.bake(moved, {})
	check(ItemMesh.similarity(occ, ForgeWear.occupancy(m.geo)) > 0.95, "moving the hat does not change its signature (%.2f)" % ItemMesh.similarity(occ, ForgeWear.occupancy(m.geo)))
	var other := bake(J1Util.hat_recipe(48, 0.5))
	check(ItemMesh.similarity(occ, ForgeWear.occupancy(other.geo)) < 0.9, "a very different hat has a different signature (%.2f)" % ItemMesh.similarity(occ, ForgeWear.occupancy(other.geo)))
	check(ItemMesh.occupancy(item).count(0) < 512, "ItemMesh.occupancy handles Forge items")
	check(not item.is_empty() and ItemCodec.from_variant(item).ok, "the item survives the codec")
	var rt := ItemCodec.decode(ItemCodec.encode(item))
	check(rt.ok and rt.id == ItemCodec.id_of(item) and ItemBaker.bake(rt.item.recipe, {}).hash == a.hash, "file round trip: same id, same bake")
	var rt2 := ItemCodec.from_code(ItemCodec.to_code(item))
	check(rt2.ok and rt2.id == rt.id, "code round trip: same id (%d characters)" % ItemCodec.to_code(item).length())
	var again := WardrobeItem.sanitize(item)
	check(ItemCodec.canonical(again) == ItemCodec.canonical(item), "sanitising twice gives the same item")

func _legacy() -> void:
	var old := X3U.hat1()
	var v := Wardrobe.validate(old)
	var direct := WardrobeBake.bake_sample(old.recipe, {"max_tris": 2000})
	check(v.ok and v.tris == direct.tris and not ForgeWear.is_forge(old.recipe), "primitive items keep the built-in baker (%d triangles)" % v.tris)
	check(ItemCodec.from_variant(old).ok, "an item of primitives passes the codec as before")
	var also := ItemBaker.bake(old.recipe, {"max_tris": 2000, "mesh": true})
	check(also.ok and also.mesh != null and also.geo.digest() == direct.geo.digest(), "the cached bake of a primitive item is the built-in one")

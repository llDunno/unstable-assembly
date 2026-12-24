extends SceneTree
## M1: recipes, history and baking. `./gd run -s res://tests/m_bake.gd` (headless, a few seconds).
var fails := 0

func check(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print("[m] ", "ok   " if ok else "FAIL ", what)

func near(a: float, b: float, rel := 0.01) -> bool: return absf(a - b) <= rel * maxf(absf(b), 1e-9)

func _init() -> void:
	# box cut by a cylinder: the volume must match the formula
	var r := ForgeRecipe.new_recipe()
	var b := ForgeRecipe.add_feature(r, "box", {"size": [1.0, 0.5, 0.5]})
	var c := ForgeRecipe.add_feature(r, "cylinder", {"size": [0.2, 1.0, 0.2], "op": "cut", "seg": 96})
	var res := ForgeEval.build(r)
	var expect := 0.25 - PI * 0.01 * 0.5 * (1.0 - 0.0)   # cylinder radius .1 through height .5
	check(res.ok() and res.errors.is_empty(), "box minus cylinder builds (%s)" % res.summary())
	check(near(res.solid.volume(), expect, 0.01), "volume %.5f matches %.5f within 1%%" % [res.solid.volume(), expect])
	# bake: hulls, mass, limits
	var bk := ForgeBake.bake(r, {"name": "Test"})
	check(bk.ok, "bake works (%s)" % bk.get("err", ""))
	var d: Dictionary = bk.def
	var wood := ForgeSchema.MATERIALS[2].density
	check(near(d.mass, d.volume * wood, 0.01), "mass = volume x density (%.2f kg)" % d.mass)
	check(d.hulls.size() >= 1 and d.hulls.size() <= 8 and d.hulls.all(func(h): return h.size() / 3 <= 32), "hulls within limits (%d)" % d.hulls.size())
	check(d.tris <= ForgeBake.MAX_TRIS and bk.mesh.size() <= ForgeBake.MAX_MESH_BYTES, "triangles %d, mesh %d bytes" % [d.tris, bk.mesh.size()])
	check(near(d.size[0], 1.0, 0.01) and near(d.size[1], 0.5, 0.01), "size recorded")
	# hulls cover the body: every hull point inside a slightly grown bound
	var half := Vector3(d.size[0], d.size[1], d.size[2]) * 0.5 + Vector3.ONE * 0.01
	var inside := true
	for h in d.hulls: for i in range(0, h.size(), 3): inside = inside and absf(h[i]) <= half.x and absf(h[i + 1]) <= half.y and absf(h[i + 2]) <= half.z
	check(inside, "hull points lie inside the body bounds")
	# the baked mesh survives the round trip
	var raw: PackedByteArray = bk.mesh.decompress(d.mesh_raw, FileAccess.COMPRESSION_ZSTD)
	var back := ForgeSolid.from_packed(raw)
	check(back.is_valid() and near(back.volume(), d.volume, 0.001), "baked mesh reloads as a valid solid")
	# limits
	var big := ForgeRecipe.new_recipe(); ForgeRecipe.add_feature(big, "box", {"size": [12.0, 1.0, 1.0]})
	var bb := ForgeBake.bake(big)
	check(not bb.ok and "too big" in bb.err, "oversized model refused: %s" % bb.err)
	var detailed := ForgeRecipe.new_recipe(); ForgeRecipe.add_feature(detailed, "sphere", {"size": [1.0, 1.0, 1.0], "seg": 96})
	var bd := ForgeBake.bake(detailed, {"max_tris": 3000})
	check(not bd.ok and "too detailed" in bd.err, "model over the triangle limit refused: %s" % bd.err)
	var empty := ForgeBake.bake(ForgeRecipe.new_recipe())
	check(not empty.ok, "empty recipe refused")
	var tiny := ForgeRecipe.new_recipe(); ForgeRecipe.add_feature(tiny, "box", {"size": [0.2, 0.2, 0.2]})
	check(ForgeBake.bake(tiny).def.hulls.size() == 1, "objects under 0.3 m get one hull")
	# undo through inverse ops
	var r2 := ForgeRecipe.new_recipe()
	var before := r2.duplicate(true)
	var a1 := ForgeRecipe.apply(r2, {"o": "add", "f": ForgeSchema.default_feature("box")})
	var a2 := ForgeRecipe.apply(r2, {"o": "set", "id": a1.id, "p": {"size": [1, 2, 3]}})
	var a3 := ForgeRecipe.apply(r2, {"o": "var", "k": "w", "v": "0.4"})
	ForgeRecipe.apply(r2, a3.inv); ForgeRecipe.apply(r2, a2.inv)
	check(r2.features[0].p.size == [0.5, 0.5, 0.5] and r2.vars.is_empty(), "inverse ops undo set and var")
	var del := ForgeRecipe.apply(r2, {"o": "del", "id": a1.id}); ForgeRecipe.apply(r2, del.inv)
	check(r2.features.size() == 1 and r2.features[0].id == a1.id, "undo of delete restores the feature with its id")
	ForgeRecipe.apply(r2, a1.inv)
	check(JSON.stringify(r2.features) == JSON.stringify(before.features), "undo of add leaves the recipe as before")
	# variables drive parameters; history edit
	var h := ForgeRecipe.new_recipe()
	ForgeRecipe.apply(h, {"o": "var", "k": "w", "v": "0.5"})
	var f1 := ForgeRecipe.add_feature(h, "box", {"size": ["w", "w", "w"]})
	var f2 := ForgeRecipe.add_feature(h, "cylinder", {"size": [0.2, "w*3", 0.2], "op": "cut"})
	var f3 := ForgeRecipe.add_feature(h, "sphere", {"size": [0.2, 0.2, 0.2], "pos": [0.25, 0.25, 0.25]})
	var cache := {}
	var r_a := ForgeEval.build(h, {"cache": cache})
	check(r_a.errors.is_empty() and r_a.computed == 3, "history of 3 builds, 3 computed")
	var r_b := ForgeEval.build(h, {"cache": cache})
	check(r_b.cached == 3 and r_b.computed == 0, "second build is fully cached")
	ForgeRecipe.apply(h, {"o": "set", "id": f3, "p": {"pos": [0.3, 0.3, 0.3]}})
	var r_c := ForgeEval.build(h, {"cache": cache})
	check(r_c.cached == 2 and r_c.computed == 1, "editing the last step recomputes only that step")
	ForgeRecipe.apply(h, {"o": "var", "k": "w", "v": "0.8"})
	var r_d := ForgeEval.build(h, {"cache": cache})
	check(r_d.errors.is_empty() and near(r_d.solid.bounds().size.x, 0.8, 0.05), "changing a variable rebuilds everything (width %.2f)" % r_d.solid.bounds().size.x)
	# a failing step is flagged and the last good shape stays
	ForgeRecipe.apply(h, {"o": "set", "id": f2, "p": {"size": [0.2, "nope+1", 0.2]}})
	var r_e := ForgeEval.build(h, {"cache": cache})
	check(r_e.errors.has(f2) and r_e.ok() and not r_e.errors.has(f1), "bad expression flags only its step (%s)" % str(r_e.errors.get(f2)))
	# edit step 2 of 10, later steps follow or are flagged
	var t := ForgeRecipe.new_recipe()
	var base_id := ForgeRecipe.add_feature(t, "box", {"size": [1.0, 0.4, 1.0]})
	var step2 := ForgeRecipe.add_feature(t, "box", {"size": [0.4, 0.4, 0.4], "pos": [0.0, 0.4, 0.0]})
	for i in 8: ForgeRecipe.add_feature(t, "cylinder", {"size": [0.05, 0.5, 0.05], "pos": [-0.4 + 0.1 * i, 0.0, -0.4], "op": "cut"})
	var rt := ForgeEval.build(t)
	var vol1 := rt.solid.volume()
	ForgeRecipe.apply(t, {"o": "set", "id": step2, "p": {"size": [0.4, 0.8, 0.4]}})
	var rt2 := ForgeEval.build(t)
	check(rt2.errors.is_empty() and rt2.solid.volume() > vol1 + 0.02, "editing step 2 of 10: later cuts follow (%.3f -> %.3f)" % [vol1, rt2.solid.volume()])
	ForgeRecipe.apply(t, {"o": "sup", "id": step2, "v": true})
	var rt3 := ForgeEval.build(t)
	check(rt3.ok() and rt3.solid.volume() < vol1, "suppressing step 2 removes its volume")
	check(base_id > 0, "feature ids assigned")
	# push/pull through a face reference, and a lost reference is flagged
	var pp := ForgeRecipe.new_recipe()
	var bx := ForgeRecipe.add_feature(pp, "box", {"size": [1.0, 1.0, 1.0]})
	var face := {"n": [0, 1, 0], "c": [0, 0.5, 0], "p": true}
	var pf := ForgeRecipe.add_feature(pp, "push_pull", {"face": face, "d": 0.5})
	var rp := ForgeEval.build(pp)
	check(rp.errors.is_empty() and near(rp.solid.volume(), 1.5, 0.01), "push the top face out by 0.5: volume %.3f" % rp.solid.volume())
	ForgeRecipe.apply(pp, {"o": "set", "id": pf, "p": {"d": -0.4}})
	var rp2 := ForgeEval.build(pp)
	check(near(rp2.solid.volume(), 0.6, 0.01), "pull it in by 0.4: volume %.3f" % rp2.solid.volume())
	ForgeRecipe.apply(pp, {"o": "set", "id": pf, "p": {"face": {"n": [1, 0, 0], "c": [5, 0, 0], "p": true}}})
	var rp3 := ForgeEval.build(pp)
	check(rp3.errors.has(pf) and rp3.ok(), "a face that is not there is flagged (%s)" % str(rp3.errors.get(pf)))
	check(bx > 0, "ok")
	# sketch + extrude + revolve + hole + mirror + pattern
	var s := ForgeRecipe.new_recipe()
	var sk := ForgeSketch.empty({"k": "xz", "off": 0.0})
	ForgeSketch.add_rect(sk, -0.5, -0.5, 0.5, 0.5)
	var sid := ForgeRecipe.add_feature(s, "sketch", sk)
	check(sid > 0, "sketch feature added")
	var ex := ForgeRecipe.add_feature(s, "extrude", {"sketch": sid, "h": 0.2})
	var hole := ForgeRecipe.add_feature(s, "hole", {"pos": [0.3, 0.2, 0.3], "dir": [0, 1, 0], "d": 0.1, "depth": 0.2})
	var pat := ForgeRecipe.add_feature(s, "pattern", {"src": hole, "kind": "linear", "count": 3, "step": [-0.3, 0, 0]})
	var rs := ForgeEval.build(s)
	check(rs.errors.is_empty(), "sketch/extrude/hole/pattern build without errors %s" % str(rs.errors))
	var plate := 1.0 * 1.0 * 0.2
	var holes := 3.0 * PI * 0.05 * 0.05 * 0.2
	check(near(rs.solid.volume(), plate - holes, 0.02), "plate with 3 holes volume %.4f vs %.4f" % [rs.solid.volume(), plate - holes])
	check(ex > 0 and pat > 0, "ok")
	var sk2 := ForgeSketch.empty({"k": "xy", "off": 0.0})
	ForgeSketch.add_rect(sk2, 0.0, 0.0, 0.3, 0.8)
	var rv := ForgeRecipe.new_recipe()
	var s2 := ForgeRecipe.add_feature(rv, "sketch", sk2)
	ForgeRecipe.add_feature(rv, "revolve", {"sketch": s2, "axis": "y", "angle": 360.0, "seg": 96})
	var rr := ForgeEval.build(rv)
	check(rr.errors.is_empty() and near(rr.solid.volume(), PI * 0.09 * 0.8, 0.02), "revolve a rectangle into a cylinder %.4f" % rr.solid.volume())
	var mr := ForgeRecipe.new_recipe(); ForgeRecipe.add_feature(mr, "box", {"size": [0.5, 0.5, 0.5], "pos": [0.5, 0.0, 0.0]}); ForgeRecipe.add_feature(mr, "mirror", {"plane": "x"})
	var rm := ForgeEval.build(mr)
	check(rm.errors.is_empty() and near(rm.solid.volume(), 0.25, 0.02), "mirror doubles the box %.3f" % rm.solid.volume())
	# round and bevel are covered by m_round; sanitiser rejects junk
	var junk := ForgeSchema.sanitize_recipe({"features": [{"type": "box", "p": {"size": [NAN, 1e30, "x"], "evil": 1}}], "vars": {"a b": "1", "ok": "2"}})
	check(not junk.is_empty() and junk.features[0].p.size[1] == ForgeSchema.MAX_SIZE and not junk.features[0].p.has("evil") and junk.vars.size() == 1, "sanitiser clamps numbers, drops unknown keys and bad names")
	print("[m] ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	quit(0 if fails == 0 else 1)

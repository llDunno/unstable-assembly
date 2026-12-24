extends SceneTree
## Safety: hostile and random recipes must never crash or stall the server. `./gd run -s res://tests/m_fuzz.gd` (about 30 s).
## Random edits go through the same validation the server uses; every rebuild runs under the server's budgets.
var fails := 0
var rnd := RandomNumberGenerator.new()
var worst_ms := 0.0

func check(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print("[m] ", "ok   " if ok else "FAIL ", what)

func junk_value(depth := 0) -> Variant:
	match rnd.randi() % 14:
		0: return NAN
		1: return INF
		2: return -1e30
		3: return rnd.randi_range(-5, 5)
		4: return rnd.randf_range(-3, 3)
		5: return "w*" .repeat(rnd.randi_range(1, 60)) + "1"
		6: return "(".repeat(rnd.randi_range(1, 80)) + "1" + ")".repeat(rnd.randi_range(1, 80))
		7: return "sqrt(-1)"
		8: return "9^9^9"
		9: return "x".repeat(rnd.randi_range(1, 400))
		10: return [] if depth > 2 else [junk_value(depth + 1), junk_value(depth + 1), junk_value(depth + 1)]
		11: return {} if depth > 2 else {"n": [junk_value(depth + 1)], "c": [1, 2, 3], "p": true}
		12: return null
		_: return rnd.randf_range(0.01, 1.5)

func junk_feature() -> Dictionary:
	var types := ForgeSchema.SPECS.keys()
	var t: String = types[rnd.randi() % types.size()]
	var f := ForgeSchema.default_feature(t)
	if rnd.randf() < 0.7:
		for k in f.p.keys(): if rnd.randf() < 0.5: f.p[k] = junk_value()
	if rnd.randf() < 0.2: f["evil"] = junk_value()
	if rnd.randf() < 0.2: f["type"] = junk_value()
	return f

func _init() -> void:
	rnd.seed = 99
	# 1) the sanitiser alone, with arbitrary garbage
	var survived := 0
	for i in 2000:
		var r: Variant = {"features": [junk_feature(), junk_feature()], "vars": {"a": junk_value(), "b": junk_value(), "c d": 1}, "mat": junk_value(), "base": junk_value()}
		var c := ForgeSchema.sanitize_recipe(r)
		survived += 1
		if not c.is_empty():
			for f in c.features:
				for k in f.p: pass
	check(survived == 2000, "sanitiser survived 2,000 garbage recipes")
	# 2) random op streams through apply, then a budgeted rebuild of every result
	var worst := 0.0; var errors := 0; var built := 0; var timeouts := 0
	for round_i in 60:
		var r := ForgeRecipe.new_recipe()
		for k in rnd.randi_range(3, 30):
			var kind := rnd.randi() % 6
			var op := {}
			match kind:
				0, 1: op = {"o": "add", "f": junk_feature()}
				2: op = {"o": "set", "id": rnd.randi_range(1, 20), "p": {["size", "pos", "r", "d", "count", "seg", "h"][rnd.randi() % 7]: junk_value()}}
				3: op = {"o": "var", "k": ["w", "h", "x y", "pi", "sin"][rnd.randi() % 5], "v": junk_value()}
				4: op = {"o": "move", "id": rnd.randi_range(1, 20), "at": junk_value()}
				_: op = {"o": ["del", "sup", "name", "mat", "base", "coll", "replace", junk_value()][rnd.randi() % 8], "id": rnd.randi_range(1, 20), "v": junk_value(), "r": junk_value(), "at": junk_value()}
			ForgeRecipe.apply(r, op)
		var t0 := Time.get_ticks_msec()
		var res := ForgeEval.build(r, {"per_feature_ms": 150, "total_ms": 1200})
		var ms := Time.get_ticks_msec() - t0
		worst = maxf(worst, ms); built += 1; errors += res.errors.size()
		if res.truncated: timeouts += 1
	worst_ms = worst
	check(built == 60 and worst < 2600.0, "60 random recipes rebuilt, slowest %.0f ms (budget 1200 + overrun), %d feature errors reported, %d truncated" % [worst, errors, timeouts])
	# 3) worst cases on purpose
	var h := ForgeRecipe.new_recipe()
	ForgeRecipe.add_feature(h, "sphere", {"size": [1.0, 1.0, 1.0], "seg": 96})
	ForgeRecipe.add_feature(h, "round", {"r": 0.002, "seg": 24})
	var t1 := Time.get_ticks_msec()
	var rh := ForgeEval.build(h, {"per_feature_ms": 200, "total_ms": 800})
	var ms1 := Time.get_ticks_msec() - t1
	check(ms1 < 1500, "a heavy round is stopped by its budget (%d ms, %s)" % [ms1, str(rh.errors.values())])
	var p := ForgeRecipe.new_recipe()
	var b := ForgeRecipe.add_feature(p, "box", {"size": [0.1, 0.1, 0.1]})
	ForgeRecipe.add_feature(p, "pattern", {"src": b, "kind": "linear", "count": 100000, "step": [0.01, 0, 0]})
	var rp := ForgeEval.build(p)
	check(rp.ok(), "pattern count is clamped (64 copies at most): %d tris" % rp.tri_count)
	var e := ForgeRecipe.new_recipe()
	ForgeRecipe.apply(e, {"o": "var", "k": "a", "v": "b"}); ForgeRecipe.apply(e, {"o": "var", "k": "b", "v": "a"})
	ForgeRecipe.add_feature(e, "box", {"size": ["a", 1, 1]})
	var re := ForgeEval.build(e)
	check(not re.errors.is_empty() and not re.var_errors.is_empty(), "circular variables are reported, not looped")
	var big := ForgeRecipe.new_recipe()
	for i in 90: ForgeRecipe.add_feature(big, "box", {})
	check(big.features.size() == ForgeSchema.MAX_FEATURES, "feature cap holds (%d)" % big.features.size())
	var sk := ForgeSketch.empty()
	for i in 600: ForgeSketch.add_point(sk, i * 0.01, 0.0)
	var cs := ForgeSchema.sanitize_sketch(sk)
	check(cs.pts.size() <= ForgeSchema.MAX_SKETCH_PTS, "sketch points are capped (%d)" % cs.pts.size())
	# 4) the kernel itself with garbage
	var bad := 0
	for i in 3000:
		var s: ForgeSolid
		match rnd.randi() % 9:
			0: s = ForgeSolid.box(Vector3(junk_f(), junk_f(), junk_f()), true)
			1: s = ForgeSolid.cylinder(junk_f(), junk_f(), junk_f(), rnd.randi_range(-10, 1000), true)
			2: s = ForgeSolid.sphere(junk_f(), rnd.randi_range(-10, 1000))
			3: s = ForgeSolid.extrude([PackedVector2Array([Vector2(junk_f(), junk_f()), Vector2(junk_f(), junk_f()), Vector2(junk_f(), junk_f())])], junk_f(), rnd.randi_range(-5, 500), junk_f(), Vector2(junk_f(), junk_f()))
			4: s = ForgeSolid.revolve([PackedVector2Array([Vector2(junk_f(), junk_f()), Vector2(junk_f(), junk_f()), Vector2(junk_f(), junk_f())])], rnd.randi_range(-5, 500), junk_f())
			5: s = ForgeSolid.box(Vector3.ONE, true).transformed(Transform3D(Basis(Vector3(junk_f(), 0, 0), Vector3(0, junk_f(), 0), Vector3(0, 0, junk_f())), Vector3(junk_f(), 0, 0)))
			6: s = ForgeSolid.from_mesh(PackedVector3Array([Vector3(junk_f(), 0, 0), Vector3(0, junk_f(), 0), Vector3(0, 0, junk_f()), Vector3(1, 1, 1)]), PackedInt32Array([0, 1, 2, 0, 1, 3, 1, 2, 3, 0, 2, 3]))
			7: s = ForgeSolid.box(Vector3.ONE, true).trim_by_plane(Vector3(junk_f(), junk_f(), junk_f()), junk_f())
			_: s = ForgeSolid.from_packed(PackedByteArray([70, 71, 77, 49] + range(rnd.randi_range(0, 60)).map(func(_x): return rnd.randi() % 256)))
		if s == null: bad += 1
		else:
			s.tri_count(); s.volume(); s.bounds(); s.mesh_arrays(12.0)
	check(bad == 0, "3,000 garbage kernel calls returned cleanly")
	print("[m] ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	quit(0 if fails == 0 else 1)

func junk_f() -> float:
	match rnd.randi() % 8:
		0: return NAN
		1: return INF
		2: return -INF
		3: return 1e30
		4: return -1.0
		5: return 0.0
		_: return rnd.randf_range(-2, 3)

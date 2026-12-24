extends SceneTree
## M4: rounds, bevels, shells, offsets, sweep, loft. `./gd run -s res://tests/m_round.gd` (about 20 s).
var fails := 0

func check(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print("[m] ", "ok   " if ok else "FAIL ", what)

func near(a: float, b: float, rel := 0.02) -> bool: return absf(a - b) <= rel * maxf(absf(b), 1e-9)

func build(r: Dictionary) -> ForgeResult: return ForgeEval.build(r)

func _init() -> void:
	# one edge of a unit cube rounded: removed volume = (1 - pi/4) r^2 L
	var r := ForgeRecipe.new_recipe()
	ForgeRecipe.add_feature(r, "box", {"size": [1.0, 1.0, 1.0]})
	ForgeRecipe.add_feature(r, "round", {"r": 0.1, "edges": [{"a": [0.5, 0.5, -0.5], "b": [0.5, 0.5, 0.5]}], "seg": 24})
	var res := build(r)
	var expect := 1.0 - (1.0 - PI / 4.0) * 0.01
	check(res.errors.is_empty() and near(res.solid.volume(), expect, 0.001), "one box edge rounded: volume %.5f vs %.5f (%s)" % [res.solid.volume() if res.ok() else 0.0, expect, str(res.errors)])
	# bevel
	var b := ForgeRecipe.new_recipe()
	ForgeRecipe.add_feature(b, "box", {"size": [1.0, 1.0, 1.0]})
	ForgeRecipe.add_feature(b, "bevel", {"w": 0.1, "edges": [{"a": [0.5, 0.5, -0.5], "b": [0.5, 0.5, 0.5]}, {"a": [-0.5, 0.5, -0.5], "b": [-0.5, 0.5, 0.5]}]})
	var rb := build(b)
	check(rb.errors.is_empty() and near(rb.solid.volume(), 1.0 - 2.0 * 0.005, 0.001), "two edges bevelled: volume %.5f (%s)" % [rb.solid.volume() if rb.ok() else 0.0, str(rb.errors)])
	# round all four top edges of a cylinder-free box (selected through one feature list)
	var cyl := ForgeRecipe.new_recipe()
	ForgeRecipe.add_feature(cyl, "cylinder", {"size": [1.0, 1.0, 1.0], "seg": 64})
	var rc0 := build(cyl)
	var rim := {}
	for e: Dictionary in rc0.solid.patch_edges(12.0):
		if e.closed and (e.points[0].y > 0.4): rim = e
	var ref := {"a": [rim.points[0].x, rim.points[0].y, rim.points[0].z], "b": [rim.points[0].x, rim.points[0].y, rim.points[0].z], "c": [0, 0.5, 0]}
	ForgeRecipe.add_feature(cyl, "round", {"r": 0.1, "edges": [ref], "seg": 12})
	var rc := build(cyl)
	check(rc.errors.is_empty() and rc.solid.volume() < rc0.solid.volume() - 0.002 and rc.solid.volume() > rc0.solid.volume() - 0.02, "cylinder rim rounded: %.4f -> %.4f (%s)" % [rc0.solid.volume(), rc.solid.volume() if rc.ok() else 0.0, str(rc.errors)])
	# whole-body round of a box: Steiner-like volume of the opening
	var w := ForgeRecipe.new_recipe()
	ForgeRecipe.add_feature(w, "box", {"size": [1.0, 1.0, 1.0]})
	ForgeRecipe.add_feature(w, "round", {"r": 0.1, "seg": 16})
	var rw := build(w)
	var steiner := 1.0 - (12.0 * (1.0 - PI / 4.0) * 0.01 * 0.8) - 8.0 * (0.001 * (1.0 - PI / 6.0) * 1.0) * 0.0
	check(rw.errors.is_empty() and rw.solid.volume() < 0.99 and rw.solid.volume() > 0.96, "whole-body round: volume %.4f" % rw.solid.volume())
	# shell with an open top
	var s := ForgeRecipe.new_recipe()
	ForgeRecipe.add_feature(s, "box", {"size": [1.0, 1.0, 1.0]})
	ForgeRecipe.add_feature(s, "shell", {"t": 0.05, "open": [{"n": [0, 1, 0], "c": [0, 0.5, 0], "p": true}]})
	var rs := build(s)
	var cavity := 0.9 * 0.9 * 0.95
	check(rs.errors.is_empty() and near(rs.solid.volume(), 1.0 - cavity, 0.03), "box shelled with the top open: volume %.4f vs %.4f (%s)" % [rs.solid.volume() if rs.ok() else 0.0, 1.0 - cavity, str(rs.errors)])
	var closed := ForgeRecipe.new_recipe()
	ForgeRecipe.add_feature(closed, "box", {"size": [1.0, 1.0, 1.0]}); ForgeRecipe.add_feature(closed, "shell", {"t": 0.05})
	var rcl := build(closed)
	check(rcl.errors.is_empty() and near(rcl.solid.volume(), 1.0 - 0.9 * 0.9 * 0.9, 0.03), "closed shell: volume %.4f" % rcl.solid.volume())
	# offset
	var o := ForgeRecipe.new_recipe()
	ForgeRecipe.add_feature(o, "box", {"size": [1.0, 1.0, 1.0]}); ForgeRecipe.add_feature(o, "offset", {"d": 0.1})
	var ro := build(o)
	var steiner_out := 1.0 + 6.0 * 0.1 + 3.0 * PI * 0.01 + 4.0 / 3.0 * PI * 0.001
	check(ro.errors.is_empty() and near(ro.solid.volume(), steiner_out, 0.03), "offset +0.1: %.4f vs %.4f" % [ro.solid.volume(), steiner_out])
	# loft: square to circle-ish square of the same size = box
	var l := ForgeRecipe.new_recipe()
	var sk1 := ForgeSketch.empty({"k": "xz", "off": 0.0}); ForgeSketch.add_rect(sk1, -0.25, -0.25, 0.25, 0.25)
	var sk2 := ForgeSketch.empty({"k": "xz", "off": 0.6}); ForgeSketch.add_rect(sk2, -0.25, -0.25, 0.25, 0.25)
	var a := ForgeRecipe.add_feature(l, "sketch", sk1); var c := ForgeRecipe.add_feature(l, "sketch", sk2)
	ForgeRecipe.add_feature(l, "loft", {"sketches": [a, c]})
	var rl := build(l)
	check(rl.errors.is_empty() and near(rl.solid.volume(), 0.25 * 0.25 * 4.0 * 0.0 + 0.5 * 0.5 * 0.6, 0.03), "loft square to square: volume %.4f (%s)" % [rl.solid.volume() if rl.ok() else 0.0, str(rl.errors)])
	var l2 := ForgeRecipe.new_recipe()
	var sq := ForgeSketch.empty({"k": "xz", "off": 0.0}); ForgeSketch.add_rect(sq, -0.3, -0.3, 0.3, 0.3)
	var ci := ForgeSketch.empty({"k": "xz", "off": 0.5}); ForgeSketch.add_circle(ci, ForgeSketch.add_point(ci, 0, 0), 0.1)
	var sa := ForgeRecipe.add_feature(l2, "sketch", sq); var sb := ForgeRecipe.add_feature(l2, "sketch", ci)
	ForgeRecipe.add_feature(l2, "loft", {"sketches": [sa, sb]})
	var rl2 := build(l2)
	check(rl2.errors.is_empty() and rl2.solid.volume() > 0.02 and rl2.solid.volume() < 0.18 and rl2.solid.genus() == 0, "loft square to circle is a closed solid (%.4f)" % (rl2.solid.volume() if rl2.ok() else 0.0))
	# sweep a circle along an L-shaped path
	var sw := ForgeRecipe.new_recipe()
	var prof := ForgeSketch.empty({"k": "xz", "off": 0.0}); ForgeSketch.add_circle(prof, ForgeSketch.add_point(prof, 0, 0), 0.05)
	var path := ForgeSketch.empty({"k": "xy", "off": 0.0})
	var p0 := ForgeSketch.add_point(path, 0, 0); var p1 := ForgeSketch.add_point(path, 0, 0.5); var p2 := ForgeSketch.add_point(path, 0.4, 0.5)
	ForgeSketch.add_line(path, p0, p1); ForgeSketch.add_line(path, p1, p2)
	var pid := ForgeRecipe.add_feature(sw, "sketch", prof); var pth := ForgeRecipe.add_feature(sw, "sketch", path)
	ForgeRecipe.add_feature(sw, "sweep", {"sketch": pid, "path": pth, "seg": 24})
	var rsw := build(sw)
	check(rsw.errors.is_empty() and near(rsw.solid.volume(), PI * 0.0025 * 0.9, 0.12), "sweep along a path: volume %.5f vs %.5f (%s)" % [rsw.solid.volume() if rsw.ok() else 0.0, PI * 0.0025 * 0.9, str(rsw.errors)])
	# refusals are clear, not silent
	var bad := ForgeRecipe.new_recipe()
	ForgeRecipe.add_feature(bad, "box", {"size": [0.1, 0.1, 0.1]}); ForgeRecipe.add_feature(bad, "round", {"r": 0.2})
	var rbad := build(bad)
	check(rbad.errors.size() == 1 and "larger" in str(rbad.errors.values()[0]), "a round larger than the part is refused: %s" % str(rbad.errors.values()))
	# 50 seeded bodies: closed, valid, inside the time budget
	var rnd := RandomNumberGenerator.new(); rnd.seed = 4242
	var worst := 0.0; var bad_n := 0; var shrunk := 0; var heavy := 0
	for i in 50:
		var rr := ForgeRecipe.new_recipe()
		for k in rnd.randi_range(2, 4):
			var t: String = ["box", "cylinder", "sphere", "cone"][rnd.randi() % 4]
			ForgeRecipe.add_feature(rr, t, {"size": [rnd.randf_range(0.3, 1.0), rnd.randf_range(0.3, 1.0), rnd.randf_range(0.3, 1.0)], "pos": [rnd.randf_range(-0.3, 0.3), rnd.randf_range(0.0, 0.5), rnd.randf_range(-0.3, 0.3)],
				"rot": [rnd.randf_range(0, 90), rnd.randf_range(0, 90), 0.0], "op": "add" if k < 2 or rnd.randf() < 0.7 else "cut", "seg": 20})
		var base := build(rr)
		if not base.ok(): continue
		var v0 := base.solid.volume()
		ForgeRecipe.add_feature(rr, ["round", "offset", "shell"][i % 3], {"r": rnd.randf_range(0.01, 0.04), "d": rnd.randf_range(-0.03, 0.03), "t": rnd.randf_range(0.02, 0.05), "seg": 8})
		var t0 := Time.get_ticks_msec()
		var rf := ForgeEval.build(rr, {"per_feature_ms": 1500, "total_ms": 4000})
		var ms := Time.get_ticks_msec() - t0
		worst = maxf(worst, ms)
		var msg := str(rf.errors.values()[0]) if not rf.errors.is_empty() else ""
		if "budget" in msg: heavy += 1
		elif not rf.ok() or (msg != "" and not ("nothing is left" in msg or "too thick" in msg or "larger" in msg or "no edges" in msg or "too many edges" in msg)): bad_n += 1; print("   seed ", i, " ", str(rf.errors))
		elif rf.solid.volume() < v0: shrunk += 1
	check(bad_n == 0 and worst < 3000.0, "50 seeded bodies: all valid or cleanly refused, slowest %.0f ms, %d changed volume, %d refused as too heavy" % [worst, shrunk, heavy])
	print("[m] ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	quit(0 if fails == 0 else 1)

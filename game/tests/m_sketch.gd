extends SceneTree
## M2: sketch solver, expressions and profiles. `./gd run -s res://tests/m_sketch.gd`
var fails := 0

func check(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print("[m] ", "ok   " if ok else "FAIL ", what)

func near(a: float, b: float, e := 1e-5) -> bool: return absf(a - b) < e

func _init() -> void:
	# expressions
	check(near(ForgeExpr.eval("2+3*4"), 14.0), "2+3*4 = 14")
	check(near(ForgeExpr.eval("40cm + 5mm"), 0.405), "units: 40cm + 5mm")
	check(near(ForgeExpr.eval("w*2", {"w": 0.3}), 0.6), "variables")
	check(near(ForgeExpr.eval("-2^2"), -4.0) or near(ForgeExpr.eval("-2^2"), 4.0), "unary minus and power parse")
	check(is_nan(ForgeExpr.eval("1/0")), "division by zero rejected")
	check(is_nan(ForgeExpr.eval("foo(1)")), "unknown function rejected")
	check(is_nan(ForgeExpr.eval("(".repeat(60) + "1" + ")".repeat(60))), "deep nesting rejected")
	check(is_nan(ForgeExpr.eval("1+".repeat(200) + "1")), "long expression rejected")
	check(is_nan(ForgeExpr.eval("9^9^9^9")), "huge exponent rejected")
	check(is_nan(ForgeExpr.eval("x", {})), "unknown variable rejected")
	var rv := ForgeExpr.resolve({"a": "b+1", "b": "2", "c": "d", "d": "c"})
	check(near(rv.values.a, 3.0) and rv.errors.has("c") and rv.errors.has("d"), "variable order resolved, cycle reported")
	# rectangle with dimensions
	var sk := ForgeSketch.empty()
	var ls := ForgeSketch.add_rect(sk, 0.0, 0.0, 0.9, 0.5)
	ForgeSketch.add_con(sk, "fixed", [0])
	ForgeSketch.add_con(sk, "distance_e", [], [ls[0]], "width")
	ForgeSketch.add_con(sk, "distance_e", [], [ls[1]], 0.25)
	var r := ForgeSketch.solve(sk, {"width": 0.4})
	check(r.ok and r.dof == 0, "rectangle with 2 dims + fixed corner: dof %d" % r.dof)
	check(near(sk.pts[2][0], 0.4) and near(sk.pts[2][1], 0.25), "dimensions applied (%s)" % str(sk.pts[2]))
	var r2 := ForgeSketch.solve(sk, {"width": 0.7})
	check(r2.ok and near(sk.pts[1][0], 0.7), "variable change re-solves")
	var pr := ForgeSketch.profiles(sk)
	check(pr.regions.size() == 1 and near(absf(ForgeSketch._area(pr.regions[0].outer)), 0.7 * 0.25), "profile is the rectangle")
	# under constrained: dof reported, free points flagged
	var sk2 := ForgeSketch.empty(); ForgeSketch.add_rect(sk2, 0, 0, 1, 1)
	var r3 := ForgeSketch.solve(sk2)
	check(r3.ok and r3.dof == 4 and r3.free.all(func(x): return x), "plain rectangle has dof 4 (%d)" % r3.dof)
	# conflict
	var sk3 := ForgeSketch.empty(); var l3 := ForgeSketch.add_rect(sk3, 0, 0, 1, 1)
	ForgeSketch.add_con(sk3, "distance_e", [], [l3[0]], 1.0); ForgeSketch.add_con(sk3, "distance_e", [], [l3[0]], 2.0)
	var r4 := ForgeSketch.solve(sk3)
	check(not r4.ok and not r4.conflicts.is_empty(), "conflicting dimensions detected %s" % str(r4.conflicts))
	# redundant
	var sk4 := ForgeSketch.empty(); var l4 := ForgeSketch.add_rect(sk4, 0, 0, 1, 1)
	ForgeSketch.add_con(sk4, "parallel", [], [l4[0], l4[2]])
	var r5 := ForgeSketch.solve(sk4)
	check(r5.ok and r5.redundant.has(sk4.cons.size() - 1), "redundant parallel on a rectangle detected %s" % str(r5.redundant))
	# circle: radius, tangent to a line, centre on a point
	var sk5 := ForgeSketch.empty()
	var a := ForgeSketch.add_point(sk5, 0, 0); var b := ForgeSketch.add_point(sk5, 1, 0)
	var ln := ForgeSketch.add_line(sk5, a, b)
	var cc := ForgeSketch.add_point(sk5, 0.5, 0.4)
	var ci := ForgeSketch.add_circle(sk5, cc, 0.3)
	ForgeSketch.add_con(sk5, "fixed", [a]); ForgeSketch.add_con(sk5, "horizontal", [], [ln]); ForgeSketch.add_con(sk5, "distance_e", [], [ln], 1.0)
	ForgeSketch.add_con(sk5, "tangent", [], [ln, ci]); ForgeSketch.add_con(sk5, "radius", [], [ci], 0.2)
	ForgeSketch.add_con(sk5, "vdist", [a, cc], [], 0.2); ForgeSketch.add_con(sk5, "hdist", [a, cc], [], 0.5)
	var r6 := ForgeSketch.solve(sk5)
	check(r6.ok and r6.dof == 0 and near(sk5.ents[ci].r, 0.2) and near(sk5.pts[cc][1], 0.2), "circle tangent to a line: dof %d r %f" % [r6.dof, sk5.ents[ci].r])
	# angle, perpendicular, symmetric, midpoint
	var sk6 := ForgeSketch.empty()
	var p0 := ForgeSketch.add_point(sk6, 0, 0); var p1 := ForgeSketch.add_point(sk6, 1, 0.2); var p2 := ForgeSketch.add_point(sk6, 0.1, 0.9)
	var la := ForgeSketch.add_line(sk6, p0, p1); var lb := ForgeSketch.add_line(sk6, p0, p2)
	ForgeSketch.add_con(sk6, "fixed", [p0]); ForgeSketch.add_con(sk6, "angle_x", [], [la], 30.0); ForgeSketch.add_con(sk6, "perpendicular", [], [la, lb])
	ForgeSketch.add_con(sk6, "distance_e", [], [la], 2.0); ForgeSketch.add_con(sk6, "equal", [], [la, lb])
	var r7 := ForgeSketch.solve(sk6)
	check(r7.ok and r7.dof == 0 and near(sk6.pts[p1][0], 2.0 * cos(deg_to_rad(30))) and near(sk6.pts[p2][1], 2.0 * cos(deg_to_rad(30)), 1e-4), "angle/perpendicular/equal (dof %d)" % r7.dof)
	var sk7 := ForgeSketch.empty()
	var s0 := ForgeSketch.add_point(sk7, 0, 0); var s1 := ForgeSketch.add_point(sk7, 1, 1)
	var axis := ForgeSketch.add_line(sk7, ForgeSketch.add_point(sk7, 0.5, -1), ForgeSketch.add_point(sk7, 0.5, 2), true)
	ForgeSketch.add_con(sk7, "symmetric", [s0, s1], [axis])
	ForgeSketch.add_con(sk7, "fixed", [s0]); ForgeSketch.add_con(sk7, "vertical", [], [axis]); ForgeSketch.add_con(sk7, "fixed", [2]); ForgeSketch.add_con(sk7, "fixed", [3])
	ForgeSketch.add_con(sk7, "vdist", [s0, s1], [], 0.0)
	var r8 := ForgeSketch.solve(sk7)
	check(r8.ok and near(sk7.pts[s1][0], 1.0, 1e-4) and near(sk7.pts[s1][1], 0.0, 1e-4), "symmetric about an axis (%s)" % str(sk7.pts[s1]))
	# dragging keeps constraints
	var sk8 := ForgeSketch.empty(); var l8 := ForgeSketch.add_rect(sk8, 0, 0, 1, 1)
	var r9 := ForgeSketch.solve(sk8, {}, [[2, 1.5, 1.5]])
	check(near(sk8.pts[1][0], sk8.pts[2][0], 1e-4) and near(sk8.pts[2][1], sk8.pts[3][1], 1e-4) and sk8.pts[2][0] > 1.2, "drag a corner: rectangle stays rectangular (%s)" % str(sk8.pts[2]))
	# profiles: hole, open chain, branching
	var sk9 := ForgeSketch.empty(); ForgeSketch.add_rect(sk9, -1, -1, 1, 1)
	ForgeSketch.add_circle(sk9, ForgeSketch.add_point(sk9, 0, 0), 0.3)
	var pf := ForgeSketch.profiles(sk9)
	check(pf.regions.size() == 1 and pf.regions[0].holes.size() == 1, "rect with circle = one region with a hole")
	var sk10 := ForgeSketch.empty(); var o0 := ForgeSketch.add_point(sk10, 0, 0); var o1 := ForgeSketch.add_point(sk10, 1, 0); var o2 := ForgeSketch.add_point(sk10, 1, 1)
	ForgeSketch.add_line(sk10, o0, o1); ForgeSketch.add_line(sk10, o1, o2)
	var po := ForgeSketch.profiles(sk10)
	check(po.regions.is_empty() and po.open == 1, "open chain is not a profile")
	var sk11 := ForgeSketch.empty(); var arc_c := ForgeSketch.add_point(sk11, 0, 0); var aa := ForgeSketch.add_point(sk11, 1, 0); var ab := ForgeSketch.add_point(sk11, -1, 0)
	ForgeSketch.add_arc(sk11, arc_c, aa, ab); ForgeSketch.add_line(sk11, ab, aa)
	var pa := ForgeSketch.profiles(sk11)
	check(pa.regions.size() == 1 and near(absf(ForgeSketch._area(pa.regions[0].outer)), PI / 2.0, 0.01), "half disc from arc + chord (area %f)" % absf(ForgeSketch._area(pa.regions[0].outer)))
	# extrude with a hole gives the right volume
	var ex := ForgeSolid.extrude(ForgeSketch.contours(pf.regions), 0.5)
	check(ex.is_valid() and absf(ex.volume() - (4.0 - PI * 0.09) * 0.5) < 0.05, "extruded plate with hole volume %f" % ex.volume())
	# stress: many random constraint soups must never hang or crash
	var rnd := RandomNumberGenerator.new(); rnd.seed = 7
	var t0 := Time.get_ticks_msec(); var bad := 0
	for k in 60:
		var s := ForgeSketch.empty()
		for i in rnd.randi_range(3, 40): ForgeSketch.add_point(s, rnd.randf_range(-2, 2), rnd.randf_range(-2, 2))
		for i in rnd.randi_range(2, 60):
			var t: String = ["coincident", "horizontal2", "vertical2", "distance", "hdist", "vdist"].pick_random()
			var pp := [rnd.randi() % s.pts.size(), rnd.randi() % s.pts.size()]
			ForgeSketch.add_con(s, t, pp, [], rnd.randf_range(-3, 3) if t in ["distance", "hdist", "vdist"] else null)
		var rr := ForgeSketch.solve(s, {}, [], 40)
		if not rr.has("ok"): bad += 1
	check(bad == 0 and Time.get_ticks_msec() - t0 < 6000, "60 random constraint soups solved or reported in %d ms" % (Time.get_ticks_msec() - t0))
	print("[m] ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	quit(0 if fails == 0 else 1)

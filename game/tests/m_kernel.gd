extends SceneTree
## M0: the Forge native kernel. `./gd run -s res://tests/m_kernel.gd` (headless, ~20 s).
## Checks that the extension loads, 1,000 random booleans are valid and obey inclusion-exclusion, the time budget
## cancels slow work, convex decomposition respects its limits, and reports timings.
var fails := 0

func check(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print("[m] ", "ok   " if ok else "FAIL ", what)

func rnd_solid(r: RandomNumberGenerator) -> ForgeSolid:
	var s: ForgeSolid
	match r.randi() % 4:
		0: s = ForgeSolid.box(Vector3(r.randf_range(0.2, 2), r.randf_range(0.2, 2), r.randf_range(0.2, 2)), true)
		1: s = ForgeSolid.cylinder(r.randf_range(0.2, 2), r.randf_range(0.1, 1), -1.0, r.randi_range(6, 48), true)
		2: s = ForgeSolid.sphere(r.randf_range(0.2, 1.2), r.randi_range(8, 32))
		_: s = ForgeSolid.cylinder(r.randf_range(0.3, 2), r.randf_range(0.4, 1), r.randf_range(0.0, 0.3), 24, true)
	var b := Basis(Quaternion(Vector3(r.randf() - 0.5, r.randf() - 0.5, r.randf() - 0.5).normalized(), r.randf() * TAU))
	return s.transformed(Transform3D(b, Vector3(r.randf_range(-1, 1), r.randf_range(-1, 1), r.randf_range(-1, 1))))

func _init() -> void:
	check(ClassDB.class_exists("ForgeSolid") and ClassDB.class_exists("ForgeSolver"), "extension classes registered")
	var r := RandomNumberGenerator.new(); r.seed = 12345
	var t0 := Time.get_ticks_usec()
	var bad := 0; var ident_bad := 0; var tris := 0
	for i in 1000:
		var a := rnd_solid(r); var b := rnd_solid(r)
		var u := a.unite(b); var d := a.subtract(b); var x := a.intersect(b)
		if not (u.is_valid() and d.is_valid() and x.is_valid()): bad += 1; continue
		var va := a.volume(); var vb := b.volume()
		if absf(u.volume() + x.volume() - va - vb) > 1e-3 * (va + vb): ident_bad += 1
		if d.volume() > va + 1e-4 or x.volume() > minf(va, vb) + 1e-4 or u.volume() < maxf(va, vb) - 1e-4: ident_bad += 1
		tris += u.tri_count()
	var dt := (Time.get_ticks_usec() - t0) / 1000.0
	check(bad == 0, "1,000 random boolean triples valid (%d invalid)" % bad)
	check(ident_bad == 0, "volume identities hold (%d violations)" % ident_bad)
	print("[m] time: %.0f ms for 3000 booleans = %.2f ms each, avg result %d tris" % [dt, dt / 3000.0, tris / 1000])
	# edge cases: bad input never crashes
	check(not ForgeSolid.box(Vector3(NAN, 1, 1), true).is_valid(), "NaN box rejected")
	check(not ForgeSolid.box(Vector3(1e9, 1, 1), true).is_valid(), "huge box rejected")
	check(not ForgeSolid.sphere(-1.0, 8).is_valid(), "negative sphere rejected")
	check(not ForgeSolid.extrude([PackedVector2Array([Vector2(0, 0), Vector2(1, 0)])], 1.0).is_valid(), "2-point contour rejected")
	check(not ForgeSolid.from_mesh(PackedVector3Array([Vector3.ZERO, Vector3.ONE, Vector3.UP, Vector3.RIGHT]), PackedInt32Array([0, 1, 2, 0, 1, 9])).is_valid(), "bad index rejected")
	check(not ForgeSolid.box(Vector3.ONE, true).transformed(Transform3D(Basis(), Vector3(INF, 0, 0))).is_valid(), "inf transform rejected")
	# extrude / revolve / hull / mass
	var sq := PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	var ex := ForgeSolid.extrude([sq], 2.0)
	check(ex.is_valid() and absf(ex.volume() - 2.0) < 1e-6, "extrude volume 2.0 (%f)" % ex.volume())
	var prof := PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	var rv := ForgeSolid.revolve([prof], 64, 360.0)
	check(rv.is_valid() and absf(rv.volume() - PI) < 0.02, "revolve volume ~pi (%f)" % rv.volume())
	var bx := ForgeSolid.box(Vector3(2, 1, 0.5), true)
	var mp := bx.mass_properties(1000.0)
	check(absf(mp.mass - 1000.0) < 0.01 and (mp.com as Vector3).length() < 1e-5, "mass 1000, com at origin")
	check(absf(mp.inertia.x.x - 1000.0 / 12.0 * (1.0 + 0.25)) < 0.5, "box inertia (%f)" % mp.inertia.x.x)
	# patches and edges of a box
	var pt := bx.patches(12.0)
	check(pt.count == 6, "box has 6 patches (%d)" % pt.count)
	var edges := bx.patch_edges(12.0)
	check(edges.size() == 12 and edges.all(func(e): return e.straight and absf(e.angle - 90.0) < 0.5), "box has 12 straight convex edges (%d)" % edges.size())
	var cyl := ForgeSolid.cylinder(1.0, 0.5, -1.0, 48, true)
	check(cyl.patches(12.0).count == 3, "cylinder has 3 patches (%d)" % cyl.patches(12.0).count)
	check(cyl.patch_edges(12.0).size() == 2, "cylinder has 2 rim loops (%d)" % cyl.patch_edges(12.0).size())
	var rc := bx.raycast(Vector3(0, 0, 5), Vector3(0, 0, -1))
	check(rc.hit and absf(rc.t - 4.75) < 1e-4, "raycast hits the top face at 4.75")
	# pack / unpack
	var pk := cyl.pack_mesh()
	var back := ForgeSolid.from_packed(pk)
	check(back.is_valid() and absf(back.volume() - cyl.volume()) < 1e-4, "pack/unpack round trip")
	check(ForgeSolid.unpack_mesh(pk, 12.0).vertices.size() > 0, "unpack_mesh gives render arrays")
	check(not ForgeSolid.from_packed(PackedByteArray([1, 2, 3])).is_valid(), "garbage pack rejected")
	check(cyl.to_stl().size() == 84 + 50 * cyl.tri_count(), "STL size matches")
	# round (opening) with minkowski
	var t1 := Time.get_ticks_usec()
	var rad := 0.1
	var ball := ForgeSolid.sphere(rad, 16)
	var rounded := bx.minkowski_diff(ball).minkowski_sum(ball)
	var t2 := (Time.get_ticks_usec() - t1) / 1000.0
	check(rounded.is_valid() and rounded.volume() < bx.volume() and rounded.volume() > bx.volume() * 0.9, "box rounded by minkowski opening (%.4f of %.4f) in %.1f ms" % [rounded.volume(), bx.volume(), t2])
	# time budget
	ForgeSolid.begin_budget(1)
	var big := ForgeSolid.sphere(1.0, 256)
	var big2 := ForgeSolid.sphere(1.0, 250).transformed(Transform3D(Basis(), Vector3(0.3, 0.2, 0.1)))
	var slow := big.minkowski_sum(big2)
	ForgeSolid.end_budget()
	check(not slow.is_valid() and "budget" in slow.get_error(), "time budget cancels slow work (%s)" % slow.get_error())
	# hulls
	var pot := ForgeSolid.box(Vector3(2, 0.2, 2), true).unite(ForgeSolid.box(Vector3(0.2, 1.5, 0.2), true).transformed(Transform3D(Basis(), Vector3(0.9, 0.7, 0.9))))
	t1 = Time.get_ticks_usec()
	var hulls := pot.convex_hulls(8, 32, 20000, 3000)
	var th := (Time.get_ticks_usec() - t1) / 1000.0
	var verts_ok := hulls.all(func(h): return h.size() <= 64)
	check(hulls.size() >= 1 and hulls.size() <= 8 and verts_ok, "convex decomposition: %d hulls in %.0f ms" % [hulls.size(), th])
	var tor := ForgeSolid.revolve([PackedVector2Array([Vector2(1.0, 0), Vector2(1.3, 0), Vector2(1.3, 0.3), Vector2(1.0, 0.3)])], 48, 360.0)
	t1 = Time.get_ticks_usec()
	var th2 := tor.convex_hulls(8, 32, 40000, 3000)
	print("[m] time: ring decomposition %d hulls in %.0f ms" % [th2.size(), (Time.get_ticks_usec() - t1) / 1000.0])
	check(th2.size() >= 2, "ring splits into several hulls (%d)" % th2.size())
	# threads: several workers at once
	var tasks: Array[int] = []
	var results := []
	results.resize(8)
	for i in 8:
		tasks.append(WorkerThreadPool.add_task(func():
			var rr := RandomNumberGenerator.new(); rr.seed = i
			var ok := true
			for k in 40:
				var s := rnd_solid(rr).unite(rnd_solid(rr))
				ok = ok and s.is_valid()
			results[i] = ok))
	for t in tasks: WorkerThreadPool.wait_for_task_completion(t)
	check(results.all(func(x): return x == true), "8 worker threads run booleans together")
	print("[m] ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	quit(0 if fails == 0 else 1)

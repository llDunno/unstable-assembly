extends Node
## Map test (offline): generates every map, checks the tags promised in docs/DESIGN.md, that every prop id exists,
## that spawns stand on solid ground with room above, and the arena's mirror symmetry. Prints generation times.
## Run: ./gd run -- --no-ui --no-save --test=res://tests/a_maps.gd
var _fails := 0

func _check(ok: bool, what: String) -> void:
	print("[a_maps] ", "ok   " if ok else "FAIL ", what)
	if not ok: _fails += 1

func _ready() -> void:
	get_tree().create_timer(55.0).timeout.connect(func() -> void: print("[a_maps] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _run() -> void:
	for id in Registry.MAPS:
		var m := Registry.new_map(id)
		var v := VoxelWorld.new(); add_child(v); v.setup(null)
		var t0 := Time.get_ticks_msec()
		m.generate(v, 1234)
		var t1 := Time.get_ticks_msec()
		v.finish_generation()
		print("[a_maps] %s: generate %d ms, finish_generation (collision) %d ms" % [id, t1 - t0, Time.get_ticks_msec() - t1])
		_check(m.title() != "" and m.description() != "" and not m.modes().is_empty(), "%s has title, description, modes %s" % [id, m.modes()])
		for mode: String in m.modes(): _check(Registry.MODES.has(mode), "%s mode %s exists" % [id, mode])
		_check(m.sky().has_all(["top", "horizon", "sun_deg", "energy"]), "%s sky" % id)
		for team in 3:
			var sp := m.spawns(team)
			_check(not sp.is_empty(), "%s spawns(%d): %d" % [id, team, sp.size()])
			var bad := 0
			for xf: Transform3D in sp:
				var c := Vector3i(xf.origin.floor())
				if m is SurfBase:   # a Slipstream course floats: no voxel ground, the spawn must stand on stage 0's start pad
					if not (m as SurfBase).course().in_start(0, xf.origin): bad += 1
					continue
				if not v.in_bounds(c) or v.get_block(c + Vector3i(0, -1, 0)) == 0 or v.get_block(c) != 0 or v.get_block(c + Vector3i(0, 1, 0)) != 0 or v.get_block(c + Vector3i(0, 2, 0)) != 0: bad += 1
			_check(bad == 0, "%s spawns(%d) stand on solid ground with headroom (%d bad)" % [id, team, bad])
		var decor := Node3D.new(); add_child(decor)
		m.build_decor(decor)
		var n := 0
		for d in decor.get_children(): if d.get_meta("kind", "") == "decor": n += 1
		print("[a_maps] %s decor bodies: %d" % [id, n])
		var props := m.initial_props()
		var missing := 0
		for p: Dictionary in props: if not Registry.has_prop(p.id): missing += 1
		_check(missing == 0, "%s initial props %d, unknown ids %d" % [id, props.size(), missing])
		for pt: String in ["pickups", "drone_spawns", "vehicles"]:
			var pts := m.points(pt)
			if id in ["bunker", "farmstead"] or m is SurfBase: continue   # indoor map for one mode: no drones or vehicles; Slipstream has no weapons, drones or cars
			_check(pts.size() >= (8 if pt == "pickups" else 1), "%s points %s: %d" % [id, pt, pts.size()])
			for p in pts: if not v.in_bounds(Vector3i((p as Vector3).floor())): _fails += 1; print("[a_maps] FAIL out-of-bounds ", pt, p)
		match id:
			"town": _check(props.size() >= 150, "town has %d loose props (>= 150)" % props.size())
			"stackpads":
				var pads := m.points("pads")
				_check(pads.size() == 12, "12 pads")
				var ok := true
				for i in pads.size():
					for j in range(i + 1, pads.size()): if Vector2(pads[i].x - pads[j].x, pads[i].z - pads[j].z).length() < 6.0: ok = false
					var c := Vector3i((pads[i] as Vector3).floor())
					for dz in 6: for dx in 6:
						if v.get_block(c + Vector3i(dx, -1, dz)) == 0 or v.get_block(c + Vector3i(dx, 0, dz)) != 0: ok = false
				_check(ok, "pads are solid 6x6 at floor level, spaced >= 6 m")
			"arena": _arena(v, m)
		decor.free(); v.free()
	print("[a_maps] ", "PASS" if _fails == 0 else "FAIL (%d)" % _fails)
	get_tree().quit(_fails)

func _arena(v: VoxelWorld, m: MapDef) -> void:
	var asym := 0
	var swap := {Registry.block_id("red"): Registry.block_id("blue"), Registry.block_id("core_red"): Registry.block_id("core_blue")}
	for y in 48:
		for z in 128:
			for x in 64:
				var a := v.get_block(Vector3i(x, y, z)); var b := v.get_block(Vector3i(127 - x, y, z))
				if swap.get(a, a) != b: asym += 1
	_check(asym == 0, "arena is mirror symmetric about x=64 (%d cells differ)" % asym)
	var c1: Vector3i = Vector3i((m.points("core_1")[0] as Vector3).round()); var c2: Vector3i = Vector3i((m.points("core_2")[0] as Vector3).round())
	var ok := c1.x < 64 and c2.x >= 64
	for d in 8:
		var o := Vector3i(d & 1, (d >> 1) & 1, (d >> 2) & 1)
		ok = ok and v.get_block(c1 + o) == Registry.block_id("core_red") and v.get_block(c2 + o) == Registry.block_id("core_blue")
	_check(ok, "cores are 2x2x2 core_red (team 1) and core_blue (team 2)")

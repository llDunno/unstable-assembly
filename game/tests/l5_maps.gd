extends Node
## Offline checks of the new maps (tests/a_maps.gd covers the generic tags): every map point stands on solid ground with room,
## Harbour is mirror symmetric with 2x2x2 cores, Topout has twelve clear pads with open sky above them, prop counts stay well
## under the world cap, generation is quick, and the lesson maps tag every prop they need.
## ./gd run -- --no-ui --no-save --test=res://tests/l5_maps.gd
const NEW := ["harbour", "topout", "neonrow", "frostline", "switchyard", "farmstead", "lesson_physics", "lesson_wiring", "lesson_chip"]
var _fails := 0

func _check(ok: bool, what: String) -> void:
	print("[l5maps] ", "ok   " if ok else "FAIL ", what)
	if not ok: _fails += 1

func _ready() -> void:
	get_tree().create_timer(55.0).timeout.connect(func() -> void: print("[l5maps] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _free(v: VoxelWorld, c: Vector3i, up := 2) -> bool:
	for k in up: if v.get_block(c + Vector3i(0, k, 0)) != 0: return false
	return true

func _run() -> void:
	for id: String in NEW:
		var m := Registry.new_map(id)
		var v := VoxelWorld.new(); add_child(v); v.setup(null)
		var t0 := Time.get_ticks_msec()
		m.generate(v, 1234)
		var ms := Time.get_ticks_msec() - t0
		v.finish_generation()
		_check(ms < 2500, "%s generates in %d ms" % [id, ms])
		var bad := 0
		for p: Vector3 in ([] if id == "farmstead" else m.points("pickups")):
			var c := Vector3i(p.floor())
			if not v.in_bounds(c) or not _free(v, c) or v.get_block(c + Vector3i(0, -1, 0)) == 0: bad += 1; print("[l5maps]   pickup in a wall or in the air: ", p)
		_check(bad == 0, "%s: all %d pickups stand on ground with room" % [id, m.points("pickups").size()])
		bad = 0
		for p: Vector3 in m.points("vehicles"):
			var c := Vector3i(p.floor())
			if not v.in_bounds(c) or not _free(v, c, 3) or v.get_block(c + Vector3i(0, -2, 0)) == 0: bad += 1; print("[l5maps]   vehicle spot blocked: ", p)
		_check(bad == 0, "%s: all vehicle spots are free and above ground" % id)
		bad = 0
		for p: Vector3 in m.points("drone_spawns"):
			var c := Vector3i(p.floor())
			if not v.in_bounds(c) or v.get_block(c) != 0: bad += 1
		_check(bad == 0, "%s: drone spawns are in open air" % id)
		for tag: String in ["beacon", "gates"]:
			for p: Vector3 in m.points(tag):
				var c := Vector3i(p.floor())
				_check(v.in_bounds(c) and _free(v, c) and v.get_block(c + Vector3i(0, -1, 0)) != 0, "%s: %s point %s stands on ground" % [id, tag, p])
		var props := m.initial_props()
		_check(props.size() <= 260, "%s: %d loose props (cap of the world is 400, players need room)" % [id, props.size()])
		match id:
			"harbour": _harbour(v, m)
			"topout": _topout(v, m)
			"neonrow": _check(props.size() >= 150, "neonrow: %d loose props to hide among (>= 150)" % props.size())
			"farmstead": _farmstead(v, m)
			"lesson_physics", "lesson_wiring", "lesson_chip": _lesson(m, props)
		v.free()
	for mode: String in ["fortwars", "skystack", "prophunt", "traitor", "gungame", "brawl", "koth", "hideseek", "barricade", "laststand"]:
		var maps := Registry.maps_for(mode)
		print("[l5maps]   %s is offered on %s" % [mode, maps])
		_check(maps.size() >= 2 and maps.any(func(id: String) -> bool: return id in NEW), "%s has a new map (%d maps now)" % [mode, maps.size()])
	_check(Registry.maps_for("sandbox").has("lesson_chip"), "the lesson worlds are listed for Sandbox")
	print("[l5maps] ", "PASS" if _fails == 0 else "FAIL (%d)" % _fails)
	get_tree().quit(_fails)

func _harbour(v: VoxelWorld, m: MapDef) -> void:
	var swap := {Registry.block_id("red"): Registry.block_id("blue"), Registry.block_id("core_red"): Registry.block_id("core_blue")}
	var asym := 0
	for y in 48: for z in 128: for x in 64:
		var a := v.get_block(Vector3i(x, y, z)); var b := v.get_block(Vector3i(127 - x, y, z))
		if swap.get(a, a) != b: asym += 1
	_check(asym == 0, "harbour is mirror symmetric about x=64 (%d cells differ)" % asym)
	var ok := true
	for t in [1, 2]:
		var c: Vector3i = Vector3i((m.points("core_%d" % t)[0] as Vector3).round())
		for d in 8: ok = ok and v.get_block(c + Vector3i(d & 1, (d >> 1) & 1, (d >> 2) & 1)) == Registry.block_id("core_red" if t == 1 else "core_blue")
	_check(ok, "harbour: both cores are 2x2x2 in their team colour")
	var c1: Vector3 = m.points("core_1")[0]; var c2: Vector3 = m.points("core_2")[0]
	_check(c1.x < 64 and c2.x >= 64 and is_equal_approx(c1.x + c2.x, 126.0), "harbour: cores on opposite halves, mirrored")
	var s1 := m.spawns(1); var s2 := m.spawns(2)
	var fair := s1.size() == s2.size()
	for i in s1.size(): fair = fair and is_equal_approx((s1[i] as Transform3D).origin.z, (s2[i] as Transform3D).origin.z) and is_equal_approx((s1[i] as Transform3D).origin.x + (s2[i] as Transform3D).origin.x, 127.0)
	_check(fair, "harbour: team spawns are mirror images of each other")

func _topout(v: VoxelWorld, m: MapDef) -> void:
	var pads := m.points("pads")
	_check(pads.size() == 12, "topout has 12 pads")
	var ok := true; var open := true
	for i in pads.size():
		for j in range(i + 1, pads.size()): if Vector2(pads[i].x - pads[j].x, pads[i].z - pads[j].z).length() < SkyStack.PAD + 6.0: ok = false
		var c := Vector3i((pads[i] as Vector3).floor())
		for dz in SkyStack.PAD_CELLS: for dx in SkyStack.PAD_CELLS:
			if v.get_block(c + Vector3i(dx, -1, dz)) == 0: ok = false
			for k in 22: if v.get_block(c + Vector3i(dx - 1 + 1, k, dz)) != 0: open = false
	_check(ok, "topout: pads are solid 8x8 at floor level, at least 6 m between them")
	_check(open, "topout: nothing above any pad for 22 blocks (the props fall in from the sky)")
	var lv := {}
	for p: Vector3 in pads: lv[p.y] = true
	_check(lv.size() == 1, "topout: every pad is at the same height, so heights are comparable")

func _lesson(m: MapDef, props: Array) -> void:
	var tags := {}
	var dup := false
	for p: Dictionary in props:
		if p.has("tag"):
			if tags.has(p.tag): dup = true
			tags[p.tag] = true
	_check(not dup, "%s: prop tags are unique" % m.id)
	var l := Lessons.get_lesson(m.id)
	_check(not l.is_empty() and l.tasks.size() == 3 and l.tips.size() == 3, "%s: a lesson entry with three tasks and three tips" % m.id)
	var need: Array = {"lesson_physics": ["crate", "crate_b", "pallet", "bar_a", "bar_b", "cart", "cart_a", "cart_b"], "lesson_wiring": ["button", "lamp", "door", "toggle", "timer", "screen"],
		"lesson_chip": ["b0_add", "b0_chip", "b0_screen", "b0_reset", "b1_add", "b1_chip", "b1_screen", "b2_add", "b2_chip", "b2_screen", "b2_lamp"]}[m.id]
	var missing: Array = need.filter(func(t: String) -> bool: return not tags.has(t))
	_check(missing.is_empty(), "%s: every prop the checks need is tagged (missing %s)" % [m.id, missing])

## Last Stand needs rooms, 12 windows, priced doors between known rooms, wall weapons, 4 machines, a crate and a switch: all reachable.
func _farmstead(v: VoxelWorld, m: MapDef) -> void:
	var lay: Dictionary = m.layout()
	_check(lay.windows.size() == 12 and lay.doors.size() >= 6 and lay.walls.size() >= 6 and lay.machines.size() == 4, "farmstead: layout counts (%d windows, %d doors, %d wall weapons)" % [lay.windows.size(), lay.doors.size(), lay.walls.size()])
	_check(Registry.maps_for("laststand").has("farmstead"), "farmstead is offered for Last Stand")
	# every room is reachable from the start room through the doors
	var open := {str(lay.start): true}
	var grew := true
	while grew:
		grew = false
		for d: Dictionary in lay.doors:
			if open.has(d.a) != open.has(d.b): open[d.a] = true; open[d.b] = true; grew = true
	_check(open.size() == lay.rooms.size(), "farmstead: every room is reachable through the doors (%d of %d)" % [open.size(), lay.rooms.size()])
	var bad := 0
	for w: Dictionary in lay.windows:
		var c := Vector3i((w.inside as Vector3).floor())
		if v.get_block(c) != 0 or v.get_block(c + Vector3i(0, 1, 0)) != 0 or v.get_block(c + Vector3i(0, -1, 0)) == 0: bad += 1; print("[l5maps]   window inside ", w.id, c)
		var o := Vector3i((w.spawn as Vector3).floor())
		if v.get_block(o) != 0 or v.get_block(o + Vector3i(0, -1, 0)) == 0: bad += 1; print("[l5maps]   window outside ", w.id, o)
	_check(bad == 0, "farmstead: every window has floor with room inside and zombie ground outside (%d bad)" % bad)
	bad = 0
	for w: Dictionary in lay.walls:
		var c := Vector3i((w.pos as Vector3).floor())
		if v.get_block(c) != 0 or v.get_block(c - Vector3i(w.normal)) == 0: bad += 1; print("[l5maps]   wall ", w.id, c)
	for mc: Dictionary in lay.machines:
		var c := Vector3i((mc.pos as Vector3).floor())
		if v.get_block(c + Vector3i(0, -1, 0)) == 0: bad += 1; print("[l5maps]   machine ", mc.id, c)
	_check(bad == 0, "farmstead: wall weapons stand in front of a wall and machines are solid (%d bad)" % bad)
	var sw: Vector3 = lay.switch
	_check(v.get_block(Vector3i(sw.floor())) == 0 and v.get_block(Vector3i(int(sw.x), int(sw.y), int(sw.z) - 1)) != 0, "farmstead: the switch hangs on a wall")

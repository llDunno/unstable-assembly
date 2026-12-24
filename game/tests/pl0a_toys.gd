extends Node
## Wave A, first minute: the Yard has a car that works and a stack that falls over, in view and a few steps from every spawn.
##   ./gd run -- --host --map=yard --port=34040 --no-ui --no-save --test=res://tests/pl0a_toys.gd
var fails := 0

func check(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print("[pl0a-toys] ", "ok   " if ok else "FAIL ", what)

func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func(): print("[pl0a-toys] FAIL timeout"); get_tree().quit(1))
	await get_tree().create_timer(2.5).timeout
	var w: World = Game.world
	var car: Prop = null
	var crates: Array[Prop] = []
	for p: Prop in w.props.props.values():
		if p.def_id == "vehicle_car_sedan": car = p
		elif p.def_id == "proto_box_c" and Vector2(p.global_position.x - 61.0, p.global_position.z - 56.0).length() < 1.0: crates.append(p)
	check(car != null and crates.size() == 10, "a car and a stack of 10 boxes are there")
	if car == null or crates.size() != 10: get_tree().quit(1); return
	crates.sort_custom(func(a: Prop, b: Prop) -> bool: return a.global_position.y < b.global_position.y or (is_equal_approx(a.global_position.y, b.global_position.y) and a.global_position.x < b.global_position.x))
	# in view and close from every spawn, and nobody spawns inside them
	for xf: Transform3D in w.map.spawns(0):
		var fwd := -xf.basis.z; fwd.y = 0.0
		for t: Prop in [car, crates[0]]:
			var d := t.global_position - xf.origin; d.y = 0.0
			var ang := rad_to_deg(fwd.angle_to(d))
			check(d.length() < 9.5 and ang < 55.0, "spawn %s sees %s at %.1f m, %.0f degrees off centre" % [str(xf.origin), t.def_id, d.length(), ang])
	var top_y := crates[9].global_position.y
	await get_tree().create_timer(3.0).timeout
	check(absf(crates[9].global_position.y - top_y) < 0.3 and absf(car.global_position.x - 68.0) < 1.0, "left alone, the stack stands and the car stays")
	# the car works: a driver gets in and goes
	var me := PlayerInfo.new(); me.id = 3001; me.name = "Driver"; me.ready = true; me.alive = true
	me.position = car.global_position + Vector3(0, 0, 2.0)
	Game.players[me.id] = me
	var start := car.global_position
	check(w.vehicles.enter(me, car), "the player can get in")
	for i in 12:
		w.vehicles._sv_input(me.id, [1.0, 0.0, 0])
		await get_tree().create_timer(0.2).timeout
	var moved := car.global_position.distance_to(start)
	check(moved > 3.0, "and drive it: %.1f m in 2.4 s" % moved)
	w.vehicles.exit(me)
	# the stack comes down when it is hit: a punt (what the gravity gun does) knocks the eighth box out and the boxes above drop,
	# a second one on the top box sends it off the top
	var before := crates[9].global_position
	for c in crates: c.sleeping = false
	var punt := func(c: Prop) -> void: c.sleeping = false; c.apply_central_impulse(Vector3(1.0, 0.0, 0.0) * minf(c.mass, ToolServer.GRAV_MAX_MASS) * ToolServer.PUNT_SPEED)
	punt.call(crates[7])
	await get_tree().create_timer(1.5).timeout
	var mid := crates[9].global_position
	check(before.y - mid.y > 0.2, "a shove on the eighth box: the boxes above it drop (top box fell %.2f m)" % (before.y - mid.y))
	punt.call(crates[9])
	await get_tree().create_timer(2.5).timeout
	var after := crates[9].global_position
	check(before.y - after.y > 1.0 or Vector2(after.x - before.x, after.z - before.z).length() > 1.0, "a second one on the top box brings it off the stack (moved %.1f m sideways, fell %.1f m)" % [Vector2(after.x - before.x, after.z - before.z).length(), before.y - after.y])
	print("[pl0a-toys] ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	get_tree().quit(1 if fails else 0)

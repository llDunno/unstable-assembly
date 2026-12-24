extends Node
## Barricade variant "Rolling Fortress" (idea 131) on the Flatgrass with fake players on a dedicated server: the truck is on a loop route, stands still in the
## setup, drives while a wave is on, carries the Beacon, props put on its deck are unfrozen and welded and ride with it, zombies come at the truck and hit
## the Beacon, the gates follow the truck, the building rule around the Beacon is 1.3 m. Exit code 0 = pass.
## ./gd run -- --server --port=33702 --no-save --rule-scale=0.1 --map=flatgrass --mode=barricade --barricade-waves=5 --barricade_variant=1 --test=res://tests/v4_truck.gd
var mode: Node
var world: World
var bots: ZBots
var failures := 0
var riders := {}   ## peer -> local position on the deck: what a real client does by itself (player/platform.gd)

func _check(ok: bool, msg: String) -> void:
	print("[v4_truck] ", "ok   " if ok else "FAIL ", msg)
	if not ok: failures += 1

func _until(cond: Callable, seconds: float) -> bool:
	var t := Time.get_ticks_msec()
	while not cond.call():
		await get_tree().process_frame
		if Time.get_ticks_msec() - t > seconds * 1000.0: return false
	return true

func _ready() -> void:
	get_tree().create_timer(float(Config.args.get("limit", 100))).timeout.connect(func(): _check(false, "timeout (phase %s sub %s wave %s)" % [str(mode.phase), str(mode.sub), str(mode.wave)]); _end())
	_run.call_deferred()

func _physics_process(_dt: float) -> void:
	if mode == null or mode.truck == null: return
	for peer: int in riders:
		var p: PlayerInfo = Game.players.get(peer)
		if p != null and p.alive: p.position = mode.truck.prop.global_transform * riders[peer]

func _end() -> void:
	print("[v4_truck] ", "PASS" if failures == 0 else "FAIL")
	get_tree().quit(0 if failures == 0 else 1)

func _run() -> void:
	await get_tree().create_timer(0.6).timeout
	world = Game.world; mode = world.mode
	var t: V4Truck = mode.truck
	_check(mode.variant_on and t != null and t.prop != null, "the variant is on and the truck exists")
	_check(t.loop and t.route.size() == 4, "the route is a loop of four legs on the Flatgrass %s" % [t.route])
	var start: Vector3 = t.prop.global_position
	_check(absf(start.y - (world.map.surface_y(start.x, start.z) + V4Truck.CENTER_Y)) < 0.3, "it stands on the ground (y %.2f)" % start.y)
	_check(not t.prop.freeze and not t.prop.sleeping and t.prop.mass >= 4000.0 and not t.prop.can_sleep, "a live heavy prop that never sleeps, so the snapshots carry it (mass %.0f)" % t.prop.mass)
	_check(mode.beacon.distance_to(t.beacon_world()) < 0.01 and t.on_deck(mode.beacon, 1.0), "the Beacon stands on the deck (%s)" % mode.beacon)
	mode.tune.set_key("start_coins", 600)
	bots = ZBots.new(mode); add_child(bots)
	bots.accuracy = 0.0   # nobody shoots: the wave lasts and the zombies come
	bots.shop = false; bots.abilities = false   # and nobody buys things that the fake player would drop into the truck
	bots.add(2, ["gunner", "builder"])
	var a: PlayerInfo = bots.bots[0]; var b: PlayerInfo = bots.bots[1]
	_check(await _until(func(): return mode.phase == GameMode.Phase.BUILD, 20.0), "setup begins")
	riders[a.id] = t.prop.global_transform.affine_inverse() * a.position; riders[b.id] = riders[a.id] + Vector3(0.8, 0, -0.6)
	_check(a.alive and t.on_deck(a.position, 2.5), "players spawn on the deck (%s)" % [t.prop.global_transform.affine_inverse() * a.position])
	# eight arrivals in a row: every spot is on the deck and nobody stands closer than 1.5 m to another (the grid spread gives 1.6 m; the old 3 x 3 m of random picks gave about 1 m)
	var spots: Array = []
	var rng := RandomNumberGenerator.new(); rng.seed = 7
	for i in 8: spots.append(t.deck_point(rng, spots))
	var closest := 99.0
	var all_on := true
	for i in spots.size():
		if not t.on_deck(spots[i], 2.0): all_on = false
		for j in range(i + 1, spots.size()): closest = minf(closest, Vector2(spots[i].x - spots[j].x, spots[i].z - spots[j].z).length())
	_check(all_on and closest >= 1.5, "eight spawns one after the other are on the deck and at least 1.5 m apart (closest %.2f m)" % closest)
	await get_tree().create_timer(1.0).timeout
	_check(t.speed < 0.01 and t.prop.global_position.distance_to(start) < 0.2, "the truck stands still during the setup")
	# the building rule (before anything is bought)
	var near: Vector3 = t.beacon_world() + Vector3(0.6, 0, 0.3)
	var far: Vector3 = t.prop.global_transform * Vector3(0, 0, -3.5)
	var r_near: bool = mode.rule_can_spawn_prop(a, "proto_box_a", near); var r_far: bool = mode.rule_can_spawn_prop(a, "proto_box_a", far)
	_check(not r_near and r_far, "1 m from the Beacon is forbidden, 3.5 m away is allowed (%s %s, coins %s)" % [str(r_near), str(r_far), str(mode.eco.coins(a.id))])
	# a prop on the deck, frozen by its owner: it is unfrozen and welded
	var loc := Vector3(0.0, -V4Truck.CENTER_Y + V4Truck.DECK_TOP + 0.6, -3.0)
	var pr := world.props.spawn("proto_box_a", Transform3D(Basis(), t.prop.global_transform * loc), a.id, true)
	_check(pr != null and pr.user_frozen, "a crate is put on the deck and frozen by its owner")
	t.weld_props()
	_check(not pr.user_frozen and t.welded.has(pr.pid), "within half a second it is unfrozen and welded to the truck")
	var ground_prop := world.props.spawn("proto_box_a", Transform3D(Basis(), Vector3(start.x + 12.0, world.map.surface_y(start.x, start.z) + 1.0, start.z)), a.id, true)
	t.weld_props()
	_check(ground_prop != null and ground_prop.user_frozen and not t.welded.has(ground_prop.pid), "a frozen crate on the ground is left alone")
	var rel0: Vector3 = t.prop.global_transform.affine_inverse() * pr.global_position
	# the wave
	_check(await _until(func(): return mode.sub == "wave", 40.0), "the first wave starts")
	var p0: Vector3 = t.prop.global_position
	_check(await _until(func(): return t.speed > 1.0, 6.0), "the truck sets off (%.2f m/s)" % t.speed)
	var pos_prev := t.prop.global_position
	await get_tree().create_timer(2.5).timeout
	var moved := t.prop.global_position.distance_to(p0)
	_check(moved > 2.0 and t.travelled > 2.0, "it drives (%.1f m in a few seconds, %.0f m travelled)" % [moved, t.travelled])
	_check(absf(t.prop.global_position.y - pos_prev.y) < 0.6, "and keeps its height")
	var rel1: Vector3 = t.prop.global_transform.affine_inverse() * pr.global_position if is_instance_valid(pr) else Vector3(99, 99, 99)
	_check(rel1.distance_to(rel0) < 0.5, "the welded crate has not moved on the deck (%.2f m)" % rel1.distance_to(rel0))
	_check(mode.beacon.distance_to(t.beacon_world()) < 0.01 and t.on_deck(mode.beacon, 1.0), "the Beacon is where the truck carries it")
	_check(a.position.distance_to(t.prop.global_position) < 6.0, "the players on the deck are within reach of the truck")
	# a wall of frozen crates across the road ahead: the truck clears its way instead of standing there for ever
	var wall: Array[int] = []
	var cx := t.prop.global_transform
	for row in 3:
		for k in range(-3, 4):
			var wp := world.props.spawn("proto_box_a", Transform3D(cx.basis, cx * Vector3(float(k), -V4Truck.CENTER_Y + 0.6 + float(row), 8.5)), a.id, true)
			if wp != null: wall.append(wp.pid)
	var wall_at: Vector3 = cx * Vector3(0, 0, 8.5)
	_check(wall.size() >= 18, "a wall of %d frozen crates is built across the road" % wall.size())
	_check(await _until(func(): return t.cleared > 0, 14.0), "the stalled truck clears its way (%d things, %d stalls)" % [t.cleared, t.stalls])
	var left := 0
	for pid in wall: if world.props.get_prop(pid) != null: left += 1
	_check(left == 0, "no crate of the wall is left (%d)" % left)
	_check(await _until(func(): return is_instance_valid(t.prop) and t.prop.global_position.distance_to(wall_at) < 3.0, 16.0), "and drives on through where the wall stood")
	await get_tree().create_timer(2.0).timeout
	_check(t.speed > 1.0 and t.prop.linear_velocity.length() > 0.8, "at speed again (%.2f m/s commanded, %.2f real)" % [t.speed, t.prop.linear_velocity.length()])
	var gates: Array = mode.gates.duplicate()
	var near_gates := 0
	for g: Vector3 in gates: if g.distance_to(t.prop.global_position) < 70.0: near_gates += 1
	_check(near_gates == 4, "the four gates are in a ring around the truck")
	# zombies
	var hp0: float = mode.beacon_hp
	_check(await _until(func(): return world.npcs.count() > 0, 15.0), "zombies are spawned")
	var hunting := 0
	for n: Npc in world.npcs.list(): if not n.to_point: hunting += 1
	_check(hunting == world.npcs.count(), "every zombie hunts the people on the truck (%d of %d)" % [hunting, world.npcs.count()])
	var boarded := [0]
	var hit := await _until(func():
		var onboard := 0
		for n: Npc in world.npcs.list():
			var l: Vector3 = t.prop.global_transform.affine_inverse() * n.pos
			if absf(l.x) <= V4Truck.DECK_X and l.z >= V4Truck.DECK_Z0 and l.z <= V4Truck.DECK_Z1: onboard += 1
		boarded[0] = maxi(boarded[0], onboard)
		return boarded[0] >= 1 and (mode.beacon_hp < hp0 or boarded[0] >= 3) or mode.phase == GameMode.Phase.END, 70.0)
	_check(hit and boarded[0] >= 1, "zombies climb onto the deck (%d at once); the Beacon holds %.0f of %.0f" % [boarded[0], mode.beacon_hp, hp0])
	var s: Dictionary = mode.state()
	_check(s.bar.truck.pid == t.prop.pid and s.bar.truck.travelled > 2, "the state for the clients carries the truck")
	_end()

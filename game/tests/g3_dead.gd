extends Node
## Deadlands on the Frontier (team G3): a dedicated server with fake players on a streamed world. The plan of places (sheds, radio tower, exit,
## truck), loot and the truck that appear when somebody comes near, the dead that spawn and leave with the players, a night horde, the radio win.
## ./gd run -- --server --port=32970 --no-save --map=frontier --mode=deadlands --world-size=1024x128x1024 --world-dir=<abs dir> --seed=4242 --rule-scale=0.05 --test=res://tests/g3_dead.gd
var world: World
var mode
var ps: Array[PlayerInfo] = []
var fails := 0

func _ready() -> void:
	get_tree().create_timer(140.0).timeout.connect(func() -> void: _check(false, "timeout"); _finish())
	_run.call_deferred()

func _check(ok: bool, msg: String) -> void:
	print("[g3d] ", "ok   " if ok else "FAIL ", msg)
	if not ok: fails += 1

func _finish() -> void:
	print("[g3d] ", "PASS" if fails == 0 else "FAIL", " ", fails)
	get_tree().quit(0 if fails == 0 else 1)

func _until(cond: Callable, seconds := 20.0) -> bool:
	var t := Time.get_ticks_msec()
	while not cond.call():
		await get_tree().process_frame
		if Time.get_ticks_msec() - t > seconds * 1000.0: return false
	return true

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _join(n: int) -> void:
	for i in n:
		var p := PlayerInfo.new()
		p.id = 3001 + i; p.name = "Bot%d" % (3001 + i); p.uid = "u%d" % (3001 + i)
		Game.players[p.id] = p
		Game._enter(p)
		p.ready = true
		ps.append(p)

func _go(p: PlayerInfo, at: Vector3) -> void:
	world.players.teleport(p, Transform3D(Basis(), at))
	await _until(func() -> bool: return world.voxels.streamer.collision_ready(at), 40.0)
	await _wait(1.0)

func _run() -> void:
	await _until(func() -> bool: return Game.world != null and Game.world.mode != null and Game.world.mode.started == false, 10.0)
	world = Game.world; mode = world.mode
	await _wait(0.5)
	_join(2)
	_check(await _until(func() -> bool: return mode.phase == GameMode.Phase.PLAY and mode.started, 15.0), "reaches play")
	var a: PlayerInfo = ps[0]; var b: PlayerInfo = ps[1]
	var m := world.map
	var v := world.voxels
	_check(v.streaming and mode.streamed, "Deadlands runs on a streamed world %s" % str(v.size))
	await _plan(a)
	await _dead(a, b)
	await _places(a)
	await _horde(a, b)
	if str(Config.args.get("win", "radio")) == "truck": await _truck(a, b)
	else: await _radio(a, b)
	_finish()

func _plan(a: PlayerInfo) -> void:
	var m := world.map
	var sheds: Array = m.plan().sheds
	_check(sheds.size() >= 10, "the plan has %d sheds with loot" % sheds.size())
	for tag in ["truck", "radio", "exit"]:
		var p: Vector3 = m.points(tag)[0]
		_check(p.x > 20 and p.z > 20 and p.x < 1004 and p.z < 1004 and p.y > 30, "the %s point lies inside the world (%s)" % [tag, str(p)])
	var kinds_ok := true
	for k: String in YLoot.KINDS: if m.points("loot:" + k).is_empty(): kinds_ok = false
	_check(kinds_ok, "every kind of loot place has points")
	var far: float = Vector2(m.points("exit")[0].x - m.points("radio")[0].x, m.points("exit")[0].z - m.points("radio")[0].z).length()
	_check(far > 200.0, "radio and exit are far apart (%.0f m)" % far)
	_check(mode.lazy.pending() >= 20, "loot, parts, kegs and the truck wait for a player to come near (%d entries)" % mode.lazy.pending())
	_check(world.items.loot_count() < 40, "little lies on the ground at the start (%d)" % world.items.loot_count())
	_check(mode.truck_pid == 0 or world.props.get_prop(mode.truck_pid) != null, "the truck is not made before somebody is near")

func _dead(a: PlayerInfo, b: PlayerInfo) -> void:
	await _wait(5.0)
	var n := world.npcs.count()
	_check(n >= 6, "the dead wander near the players by day (%d)" % n)
	var ok := true
	var idle := 0
	for z: Npc in world.npcs.list():
		var d := minf(z.pos.distance_to(a.position), z.pos.distance_to(b.position))
		if d > NpcManager.CULL_DIST: ok = false
		if world.npcs._grid.standing_at(z.pos).x < 0: ok = false
		if z.idle: idle += 1
	_check(ok, "they all stand on loaded ground within %d m of a player" % int(NpcManager.CULL_DIST))
	_check(idle == n, "all of them idle until they hear you")
	# the players walk 400 m away: the old dead are gone, new ones come
	var old := world.npcs.list().map(func(z: Npc) -> int: return z.nid)
	var to_mid := (Vector3(512, 0, 512) - Vector3(a.position.x, 0, a.position.z)).normalized()
	var far := a.position + to_mid * 330.0
	far.y = world.map.surface_y(far.x, far.z) + 2.0
	await _go(a, far)
	await _go(b, far + Vector3(4, 0, 0))
	await _wait(14.0)
	var left := 0
	for z: Npc in world.npcs.list(): if z.nid in old: left += 1
	_check(left == 0, "the dead left behind are gone (%d of %d left)" % [left, old.size()])
	_check(world.npcs.count() >= 6, "and new ones came to the players' new place (%d)" % world.npcs.count())

func _places(a: PlayerInfo) -> void:
	var m := world.map
	var truck: Vector3 = m.points("truck")[0]
	var before := world.items.loot_count()
	await _go(a, truck + Vector3(0, 6, 8))
	await _wait(2.5)
	_check(mode.truck_pid != 0 and world.props.get_prop(mode.truck_pid) != null, "the truck appears when a player comes near it")
	var tr: Prop = world.props.get_prop(mode.truck_pid)
	_check(tr != null and tr.global_position.distance_to(truck) < 6.0, "it stands at the truck point")
	_check(world.items.loot_count() > before, "loot lay down around the first shed (%d -> %d items)" % [before, world.items.loot_count()])
	var s: Dictionary = m.plan().sheds[0]
	var inside := world.voxels.get_block(Vector3i(s.x, s.y, s.z)) == 0 and world.voxels.get_block(Vector3i(s.x + 3, s.y, s.z + 1)) == Registry.block_id("planks")
	_check(inside, "the shed is built: air inside, plank wall at its side")
	var radio: Vector3 = m.points("radio")[0]
	await _go(a, radio + Vector3(0, 12, 5))
	_check(world.voxels.get_block(Vector3i(floori(radio.x), floori(radio.y) - 1, floori(radio.z))) == Registry.block_id("cobble"), "the radio tower stands on its pad")
	var lamp := Registry.block_id("lamp")
	var lamps := 0
	for y in range(floori(radio.y), floori(radio.y) + 14): if world.voxels.get_block(Vector3i(floori(radio.x), y, floori(radio.z))) == lamp: lamps += 1
	_check(lamps >= 1, "with a lamp on top")

func _horde(a: PlayerInfo, b: PlayerInfo) -> void:
	mode.clock = mode.DAY_LEN + 1.0
	await _wait(2.5)
	_check(mode.night, "night falls")
	for z: Npc in world.npcs.list(): z.idle = false
	var n0 := world.npcs.count()
	await _wait(5.0)
	var hordes := 0
	for z: Npc in world.npcs.list(): if z.meta.get("horde", false): hordes += 1
	_check(hordes >= 2, "a horde spawned around the players at night (%d)" % hordes)
	var near := 0
	for z: Npc in world.npcs.list(): if z.pos.distance_to(a.position) < 60.0: near += 1
	_check(near >= 2, "and walks near the first player (%d within 60 m; %d in all, %d before)" % [near, world.npcs.count(), n0])
	_check(world.npcs._grid is NpcGridS and world.npcs._grid.page_count() < 400, "the path grid holds %d pages" % world.npcs._grid.page_count())
	var us: Array = world.npcs.perf()
	print("[g3d] npc tick p50 %d us, p95 %d us, max %d us, field %d us" % [us[0], us[1], us[2], us[3]])

func _truck(a: PlayerInfo, b: PlayerInfo) -> void:
	var exit: Vector3 = world.map.points("exit")[0]
	var tp: Vector3 = world.map.points("truck")[0]
	await _go(a, tp + Vector3(0, 3, 6))
	await _until(func() -> bool: return mode.truck_pid != 0 and world.props.get_prop(mode.truck_pid) != null, 10.0)
	var tr: Prop = world.props.get_prop(mode.truck_pid)
	for part: String in mode.TRUCK_PARTS: mode.truck_have[part] = true
	mode.truck_fuel = true
	_check(mode.truck_ready(), "the truck has its parts and fuel")
	# somebody drives it to the exit gate: the player sits in it (the server's seat bookkeeping), the truck is put there
	a.vehicle = mode.truck_pid
	await _go(b, exit + Vector3(0, 4, 8))
	tr.global_position = exit + Vector3(0, 2.0, 0); tr.linear_velocity = Vector3.ZERO
	a.position = exit + Vector3(0, 2.5, 0)
	_check(await _until(func() -> bool: return mode.phase == GameMode.Phase.END, 20.0), "a truck at the exit gate ends the round")

func _radio(a: PlayerInfo, b: PlayerInfo) -> void:
	var radio: Vector3 = world.map.points("radio")[0]
	await _go(a, radio + Vector3(2, 3, 0))
	await _go(b, radio + Vector3(-2, 3, 0))
	for item: String in mode.RADIO_PARTS: world.items.give(a, item, 1)
	mode.radio_fuel = true
	mode.night = false; mode.clock = 10.0
	var used: bool = mode.on_use(a, {})
	_check(used and mode.radio_left > 0.0, "with both parts and fuel the radio starts broadcasting (%.0f s left)" % mode.radio_left)
	_check(await _until(func() -> bool: return mode.phase == GameMode.Phase.END, 40.0), "holding the tower for the broadcast ends the round")

extends Node
## Getting up things (DEPTH 243, 244): a ladder climbs and tops out onto the platform, jump held against a wall of two blocks pulls
## you up while three is too high, E on a rope hangs you on it and the rope carries you, and the server lets all of it through without
## one correction.
## ./gd run -- --host --map=void --port=32901 --no-ui --no-save --test=res://tests/g1_climb.gd
const T := preload("res://tests/b_util.gd")
var w: World
var me: PlayerInfo
var lc: LocalController
var sp: ServerPlayer

func _ready() -> void:
	get_tree().create_timer(58.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "g1_climb"))
	await get_tree().process_frame
	w = Game.world
	me = T.player(1, Vector3(5, 1.05, 5))
	lc = w.players.local
	sp = w.players.server_player(1)
	var stone := Registry.block_id("stone")
	for x in range(0, 90): for z in range(0, 90): w.voxels.set_block(Vector3i(x, 0, z), stone)
	for i in 200:
		if w.voxels.is_idle(): break
		await get_tree().process_frame
	await wait(0.3)
	await _ladder()
	await _mantle()
	await _rope()
	T.finish(get_tree(), "g1_climb")

func wait(s: float) -> void:
	for i in maxi(1, roundi(s * 60.0)): await get_tree().physics_frame

func put_local(pos: Vector3, yaw: float) -> void:
	me.position = pos; me.yaw = yaw; me.pitch = 0.0
	sp.reset_motion(pos)
	lc.climb.cancel()
	lc.place(pos, yaw, lc.corr_echo)
	lc.pitch = 0.0
	lc.bot = {"yaw": yaw, "pitch": 0.0}

func press(inp: Dictionary) -> void:
	var b := {"yaw": lc.bot.get("yaw", 0.0), "pitch": lc.bot.get("pitch", 0.0)}
	b.merge(inp, true)
	lc.bot = b

func _ladder() -> void:
	var stone := Registry.block_id("stone"); var ladder := Registry.block_id("ladder")
	for x in range(30, 34): for z in range(30, 34): for y in range(1, 6): w.voxels.set_block(Vector3i(x, y, z), stone)   # a platform with its top at y = 6
	for y in range(1, 6): w.voxels.set_block(Vector3i(29, y, 31), ladder)
	await wait(0.3)
	var corr := sp.corr_id
	put_local(Vector3(29.5, 1.0, 31.5), -PI * 0.5)
	await wait(0.3)
	T.ok(not lc.climb.active(), "standing in a ladder cell without pressing anything does not grab it")
	press({"move": Vector2(0, -1)})
	await wait(0.6)
	T.ok(lc.climb.mode == Climb.LADDER and lc.global_position.y > 2.0, "forward grabs the ladder and climbs (y %.2f)" % lc.global_position.y)
	T.ok(sp.climbing and sp.climb_ok, "the server sees the climb flag and confirms a ladder")
	var y1 := lc.global_position.y
	press({"move": Vector2.ZERO})
	await wait(0.5)
	T.ok(absf(lc.global_position.y - y1) < 0.15 and lc.climb.active(), "letting go of the keys holds still on the rungs")
	press({"move": Vector2(0, 1)})
	await wait(0.3)
	T.ok(lc.global_position.y < y1 - 0.5, "back goes down")
	press({"move": Vector2(0, -1)})
	var best := 0.0
	for i in 60 * 5:
		await get_tree().physics_frame
		best = maxf(best, lc.global_position.y)
		if lc.global_position.y > 5.9 and not lc.climb.active() and lc.is_on_floor(): break
	T.ok(lc.global_position.y > 5.95 and lc.global_position.x > 29.9 and lc.is_on_floor(), "at the top forward pulls you onto the platform (%.2f, %.2f, %.2f)" % [lc.global_position.x, lc.global_position.y, lc.global_position.z])
	press({"move": Vector2.ZERO})
	await wait(0.4)
	T.ok(sp.corr_id == corr, "the server never corrected the climb (%d corrections)" % (sp.corr_id - corr))
	T.ok(me.health == 100, "and nothing hurt")

func _wall(x: int, high: int) -> void:
	var stone := Registry.block_id("stone")
	for xx in range(x, x + 4): for z in range(40, 46): for y in range(1, 1 + high): w.voxels.set_block(Vector3i(xx, y, z), stone)

func _mantle() -> void:
	_wall(40, 2); _wall(50, 3); _wall(60, 1)
	await wait(0.3)
	var corr := sp.corr_id
	put_local(Vector3(39.6, 1.0, 42.5), -PI * 0.5)
	await wait(0.3)
	press({"jump": true})
	for i in 90:
		await get_tree().physics_frame
		if lc.global_position.y > 2.9 and lc.is_on_floor(): break
	press({})
	await wait(0.2)
	T.ok(lc.global_position.y > 2.95 and lc.global_position.y < 3.2 and lc.global_position.x > 40.1 and lc.is_on_floor(), "jump held against a two block wall pulls you on top (%.2f, %.2f)" % [lc.global_position.x, lc.global_position.y])
	press({})
	await wait(0.3)
	T.ok(sp.corr_id == corr and me.health == 100, "the server lets the mantle through (%d corrections)" % (sp.corr_id - corr))
	put_local(Vector3(49.6, 1.0, 42.5), -PI * 0.5)
	await wait(0.3)
	press({"jump": true})
	var peak := 0.0
	for i in 90:
		await get_tree().physics_frame
		peak = maxf(peak, lc.global_position.y)
	T.ok(peak < 3.0 and lc.global_position.x < 50.0, "three blocks are too high (peak %.2f)" % peak)
	press({})
	put_local(Vector3(59.6, 1.0, 42.5), -PI * 0.5)
	await wait(0.3)
	press({"jump": true})
	var stepped := false
	for i in 90:
		await get_tree().physics_frame
		if lc.climb.mode == Climb.MANTLE: stepped = true
	T.ok(not stepped, "one block is an ordinary jump, no mantle")
	press({})

func _rope() -> void:
	var anchor := w.props.spawn("proto_box_a", Transform3D(Basis(), Vector3(70.5, 8.0, 70.5)), 1, true)
	var weight := w.props.spawn("proto_box_a", Transform3D(Basis(), Vector3(70.5, 1.6, 70.5)), 1, false)
	await wait(0.3)
	var cid := w.constraints.add("rope", anchor.pid, weight.pid, {"la": Vector3.ZERO, "lb": Vector3.ZERO}, 1)
	T.ok(cid != 0, "a rope between a hook and a weight")
	await wait(1.0)
	var corr := sp.corr_id
	put_local(Vector3(69.4, 1.0, 70.5), -PI * 0.5)
	lc.pitch = 0.0
	await wait(0.4)
	var mid := Vector3(70.5, 2.6, 70.5)
	var eye := lc.eye_pos()
	lc.pitch = atan2(mid.y - eye.y, 1.1)
	lc.bot.pitch = lc.pitch
	await wait(0.2)
	T.ok(lc.climb.use_pressed() and lc.climb.mode == Climb.ROPE, "E on the rope grabs it")
	var y0 := lc.global_position.y
	press({"move": Vector2(0, -1)})
	await wait(0.8)
	T.ok(lc.global_position.y > y0 + 1.2, "forward climbs up the rope (%.2f to %.2f)" % [y0, lc.global_position.y])
	T.ok(absf(lc.global_position.x - 70.5) < 0.2 and sp.climbing and sp.climb_ok, "hanging on the line, the server confirms the rope")
	var yb := lc.global_position.y
	press({"move": Vector2(0, 1)})
	await wait(0.4)
	T.ok(lc.global_position.y < yb - 0.6 and lc.climb.mode == Climb.ROPE, "back slides down")
	press({})
	await wait(0.4)
	T.ok(sp.corr_id == corr, "no corrections on the rope (%d)" % (sp.corr_id - corr))
	w.constraints.remove(cid)
	await wait(0.4)
	T.ok(lc.climb.mode == Climb.NONE, "a cut rope drops you")
	await wait(1.2)
	T.ok(lc.is_on_floor() or lc.global_position.y < 3.0, "and you fall (y %.2f)" % lc.global_position.y)

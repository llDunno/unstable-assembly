extends Node
## Swimming (docs/DEPTH.md item 227): slow sinking, 3 m/s, jump swims up and hops out, falls into water do not hurt, the
## server lets swimmers rise, the sound is muffled under water.
## ./gd run -- --host --map=void --port=27306 --no-ui --no-save --test=res://tests/u_swim.gd
const T := preload("res://tests/b_util.gd")
const U := preload("res://tests/u_util.gd")
var w: World
var me: PlayerInfo
var lc: LocalController
const X0 := 20
const Z0 := 20

func _ready() -> void:
	get_tree().create_timer(55.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "u_swim"))
	await get_tree().process_frame
	w = Game.world
	me = T.player(1, Vector3(0, 0.05, 0))
	lc = w.players.local
	await _pool()
	await _fall()
	await _swim()
	await _out()
	T.finish(get_tree(), "u_swim")

func wait(s: float) -> void:
	for i in maxi(1, roundi(s * 60.0)): await get_tree().physics_frame

func _pool() -> void:
	var stone := Registry.block_id("stone"); var water := Registry.block_id("water")
	for x in range(X0 - 6, X0 + 24): for z in range(Z0 - 6, Z0 + 24): w.voxels.set_block(Vector3i(x, 0, z), stone)
	for x in range(X0, X0 + 12): for z in range(Z0, Z0 + 12):
		for y in range(1, 6): w.voxels.set_block(Vector3i(x, y, z), water)      # a pool 5 deep: surface at y = 6
	# a ring of stone as high as the water keeps the real simulation from spilling the pool (the east side is the ledge)
	for i in range(-1, 13):
		for y in range(1, 6):
			for c: Vector3i in [Vector3i(X0 + i, y, Z0 - 1), Vector3i(X0 + i, y, Z0 + 12), Vector3i(X0 - 1, y, Z0 + i), Vector3i(X0 + 12, y, Z0 + i)]:
				w.voxels.set_block(c, stone)
	for i in 400:
		if w.voxels.is_idle(): break
		await get_tree().process_frame
	await wait(0.3)
	T.ok(w.voxels.is_fluid(Vector3i(X0 + 3, 3, Z0 + 3)) and Swim.deep(w, Vector3(X0 + 3.5, 2.5, Z0 + 3.5)), "a pool of water cells, deep sees it")

func put_local(pos: Vector3, yaw := 0.0) -> void:
	me.position = pos; me.yaw = yaw; me.pitch = 0.0
	w.players.server_player(1).reset_motion(pos)
	lc.place(pos, yaw, lc.corr_echo)
	lc.pitch = 0.0
	lc.bot = {"yaw": yaw, "pitch": 0.0}

func _fall() -> void:
	me.health = 100
	put_local(Vector3(X0 + 4.5, 14.0, Z0 + 4.5))   # 8 m above the surface, 13 m above the floor of the pool
	lc.velocity = Vector3.ZERO
	var seen_in := false
	var best_vy := 0.0
	for i in 240:
		await get_tree().physics_frame
		if lc.in_water:
			seen_in = true
			best_vy = minf(best_vy, lc.velocity.y)
	T.ok(seen_in, "the body notices it is in water")
	T.ok(lc.global_position.y < 6.0 and lc.global_position.y > 0.9, "and ends up in the pool, sinking slowly (y %.2f)" % lc.global_position.y)
	await wait(1.0)
	T.ok(me.health == 100, "no fall damage into water (health %d)" % me.health)
	T.ok(absf(lc.velocity.y) < 1.5, "the sink speed is gentle (%.2f m/s)" % lc.velocity.y)
	await wait(4.0)
	T.ok(lc.global_position.y < 1.5 and lc.is_on_floor(), "it settles on the floor of the pool (y %.2f)" % lc.global_position.y)

func _swim() -> void:
	# forward at 3 m/s
	put_local(Vector3(X0 + 2.5, 3.0, Z0 + 6.0), PI / 2.0)   # yaw 90 degrees faces -X ... use the move vector for the direction instead
	lc.bot = {"yaw": 0.0, "pitch": 0.0, "move": Vector2(0, -1)}
	await wait(0.8)
	var v := Vector2(lc.velocity.x, lc.velocity.z).length()
	T.ok(absf(v - Swim.SPEED) < 0.35, "swimming speed is 3 m/s (%.2f)" % v)
	lc.bot = {"yaw": 0.0, "pitch": 0.0, "move": Vector2(0, -1), "sprint": true}
	await wait(0.8)
	v = Vector2(lc.velocity.x, lc.velocity.z).length()
	T.ok(v > Swim.SPEED + 0.5 and v < Swim.SPRINT + 0.3, "sprint swims a little faster (%.2f)" % v)
	# jump swims up, the server follows
	put_local(Vector3(X0 + 6.5, 1.3, Z0 + 6.5))
	await wait(0.5)
	lc.bot = {"yaw": 0.0, "pitch": 0.0, "jump": true}
	await wait(0.6)
	var rise_v := lc.velocity.y
	await wait(0.4)
	T.ok(lc.global_position.y > 3.2, "holding jump swims up (y %.2f)" % lc.global_position.y)
	T.ok(rise_v > 2.4 and rise_v < 3.6, "at about 3 m/s (%.2f)" % rise_v)
	T.ok(me.position.distance_to(lc.global_position) < 1.0, "the server accepted the climb of %.1f m (server y %.2f, client y %.2f)" % [lc.global_position.y - 1.3, me.position.y, lc.global_position.y])
	# crouch dives
	lc.bot = {"yaw": 0.0, "pitch": 0.0}
	await wait(0.5)
	var top := lc.global_position.y
	lc.bot = {"yaw": 0.0, "pitch": 0.0, "crouch": true}
	await wait(1.0)
	T.ok(lc.global_position.y < top - 1.5 and lc.underwater, "crouch swims down (y %.2f)" % lc.global_position.y)
	# looking down while moving swims down, looking up swims up
	lc.bot = {"yaw": 0.0, "pitch": 0.8, "move": Vector2(0, -1)}
	await wait(0.6)
	var y0 := lc.global_position.y
	await wait(0.5)
	T.ok(lc.global_position.y > y0 + 0.5, "swimming forward and looking up rises (%.2f -> %.2f)" % [y0, lc.global_position.y])
	# the muffle
	lc.bot = {"yaw": 0.0, "pitch": 0.0, "crouch": true}
	put_local(Vector3(X0 + 6.5, 2.0, Z0 + 6.5))
	await wait(1.5)
	var fx: Swim.SwimFx = w.verbs._swim
	T.ok(lc.underwater and fx._filter != null and fx._filter.cutoff_hz < 4000.0 and fx._tint.color.a > 0.1, "under water the sound is muffled (%.0f Hz) and the view tinted" % (fx._filter.cutoff_hz if fx._filter else -1.0))

func _out() -> void:
	# a jump at the surface hops out onto the ledge (2 high, the pool surface is at 6, so use a shallow edge instead)
	var stone := Registry.block_id("stone")
	for x in range(X0 + 12, X0 + 18): for z in range(Z0, Z0 + 12): for y in range(1, 6): w.voxels.set_block(Vector3i(x, y, z), stone)
	for x in range(X0 + 12, X0 + 18): for z in range(Z0, Z0 + 12): w.voxels.set_block(Vector3i(x, 6, z), stone)
	for i in 300:
		if w.voxels.is_idle(): break
		await get_tree().process_frame
	await wait(0.3)
	# a ledge at the pool surface level: its top is y = 7, the water surface y = 6: a hop of one metre
	put_local(Vector3(X0 + 10.5, 5.2, Z0 + 5.5), -PI / 2.0)
	lc.bot = {"yaw": -PI / 2.0, "pitch": 0.0, "move": Vector2(0, -1), "jump": true}
	var got_out := false
	for i in 200:
		await get_tree().physics_frame
		if lc.global_position.x > X0 + 12.4 and lc.global_position.y > 6.9: got_out = true; break
	T.ok(got_out and not lc.in_water, "swim to the edge, jump, and you are out on the ledge (%s)" % [lc.global_position])
	lc.bot = {}
	# wading: knee deep is slower
	for x in range(X0 + 18, X0 + 24): for z in range(Z0, Z0 + 12): w.voxels.set_block(Vector3i(x, 1, z), Registry.block_id("water"))
	await wait(0.3)
	put_local(Vector3(X0 + 18.5, 1.05, Z0 + 2.5), -PI / 2.0)
	lc.bot = {"yaw": -PI / 2.0, "pitch": 0.0, "move": Vector2(0, -1)}
	await wait(0.8)
	var v := Vector2(lc.velocity.x, lc.velocity.z).length()
	T.ok(Swim.wading(w, lc.global_position, lc.in_water) and not lc.in_water and v < PMsg.WALK * 0.85, "in knee deep water you wade slower than you walk (%.2f of %.1f m/s)" % [v, PMsg.WALK])
	lc.bot = {}

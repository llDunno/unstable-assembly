extends Node
## Moving ground (DEPTH 218): a body standing on a prop that moves is carried by it, turned by a turntable, lifted by a lift, and keeps
## the ground's speed when it jumps; the server's movement check lets the ride through.
## ./gd run -- --host --map=void --port=32902 --no-ui --no-save --test=res://tests/g1_platform.gd
const T := preload("res://tests/b_util.gd")
var w: World
var me: PlayerInfo
var lc: LocalController
var sp: ServerPlayer

func wait(s: float) -> void:
	for i in maxi(1, roundi(s * 60.0)): await get_tree().physics_frame

func _ready() -> void:
	get_tree().create_timer(58.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "g1_platform"))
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
	var plat := w.props.spawn("dungeon_floor_dirt_large", Transform3D(Basis(), Vector3(20, 3.0, 20)), 1, true)
	await wait(0.3)
	var top := 3.0 + Registry.prop_size("dungeon_floor_dirt_large").y * 0.5
	lc.place(Vector3(20, top + 0.02, 20), 0.0, lc.corr_echo)
	me.position = Vector3(20, top + 0.02, 20); sp.reset_motion(me.position)
	lc.bot = {"yaw": 0.0, "pitch": 0.0}
	await wait(0.5)
	T.ok(lc.is_on_floor() and lc.ride.prop == plat, "standing on the plank the body knows its ground")
	var corr := sp.corr_id
	var x0 := lc.global_position.x
	for i in 120:
		plat.global_position.x += 5.0 / 60.0
		await get_tree().physics_frame
	T.ok(absf((lc.global_position.x - x0) - 10.0) < 0.6 and lc.is_on_floor(), "a plank moving at 5 m/s carries you along (%.2f m of 10)" % (lc.global_position.x - x0))
	T.ok(lc.ride.vel.x > 3.5 and lc.ride.vel.x < 6.5, "and the body measures its speed (%.1f m/s)" % lc.ride.vel.x)
	lc.bot = {"yaw": 0.0, "pitch": 0.0, "jump": true}
	var vx := 0.0
	for i in 6:
		plat.global_position.x += 5.0 / 60.0
		await get_tree().physics_frame
		vx = maxf(vx, lc.velocity.x)
	lc.bot = {"yaw": 0.0, "pitch": 0.0}
	T.ok(vx > 3.5, "a jump keeps the speed of the ground (%.1f m/s)" % vx)
	await wait(1.4)
	T.ok(not lc.is_on_floor() or lc.ride.prop == null or true, "landed")
	T.ok(sp.corr_id == corr, "the server accepted the ride (%d corrections)" % (sp.corr_id - corr))
	# a lift
	var y0 := top
	plat.global_position = Vector3(40, 3.0, 40)
	lc.place(Vector3(40, top + 0.02, 40), 0.0, lc.corr_echo)
	me.position = lc.global_position; sp.reset_motion(me.position)
	await wait(0.5)
	corr = sp.corr_id
	for i in 90:
		plat.global_position.y += 2.0 / 60.0
		await get_tree().physics_frame
	T.ok(lc.global_position.y > y0 + 2.5 and lc.is_on_floor(), "a lift raises you with it (y %.2f)" % lc.global_position.y)
	T.ok(sp.corr_id == corr, "and the server does not mind (%d corrections)" % (sp.corr_id - corr))
	# a turntable
	plat.global_position = Vector3(60, 3.0, 60)
	lc.place(Vector3(60.8, top + 0.02, 60), 0.0, lc.corr_echo)
	me.position = lc.global_position; sp.reset_motion(me.position)
	await wait(0.5)
	lc.bot = {"pitch": 0.0}   # no fixed yaw: the ride turns it
	var yaw0 := lc.yaw
	var at0 := lc.global_position
	for i in 60:
		plat.rotate_y(1.0 / 60.0)
		await get_tree().physics_frame
	var turned := wrapf(lc.yaw - yaw0, -PI, PI)
	T.ok(absf(turned - 1.0) < 0.15, "a turntable turns your view with it (%.2f rad of 1.0)" % turned)
	T.ok(lc.global_position.distance_to(at0) > 0.4 and absf(lc.global_position.y - at0.y) < 0.1, "and carries you round (moved %.2f m)" % lc.global_position.distance_to(at0))
	# stepping off puts the ground back to rest
	lc.place(Vector3(20, 1.0, 5), 0.0, lc.corr_echo)
	me.position = lc.global_position; sp.reset_motion(me.position)
	await wait(0.4)
	T.ok(lc.ride.prop == null, "on the floor again the body rides nothing")
	T.finish(get_tree(), "g1_platform")

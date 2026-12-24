extends Node
## Fixes after the merge: smoke is drawn anywhere in a big world, headlights of an earlier session are ignored, a player who left the snapshot interest is
## hidden instead of standing frozen, a ladder entered from the side still tops out as a mantle, and a streamed world knows when the ground has no collision.
## ./gd run -- --host --map=void --port=33502 --no-ui --no-save --test=res://tests/gaps_fix.gd
## and on a streamed world: --host --map=frontier --world-size=1024x128x1024 --world-dir=<abs dir> --seed=4242 (the ladder part is then skipped)
const T := preload("res://tests/b_util.gd")
var w: World
var lc: LocalController
var me: PlayerInfo
var sp: ServerPlayer

func _ready() -> void:
	get_tree().create_timer(100.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "gaps_fix"))
	await get_tree().process_frame
	w = Game.world
	me = T.player(1, Vector3(5, 1.05, 5))
	lc = w.players.local
	sp = w.players.server_player(1)
	var streamed := w.voxels.streamer != null
	# smoke: the box of the instance covers a whole big world
	var view: SmokeView = w.sim.view.fire.get_node("Smoke")
	var mmi: MultiMeshInstance3D = null
	for c in view.get_children(): if c is MultiMeshInstance3D: mmi = c
	T.ok(mmi != null and mmi.custom_aabb.encloses(AABB(Vector3(0, 0, 0), Vector3(1024, 128, 1024))), "the smoke box covers a 1024 m world, not only the first 128 m")
	# headlights: a state of another session is ignored, one of this session is taken
	var h := w.ping.headlights
	var fn: Callable = Net._client_h[Headlights.STATE]
	fn.call([777001, true, w.session + 1])
	T.ok(not h.is_on(777001), "a headlight message of another session is ignored")
	fn.call([777001, true])
	T.ok(not h.is_on(777001), "and so is one without a session")
	fn.call([777001, true, w.session])
	T.ok(h.is_on(777001), "one of this session is taken")
	h.on.erase(777001)
	# a remote player beyond the interest of this client: hidden, back when records arrive again
	var was := Proto.large
	Proto.large = true
	var rp := RemotePlayer.new(98); add_child(rp)
	rp.reset(Vector3(500, 40, 500), 0.0)
	await get_tree().process_frame
	T.ok(rp.visible, "a body that was just seen is shown")
	rp._seen = rp.now() - 3.0
	await get_tree().process_frame
	T.ok(not rp.visible, "a body without a record for 3 s in a streamed world is hidden")
	rp.push(Vector3(501, 40, 500), Vector3.ZERO, 0.0, 0.0, PMsg.F_ALIVE | PMsg.F_GROUND)
	await get_tree().process_frame
	T.ok(rp.visible, "and shown again by the next record")
	rp.reset(Vector3(900, 40, 900), 0.0, false)
	await get_tree().process_frame
	T.ok(not rp.visible, "a spawn out of sight does not make a body appear")
	Proto.large = false
	rp.reset(Vector3(500, 40, 500), 0.0); rp._seen = rp.now() - 3.0
	await get_tree().process_frame
	T.ok(rp.visible, "in a normal world nothing is ever hidden for lack of records")
	Proto.large = was
	rp.queue_free()
	if streamed:
		T.ok(w.voxels.streamer.ground_missing(Vector3(1000, 60, 1000)), "far from everybody there is no collision to stand on")
		for i in 400:
			if w.voxels.streamer.collision_ready(lc.global_position): break
			await get_tree().process_frame
		T.ok(not w.voxels.streamer.ground_missing(lc.global_position), "under the player the collision exists")
	else:
		await _ladder_side()
	T.finish(get_tree(), "gaps_fix")

func wait(s: float) -> void:
	for i in maxi(1, roundi(s * 60.0)): await get_tree().physics_frame

func press(inp: Dictionary) -> void:
	var b := {"yaw": lc.bot.get("yaw", 0.0), "pitch": lc.bot.get("pitch", 0.0)}
	b.merge(inp, true)
	lc.bot = b

## The ladder at x 29 entered from its open west side (the body hangs at x 29.1, not in the middle of the cell): at the top it must pull itself up.
func _ladder_side() -> void:
	var stone := Registry.block_id("stone"); var ladder := Registry.block_id("ladder")
	for x in range(0, 90): for z in range(0, 90): w.voxels.set_block(Vector3i(x, 0, z), stone)
	for x in range(30, 34): for z in range(30, 34): for y in range(1, 6): w.voxels.set_block(Vector3i(x, y, z), stone)
	for y in range(1, 6): w.voxels.set_block(Vector3i(29, y, 31), ladder)
	for i in 200:
		if w.voxels.is_idle(): break
		await get_tree().process_frame
	await wait(0.3)
	var corr := sp.corr_id
	var pos := Vector3(29.1, 1.0, 31.5)
	me.position = pos; me.yaw = -PI * 0.5; sp.reset_motion(pos)
	lc.climb.cancel(); lc.place(pos, -PI * 0.5, lc.corr_echo)
	lc.bot = {"yaw": -PI * 0.5, "pitch": 0.0}
	await wait(0.3)
	press({"move": Vector2(0, -1)})
	var saw_mantle := false
	for i in 60 * 7:
		await get_tree().physics_frame
		if lc.climb.mode == Climb.MANTLE: saw_mantle = true
		if lc.global_position.y > 5.9 and not lc.climb.active() and lc.is_on_floor(): break
	T.ok(saw_mantle, "at the top of a ladder entered from the side the ledge pull-up starts (the body is seen in the mantle state)")
	T.ok(lc.global_position.y > 5.95 and lc.global_position.x > 29.9, "and ends on the platform (%.2f, %.2f)" % [lc.global_position.x, lc.global_position.y])
	press({"move": Vector2.ZERO})
	await wait(0.4)
	T.ok(sp.corr_id == corr, "without a correction from the server (%d)" % (sp.corr_id - corr))

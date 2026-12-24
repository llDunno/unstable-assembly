extends Node
## Bushes are soft (DEPTH 245): a player walks through a bush, it rustles, a shot still hits it, a crate does not pass through it, and
## standing in it hides the name tag; a wall of other props still stops you.
## ./gd run -- --host --map=void --port=32903 --no-ui --no-save --test=res://tests/g1_soft.gd
const T := preload("res://tests/b_util.gd")
var w: World
var me: PlayerInfo
var lc: LocalController
var sp: ServerPlayer

func wait(s: float) -> void:
	for i in maxi(1, roundi(s * 60.0)): await get_tree().physics_frame

func _ready() -> void:
	get_tree().create_timer(50.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "g1_soft"))
	await get_tree().process_frame
	w = Game.world
	me = T.player(1, Vector3(5, 1.05, 5))
	lc = w.players.local; sp = w.players.server_player(1)
	var stone := Registry.block_id("stone")
	for x in range(0, 60): for z in range(0, 60): w.voxels.set_block(Vector3i(x, 0, z), stone)
	for i in 200:
		if w.voxels.is_idle(): break
		await get_tree().process_frame
	T.ok(SoftProps.is_soft("city_bush") and not SoftProps.is_soft("city_streetlight") and not SoftProps.is_soft("furniture_cactus_small_a"), "a bush is soft; a streetlight and a cactus are not")
	var bush := w.props.spawn("city_bush", Transform3D(Basis(), Vector3(20.5, 1.0 + 0.95, 20.5)), 1, true)
	var box := w.props.spawn("proto_box_a", Transform3D(Basis(), Vector3(26.5, 1.5, 20.5)), 1, true)
	await wait(0.5)
	T.ok(w.matter.soft.props.has(bush.pid) and not w.matter.soft.props.has(box.pid), "the matter layer knows the bush")
	lc.place(Vector3(18.0, 1.0, 20.5), -PI * 0.5, lc.corr_echo)
	me.position = lc.global_position; sp.reset_motion(me.position)
	lc.bot = {"yaw": -PI * 0.5, "pitch": 0.0, "move": Vector2(0, -1)}
	var corr := sp.corr_id
	var inside := false
	var hidden := false
	for i in 150:
		await get_tree().physics_frame
		if absf(lc.global_position.x - 20.5) < 0.3: inside = true; hidden = hidden or w.matter.soft.hides(lc.global_position + Vector3.UP)
	T.ok(inside and lc.global_position.x > 22.0, "a player walks through a bush (now at x %.2f)" % lc.global_position.x)
	T.ok(hidden, "inside it the head counts as hidden (name tags)")
	T.ok(not w.matter.soft._rustled.is_empty(), "and it rustled")
	var kept: int = w.matter.soft._done.size()
	w.matter.soft.forget(bush.pid)
	T.ok(w.matter.soft._done.size() < kept or kept == 0, "forgetting a bush drops its exception memo (%d -> %d)" % [kept, w.matter.soft._done.size()])
	T.ok(sp.corr_id == corr, "the server does not correct the walk (%d)" % (sp.corr_id - corr))
	# a shot still hits it
	var hit := w.aim(Vector3(15.0, 2.0, 20.5), Vector3.RIGHT, 20.0, Layers.ALL_SOLID)
	T.ok(hit.get("kind", "") == "prop" and int(hit.ref) == bush.pid, "a ray still hits the bush")
	# other props stay hard
	lc.place(Vector3(24.0, 1.0, 20.5), -PI * 0.5, lc.corr_echo)
	me.position = lc.global_position; sp.reset_motion(me.position)
	await wait(0.3)
	for i in 120: await get_tree().physics_frame
	T.ok(lc.global_position.x < 26.1, "a crate still stops you (x %.2f)" % lc.global_position.x)
	T.finish(get_tree(), "g1_soft")

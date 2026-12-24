extends Node
## What the depth effects cost a client: a burning plank field (the fire cap), thirty lit candles and torches, a flood and falling sand, seen
## from eight metres, measured at each graphics quality. Prints the frame time (the whole frame, GPU included, vsync off): the numbers depend on the graphics card, compare the qualities with each other.
##   ./gd shot 100 -- --host --no-ui --no-save --port=27560 --map=flatgrass --test=res://tests/int_clientload.gd      (needs a window)
const G := 16
var w: World

func _ready() -> void:
	get_tree().create_timer(95.0).timeout.connect(func() -> void: print("[clientload] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _run() -> void:
	while Game.world == null or Game.world.players.local == null: await get_tree().process_frame
	w = Game.world
	var v := w.voxels
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	await _wait(2.5)
	var me: PlayerInfo = Game.players.get(1)
	me.admin = true
	var o := Vector3i(40, G, 40)
	for x in 20: for z in 20: v.set_block(o + Vector3i(x, 0, z), Registry.block_id("planks"))
	for x in 20: for z in 20: v.set_block(o + Vector3i(x, 1, z), Registry.block_id("planks"))
	for i in 15:
		w.props.spawn("dungeon_candle", Transform3D(Basis(), Vector3(o) + Vector3(2 + i, 2.5, 3.0)), 1, true)
		w.props.spawn("dungeon_torch", Transform3D(Basis(), Vector3(o) + Vector3(2 + i, 2.5, 6.0)), 1, true)
	for i in 8: w.props.spawn("furniture_chair_a", Transform3D(Basis(), Vector3(o) + Vector3(3 + i * 2, 2.5, 10.0)), 1, false)
	await _wait(1.0)
	for p: Prop in w.props.props.values():
		if PropState.fixture(p.def_id).get("kind", "") == "flame" or p.def_id.contains("torch") or p.def_id.contains("candle"): w.matter.set_lit(p, true)
	w.sim.rng.seed = 5
	for i in 6: w.sim.fire.ignite(o + Vector3i(4 + i * 2, 1, 12), 0, o)
	for x in range(0, 6): for z in range(0, 6): v.set_block(o + Vector3i(14 + x, 8, 14 + z), Registry.block_id("sand"))
	v.set_block(o + Vector3i(10, 6, 10), Registry.block_id("water"))
	var l := w.players.local
	l.global_position = Vector3(o) + Vector3(10.0, 2.2, 26.0)
	l.yaw = 0.0; l.pitch = -0.1
	await _wait(5.0)
	for q in [2, 1, 0]:
		Config.set_setting("quality", q)
		await _wait(1.5)
		var times := PackedFloat32Array(); var n := 0
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 4000:
			await get_tree().process_frame
			times.append(get_process_delta_time() * 1000.0)
			n += 1
		times.sort()
		print("[clientload] quality %d: %d frames, frame p50 %.1f ms, p95 %.1f ms; fire %d cells, %s" % [q, n, times[times.size() / 2], times[int(times.size() * 0.95)], w.sim.fire.cells.size(), w.sim.load_text()])
	print("[clientload] PASS")
	get_tree().quit(0)

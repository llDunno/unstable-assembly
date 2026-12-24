extends Node
## Screenshots of Slipstream: ./gd shot 100 -- --host --no-ui --no-save --port=26510 --map=surf_light --mode=slipstream --test=res://tests/s_shot.gd --prefix=shot_s_light
## Overview of each stage from a high camera, then a run with the autopilot (first person), a ghost and the HUD.
var _prefix := ""

func _ready() -> void:
	_prefix = Config.args.get("prefix", "shot_s")
	get_tree().create_timer(float(Config.args.get("limit", 95.0))).timeout.connect(func(): print("[test] FAIL shot timeout"); get_tree().quit(1))
	_run()

func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://../%s_%s.png" % [_prefix, name])
	print("[shot] saved ", name, " ", img.get_size())

func _client() -> SClient:
	var m = Game.world.mode if Game.world else null
	return m.client if m != null else null

func _run() -> void:
	var cl: SClient
	while true:
		await get_tree().create_timer(0.4).timeout
		cl = _client()
		if cl != null and cl.driver != null and Game.world.players.local != null and Game.world.players.local.alive: break
	var c := Game.world.players.local
	var course := cl.course
	# overview cameras
	var cam := Camera3D.new(); cam.far = 600.0; cam.fov = 60.0
	Game.world.add_child(cam)
	var shots := int(Config.args.get("stages", 2))
	for i in mini(shots, course.stage_count()):
		var bb := course.stage_bounds(i)
		var centre := bb.get_center()
		var eye := centre + Vector3(0.35, 0.55, 1.0).normalized() * bb.size.length() * 0.95
		cam.look_at_from_position(eye, centre, Vector3.UP); cam.current = true
		await get_tree().create_timer(0.5).timeout
		await _snap("overview%d" % i)
	# a close look at the start pad
	var xf := course.start_xf(0)
	cam.look_at_from_position(xf.origin + Vector3(7, 4, 9), xf.origin + xf.basis * Vector3(0, 0, -8) + Vector3(0, -3, 0), Vector3.UP)
	await get_tree().create_timer(0.4).timeout
	await _snap("pad")
	cam.queue_free(); c.cam.current = true
	# a ghost 0.4 s ahead of the autopilot
	var g_sim := SSim.new(course); var g_log := PackedByteArray(); var g_auto := SAuto.new(course)
	for t in 60 * 40:
		var inp := g_auto.inputs(g_sim)
		if g_sim.in_zone and g_sim.attempt_ticks >= 12 and g_sim.attempt_ticks < 40: inp.move = Vector2(0, -1)
		var keys := SLog.keys_from(inp.move, false, false, false)
		var yq := SLog.quant_yaw(inp.yaw)
		SLog.push(g_log, keys, yq)
		var ev := g_sim.tick(keys, yq)
		var done := false
		for e in ev: if e.k == SSim.GATE or e.k == SSim.FINISH or e.k == SSim.FALL: done = true
		if done: break
	cl.rec[0] = {"ticks": 600, "name": "Aurora", "log": g_log}
	cl._begin_ghosts(0)
	var auto := SAuto.new(course)
	var t := 0.0; var next := 1.2; var n := 0
	while t < float(Config.args.get("run", 12.0)):
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		var d := cl.driver
		var inp := auto.inputs(d.sim)
		c.bot = {"move": inp.move, "yaw": inp.yaw, "pitch": -0.12 if d.sim.in_zone else -0.22}
		if t >= next:
			next += float(Config.args.get("every", 2.2)); n += 1
			await _snap("run%d" % n)
	# spectate view
	print("[test] PASS shots")
	get_tree().quit(0)

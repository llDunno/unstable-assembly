extends Node
## Wave 8, team slip: one real Slipstream round with the real interface, played by a scripted newcomer, with pictures and numbers.
##   ./gd shot 150 --resolution 1920x1080 -- --no-vsync --no-save --seed=4242 --name=Player100 --test=res://tests/p2s_slip.gd \
##        --host --map=surf_light --mode=slipstream --port=34485 --rule-scale=0.3 --out=<absolute dir> --prefix=slip
## What it does: waits for the play phase, pictures of the pad (first view), a run of the newcomer bot (forward only, no strafing, mouse
## along the chute) with a picture every 1.4 s until stage 2, then the retry: R pressed mid-stage, the ticks until the runner is moving
## again are counted (printed as [p2s] retry ...). Values go to values.p2s_slip.json in --out when given.
## --newcomer=0 uses the full autopilot (strafes on walls) instead; --pics=0 takes no pictures (headless numbers only).
var out := ""
var prefix := "slip"
var pics := true
var vals := {}
var ui: CanvasLayer
var _saved := 0
var _fails := 0
var arrows_seen := 0

func _init() -> void:
	Config.settings.set_value("user", "hints_done", true)   # the first-run toasts are the Yard's, and pictured there

func _ready() -> void:
	out = str(Config.args.get("out", ""))
	prefix = str(Config.args.get("prefix", "slip"))
	pics = str(Config.args.get("pics", "1")) != "0"
	if out != "": DirAccess.make_dir_recursive_absolute(out)
	get_tree().create_timer(float(Config.args.get("limit", 140.0))).timeout.connect(func() -> void: print("[p2s] FAIL timeout"); _quit(1))
	for c in get_parent().get_children(): if c is CanvasLayer: ui = c
	if pics: _fit_window()
	_run.call_deferred()

func _fit_window() -> void:
	var win := get_window()
	win.borderless = true; win.mode = Window.MODE_WINDOWED
	win.position = Vector2i.ZERO; win.size = Vector2i(1920, 1080)

func _quit(code: int) -> void:
	if out != "":
		var f := FileAccess.open(out.path_join("values.p2s_slip.json"), FileAccess.WRITE)
		if f: f.store_string(JSON.stringify(vals, "\t"))
	get_tree().quit(code)

func _ok(cond: bool, what: String) -> void:
	print("[p2s] ", "ok   " if cond else "FAIL ", what)
	if not cond: _fails += 1

func _snap(name_: String) -> void:
	if not pics or out == "": return
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s_%s.png" % [out, prefix, name_])
	_saved += 1
	print("[p2s] saved ", name_)

func _until(cond: Callable, seconds: float) -> bool:
	var t := Time.get_ticks_msec()
	while not cond.call():
		await get_tree().process_frame
		if Time.get_ticks_msec() - t > seconds * 1000.0: return false
	return true

func _ingame() -> void:
	while Game.world == null or Game.me() == null or not Game.me().ready or Game.world.players.local == null or ui == null or ui.state != "game":
		await get_tree().process_frame

func _run() -> void:
	await _ingame()
	var mode := Game.world.mode as RoundMode
	await get_tree().create_timer(1.0).timeout
	if not await _until(func() -> bool: return mode.phase == GameMode.Phase.PLAY, 40.0): print("[p2s] FAIL never reached PLAY"); _quit(1); return
	var cl: SClient = (mode as Object).get("client")
	if not await _until(func() -> bool: return cl != null and cl.driver != null, 5.0): print("[p2s] FAIL no client"); _quit(1); return
	var c: LocalController = Game.world.players.local
	var course := cl.course
	var newcomer := str(Config.args.get("newcomer", "1")) != "0"
	vals["map"] = course.name
	# the first picture of a round: nobody has moved yet
	await get_tree().create_timer(0.5).timeout
	await _snap("pad")
	_ok(cl.goal.on and cl.goal.target.distance_to(course.stages[0].gate.p) < 0.1, "the Goal mark is on and sits on the gate of stage 1 (%.0f m away)" % c.global_position.distance_to(course.stages[0].gate.p))
	_ok(cl.guide.on, "the path chevrons are on for a stage without a personal best")
	await _high_goal(cl)
	var auto := SAuto.new(course)
	var events := []
	cl.driver.event.connect(func(e: Dictionary) -> void: events.append([Time.get_ticks_msec(), e]))
	var t0 := Time.get_ticks_msec()
	var next_pic := 1.0
	var pic_n := 0
	var done_stage := false
	var retried := false
	var run_t := 0.0
	while run_t < float(Config.args.get("run", 40.0)):
		await get_tree().physics_frame
		var dt := get_physics_process_delta_time()
		run_t += dt
		var d := cl.driver
		var inp := auto.inputs(d.sim)
		var mv: Vector2 = inp.move
		if newcomer and not d.sim.in_zone: mv = Vector2.ZERO    # no strafing: only the mouse and the chute
		if newcomer and d.sim.in_zone and d.sim.attempt_ticks >= 30: mv = Vector2(0, -1)
		c.bot = {"move": mv, "yaw": inp.yaw, "pitch": -0.10 if d.sim.in_zone else -0.2}
		if run_t >= next_pic and pic_n < 7:
			next_pic += 1.4; pic_n += 1
			await _snap("run%d" % pic_n)
			if pic_n == 2: arrows_seen = cl.guide.shown   # the arrows must be a row (3 and more), not slivers: pictures
			if pic_n == 3 and pics: _ok(cl.guide.shown >= 3 and arrows_seen >= 3, "a row of arrows shows on the way (%d, then %d)" % [arrows_seen, cl.guide.shown])
		for e in events:
			if e[1].k == SSim.GATE and not done_stage:
				done_stage = true
				vals["stage1_s"] = float(e[1].stage_ticks) / 60.0
				print("[p2s] stage 1 done in %.2f s of stage clock" % vals["stage1_s"])
		if done_stage and not retried:
			retried = true
			await _snap("gate")
			break
	_ok(done_stage, "the newcomer (no strafing) finished stage 1 of %s" % course.name)
	# the retry: stage 2 for a while, then R. Count ticks until moving again with the key held forward.
	await _retry(cl, c, auto)
	if str(Config.args.get("full", "1")) != "0": await _full_run(cl, c, auto, newcomer, events)
	if pics: await _end_pics(mode)
	print("[p2s] ", "PASS" if _fails == 0 else "FAIL (%d)" % _fails, " pictures ", _saved)
	_quit(_fails)

## A goal far above the screen: its mark stays under the clock panel (it was drawn behind it). A second mark on the same layer, so the real one is left alone.
func _high_goal(cl: SClient) -> void:
	var cam := get_viewport().get_camera_3d()
	var g := GoalMark.new(); g.on = true; g.word = "Gate"
	cl.goal.get_parent().add_child(g)
	g.target = cam.global_position - cam.global_transform.basis.z * 40.0 + Vector3(0, 70, 0)
	await get_tree().process_frame; await get_tree().process_frame
	var sp: Array = g.spot(cam, g.target)
	var floor_y := g._top_floor()
	vals["goal_high_y"] = snappedf(sp[0].y, 1.0); vals["clock_bottom"] = snappedf(floor_y, 1.0)
	_ok(floor_y > 100.0 and sp[0].y > floor_y + 10.0 and not sp[1], "a goal 70 m above the view: the mark stands at y %.0f, under the clock panel (bottom %.0f)" % [sp[0].y, floor_y])
	await _snap("goal_high")
	g.queue_free()

## R mid-stage: ticks from the key to (a) leaving the pad (the clock starts) and (b) 5 m/s over the ground. Forward is held from the key on.
func _retry(cl: SClient, c: LocalController, auto: SAuto) -> void:
	var d := cl.driver
	var n := 0
	while n < 180:   # three seconds of stage 2 first
		await get_tree().physics_frame; n += 1
		var inp := auto.inputs(d.sim)
		c.bot = {"move": Vector2.ZERO if not d.sim.in_zone else Vector2(0, -1), "yaw": inp.yaw, "pitch": -0.2}
	var start_ms := Time.get_ticks_msec()
	var ticks := 0
	var left_pad := -1
	var s2 := -1
	var s5 := -1
	var yaw := d.sim.yaw_of_stage_start()
	var restarted := false
	while ticks < 240:
		var bot := {"move": Vector2(0, -1), "yaw": yaw, "pitch": -0.1}
		if ticks == 0: bot["restart_stage"] = true
		c.bot = bot
		await get_tree().physics_frame
		ticks += 1
		if ticks == 1: restarted = d.sim.attempt_ticks <= 2
		var sp := d.sim.speed_h()
		if left_pad < 0 and d.sim.stage_started: left_pad = ticks
		if s2 < 0 and sp >= 2.0: s2 = ticks
		if s5 < 0 and sp >= 5.0: s5 = ticks
		if s5 >= 0 and left_pad >= 0: break
	var wall := (Time.get_ticks_msec() - start_ms) / 1000.0
	var tps := ticks / maxf(wall, 0.001)
	print("[p2s] retry: restart seen %s, leaves the pad after %d ticks, 2 m/s after %d, 5 m/s after %d (%.0f ticks per wall second)" % [restarted, left_pad, s2, s5, tps])
	vals["retry_pad_ticks"] = left_pad; vals["retry_2ms_ticks"] = s2; vals["retry_5ms_ticks"] = s5
	vals["retry_5ms_s"] = float(s5) / 60.0
	_ok(restarted, "R put the runner back on the pad in the same tick")
	_ok(s5 > 0 and s5 <= 120, "the runner is moving at 5 m/s within 2 s of the key (%d ticks = %.2f s)" % [s5, s5 / 60.0])
	c.bot = {}

## The whole course from the start (Shift+R), as the newcomer: forward and the mouse along the chute, no strafing. Falls are counted.
func _full_run(cl: SClient, c: LocalController, auto: SAuto, newcomer: bool, events: Array) -> void:
	var d := cl.driver
	var n0 := events.size()
	c.bot = {"move": Vector2.ZERO, "yaw": d.sim.yaw_of_stage_start(), "restart_map": true}
	await get_tree().physics_frame
	await get_tree().process_frame
	_ok(not cl.guide.on, "the chevrons are off for a stage that has a personal best")
	var t := 0.0
	var stages := cl.course.stage_count()
	while t < float(Config.args.get("full_limit", 110.0)) and not d.sim.finished:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		var inp := auto.inputs(d.sim)
		var mv: Vector2 = inp.move
		if newcomer and not d.sim.in_zone: mv = Vector2.ZERO
		if d.sim.in_zone and d.sim.attempt_ticks >= 30: mv = Vector2(0, -1)
		c.bot = {"move": mv, "yaw": inp.yaw, "pitch": -0.2}
	var falls := 0
	for i in range(n0, events.size()): if events[i][1].k == SSim.FALL: falls += 1
	c.bot = {}
	vals["full_run_s"] = float(d.sim.map_ticks) / 60.0; vals["full_run_falls"] = falls
	print("[p2s] full run: finished %s, clock %.2f s, falls %d" % [d.sim.finished, float(d.sim.map_ticks) / 60.0, falls])
	_ok(d.sim.finished, "%s: a newcomer who never strafes finishes all %d stages (%.1f s, %d falls)" % [cl.course.name, stages, float(d.sim.map_ticks) / 60.0, falls])
	await get_tree().create_timer(0.35).timeout
	await _snap("finish")
	await get_tree().create_timer(2.2).timeout
	await _snap("finish_later")

func _end_pics(mode: RoundMode) -> void:
	mode.time_left = 3.0 * Config.rule_scale; mode.push_state()
	await get_tree().create_timer(0.3).timeout
	if mode.has_method("time_up"): mode.time_up()
	await get_tree().create_timer(2.0).timeout
	await _snap("end")

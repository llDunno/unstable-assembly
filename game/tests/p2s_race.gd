extends Node
## Wave 8, team slip: one real round of a race mode with the real interface, played alone by a script, with pictures.
##   ./gd shot 170 --resolution 1920x1080 -- --no-vsync --no-save --seed=4242 --name=Player100 --test=res://tests/p2s_race.gd \
##        --host --map=race_ring --mode=racecircuit --port=34486 --rule-scale=0.3 --race_laps=1 --out=<absolute dir> --prefix=circuit
## Pictures: the first view of the build phase, the build card after pressing the ready key, the grid, the lights, the car driving, the reset,
## the end. Values (reset key to a moving car) go to values.p2s_race.<mode>.json in --out. --pics=0: numbers only.
var out := ""
var prefix := "race"
var pics := true
var vals := {}
var ui: CanvasLayer
var _fails := 0
var _saved := 0

func _init() -> void:
	Config.settings.set_value("user", "hints_done", true)

func _ready() -> void:
	out = str(Config.args.get("out", ""))
	prefix = str(Config.args.get("prefix", "race"))
	pics = str(Config.args.get("pics", "1")) != "0"
	if out != "": DirAccess.make_dir_recursive_absolute(out)
	get_tree().create_timer(float(Config.args.get("limit", 150.0))).timeout.connect(func() -> void: print("[p2r] FAIL timeout"); _quit(1))
	for c in get_parent().get_children(): if c is CanvasLayer: ui = c
	if pics:
		var win := get_window()
		win.borderless = true; win.mode = Window.MODE_WINDOWED
		win.position = Vector2i.ZERO; win.size = Vector2i(1920, 1080)
	_run.call_deferred()

func _quit(code: int) -> void:
	if out != "":
		var m := str(Config.args.get("mode", "race"))
		var f := FileAccess.open(out.path_join("values.p2s_race.%s.json" % m), FileAccess.WRITE)
		if f: f.store_string(JSON.stringify(vals, "\t"))
	get_tree().quit(code)

func _ok(cond: bool, what: String) -> void:
	print("[p2r] ", "ok   " if cond else "FAIL ", what)
	if not cond: _fails += 1

func _snap(name_: String) -> void:
	if not pics or out == "": return
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [out, prefix, name_])
	_saved += 1
	print("[p2r] saved ", name_)

func _until(cond: Callable, seconds: float) -> bool:
	var t := Time.get_ticks_msec()
	while not cond.call():
		await get_tree().process_frame
		if Time.get_ticks_msec() - t > seconds * 1000.0: return false
	return true

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _steer(c: Prop, tr: RaceTrack) -> float:
	var si := tr.nearest(c.global_position)
	var target := tr.samples[posmod(si + 8, tr.samples.size()) if tr.closed else mini(si + 8, tr.samples.size() - 1)].pos
	var fwd := c.global_transform.basis.z; fwd.y = 0.0
	var to := target - c.global_position; to.y = 0.0
	return clampf(fwd.signed_angle_to(to, Vector3.UP) * 1.8, -1.0, 1.0)

func _run() -> void:
	while Game.world == null or Game.me() == null or not Game.me().ready or Game.world.players.local == null or ui == null or ui.state != "game": await get_tree().process_frame
	var w: World = Game.world
	var m := w.mode as RaceMode
	var me := Game.me()
	var tr := m.track
	if not await _until(func() -> bool: return m.phase == GameMode.Phase.BUILD, 40.0): print("[p2r] FAIL no build phase"); _quit(1); return
	await _wait(1.2)
	await _snap("build_start")   # where the builder stands and what is in front
	var c := m.chassis_of(me)
	_ok(c != null, "a cart is in the bay")
	var l: LocalController = w.players.local
	var to_cart := (c.global_position - l.global_position)
	var look := Vector3(-sin(l.yaw), 0.0, -cos(l.yaw))
	var dot := look.dot(Vector3(to_cart.x, 0.0, to_cart.z).normalized())
	vals["cart_in_view_dot"] = dot
	_ok(dot > 0.9, "the builder looks at the own cart on arrival (cos %.2f)" % dot)
	# the ready key
	var t0 := Time.get_ticks_msec()
	Net.to_server(RaceMsg.READY, [])
	await _wait(0.5)
	await _snap("build_ready")
	var left0: float = m.time_left
	if not await _until(func() -> bool: return m.phase == GameMode.Phase.PLAY, 10.0): print("[p2r] FAIL ready did not end the build phase"); _fails += 1
	else:
		var s := (Time.get_ticks_msec() - t0) / 1000.0
		vals["ready_to_play_s"] = s
		_ok(s < 4.0, "ready ended the build phase after %.1f s (the clock had %.1f s left)" % [s, left0])
	await _wait(0.8)
	await _snap("grid")
	if str(Config.args.get("dbg-near", "")) != "":   # what hangs within 6 m of the camera (a stray white lump at the foot of the picture)
		var cam := get_viewport().get_camera_3d()
		var stack: Array[Node] = [get_tree().root]
		while not stack.is_empty():
			var nd: Node = stack.pop_back()
			stack.append_array(nd.get_children())
			if nd is Node3D and not (nd is MeshInstance3D) and (nd is GeometryInstance3D or nd is Decal or nd is Sprite3D) and (nd as Node3D).is_visible_in_tree() and cam != null and (nd as Node3D).global_position.distance_to(cam.global_position) < 8.0:
				print("[p2r] near: ", nd.get_path(), " ", nd.get_class(), " ", (nd as Node3D).global_position.distance_to(cam.global_position))
			elif nd is MeshInstance3D and (nd as MeshInstance3D).is_visible_in_tree() and cam != null and (nd as Node3D).global_position.distance_to(cam.global_position) < 3.5:
				print("[p2r] near mesh: ", nd.get_path(), " ", (nd as MeshInstance3D).mesh, " ", (nd as Node3D).global_position.distance_to(cam.global_position))
	if not await _until(func() -> bool: return m.go, 15.0): print("[p2r] FAIL the lights never went out"); _fails += 1
	await _wait(0.3)
	await _snap("go")
	c = m.chassis_of(me)
	var sim := w.vehicles.sim_of(c)
	var n := 0
	var shots := 0
	while n < 60 * 14:
		await get_tree().physics_frame; n += 1
		sim.set_input(1.0, _steer(c, tr), false)
		if n % 150 == 0 and shots < 4: shots += 1; await _snap("drive%d" % shots)
	# the retry
	var t1 := Time.get_ticks_msec()
	m.rs(me).last_reset = 0
	if m.variant() == "downhill": m.rs(me).waiting = true
	Net.to_server(RaceMsg.RESET, [])
	var frames := 0
	var moving := -1
	var placed := false
	while frames < 240:
		await get_tree().physics_frame; frames += 1
		sim = w.vehicles.sim_of(m.chassis_of(me))
		if sim != null: sim.set_input(1.0, 0.0, false)
		var v := m.chassis_of(me).linear_velocity.length()
		if not placed and v < 1.0: placed = true   # the server put the car back (it stands still)
		elif placed and v >= 2.0: moving = frames; break
	print("[p2r] retry: key to 2 m/s after %d frames (%d ms wall)" % [moving, Time.get_ticks_msec() - t1])
	vals["retry_2ms_frames"] = moving
	_ok(moving > 0 and moving < 120, "the reset key to a moving car in under 2 s")
	await _wait(0.4)
	await _snap("reset")
	m.time_up()
	await _wait(2.5)
	await _snap("end")
	print("[p2r] ", "PASS" if _fails == 0 else "FAIL (%d)" % _fails, " pictures ", _saved)
	_quit(_fails)

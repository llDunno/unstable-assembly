extends Node
## Pictures and checks of one full round or visit of the modes of team yard, in the real interface on the invisible desktop, at 1920x1080
## (wave 8). One scene per run; fake players ("bots") stand in for the others and do what a player does through the server's own entry points.
##   APPDATA=<folder in scratch/> ./gd shot 100 --resolution 1920x1080 -- --no-vsync --no-save --beacon=false --host --port=34521 \
##        --map=whisper_hall --mode=telephone --test=res://tests/p2y_modes.gd --scene=telephone --out=<absolute dir>
## scene=telephone  the round: countdown, the build step (block in hand), blocks placed by the player, done, naming, the reveal, the result
## scene=lessons    the Yard lessons board and the first lesson's panel                            (--map=yard --mode=sandbox)
## scene=zoo        the Machine Zoo: the entry sign and plot 3's sign from the spawn and from 6 m (--map=machine_zoo --mode=sandbox)
## scene=millrace   the first look at Millrace: the Lighthouse goal and the rings over the orders board and the depot, gone once the board was opened (--map=millrace --mode=millrace)
## scene=yard        the Yard: the BUILD HERE sign and the counter's chip label, the skittles before and after a punt (--map=yard --mode=sandbox)
var out := ""
var ok := true
var ui: Node
var w: World
var l: LocalController
var shots: Array[String] = []

func _ready() -> void:
	out = str(Config.args.get("out", ProjectSettings.globalize_path("res://../scratch/p2y")))
	DirAccess.make_dir_recursive_absolute(out)
	get_tree().create_timer(float(Config.args.get("limit", 95.0))).timeout.connect(func() -> void: print("[p2y] FAIL timeout, pictures ", shots); get_tree().quit(1))
	for c in get_parent().get_children(): if c is CanvasLayer: ui = c
	var win := get_window()
	win.borderless = true; win.mode = Window.MODE_WINDOWED; win.position = Vector2i.ZERO; win.size = Vector2i(int(str(Config.args.get("size", "1920x1080")).split("x")[0]), int(str(Config.args.get("size", "1920x1080")).split("x")[1]))   # --size=1280x720 for the small window
	_run.call_deferred()

func _run() -> void:
	while Game.world == null or Game.me() == null or not Game.me().ready or Game.world.players.local == null or ui == null or ui.state != "game": await get_tree().process_frame
	w = Game.world; l = w.players.local
	var scene := str(Config.args.get("scene", "telephone"))
	match scene:
		"telephone": await _telephone()
		"lessons": await _lessons()
		"zoo": await _zoo()
		"yard": await _yard()
		"millrace": await _millrace()
	print("[p2y] ", scene, " ", "PASS" if ok else "FAIL", " pictures ", shots)
	get_tree().quit(0 if ok else 1)

func check(c: bool, n: String) -> void: print("[p2y] ", "ok   " if c else "FAIL ", n); ok = ok and c
func _wait(s: float) -> void: await get_tree().create_timer(s).timeout
func _until(cond: Callable, seconds: float) -> bool:
	var t := Time.get_ticks_msec()
	while not cond.call():
		await get_tree().process_frame
		if Time.get_ticks_msec() - t > seconds * 1000.0: return false
	return true

func _snap(n: String) -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [out, str(Config.args.get("scene", "x")), n])
	shots.append(n)
	print("[p2y] saved ", n)

func _look(pos: Vector3, at: Vector3) -> void:
	w.players.teleport(Game.me(), Transform3D(Basis(), pos))
	var d := at - (pos + Vector3.UP * 1.62)
	l.yaw = atan2(-d.x, -d.z); l.pitch = atan2(d.y, Vector2(d.x, d.z).length())

func _bot(id: int, name_: String) -> PlayerInfo:
	var p := PlayerInfo.new()
	p.id = id; p.name = name_; p.uid = "p2ybot%d" % id; p.alias = "p2yalias%d" % id; p.ready = true; p.alive = true; p.ping = 20 + id % 7 * 9
	Game.players[p.id] = p
	Game._enter(p)
	return p

func _mouse(b: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new(); e.button_index = b; e.pressed = down; e.position = get_viewport().get_visible_rect().size / 2; Input.parse_input_event(e)

func _key(k: Key, down: bool) -> void:
	var e := InputEventKey.new(); e.keycode = k; e.physical_keycode = k; e.pressed = down; Input.parse_input_event(e)

func _aim_at(target: Vector3) -> void:
	var eye: Vector3 = l.global_position + Vector3.UP * (l.height - 0.18)
	var d := target - eye
	l.yaw = atan2(-d.x, -d.z); l.pitch = asin(clampf(d.normalized().y, -1.0, 1.0))

# --- Build Telephone ----------------------------------------------------------------------------------------------
func _telephone() -> void:
	var m := w.mode as TelephoneMode
	var bots: Array[PlayerInfo] = [_bot(41, "Ada"), _bot(42, "Bram"), _bot(43, "Cleo")]
	for b in bots: m.joined(b)
	check(await _until(func() -> bool: return m.phase == GameMode.Phase.WARMUP and m.time_left > 0.0, 25.0), "warm-up started")
	await _until(func() -> bool: return m.phase != GameMode.Phase.WARMUP or m.time_left <= 2.7, 12.0)
	await _snap("t0_countdown")
	check(await _until(func() -> bool: return m.stage == "build", 20.0), "the build step started")
	await _wait(1.2)
	var item0 := Game.item()
	print("[p2y] in hand at the start of building: ", item0)
	check(item0.begins_with("block:"), "a block is in hand at the start of building (%s)" % item0)
	await _snap("t1_build_start")
	# a newcomer builds with the mouse: right button places a block in front of them
	var me := Game.me().id
	var plot := m.plot_of(me)
	check(plot >= 0, "the local player has a plot (%d)" % plot)
	var fwd := (TeleLayout.plot_center(plot) - TeleLayout.home_xf(plot).origin).normalized()   # the plot lies this way from where the builder stands
	for i in 5:
		_aim_at(TeleLayout.home_xf(plot).origin + fwd * (2.5 + 0.9 * (i % 3)))
		await _wait(0.2)
		_mouse(MOUSE_BUTTON_RIGHT, true); await _wait(0.1); _mouse(MOUSE_BUTTON_RIGHT, false); await _wait(0.25)
	await _wait(0.5)
	var placed := 0
	var a := TeleLayout.plot_min(plot); var b := TeleLayout.plot_max(plot)
	for x in range(a.x, b.x + 1): for y in range(a.y, a.y + 3): for z in range(a.z, b.z + 1): if w.voxels.get_block(Vector3i(x, y, z)) != 0: placed += 1
	check(placed >= 1, "right click placed blocks in the plot (%d)" % placed)
	# the others build a house each (through the same calls the tools use)
	for k in bots.size():
		var o := TeleLayout.plot_min(m.plot_of(bots[k].id))
		for x in range(2, 9): for z in range(2, 8): for y in 4:
			if x in [2, 8] or z in [2, 7] or y == 3: w.voxels.set_block(o + Vector3i(x, y, z), Registry.block_id("planks"))
	await _wait(0.6)
	await _snap("t2_built")
	m._sv_done(me, [w.session])
	for bt in bots: m._sv_done(bt.id, [w.session])
	await _wait(1.2)
	await _snap("t3_name_step")
	for bt in bots: m._sv_submit(bt.id, [w.session, m.step, "a small house", -1])
	m._sv_submit(me, [w.session, m.step, "a small house", -1])
	await _wait(0.6)
	check(m.step == 2, "the third step (build) follows the names (step %d)" % m.step)
	await _snap("t4_second_build")
	var rs := w.get_node_or_null("ReplayServer") as ReplayServer
	check(rs != null and rs.allow == bool(Config.sv("allow_recording", true)), "the server's clip setting is not touched (allow %s)" % str(rs.allow if rs != null else "no ReplayServer"))
	check(rs != null and rs.sent.all(func(e: Array) -> bool: return e[1] != "explosion"), "clearing the plots made no 'Big explosion' highlight (%s)" % str(rs.sent if rs != null else []))
	while m.stage != "reveal" and m.phase == GameMode.Phase.PLAY: m.time_up()
	await _wait(1.5)
	await _snap("t5_reveal")
	var guard := 0
	while m.phase == GameMode.Phase.PLAY and guard < 40: m.time_up(); guard += 1; await _wait(0.1)
	await _wait(2.0)
	await _snap("t6_end")
	await _wait(2.5)
	await _snap("t7_end_later")

## One lesson world (--map=lesson_physics, lesson_wiring or lesson_chip): the first sight from the spawn, the first bay, the three tasks ticked off by
## the guide, the finish (announcement, sound, board).
func _lessons() -> void:
	var g: LessonGuide = w.get_node("LessonGuide")
	await _wait(2.5)
	await _snap("t0_spawn")
	check(not Game.item().is_empty() and Game.hotbar.has("tool:physgun"), "the lesson hotbar is in (%s)" % str(Game.hotbar))
	await _wait(2.0)
	await _snap("t1_panel")
	_look(Vector3(CX_BAY(0), 16, 56), Vector3(CX_BAY(0), 18, 36))
	await _wait(1.2); await _snap("t2_bay")
	g.finish(0)
	await _wait(1.0); await _snap("t3_one_done")
	g.finish(1); g.finish(2)
	await _wait(1.2); await _snap("t4_complete")
	_look(Vector3(100, 16, 70), Vector3(100, 17.5, 76))
	await _wait(1.0); await _snap("t5_board")

func CX_BAY(i: int) -> float: return LessonMap.CX[i]

func _zoo() -> void:
	var g := 12.0   # the zoo floor
	await _wait(1.5)
	await _snap("z0_spawn")   # the entry sign from where one arrives
	_look(ZooWorld.view_spot(2, g), Vector3(59.0, g + 5.0, float(ZooWorld.WALL_Z[0]) + 1.1)); await _wait(1.2); await _snap("z1_plot3_near")   # plot 3's two boards on the wall behind it
	_look(ZooWorld.view_spot(3, g) + Vector3(0, 0, 3.0), Vector3(66.0, g + 4.5, float(ZooWorld.WALL_Z[0]) + 1.1)); await _wait(1.2); await _snap("z2_both_signs")

func _yard() -> void:
	var g := float(Yard.G)
	await _wait(2.5)
	_look(Vector3(64.0, g, 66.5), Vector3(58.0, g + 1.0, 78.0)); await _wait(1.5); await _snap("y0_pad_and_sign")
	_look(Vector3(61.0, g, 64.0), Vector3(55.6, g + 1.5, 54.0)); await _wait(1.0); await _snap("y1_skittles")
	var ball: Prop = null
	for p: Prop in w.props.props.values(): if is_instance_valid(p) and p.def_id == "halloween_pumpkin_orange" and absf(p.global_position.x - Yard.BOWL_X) < 1.0 and absf(p.global_position.z - (Yard.TOYS_Z + 2.4)) < 3.0: ball = p
	check(ball != null, "the pumpkin to bowl is there")
	if ball != null:
		ball.linear_velocity = Vector3(0, 0, -18.0)   # a gravity gun punt
		await _wait(0.5); await _snap("y2_punt_hits")
		await _wait(3.0); await _snap("y3_after")
		var down := 0
		for p: Prop in w.props.props.values(): if is_instance_valid(p) and p.def_id == Yard.PIN and p.global_transform.basis.y.y < 0.7: down += 1
		check(down >= 3, "the punted pumpkin knocked %d of 6 skittles over" % down)

func _millrace() -> void:
	var m: Variant = w.mode   # (Millrace has no class_name)
	await _wait(3.0)
	var mc: MlClient = m._client
	await _snap("m0_spawn")
	check(mc._board_mark != null and mc._board_mark.visible and mc._depot_mark.visible, "the rings over the board and the depot show at the spawn")
	check(mc._lh_mark != null and mc._lh_mark.visible, "the Lighthouse goal shows too")
	mc._on_board([w.session, m.board_info()])
	await _wait(0.6)
	check(not mc._board_mark.visible and not mc._depot_mark.visible, "the rings are gone once the board was opened")
	await _snap("m1_board_open")
	mc.close()
	await _wait(0.5); await _snap("m2_after")

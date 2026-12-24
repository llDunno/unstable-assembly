extends Node
## After beta 4: pictures of the minor findings. Run through ./gd shot (renders on the invisible desktop), own data folder:
##   APPDATA=<fresh folder> ./gd shot 150 --resolution 1280x720 -- --no-first-run --beacon=false --no-vsync --no-save --test=res://tests/nx_shots.gd --shot=menu --out=<absolute dir> --play-port=<p>
##   APPDATA=<fresh folder> ./gd shot 150 --resolution 1280x720 -- --host --map=yard --mode=sandbox --rule-scale=0.01 --port=<p> --no-first-run --no-vsync --no-save --test=res://tests/nx_shots.gd --shot=yard --out=<absolute dir>
## menu: the main menu with Continue and Play with others at interface 150 % (1280x720 and 1024x768).  yard: the physgun and the gravity gun with the hotbar
## at 80 degrees, the offer board and the records sign.
var ui: Node
var out := ""

func _ready() -> void:
	get_tree().create_timer(140.0).timeout.connect(func() -> void: print("[nx-shots] FAIL timeout"); get_tree().quit(1))
	if not "scratch" in OS.get_user_data_dir(): print("[nx-shots] FAIL not an isolated data folder"); get_tree().quit(1); return
	out = str(Config.args.get("out", ""))
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()

func _save(n: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(out.path_join(n + ".png"))
	print("[nx-shots] saved %s %dx%d" % [n, img.get_width(), img.get_height()])

func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame

func _run() -> void:
	Config.settings.set_value("user", "hints_done", true)
	await get_tree().create_timer(2.0).timeout
	ui = get_tree().get_first_node_in_group("ui_root")
	if str(Config.args.get("shot", "menu")) == "menu": await _menu()
	else: await _yard()
	print("[nx-shots] PASS")
	get_tree().quit(0)

func _menu() -> void:
	var win := get_window()
	Config.set_setting("last_world", {"slug": "q_x", "name": "Meadow, 22 Dec 14:05", "map": "meadow", "mode": "sandbox"})
	for spec in [[Vector2i(1280, 720), 1.5], [Vector2i(1024, 768), 1.5], [Vector2i(1280, 720), 1.0]]:
		win.size = spec[0]; win.content_scale_factor = spec[1]
		ui.main.refresh(); ui._show_menu(ui.main)
		await _frames(10)
		var tag := "%dx%d_%d" % [spec[0].x, spec[0].y, int(spec[1] * 100)]
		await _save("menu_main_" + tag)
		ui._show_menu(ui.others)
		await _frames(10)
		await _save("menu_others_" + tag)

func _until(cond: Callable, seconds: float) -> bool:
	var t := Time.get_ticks_msec()
	while not cond.call():
		await get_tree().process_frame
		if Time.get_ticks_msec() - t > seconds * 1000.0: return false
	return true

func _look(pos: Vector3, at: Vector3) -> void:
	var l: LocalController = Game.world.players.local
	Game.world.players.teleport(Game.me(), Transform3D(Basis(), pos))
	var d := at - (pos + Vector3.UP * 1.62)
	l.yaw = atan2(-d.x, -d.z)
	l.pitch = atan2(d.y, Vector2(d.x, d.z).length())

func _yard() -> void:
	await _until(func() -> bool: return Game.world != null and Game.me() != null and Game.me().ready and Game.world.players.local != null and ui.state == "game", 40.0)
	var w := Game.world
	await get_tree().create_timer(2.0).timeout
	var l := w.players.local
	var c := Vector3(64, 16, 62)
	for item in ["tool:physgun", "tool:gravgun", "tool:weld", "weapon:blaster"]:
		Game.set_slot(0, item); Game.select(0)
		_look(c + Vector3(0, 0, 6), c + Vector3(0, 0, -20))
		await get_tree().create_timer(1.0).timeout
		await _save("hand_" + item.get_slice(":", 1))
	# the offer board (minute 6 and 9 at rule scale 0.01 is a few seconds) and the records sign
	await _until(func() -> bool: return w.get_node_or_null("YardGuide") != null and (w.get_node("YardGuide") as YardGuide)._board_screen != 0, 30.0)
	var g := w.get_node("YardGuide") as YardGuide
	var rb: Node3D = null
	for n in w.find_children("RecordBoard", "", true, false): rb = n
	var sp: Prop = w.props.get_prop(g._board_screen)
	print("[nx-shots] offer screen at %s, records sign at %s" % [str(sp.global_position) if sp else "none", str(rb.global_position) if rb else "none"])
	if sp != null:
		for side in [[0.0, 5.0, "s"], [0.0, -5.0, "n"], [-3.0, 3.0, "sw"]]:
			_look(sp.global_position + Vector3(side[0], -sp.global_position.y + 16.0, side[1]), sp.global_position + Vector3(0, 0.3, 0))
			await get_tree().create_timer(1.5).timeout
			await _save("offer_%s" % side[2])
		_look(c + Vector3(-12, 0, 8), sp.global_position)
		await get_tree().create_timer(1.0).timeout
		await _save("offer_far")
	if rb != null:
		_look(rb.global_position + rb.global_transform.basis.z * 5.0 - Vector3(0, rb.global_position.y - 16.0, 0), rb.global_position + Vector3(0, 2, 0))
		await get_tree().create_timer(1.0).timeout
		await _save("records")

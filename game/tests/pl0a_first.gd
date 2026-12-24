extends Node
## Wave A, first launch, menu and quick worlds, driven through the real UI. Always run with an isolated data folder:
##   APPDATA=<fresh folder> ./gd shot 90 -- --no-vsync --play-port=34050 --beacon=false --first-launch --test=res://tests/pl0a_first.gd --stage=first --out=pl0a_first --shots=<folder>
##   (then, same APPDATA, no --first-launch)  ... --stage=menu   shows the menu with Continue, presses it, checks the build is back
## --stage=first : first launch lands in the Yard, physgun in hand, one line of help, toys near the spawn, graphics line; a build is saved
## --stage=menu  : second launch shows the menu with Continue naming the world; Continue brings the build back
## --stage=settings : a picture of Settings, Video
## --stage=failure  : the first launch while its port is taken (start another server on --play-port first)
## --crash (with --stage=first): the process kills itself after the build instead of quitting
var dir := ""
var out := "pl0a"
var ui: Node
var fails := 0

func _ready() -> void:
	out = Config.args.get("out", "pl0a")
	dir = Config.args.get("shots", ProjectSettings.globalize_path("res://").path_join("../shots"))
	DirAccess.make_dir_recursive_absolute(dir)
	var limit := float(Config.args.get("limit", 85))
	get_tree().create_timer(limit).timeout.connect(func(): print("[pl0a] FAIL timeout"); get_tree().quit(1))
	ui = get_tree().get_first_node_in_group("ui_root")
	if ui == null: print("[pl0a] FAIL no ui"); get_tree().quit(1); return
	print("[pl0a] data folder: ", OS.get_user_data_dir())
	if not "scratch" in OS.get_user_data_dir(): print("[pl0a] FAIL not an isolated data folder, refusing to go on"); get_tree().quit(1); return
	match str(Config.args.get("stage", "first")):
		"first": await _first()
		"menu": await _menu()
		"settings": await _settings()
		"failure": await _failure()
	print("[pl0a] ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	get_tree().quit(1 if fails else 0)

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func check(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print("[pl0a] ", "ok   " if ok else "FAIL ", what)

func _snap(n: String) -> void:
	if DisplayServer.get_name() == "headless": return   # no picture without a screen
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir.path_join("%s_%s.png" % [out, n]))
	print("[pl0a] saved ", n)

func _in_game(t := 60.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while ui.state != "game" and Time.get_ticks_msec() - t0 < t * 1000.0: await get_tree().process_frame
	return ui.state == "game"

func _first() -> void:
	await _wait(0.5)
	check(not ui.main.visible and (ui.loading.visible or ui.state == "game"), "no menu on the first launch: the loading screen or the world straight away (state %s)" % ui.state)
	check(await _in_game(), "the Yard loaded")
	await _wait(3.0)
	check(Game.map_id == "yard", "map is the Yard (%s)" % Game.map_id)
	check(Game.hotbar[Game.selected] == "tool:physgun", "physgun selected (%s)" % Game.hotbar[Game.selected])
	check(ui.first_hint.is_live(), "the help line is showing: %s" % FirstHint.text())
	check(Config.setting("launched", false) == true and Config.setting("yard_seen", false) == true, "first launch noted")
	print("[pl0a] graphics: level ", Quality.level(), " auto ", GfxCheck.is_auto(), " note=", ui._gfx_note)
	var w: World = Game.world
	var me: Vector3 = w.players.local.global_position
	var car: Prop = _find(w, "vehicle_car_sedan")
	var crate: Prop = _find(w, "proto_box_c", Vector3(61.0, 0, 56.0))
	check(car != null and car.global_position.distance_to(me) < 9.5, "a car within a few steps: %s" % (str(snappedf(car.global_position.distance_to(me), 0.1)) if car else "none"))
	check(crate != null and crate.global_position.distance_to(me) < 9.5, "a stack within a few steps: %s" % (str(snappedf(crate.global_position.distance_to(me), 0.1)) if crate else "none"))
	await _snap("first")
	# Settings, Video after the first-run check: the level the check picked, and the line saying the game picked it
	ui._settings_from = "pause"; ui.settings.visible = true; ui.settings._page("video")
	await _wait(0.3)
	await _snap("settings_video")
	check(ui.settings._quality_opt.selected == Quality.level(), "the page shows the level in force: %s" % ui.settings._quality_opt.get_item_text(ui.settings._quality_opt.selected))
	check(not GfxCheck.is_auto() or ui.settings._gfx_line.text.contains("was picked for this computer"), "and who picked it: %s" % ui.settings._gfx_line.text)
	ui.settings.visible = false
	# a build: one crate by the player's hand, then the autosave
	var xf := Transform3D(Basis(), me + Vector3(0, 1.0, -2.0))
	w.props.spawn("kitchen_crate", xf, 1)
	await _wait(0.3)
	Game.services._quick_t = Services.QUICK_EVERY - 0.2   # the save that follows a change comes by itself, not through leaving the world
	await _wait(1.5)
	var last: Variant = Config.setting("last_world", {})
	check(last is Dictionary and not (last as Dictionary).is_empty(), "the quick world is noted: %s" % str(last))
	check(FileAccess.file_exists(Game.services.save_dir().path_join(str(Game.services.quick.slug) + ".props")), "and its files are on disk without anyone leaving the world")
	print("[pl0a] toast text check: ", Game.services.quick.get("name", "?"))
	await _wait(1.0)
	await _snap("first_after")
	if Config.args.has("crash"):   # the process dies at once, nothing runs on the way out: the next start must still offer Continue
		print("[pl0a] ", "PASS" if fails == 0 else "FAIL (%d)" % fails, " before the crash")
		print("[pl0a] killing myself (crash)")
		OS.kill(OS.get_process_id())

func _menu() -> void:
	await _wait(2.0)
	check(ui.state == "menu", "second launch shows the menu (%s)" % ui.state)
	var w := WorldKeep.last()
	check(not w.is_empty() and ui.main._cont.visible, "Continue is on top: %s" % str(w))
	await _snap("menu")
	ui._continue()
	check(await _in_game(), "Continue loaded the world")
	await _wait(2.0)
	var mine := 0
	for p: Prop in Game.world.props.props.values():
		if p.owner_peer == 1: mine += 1
	check(mine >= 1, "the build is back (%d prop(s) of mine)" % mine)
	await _snap("continued")

func _find(w: World, id: String, near := Vector3.INF) -> Prop:
	var best: Prop = null
	for p: Prop in w.props.props.values():
		if p.def_id != id: continue
		if near != Vector3.INF and Vector2(p.global_position.x - near.x, p.global_position.z - near.z).length() > 2.0: continue
		best = p
	return best

## Settings, Video: the level, who picked it, Check again.
func _settings() -> void:
	await _wait(2.0)
	ui._show_menu(ui.settings)
	ui.settings._page("video")
	await _wait(0.5)
	await _snap("settings_video")
	check(ui.settings._gfx_line.text != "", "the line under the graphics level reads: %s" % ui.settings._gfx_line.text)

## First launch with the port taken: the menu comes back with the reason instead of a loading screen that never ends.
func _failure() -> void:
	await _wait(8.0)
	check(ui.state == "menu" and ui.main.visible and not ui.loading.visible, "the menu is back (state %s)" % ui.state)
	check(ui.dialog.visible and ui.dialog._title.text == "Could not host", "and it says why: [%s] %s" % [ui.dialog._title.text, ui.dialog._text.text])
	check(Config.setting("launched", false) == true, "the first launch is used up: the next start shows the menu")
	check(Config.setting("yard_seen", false) == false, "but the Yard is not: the next Play still opens it")

extends Node
## Wave A part one, the parts that live in the menus and Settings, with the real UI (headless):
## the graphics choice in Settings, "Check again", the menu order with and without Continue, Play with others.
##   APPDATA=<fresh folder> ./gd run -- --no-first-run --play-port=34060 --beacon=false --test=res://tests/pl0a_ui.gd
## (saves and settings go to the data folder, which must be an isolated one: the test refuses the real one)
var ui: Node
var fails := 0

func check(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print("[pl0a-ui] ", "ok   " if ok else "FAIL ", what)

func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func(): print("[pl0a-ui] FAIL timeout"); get_tree().quit(1))
	if not "scratch" in OS.get_user_data_dir(): print("[pl0a-ui] FAIL not an isolated data folder, refusing to go on"); get_tree().quit(1); return
	await get_tree().create_timer(1.0).timeout
	ui = get_tree().get_first_node_in_group("ui_root")
	await _settings()
	await _menu()
	_hint_text()
	_rebind()
	_bad_settings()
	_graphics_page()
	await _first_cancelled()
	await _host_keeps()
	print("[pl0a-ui] ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	get_tree().quit(1 if fails else 0)

func _settings() -> void:
	var s: SettingsPanel = ui.settings
	Config.settings.clear()
	# the player picks a level: it is theirs from now on
	s._quality_opt.item_selected.emit(0)
	check(int(Config.setting("quality", -1)) == 0 and GfxCheck.is_auto() == false, "picking Low in Settings stores it as the player's own")
	check(not GfxCheck.should_run(Config.settings.has_section_key("user", "quality"), bool(Config.setting("gfx_checked", false)), Quality.safe), "and the first-run check will not run over it")
	check(s._gfx_line.text.begins_with("You picked"), "the line under the choice says so: %s" % s._gfx_line.text)
	# Check again: measures, picks, updates the button and the line
	var answered := []
	ui.graphics_checked.connect(func(l: int, t: String): answered.append(l))
	s._check_btn.pressed.emit()
	check(s._check_btn.disabled and s._gfx_line.text.begins_with("Checking"), "the button waits while it measures")
	var g: GfxCheck = ui.gfx
	g.set_process(false)
	var t := 0.0
	while answered.is_empty() and t < 20.0: g.feed(0.004); t += 0.004
	check(answered == [2] and int(Config.setting("quality", -1)) == 2, "fast frames: High")
	check(not s._check_btn.disabled and s._quality_opt.selected == 2 and s._gfx_line.text.begins_with("High was picked for this computer"), "the choice box and the line follow: %s" % s._gfx_line.text)
	check(GfxCheck.is_auto(), "stored as automatic again")
	# Check again also brings back the normal graphics after a safe start
	Quality.safe = true
	answered.clear()
	s._check_btn.pressed.emit()
	g.set_process(false); t = 0.0
	while answered.is_empty() and t < 20.0: g.feed(0.012); t += 0.012
	check(not Quality.safe and answered == [1], "Check again ends safe graphics and picks for this computer (Medium at 12 ms)")

func _menu() -> void:
	var m: MainMenu = ui.main
	var order := func() -> Array:
		var out := []
		for c in m._col.get_children():
			if c is Button and c.visible: out.append(c.text)
		return out
	m.refresh()
	check(order.call().slice(0, 2) == ["Play", "Play with others"], "no last world: Play, Play with others (%s)" % str(order.call().slice(0, 3)))
	Config.set_setting("last_world", {"slug": "q_x", "name": "Meadow, 22 Dec 14:05", "map": "meadow", "mode": "sandbox"})
	m.refresh()
	check(order.call().slice(0, 3) == ["Continue", "Play with others", "New world"], "a last world: Continue on top, Play with others second (%s)" % str(order.call().slice(0, 4)))
	check(m._cont_note.text.begins_with("Meadow, 22 Dec 14:05") and m._cont_note.text.contains("gone"), "Continue names the world (and says the file is gone): %s" % m._cont_note.text)
	ui._show_menu(ui.others)
	check(ui.others.visible and not ui.main.visible, "Play with others opens its own screen")
	var emitted := []
	ui.others.join.connect(func(): emitted.append("join")); ui.others.host.connect(func(): emitted.append("host"))
	ui.others.join.emit()
	check(ui.browser.visible, "Join a friend reaches the join screen")
	ui.browser.back.emit()
	check(ui.others.visible, "and Back returns to Play with others")
	ui._show_menu(ui.main)

## The first-launch line reads the real bindings: Esc, the main button and hold or click.
func _hint_text() -> void:
	Config.settings.clear()
	var t := FirstHint.text()
	check(t.contains("Hold") and t.contains("Left Mouse Button") and t.contains("Esc:"), "default line: %s" % t)
	Config.set_setting("bind_menu", KEY_F10)
	InputSetup.bind_key("menu", KEY_F10)
	Config.set_setting("toggle_grab", true)
	InputMap.action_erase_events("primary")
	var e := InputEventMouseButton.new(); e.button_index = MOUSE_BUTTON_MIDDLE; InputMap.action_add_event("primary", e)
	t = FirstHint.text()
	check(t.contains("F10") and t.contains("Click") and t.contains("Middle Mouse Button") and not t.contains("Escape"), "after a rebind the line follows: %s" % t)
	InputSetup.apply(); Config.settings.clear()

# --- review fixes ---------------------------------------------------------------------------------
func _key(code: Key) -> InputEventKey:
	var e := InputEventKey.new(); e.physical_keycode = code; e.pressed = true
	return e

## Settings, Controls: a click on a key button and a key press rebinds it (it raised a script error for every capture), a key that
## is in use swaps places, and the texts that name a key follow.
func _rebind() -> void:
	Config.settings.clear(); InputSetup.apply()
	var s: SettingsPanel = ui.settings
	s._begin_capture("spawn_menu")
	check(s.capturing and s._buttons["spawn_menu"].text == "Press a key...", "clicking a key button waits for a key")
	s._input(_key(KEY_B))   # B is the Listen key: the two swap
	check(not s.capturing and int(Config.setting("bind_spawn_menu", 0)) == KEY_B, "B is the spawn menu now (capture ended)")
	check(int(Config.setting("bind_listen", 0)) == KEY_Q and s._buttons["listen"].text == "Q" and s._buttons["spawn_menu"].text == "B", "and Listen took the old key, Q (the buttons show it)")
	var ev := InputMap.action_get_events("spawn_menu")
	check(not ev.is_empty() and (ev[0] as InputEventKey).physical_keycode == KEY_B, "the action itself is bound to B")
	s._begin_capture("ping")   # an extra bind: its default is not in InputSetup.KEYS
	s._input(_key(KEY_F7))
	check(int(Config.setting("bind_ping", 0)) == KEY_F7 and not s.capturing, "an extra bind (Ping) rebinds too")
	s._begin_capture("reload")
	s._input(_key(KEY_T))
	var th := ToolHandler.new()
	var hint: String = YardPrompts.keys(th.hint("tool:physgun"))
	th.free()
	check(hint.contains("Hold T +") and not hint.contains("{"), "the physgun line names the key that is bound now: %s" % hint.left(60))
	var mode: Object = load("res://modes/sandbox.gd").new()
	mode.start()
	var obj := YardPrompts.keys(mode.objective)
	mode.free()
	check(obj.contains("Press B for the spawn menu") and not obj.contains("{"), "the Sandbox banner names it too: %s" % obj.left(50))
	s._begin_capture("jump"); s._input(_key(KEY_ESCAPE))
	check(not s.capturing, "Escape ends a capture and changes nothing")
	Config.settings.clear(); InputSetup.apply()

## Settings, Video shows what the first-run check picked, and who picked it, whenever the page is opened.
func _graphics_page() -> void:
	Config.settings.clear()
	var s: SettingsPanel = ui.settings
	s.visible = false
	Config.set_setting("quality", 0); Config.set_setting("quality_auto", true); Config.set_setting("gfx_checked", true)
	s.visible = true
	check(s._quality_opt.selected == 0 and s._gfx_line.text.begins_with("Low was picked for this computer"), "the check picked Low: the page says Low and that the game picked it (%s)" % s._gfx_line.text)
	s.visible = false
	GfxCheck.chosen_by_player(); Config.set_setting("quality", 1)
	s.visible = true
	check(s._quality_opt.selected == 1 and s._gfx_line.text.begins_with("You picked"), "a level the player chose: Medium, 'You picked this level'")
	s.visible = false
	Config.settings.clear()

## A Play that could not start (the port is taken, or Cancel on "Getting ready") does not use up the Yard: the next Play opens it.
func _first_cancelled() -> void:
	Config.settings.clear()
	var blocker := ENetMultiplayerPeer.new()
	check(blocker.create_server(int(Config.args.get("play-port", 34060)), 2) == OK, "the port Play uses is taken")
	ui._play()
	await get_tree().create_timer(1.0).timeout
	check(ui.state == "menu" and ui.dialog.visible, "Play says it could not host (state %s)" % ui.state)
	check(Config.setting("yard_seen", false) == false, "the Yard is not used up by it")
	blocker.close(); ui.dialog.visible = false
	ui._play()
	check(await _in_game(), "the next Play loads a world")
	check(Game.map_id == "yard" and Config.setting("yard_seen", false) == true, "and it is the Yard (%s), noted once it is up" % Game.map_id)
	Game.leave(""); ui._to_menu()

func _in_game(t := 60.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while ui.state != "game" and Time.get_ticks_msec() - t0 < t * 1000.0: await get_tree().process_frame
	return ui.state == "game"

## "Host a game" as it comes keeps a Sandbox like Play does; the pause menu says so and has Keep this world.
func _host_keeps() -> void:
	for f in DirAccess.get_files_at(Game.services.save_dir()): DirAccess.remove_absolute(Game.services.save_dir().path_join(f))
	Config.settings.clear()
	ui._show_menu(ui.host)
	ui._host("meadow", "sandbox", 8, "", int(Config.args.get("play-port", 34060)) + 1, false, false)
	check(await _in_game(), "hosting Meadow, Sandbox, with the dialog's defaults")
	check(not Game.services.quick.is_empty(), "the world is a quick world")
	Game.world.props.spawn("kitchen_crate", Transform3D(Basis(), Vector3(60, 40, 60)), 1)
	ui.pause.refresh()
	check(ui.pause._leave.text == "Leave to menu (this world is saved)" and ui.pause._keep_btn.visible and not ui.pause._keep_btn.disabled, "the pause menu: '%s', and a Keep this world button" % ui.pause._leave.text)
	ui.pause.keep.emit()
	ui.pause.refresh()
	check(Game.services.quick.get("kept", false) == true and ui.pause._keep_btn.disabled and ui.pause._keep_btn.text == "This world is kept", "pressing it keeps the world (saved now, pinned)")
	check(WorldKeep.meta(str(Game.services.quick.slug)).get("kept", false) == true and not WorldKeep.last().is_empty(), "the note on disk says so, and Continue knows the world")
	Game.leave(""); ui._to_menu()
	var n := 0
	for f in DirAccess.get_files_at(Game.services.save_dir()): if f.ends_with(".props"): n += 1
	check(n == 1, "after leaving, the world is on disk (%d)" % n)

## settings.cfg is a text file people edit: a value of the wrong kind gives the default, it does not stop a screen (it gave 15 script
## errors). Script errors are not visible here: tests/pl0a_start.sh starts the game on such a file and scans the log for them.
func _bad_settings() -> void:
	Config.settings.clear()
	for kv: Array in [["quality", "loud"], ["name", [1, 2]], ["palette", []], ["music_on", 3], ["fov", "wide"], ["sensitivity", "x"], ["ui_scale", "big"], ["bind_jump", "Q"], ["vol_master", []],
			["flash_level", "a"], ["shake_level", {}], ["hints_done", "yes"], ["last_world", 5], ["host_port", "abc"], ["max_fps", "fast"], ["fullscreen", "no"], ["vsync", 7], ["view_bob", "maybe"], ["reduced_motion", [1]]]:
		Config.settings.set_value("user", kv[0], kv[1])
	check(Palette.index() == 0 and Quality.level() == 2 and Game.player_name() is String and int(Config.setting("host_port", 24565)) == 24565, "wrong kinds give the defaults: palette, quality, name, port")
	check(Config.setting("music_on", false) == true and Config.setting("vsync", true) == true and Config.setting("fullscreen", false) == false and Config.setting("sensitivity", 0.25) == 0.25, "a number is a switch, 'no' is not, a word is not a number")
	check(WorldKeep.last().is_empty() and not Comfort.reduced_motion() and Comfort.shake() == 1.0, "a world note that is not a note, motion and shake as if unset")
	var s := SettingsPanel.new(); add_child(s)
	SettingsPanel.apply_video()
	var h := HostDialog.new(); add_child(h)
	ui.main.refresh()
	check(s._quality_opt.selected == 2, "Settings and the host dialog build on it; Video shows High")
	s.queue_free(); h.queue_free()
	Config.settings.clear()

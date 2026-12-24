extends CanvasLayer
## OWNER D. Creates menus and HUD, reacts to Game signals, and owns the mouse: it is captured only while the
## player is in the game with no menu, spawn menu, chat box or other overlay open.
## While another Control (for example a code editor opened by another module) has keyboard focus, none of the
## global hotkeys fire.
const HOLD := 0.3     ## a tap shorter than this makes Tab / Q stay open, a longer hold closes on release
const PLAY_PORTS := [24565, 24567, 24568, 24569, 24570]

## The ports Play tries; tests give one of their own (--play-port=).
func _play_ports() -> Array: return [int(Config.args["play-port"])] if Config.args.has("play-port") else PLAY_PORTS
signal graphics_checked(level: int, text: String)   ## the "Check again" button of Settings, Video got its answer

var state := "menu"   ## menu | loading | game
var main: MainMenu
var browser: ServerBrowser
var host: HostDialog
var lessons: LessonMenu
var settings: SettingsPanel
var loading: LoadingScreen
var dialog: Dialog
var backdrop: MenuScene
var hud: Hud
var spawn: SpawnMenu
var scoreboard: Scoreboard
var chat: ChatBox
var round_panel: RoundPanel
var pause: PauseMenu
var wardrobe: WardrobeScreen
var store: StoreScreen
var yard: YardPrompts
var net: NetOverlay
var others: OthersMenu
var first_hint: FirstHint
var notes: QuietNotes
var link: LinkBanner
var script_window: ScriptUiWindow   ## the one window a script may open (scriptui/); the view of the world finds it by the group "ui_root"
var gfx: GfxCheck   ## the first-run graphics check (gfx/first_run.gd), while one runs
var sticky_scoreboard := false
var _root := Control.new()
var _menu_screens: Array[Control] = []
var _settings_from := "main"
var _last := {}
var _held := {}
var _sb_refresh := 0.0
var _phase := -1
var _was_captured := false
var _wardrobe_from_pause := false
var _first_run := false          ## this start is the first launch ever: Yard, physgun in hand, one line of help
var _gfx_note := ""              ## what the graphics check chose, said once in the world
var _watch_tries := 0
var _safe_told := false

func _ready() -> void:
	layer = 10
	add_to_group("ui_root")
	DisplayServer.window_set_title(BYTheme.game_name())
	_root.theme = BYTheme.build()
	UIKit.full_rect(_root)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	if DisplayServer.get_name() != "headless":
		var icon := load("res://assets/icons/app_icon.png") as Texture2D
		if icon: DisplayServer.set_icon(icon.get_image())
	SettingsPanel.apply_video()
	_build()
	_connect_game()
	_show_menu(main)
	add_child(ReplayHub.new())   # H: replay recorder, F9 clips, clip editor
	_boot.call_deferred()

func _build() -> void:
	backdrop = MenuScene.new(); _root.add_child(backdrop)
	main = MainMenu.new(); browser = ServerBrowser.new(); host = HostDialog.new(); settings = SettingsPanel.new(); lessons = LessonMenu.new(); others = OthersMenu.new()
	_menu_screens = [main, browser, host, lessons, others]
	for s in _menu_screens: _root.add_child(s)
	hud = Hud.new(); chat = ChatBox.new(); scoreboard = Scoreboard.new(); round_panel = RoundPanel.new(); net = NetOverlay.new()
	spawn = SpawnMenu.new(); pause = PauseMenu.new(); yard = YardPrompts.new(); first_hint = FirstHint.new(); notes = QuietNotes.new()
	wardrobe = WardrobeScreen.new(); store = StoreScreen.new()
	_root.add_child(KitPrompt.new())
	for n in [hud, chat, scoreboard, net, spawn, pause, wardrobe, settings, store]: _root.add_child(n)
	script_window = ScriptUiWindow.new(); _root.add_child(script_window); _root.move_child(script_window, hud.get_index() + 1)   # above the HUD, below every menu and dialog
	# the pieces of the screen that live in slots (ui/screen.gd): they cannot overlap each other or the banner
	hud.screen.adopt("left", yard); hud.screen.adopt("card", first_hint); hud.screen.adopt("left_low", notes); hud.screen.adopt_end(round_panel)
	hud.rule_blocked = func() -> bool: return _first_run or first_hint.showing() or Lessons.is_lesson_map(Game.map_id)   # a lesson's panel is the one line (its world runs the Sandbox, whose rule would be wrong)
	for n in [spawn, pause, settings, scoreboard, wardrobe, store]: Motion.watch(n)   # a short fade when a panel opens
	loading = LoadingScreen.new(); dialog = Dialog.new()
	_root.add_child(loading); _root.add_child(dialog)
	Motion.watch(dialog)
	link = LinkBanner.new(); _root.add_child(link)   # above everything: a lost connection is shown over loading and menus too
	for n in [hud, chat, scoreboard, round_panel, net]: n.visible = false
	main.play.connect(_play); main.cont.connect(_continue); main.others.connect(func(): _show_menu(others))
	others.join.connect(func(): _show_menu(browser)); others.host.connect(func(): _show_menu(host)); others.host_mode.connect(func(m: String): _show_menu(host); host.preselect(m)); others.back.connect(func(): _show_menu(main))
	main.settings.connect(func(): _settings_from = "main"; _show_menu(settings)); main.quit.connect(_quit)
	main.store.connect(func(): store.open("builtin"))
	pause.store.connect(func(): pause.visible = false; store.open("builtin"))
	browser.back.connect(func(): _show_menu(others)); host.back.connect(func(): _show_menu(others))
	main.lessons.connect(func(): _show_menu(lessons)); lessons.back.connect(func(): _show_menu(main))
	lessons.start.connect(func(map: String): _start_hosting(map, "sandbox", _play_ports(), 8, "", false, false))
	browser.join_requested.connect(_join_requested)
	browser.join_code_requested.connect(func(code: String, relay: String): connect_with_code(code, relay))
	Game.services.relay_join_status.connect(func(t: String): loading.set_status(t))
	Game.services.world_kept.connect(func(t: String): notes.add(t, 12.0))
	Game.services.relay_join_failed.connect(func(t: String): _to_menu(); dialog.show_message("Cannot connect", t))
	host.start.connect(_host)
	settings.back.connect(_settings_back); settings.check_again.connect(check_again); graphics_checked.connect(settings.show_graphics)
	loading.cancel.connect(_on_loading_cancel)
	pause.resume.connect(_resume)
	main.wardrobe.connect(func(): wardrobe.open())
	pause.wardrobe.connect(func(): _wardrobe_from_pause = true; pause.visible = false; wardrobe.open())
	wardrobe.open_store.connect(func(): wardrobe.visible = false; store.open("builtin"))
	wardrobe.closed.connect(func(): if state == "game": pause.visible = _wardrobe_from_pause; _wardrobe_from_pause = false)
	yard.goal_done.connect(func(text: String): hud.toasts.toast("Done: %s" % text, 4.0, BYTheme.GREEN))
	pause.settings.connect(func(): _settings_from = "pause"; pause.visible = false; settings.visible = true)
	pause.disconnect.connect(func(): Game.leave(""); _to_menu())
	pause.join_friend.connect(func(): Game.leave(""); _to_menu(); _show_menu(browser); browser.open_for_friend())   # leaving saves the world as Leave to menu does
	pause.keep.connect(func(): var n := Game.services.keep_quick_world(); hud.toasts.toast("Kept: \"%s\". No limit removes it." % n if n != "" else "This world could not be saved.", 4.0, BYTheme.GREEN if n != "" else BYTheme.RED))
	spawn.close_requested.connect(func(): Motion.close(spawn))
	spawn.assigned.connect(func(item: String): hud.toasts.toast("Slot %d: %s" % [Game.selected + 1, Registry.item_name(item)], 2.5, BYTheme.GREEN))
	Game.services.chips_prompt.connect(_on_chips_prompt)
	dialog.chose.connect(func(yes: bool): Net.to_server(Services.CHIPS_REPLY, [yes]))
	dialog.submitted.connect(func(pw: String):
		if _last.has("code"): connect_with_code(_last.code, _last.relay, pw)
		elif not _last.is_empty(): connect_to(_last.host, _last.port, _last.name, pw))

func _connect_game() -> void:
	Game.session_started.connect(func(): _set_state("loading"))   # also for a map or round change inside a game
	Game.session_changing.connect(func(): _set_state("loading"))
	Game.session_ready.connect(_on_ready)
	Game.session_ended.connect(_on_ended)
	Game.mode_state_changed.connect(_on_mode_state)

# --- screens ---------------------------------------------------------------------------
func _show_menu(screen: Control) -> void:
	for s in _menu_screens: s.visible = s == screen
	settings.visible = screen == settings
	backdrop.visible = true
	backdrop.set_dim(screen != main)
	if screen == main: main.refresh()

func _set_state(s: String) -> void:
	state = s
	var game := s == "game"
	if s == "loading": backdrop.set_dim(true)
	if s != "menu" and gfx != null and gfx.is_running() and gfx.mode == "menu" and not _first_run: gfx.cancel()   # the player started something: a check of the menu would measure the wrong thing
	backdrop.visible = s == "menu"
	for m in _menu_screens: m.visible = m.visible and s == "menu"
	if s != "menu": settings.visible = false
	if s == "loading": loading.visible = true
	elif game and loading.visible: loading.finish()   # the world fades in under it
	else: loading.visible = false
	hud.visible = game; chat.visible = game; round_panel.visible = game and round_panel.visible
	yard.visible = game and yard.visible
	notes.visible = game
	if not game: first_hint.end()
	if not game:
		for n in [spawn, scoreboard, pause, net, wardrobe]: n.visible = false
		sticky_scoreboard = false; chat.close(); round_panel.interactive = false

## For screenshots and tests: show the in-game view without a running session.
func enter_game_view() -> void: _set_state("game")

func _to_menu() -> void:
	Game.services.remote_target = {}
	_set_state("menu")
	_show_menu(main)

func _on_ready() -> void:
	_set_state("game")
	if Game.map_id == "yard" and Net.is_server(): Config.set_setting("yard_seen", true)
	if not _last.is_empty() and not _last.has("code") and not Net.is_server():
		ServerBook.add_recent(Game.server_name, _last.host, _last.port)
	hud.bind_world()
	if _first_run:
		_first_run = false
		_first_hands.call_deferred()   # the loadout has arrived by now; choose the tool next frame
	else: _hints()
	if not _safe_told: _safe_told = true; notes.add(StartGuard.notice, 12.0)
	notes.add(_gfx_note, 10.0, "gfx"); _gfx_note = ""
	_watch_graphics()

## First launch: the physgun in hand and the one line of help.
func _first_hands() -> void:
	if state != "game": return
	var slot := Game.hotbar.find("tool:physgun")
	if slot >= 0: Game.select(slot)
	first_hint.begin()
	Config.set_setting("hints_done", true)   # the first line of help took the place of the three block toasts: not again in the next world (a lesson, the Meadow)

## The first world of an automatic graphics level: if it runs under 30 fps, graphics step down (gfx/first_run.gd).
func _watch_graphics() -> void:
	if DisplayServer.get_name() == "headless" or Config.args.has("no-gfx-check") or Quality.safe: return
	if not GfxCheck.is_auto() or bool(Config.setting("gfx_watched", false)) or _watch_tries >= 3: return
	if gfx != null and gfx.is_running(): return
	_watch_tries += 1
	if gfx == null: gfx = GfxCheck.new(); add_child(gfx)
	if not gfx.finished.is_connected(_on_gfx_world): gfx.finished.connect(_on_gfx_world)
	gfx.start("world")

func _on_gfx_world(level: int, text: String) -> void:
	if gfx.mode != "world": return
	if text != "":
		if state == "game": notes.add(text, 10.0, "gfx")
		if level > 0 and state == "game": get_tree().create_timer(1.0).timeout.connect(_watch_graphics)   # still slow? step down again

func _on_ended(reason: String) -> void:
	var phase := "loading" if state == "loading" else ("playing" if state == "game" else "connecting")
	_first_run = false
	_to_menu()
	if reason == "": return
	var ctx := _last.duplicate()
	ctx["tried_password"] = bool(_last.get("pw", false))
	ctx["phase"] = phase
	var e := JoinError.explain(reason, ctx)
	if e.kind == "password" and not _last.is_empty() and not _last.has("code"):
		dialog.ask_password("Password needed" if not bool(_last.get("pw", false)) else "Wrong password", e.text)
	else:
		dialog.show_message(e.title, e.text)

func _hints() -> void:
	if bool(Config.setting("hints_done", false)) or _no_build_tips(): return   # (a skipped game leaves the tips for the next one)
	Config.set_setting("hints_done", true)
	var q := KeyNames.action("spawn_menu")
	var z := KeyNames.action("undo")
	var lines := [ToolKeys.words("LMB break\nRMB place"), "%s  spawn menu" % q, "%s  undo" % z]
	for i in lines.size():
		get_tree().create_timer(0.8 + i * 1.1).timeout.connect(func(): if state == "game" and (i == 1 or (str(Game.hotbar[Game.selected]).begins_with("block:") and not Lessons.is_lesson_map(Game.map_id))): hud.toasts.toast(lines[i], 9.0))   # break/place and undo are for blocks: not with the physgun in hand (the Yard's default) and not in a lesson (its kit arrives after the first toast)

## The first-run tips are about building: not in a mode where nothing can be built, broken or spawned (a friend's first game may be Last Stand or Brawl).
func _no_build_tips() -> bool:
	if Game.world == null or Game.world.mode == null: return false
	var m: GameMode = Game.world.mode
	return m.id in ["laststand", "lastzone", "deadlands", "traitor", "timeloop", "brawl", "gungame", "prophunt"] or not m.allows_spawning(Game.me())

func _on_loading_cancel() -> void:
	Game.services.cancel_relay_join()
	_first_run = false
	if gfx != null: gfx.cancel()
	Game.leave("")
	_to_menu()

func _on_chips_prompt(lines: Array) -> void:
	var shown: Array = lines.slice(0, 6)
	var more := "" if lines.size() <= 6 else "\n...and %d more" % (lines.size() - 6)
	dialog.ask_choice("Chips from another computer", "This world was saved elsewhere. Its chips are stopped:\n%s%s\n\nRun them? (Same as /approvechips.)" % ["\n".join(shown), more], "Run them", "Keep stopped")

func _on_mode_state(s: Dictionary) -> void:
	var phase := int(s.get("phase", 0))
	if phase == _phase: return
	_phase = phase
	if phase == GameMode.Phase.PLAY and s.get("mode", "") not in ["sandbox", "millrace"]: Sfx.play("round_start")
	elif phase == GameMode.Phase.END:
		var res: Dictionary = s.get("result", {})
		if res.has("winners") and not res.winners.is_empty():
			Sfx.play("round_win" if Net.my_id() in res.winners else "round_lose")

# --- starting games ----------------------------------------------------------------------
## Play starts a quick world (kept like a saved world once the player changed something: connect/world_keep.gd). The first
## Play ever opens the Yard (a world with things to try); after that Play opens the Meadow.
func _play() -> void:
	var first := not bool(Config.setting("yard_seen", false))   # noted when the Yard is up (_on_ready), not when Play is pressed
	Game.services.quick_resume = {}
	_start_hosting("yard" if first else "meadow", "sandbox", _play_ports(), 8, "", false, false, true)

## Continue: the world last played; when its files are gone, a new world on the same map under the same name.
func _continue() -> void:
	var w := WorldKeep.last()
	if w.is_empty(): _play(); return
	Config.set_setting("yard_seen", true)
	Game.services.quick_resume = {"slug": w.slug, "name": w.name, "map": w.map, "mode": w.mode}
	_start_hosting(w.map, w.mode, _play_ports(), 8, "", false, false, true)

## A Sandbox hosted for friends is kept like Play's: a quick world with a name that Continue finds, unless the host chose "Keep my
## world" (the one autosave of the map) or a world to load (their own file).
func _host(map: String, mode: String, max_players: int, password: String, port: int, upnp: bool, persist: bool) -> void:
	var quick: bool = not persist and mode in Services.QUICK_MODES and not Game.services.has_pending_load()
	if quick: Game.services.quick_resume = {}
	_start_hosting(map, mode, [port], max_players, password, upnp, persist, quick)

func _start_hosting(map: String, mode: String, ports: Array, max_players: int, password: String, upnp: bool, persist: bool, quick := false) -> void:
	_last = {}
	Game.services.want_upnp = upnp; Game.services.want_persist = persist; Game.services.remote_target = {}
	Game.services.want_quick = quick
	if not quick: Game.services.quick_resume = {}
	_set_state("loading")
	loading.begin("Loading %s" % UIKit.map_title(map), "Building the world...")
	await get_tree().process_frame
	await get_tree().process_frame
	var err := ERR_CANT_CREATE
	for port in ports:
		err = Game.host_game(map, mode, port, max_players, password)
		if err == OK: break
	if err != OK:
		_first_run = false
		_to_menu()
		dialog.show_message("Could not host", "The port is already in use (%s). Close the other game or pick a different port." % error_string(err))

# --- the first launch, and the graphics check -----------------------------------------------------
## Start-up, one frame after the menu exists: the first launch goes straight into the Yard; any other start may run the graphics check.
func _boot() -> void:
	main.set_notice(StartGuard.notice)
	if first_launch_wanted(): _first_launch(); return
	if GfxCheck.needed():
		_check_graphics()
		var r: Array = await gfx.finished
		if state == "menu": main.set_notice(str(r[1]))

## No menu the first time ever: not for someone who starts by joining (their first Play still opens the Yard), not in tests.
static func first_launch_wanted() -> bool:
	var a := Config.args
	if a.has("no-first-run") or a.has("connect") or a.has("connect-code") or a.has("host") or a.has("server") or a.has("no-ui"): return false
	if a.has("test") and not a.has("first-launch"): return false
	return not bool(Config.setting("launched", false)) and not bool(Config.setting("yard_seen", false))

func _first_launch() -> void:
	Config.set_setting("launched", true)   # the menu shows on the next start, whatever happens to this one; the Yard counts as seen once it is up (_on_ready)
	_first_run = true
	main.visible = false
	loading.begin("Getting ready", "Checking what this computer can run...")
	if GfxCheck.needed():
		_check_graphics()
		var r: Array = await gfx.finished
		if state != "menu" or not _first_run: return   # cancelled
		_gfx_note = str(r[1])
	Game.services.quick_resume = {}
	_start_hosting("yard", "sandbox", _play_ports(), 8, "", false, false, true)
	_first_run_guard()

## If the first world has not come up after a minute and a half, the menu comes back instead of a loading screen that never ends.
func _first_run_guard() -> void:
	await get_tree().create_timer(90.0).timeout
	if state == "loading" and Game.session_number() <= 1 and not Game.session_synced:
		Game.leave("", false)
		_to_menu()
		dialog.show_message("The first world did not start", "It took too long to build. The menu is here instead: press Play to try again, or turn graphics down in Settings, Video.")

func _check_graphics() -> void:
	if gfx == null: gfx = GfxCheck.new(); add_child(gfx)
	if not gfx.finished.is_connected(_on_gfx_done): gfx.finished.connect(_on_gfx_done)
	gfx.start("menu")

func _on_gfx_done(_level: int, _text: String) -> void: settings.refresh_graphics()   # the page shows the level the check picked

## Settings, Video, "Check again": measure what is on screen now (the menu scene, or the running world).
func check_again() -> void:
	if gfx == null: gfx = GfxCheck.new(); add_child(gfx)
	if gfx.is_running(): return
	if not gfx.finished.is_connected(_on_gfx_again): gfx.finished.connect(_on_gfx_again)
	Quality.safe = false   # the player asks for the normal graphics again
	Config.set_setting("gfx_watched", false)
	_watch_tries = 0
	gfx.start("menu")

func _on_gfx_again(level: int, text: String) -> void:
	if gfx.mode == "menu": graphics_checked.emit(level, text)

func _join_requested(h: String, port: int, server_name: String, needs_password: bool) -> void:
	_last = {"host": h, "port": port, "name": server_name if server_name != "" else "%s:%d" % [h, port]}
	if needs_password: dialog.ask_password("Password needed", "Enter the password for %s." % _last.name)
	else: connect_to(h, port, _last.name)

func connect_to(h: String, port: int, server_name := "", password := "") -> void:
	_last = {"host": h, "port": port, "name": server_name if server_name != "" else "%s:%d" % [h, port], "pw": password != ""}
	Game.services.remote_target = {"host": h, "port": port}
	ServerBook.add_recent(_last.name, h, port)
	if not h.is_valid_ip_address() and IP.resolve_hostname(h) == "":   # a name nobody knows: say so before dialling
		var le := JoinError.explain("", {"lookup_failed": true, "host": h, "port": port})
		_to_menu(); dialog.show_message(le.title, le.text); return
	_set_state("loading")
	loading.begin("Joining", "Connecting to %s:%d..." % [h, port])
	var err := Game.join_game(h, port, password)
	if err != OK:
		var e := JoinError.explain("", {"start_error": err, "host": h, "port": port})
		_to_menu(); dialog.show_message(e.title, e.text)

## Joining with a short code from the join-code service (no port forwarding on either side).
func connect_with_code(code: String, relay: String, password := "") -> void:
	_last = {"code": code, "relay": relay, "name": RelayProto.pretty(code)}
	Game.services.remote_target = {}
	_set_state("loading")
	loading.begin("Joining", "Looking up %s..." % RelayProto.pretty(code))
	Game.services.join_with_code(code, relay, password)

func _settings_back() -> void:
	settings.visible = false
	if _settings_from == "pause" and state == "game": pause.visible = true
	else: _show_menu(main)

func _resume() -> void:
	Motion.close(pause)

func _quit() -> void:
	StartGuard.reached()   # a quit from the menu is a finished start, as closing the window is
	Game.leave("", false)
	get_tree().quit()

# --- input ---------------------------------------------------------------------------------
func _input(e: InputEvent) -> void:
	if not e is InputEventKey or e.echo or settings.capturing: return
	if Engine.get_meta("ui_modal", false): return   # the chip editor or a gadget panel is open
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null and not _root.is_ancestor_of(focus): return   # someone else's editor has the keyboard
	var down: bool = e.pressed
	if state != "game":
		if down and e.is_action_pressed("store") and get_viewport().gui_get_focus_owner() == null and not settings.visible and not dialog.visible:
			store.toggle(); get_viewport().set_input_as_handled(); return
		if down and e.is_action_pressed("menu") and state == "menu" and not dialog.visible:
			if store.visible: store.close_screen(); return
			if settings.visible or browser.visible or host.visible or lessons.visible or others.visible: _show_menu(main)
		return
	if dialog.visible: return
	if down and e.is_action_pressed("store") and get_viewport().gui_get_focus_owner() == null and not pause.visible and not settings.visible:
		store.toggle(); get_viewport().set_input_as_handled(); return
	if not down and e.is_action_released("spawn_menu") and _held.has("spawn"):
		# a long hold closes the menu on release; a quick tap leaves it open
		if (Time.get_ticks_msec() - _held.spawn) / 1000.0 >= HOLD and not HoldToggle.is_toggle("spawn"): Motion.close(spawn)
		_held.erase("spawn")
	if focus != null:                                  # typing in the chat box or search field
		return
	if down and e.is_action_pressed("menu"):
		_escape(); get_viewport().set_input_as_handled(); return
	if down and e.is_action_pressed("wardrobe") and not _modal(): wardrobe.open(); get_viewport().set_input_as_handled(); return
	if down and e.is_action_pressed("outfit_info") and not _modal(): _inspect()
	if _modal():
		if down and e.is_action_pressed("spawn_menu") and spawn.visible and not spawn.search.has_focus(): Motion.close(spawn)
		return
	if down and (e.is_action_pressed("chat") or e.is_action_pressed("chat_enter")):
		chat.open(); get_viewport().set_input_as_handled(); return
	if e.is_action("spawn_menu") and down:
		if spawn.visible: Motion.close(spawn)
		else: _held.spawn = Time.get_ticks_msec(); spawn.visible = true
	if e.is_action("scoreboard"):
		if down:
			if sticky_scoreboard: sticky_scoreboard = false; Motion.close(scoreboard)
			else: _held.score = Time.get_ticks_msec(); _show_scoreboard()
			get_viewport().set_input_as_handled()
		elif _held.has("score"):
			if (Time.get_ticks_msec() - _held.score) / 1000.0 < HOLD: sticky_scoreboard = true
			else: Motion.close(scoreboard)
			_held.erase("score")
	if down and e.is_action_pressed("net_overlay"): net.visible = not net.visible
	if down and e.is_action_pressed("vote"): round_panel.toggle_interactive()

func _modal() -> bool:
	return pause.visible or settings.visible or dialog.visible or wardrobe.visible or store.visible

## True while something else has the screen: a script window does not open over it and closes when one of these opens (a real dialog always wins).
func script_blocked() -> bool:
	if state != "game" or _modal() or spawn.visible or chat.typing or round_panel.interactive or sticky_scoreboard: return true
	var m: Variant = Engine.get_meta("ui_modal", false)
	return bool(m) and not (typeof(m) == TYPE_INT and int(m) == ScriptUiWindow.FLAG)   # another panel set the flag

func _escape() -> void:
	if store.visible: store.close_screen()
	elif chat.typing: chat.close()
	elif wardrobe.visible: wardrobe.close()
	elif spawn.visible: Motion.close(spawn)
	elif settings.visible: _settings_back()
	elif pause.visible: Motion.close(pause)
	elif sticky_scoreboard: sticky_scoreboard = false; Motion.close(scoreboard)
	elif round_panel.interactive: round_panel.interactive = false
	else: pause.visible = true

func _show_scoreboard() -> void:
	scoreboard.refresh(); scoreboard.visible = true; _sb_refresh = 0.0

func _process(dt: float) -> void:
	hud.menu_open = spawn.visible or pause.visible or settings.visible or dialog.visible or wardrobe.visible or store.visible
	hud.dim = pause.visible or settings.visible or dialog.visible or wardrobe.visible or store.visible   # the banner and hotbar do not show through a menu
	yard.modulate.a = 0.0 if hud.menu_open or first_hint.line_up() else 1.0   # the first minute has one line of help, not two
	first_hint.visible = state == "game" and first_hint.showing() and not hud.menu_open
	if scoreboard.visible:
		_sb_refresh -= dt
		if _sb_refresh <= 0.0: _sb_refresh = 0.5; scoreboard.refresh()
	if DisplayServer.get_name() == "headless": return
	var free: bool = state != "game" or Engine.get_meta("ui_modal", false) or pause.visible or spawn.visible or settings.visible or dialog.visible or wardrobe.visible or store.visible or chat.typing or sticky_scoreboard or round_panel.interactive
	var want := Input.MOUSE_MODE_VISIBLE if free else Input.MOUSE_MODE_CAPTURED
	if Input.mouse_mode != want: Input.mouse_mode = want

## Key G: show what the player in the middle of the view wears.
func _inspect() -> void:
	var peer := WardrobeHub.inspect_target()
	if peer == 0: hud.toasts.toast("Look at a player, then press %s" % KeyNames.key(int(Config.setting("bind_inspect", InputSetup.KEYS.inspect))), 2.5)
	else: wardrobe.inspect(peer)

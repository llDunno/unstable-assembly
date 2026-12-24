extends Node
## Wave 0 before-pictures (docs/POLISH_PLAN.md section 8), driven by tools/polish_pictures.sh. Same seed, camera and clock every run.
##   (--pl-size=1280x720 pictures at another size; the window is made that size)
##   ./gd shot 120 --resolution 1920x1080 -- --no-vsync --no-save --seed=4242 --port=34020 --test=res://tests/pl0_shots.gd \
##        --pl-kind=mode --host --map=town --mode=brawl --out=<absolute dir>
## --pl-kind=mode  the mode's round: countdown, build, start, play, end (with the vote)         (needs --host --map --mode)
## --pl-kind=ui    first launch: main menu, join, host, settings, loading, Yard with the first-run hints, spawn menu, pause, scoreboard
## --pl-kind=review  Play (the Yard as a quick world): the first-run toasts under the banner, the pause menu, Settings, Controls and Video
## --pl-kind=yard  six views around the Yard with the HUD                                        (needs --host --map=yard)
## --pl-kind=zoo   the Machine Zoo with AI notes pinned on machines and the chips' state labels   (needs --host --map=machine_zoo --mode=sandbox)
## --pl-list       prints "mode map" for every Registry.MODES entry and quits (no window needed)
const SEED := 20261222
const PLAYERS := 3            ## a small group: the local player and two fake ones (more when the mode needs them)
const MAPS := {"sandbox": "yard", "fortwars": "arena", "skystack": "stackpads", "prophunt": "town", "brawl": "arena", "traitor": "town",
	"hideseek": "town", "gungame": "arena", "koth": "arena", "deadlands": "wasteland", "lastzone": "wasteland", "barricade": "town",
	"laststand": "bunker", "slipstream": "surf_light", "flood": "tidewater", "racecircuit": "race_ring", "racedownhill": "race_switchback",
	"racerelay": "race_ring", "robots": "robot_arena", "millrace": "millrace", "timeloop": "echo_works", "telephone": "whisper_hall",
	"heist": "vault_row"}
const YARD_VIEWS := [   # the same six eyes every run: spawn, door, catapult, car, range, overview
	["spawn", Vector3(64, 16, 80), Vector3(64, 19, 55), NAN], ["door", Vector3(41, 16, 59), Vector3(41.5, 18, 49), NAN],
	["catapult", Vector3(78, 16, 58), Vector3(84, 18, 49.5), NAN], ["car", Vector3(70, 16, 82), Vector3(76.5, 19.5, 75.5), NAN],
	["range", Vector3(64, 16, 86), Vector3(64, 17.5, 106), NAN], ["overview", Vector3(64, 16, 100), Vector3(64, 22, 40), -0.06]]
## What a mode without rounds says when it is busiest: the text is the mode's own wording (modes/millrace.gd), staged here because the
## real moment needs a played order.
const NO_ROUNDS_BUSY := {"millrace": "Order filled: 12 flour, 80 marks"}
var reseed := true     ## until the local player has spawned and (in a mode) the round has started: spawn points and roles then come out the same every run
var out := ""
var kind := ""
var ui: CanvasLayer
var saved: Array[String] = []
var fails := 0

func _init() -> void:
	seed(SEED)
	if not str(Config.args.get("pl-kind", "")) in ["ui", "review"]: Config.settings.set_value("user", "hints_done", true)   # the first-run toasts are pictured once, in the ui run

func _ready() -> void:
	if Config.args.has("pl-list"):
		for m: String in Registry.MODES: print("[pl0] plan ", m, " ", MAPS.get(m, (Registry.maps_for(m) + ["meadow"])[0]))
		get_tree().quit(0); return
	kind = str(Config.args.get("pl-kind", "mode"))
	out = str(Config.args.get("out", ProjectSettings.globalize_path("res://../shots/polish")))
	DirAccess.make_dir_recursive_absolute(out)
	get_tree().create_timer(float(Config.args.get("pl-limit", 150.0))).timeout.connect(func(): print("[pl0] FAIL timeout, saved ", saved); get_tree().quit(1))
	for c in get_parent().get_children(): if c is CanvasLayer: ui = c
	print("[pl0] screen ", DisplayServer.screen_get_size(), " usable ", DisplayServer.screen_get_usable_rect(), " window ", get_window().size, " borderless ", get_window().borderless)
	_fit_window()
	print("[pl0] kind=", kind, " window=", get_window().size, " vp=", get_viewport().get_visible_rect().size)
	match kind:
		"mode": _mode.call_deferred()
		"yard": _yard.call_deferred()
		"zoo": _zoo.call_deferred()
		"ui": _ui.call_deferred()
		"review": _review.call_deferred()
		_: print("[pl0] FAIL unknown kind ", kind); get_tree().quit(2)

## The invisible desktop gives a window a few pixels less than asked for; pictures must be exactly 1920x1080.
func _fit_window() -> void:
	var win := get_window()
	win.borderless = true; win.mode = Window.MODE_WINDOWED
	var wh := str(Config.args.get("pl-size", "1920x1080")).split("x")
	win.position = Vector2i.ZERO; win.size = Vector2i(int(wh[0]), int(wh[1]))

func _process(_dt: float) -> void:
	if reseed: seed(SEED)   # last in the frame, so every consumer of the next frame starts from the same state

# --- helpers ---------------------------------------------------------------------------
func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _snap(name_: String, frames := 3) -> void:
	await _frames(frames)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := "%s/%s_%s.png" % [out, str(Config.args.get("pl-prefix", kind)), name_]
	img.save_png(path)
	saved.append(name_)
	print("[pl0] saved %s %dx%d" % [name_, img.get_width(), img.get_height()])
	if img.get_width() != 1920 or img.get_height() != 1080: print("[pl0] WARN picture is not 1920x1080")

func _ingame() -> void:
	while Game.world == null or Game.me() == null or not Game.me().ready or Game.world.players.local == null or ui == null or ui.state != "game":
		await get_tree().process_frame

func _until(cond: Callable, seconds: float) -> bool:
	var t := Time.get_ticks_msec()
	while not cond.call():
		await get_tree().process_frame
		if Time.get_ticks_msec() - t > seconds * 1000.0: return false
	return true

func _look(pos: Vector3, at: Vector3, pitch := NAN) -> void:
	var l: LocalController = Game.world.players.local
	Game.world.players.teleport(Game.me(), Transform3D(Basis(), pos))
	var d := at - (pos + Vector3.UP * 1.62)
	l.yaw = atan2(-d.x, -d.z)
	l.pitch = pitch if not is_nan(pitch) else atan2(d.y, Vector2(d.x, d.z).length())

func _fake_players(n: int) -> void:
	var names := ["Ada", "Bolt", "Cleo", "Dax", "Eli", "Fay", "Gus", "Hana"]
	for i in n:
		var p := PlayerInfo.new()
		p.id = 3001 + i; p.name = names[i % names.size()]; p.uid = "pl0bot%d" % i; p.alias = "pl0alias%d" % i; p.ping = 20 + i * 15
		Game.players[p.id] = p
		Game._enter(p)

func _done() -> void:
	print("[pl0] ", "PASS" if fails == 0 else "FAIL", " ", kind, " ", saved.size(), " pictures")
	get_tree().quit(0 if fails == 0 else 1)

# --- one mode ---------------------------------------------------------------------------
func _mode() -> void:
	await _ingame()
	var w: World = Game.world
	var mode: GameMode = w.mode
	var rm := mode as RoundMode
	await _wait(1.5)
	var want := maxi(PLAYERS, mode.min_players())
	_fake_players(want - Game.players.size())
	print("[pl0] mode ", mode.id, " players ", Game.players.size(), " rounds ", rm != null and rm.has_rounds(), " title ", mode.title())
	if rm == null or not rm.has_rounds():
		reseed = false
		await _snap("start", 1)
		var line: String = NO_ROUNDS_BUSY.get(mode.id, "")
		if line != "":   # a mode without rounds has no start or end: its own busiest text is a message on the screen
			Game.announce(line, Color(0.6, 1.0, 0.6), 3.0)
			await _wait(0.7); await _snap("announce", 1)
		await _wait(5.0)
		await _snap("play")
		_done(); return
	# countdown: the last seconds of the warmup
	if await _until(func(): return mode.phase == GameMode.Phase.WARMUP and mode.time_left > 0.0, 25.0):
		await _until(func(): return mode.phase != GameMode.Phase.WARMUP or mode.time_left <= 2.7, 12.0)
		if mode.phase == GameMode.Phase.WARMUP: await _snap("countdown", 1)
	else: print("[pl0] no warmup countdown, objective: ", mode.objective); await _snap("waiting", 1)
	var build := false
	if await _until(func(): return mode.phase != GameMode.Phase.WARMUP, 20.0) and mode.phase == GameMode.Phase.BUILD:
		build = true
		await _wait(0.5); await _snap("build_start", 1)
		await _wait(5.0); await _snap("build")
		mode.time_left = 2.0 * Config.rule_scale; mode.push_state()
	if not await _until(func(): return mode.phase == GameMode.Phase.PLAY, 30.0): print("[pl0] FAIL never reached PLAY"); fails += 1; await _snap("stuck"); _done(); return
	reseed = false
	await _wait(0.4); await _snap("start", 1)
	await _wait(1.0); await _snap("start2", 1)
	await _wait(6.0)
	if mode.time_left > 0.0: mode.time_left = roundf(rm.play_seconds() * 0.62); mode.push_state()   # a believable clock, not the test's shortened one
	await _wait(0.4)
	await _snap("play")
	print("[pl0] build=", build, " objective=", mode.objective)
	rm.time_up()
	await _wait(2.5); await _snap("end", 1)
	await _wait(2.0); await _snap("end_later", 1)
	_done()

# --- the Yard ------------------------------------------------------------------------------
func _yard() -> void:
	await _ingame()
	reseed = false
	await _wait(3.0)
	for v in YARD_VIEWS:
		_look(v[1], v[2], v[3])
		await _wait(1.4)
		await _snap(v[0], 2)
	_done()

# --- the Machine Zoo: AI notes and chip labels ----------------------------------------------------------------
func _zoo() -> void:
	await _ingame()
	reseed = false
	await _wait(3.0)
	var w: World = Game.world
	var zoo: ZooWorld = w.get_meta("zoo", null)
	if zoo == null: print("[pl0] FAIL no zoo"); fails += 1; _done(); return
	var notes := AiNotes.new(); w.add_child(notes)
	var texts := ["the switch sends 1 to the chip", "the chip counts presses and draws the number", "this lamp shows the count is odd", "this wire carries the pulse"]
	for id: String in ["counter", "blinker", "traffic_light"]:
		var pids: Array = zoo.plots[id].pids
		var mid := Vector3.ZERO
		for pid: int in pids: mid += w.props.get_prop(pid).global_position
		mid /= pids.size()
		for i in mini(pids.size(), 4): notes.pin(pids[i], texts[i])
		_look(mid + Vector3(0, 0, 4.5) - Vector3(0, 0, 0), mid)
		await _wait(1.6)
		await _snap("notes_" + id, 2)
	notes.clear()
	await _wait(0.3)
	_look(Vector3(64, 16, 110), Vector3(64, 18, 64)); await _wait(1.2); await _snap("overview", 2)
	_done()

# --- first launch: menus, then the Yard -------------------------------------------------------------
func _ui() -> void:
	await _wait(3.0)
	await _snap("main_menu")
	ui._show_menu(ui.browser); await _wait(0.6); await _snap("join")
	ui._show_menu(ui.host); await _wait(0.6); await _snap("host")
	ui._show_menu(ui.lessons); await _wait(0.6); await _snap("lessons")
	ui._settings_from = "main"; ui._show_menu(ui.settings); await _wait(0.6); await _snap("settings")
	for page: String in ["controls", "audio", "video", "comfort", "ai"]:
		ui.settings._page(page); await _wait(0.4); await _snap("settings_" + page, 2)
	ui._show_menu(ui.main)
	await _wait(0.3)
	var port := int(Config.args.get("port", 34020))
	ui._start_hosting("yard", "sandbox", [port], 8, "", false, false)   # what Play does the first time (ports are the test's own)
	await _snap("loading", 0)
	await _ingame()
	reseed = false
	_look(YARD_VIEWS[0][1], YARD_VIEWS[0][2])   # the first spawn is one of several; the same eyes every run
	await _wait(3.2); await _snap("yard_first_hints", 1)
	await _wait(1.5); await _snap("yard_first_hints2", 1)
	await _wait(4.0)
	_fake_players(3)
	await _wait(1.0)
	ui.spawn.visible = true; await _wait(0.6); await _snap("spawn_menu")
	ui.spawn.visible = false
	ui.pause.visible = true; await _wait(0.6); await _snap("pause")
	ui.pause.visible = false
	_fake_scores()
	ui._show_scoreboard(); await _wait(0.6); await _snap("scoreboard")
	ui.scoreboard.visible = false
	ui.hud.toasts.toast("Slot 5: Physgun", 2.5)
	Game.announce("Round starts in 3", Color(1, 0.9, 0.4), 3.0)
	await _wait(0.8); await _snap("hud_toast_announce", 1)
	_done()

## The screens the review of the first launch found faults in: toasts over the banner, the pause menu, the Controls page.
func _review() -> void:
	await _wait(2.0)
	var port := int(Config.args.get("port", 34020))
	ui._play()
	await _ingame()
	reseed = false
	await _wait(4.5); await _snap("hints", 1)
	ui.pause.visible = true; await _wait(0.8); await _snap("pause")
	ui._settings_from = "pause"; ui.pause.visible = false; ui.settings.visible = true
	ui.settings._page("controls"); await _wait(0.5); await _snap("controls")
	ui.settings._page("video"); await _wait(0.5); await _snap("video")
	_done()

func _fake_scores() -> void:
	Game.me().score = 4; Game.me().kills = 3
	var i := 0
	for p: PlayerInfo in Game.players.values():
		if p.id == Game.me().id: continue
		p.score = 5 - i; p.kills = i + 1; p.deaths = i; p.ping = 24 + i * 38; i += 1
		Game.push_info(p)
	Game.push_info(Game.me())

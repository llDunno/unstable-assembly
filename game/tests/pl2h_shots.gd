extends Node
## Wave 8, team hold: pictures of Barricade and Flood rounds and of single views (same seed, camera and clock every run, like pl0_shots.gd).
##   ./gd shot 150 --resolution 1920x1080 -- --no-vsync --no-save --seed=4242 --port=P --test=res://tests/pl2h_shots.gd --host --map=town --mode=barricade --pl-kind=views \
##        --views="x,y,z>tx,ty,tz;..." --out=<absolute dir>
## --pl-kind=views      one picture per eye position of --views, in the lobby/warm-up
## --pl-kind=round      the whole round: warm-up, build, first wave, store, roles, last seconds, end (the moment list is in _round)
const SEED := 20261222
var out := ""
var kind := ""
var ui: CanvasLayer
var saved: Array[String] = []
var fails := 0
var reseed := true

func _init() -> void:
	seed(SEED)
	Config.settings.set_value("user", "hints_done", true)

func _ready() -> void:
	kind = str(Config.args.get("pl-kind", "round"))
	out = str(Config.args.get("out", ProjectSettings.globalize_path("res://../shots/hold")))
	DirAccess.make_dir_recursive_absolute(out)
	get_tree().create_timer(float(Config.args.get("pl-limit", 150.0))).timeout.connect(func(): print("[pl2h] FAIL timeout, saved ", saved); get_tree().quit(1))
	for c in get_parent().get_children(): if c is CanvasLayer: ui = c
	var win := get_window()
	win.borderless = true; win.mode = Window.MODE_WINDOWED
	var wh := str(Config.args.get("pl-size", "1920x1080")).split("x")
	win.position = Vector2i.ZERO; win.size = Vector2i(int(wh[0]), int(wh[1]))
	match kind:
		"views": _views.call_deferred()
		"round": _round.call_deferred()
		_: print("[pl2h] FAIL unknown kind"); get_tree().quit(2)

func _process(_dt: float) -> void:
	if reseed: seed(SEED)

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout
func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame

func _snap(name_: String, frames := 3) -> void:
	await _frames(frames)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s_%s.png" % [out, str(Config.args.get("pl-prefix", kind)), name_])
	saved.append(name_)
	print("[pl2h] saved %s %dx%d" % [name_, img.get_width(), img.get_height()])
	if str(Config.args.get("until", "")) == name_: _done()   # --until=<picture>: stop after that one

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
		p.id = 3001 + i; p.name = names[i % names.size()]; p.uid = "pl2bot%d" % i; p.alias = "pl2alias%d" % i; p.ping = 20 + i * 15
		Game.players[p.id] = p
		Game._enter(p)

func _done() -> void:
	print("[pl2h] ", "PASS" if fails == 0 else "FAIL", " ", kind, " ", saved.size(), " pictures")
	get_tree().quit(0 if fails == 0 else 1)

func _views() -> void:
	await _ingame()
	reseed = false
	await _wait(2.5)
	var i := 0
	for v: String in str(Config.args.get("views", "")).split(";", false):
		var a := v.split(">")
		var f := a[0].split(","); var t := a[1].split(",")
		_look(Vector3(float(f[0]), float(f[1]), float(f[2])), Vector3(float(t[0]), float(t[1]), float(t[2])))
		await _wait(1.5)
		await _snap("v%d" % i, 2); i += 1
	_done()

func _round() -> void:
	await _ingame()
	var mode: RoundMode = Game.world.mode as RoundMode
	await _wait(1.5)
	_fake_players(int(Config.args.get("players", 3)) - Game.players.size())
	print("[pl2h] mode ", mode.id, " players ", Game.players.size())
	await _snap("lobby", 1)
	match mode.id:
		"barricade": await _barricade(mode)
		"flood": await _flood(mode)
		_: print("[pl2h] FAIL no script for ", mode.id); fails += 1
	_done()

func _to_build(mode: RoundMode) -> void:
	if await _until(func(): return mode.phase == GameMode.Phase.WARMUP and mode.time_left > 0.0, 25.0):
		await _until(func(): return mode.phase != GameMode.Phase.WARMUP or mode.time_left <= 2.7, 12.0)
		if mode.phase == GameMode.Phase.WARMUP: await _snap("countdown", 1)
	await _until(func(): return mode.phase != GameMode.Phase.WARMUP, 20.0)

func _barricade(mode: Node) -> void:
	await _to_build(mode)
	await _wait(0.5); await _snap("build_start", 1)
	await _wait(4.0); await _snap("build")
	var ui_z: ZUi = mode.ui
	if ui_z != null:
		ui_z.toggle_store(); await _wait(0.6); await _snap("store", 2)
		ui_z.toggle_roles(); await _wait(0.6); await _snap("roles", 2)
		ui_z.toggle_roles()
	await _wait(0.4)
	if not mode.next_gates.is_empty():   # from the Beacon towards a gate of the first wave, as a builder looks for where they come from
		var g: Vector3 = mode.gates[mode.next_gates[0]]
		_look(mode.beacon + (g - mode.beacon).normalized() * 3.0, g + Vector3(0, 3, 0)); await _wait(0.8); await _snap("gate_view", 2)
	mode.time_left = 2.0 * Config.rule_scale; mode.push_state()
	if not await _until(func(): return mode.phase == GameMode.Phase.PLAY, 30.0): print("[pl2h] FAIL never reached PLAY"); fails += 1; return
	reseed = false
	await _wait(0.4); await _snap("start", 1)
	await _wait(1.0); await _snap("start2", 1)
	var g1: Vector3 = mode.gates[mode.active_gates[0]] if not mode.active_gates.is_empty() else mode.gates[0]
	_look(mode.beacon + (g1 - mode.beacon).normalized() * 4.0, g1 + Vector3(0, 1, 0))
	await _wait(9.0); await _snap("play_gate")
	await _wait(5.0); await _snap("contact")
	mode.beacon_hp = mode.beacon_max * 0.18; mode._dirty = true; mode.push_state()
	await _wait(1.2); await _snap("tense")
	var win := str(Config.args.get("end", "win")) == "win"
	mode._finish(win, "")
	await _wait(2.5); await _snap("end", 1)
	await _wait(2.0); await _snap("end_later", 1)

func _flood(mode: Node) -> void:
	await _to_build(mode)
	await _wait(0.5); await _snap("build_start", 1)
	await _wait(4.0); await _snap("build")
	var me := Game.me()
	var c: int = mode.crew_of(me)
	var pad: Vector3 = mode.pads[c]
	var mid := Vector3(64, pad.y, 64)
	var to_mid := (mid - pad).normalized()
	_look(pad + to_mid * 9.0, pad + Vector3(0, 1.5, 0)); await _wait(0.8); await _snap("pad_view", 2)
	mode.time_left = 2.0 * Config.rule_scale; mode.push_state()
	if not await _until(func(): return mode.phase == GameMode.Phase.PLAY, 30.0): print("[pl2h] FAIL never reached PLAY"); fails += 1; return
	reseed = false
	_look(pad + to_mid * 3.0, mid + Vector3(0, 9, 0))   # as spawned: on the boatyard, looking at the island
	await _wait(0.4); await _snap("start", 1)
	mode.round_stage_t = 5.0; await _wait(1.0); await _snap("warn", 1)
	await _wait(2.2); await _snap("count", 1)
	await _wait(3.0); await _snap("rising", 1)
	await _wait(4.0); await _snap("stage1", 1)
	mode.stage = 3; mode.sea.snap(7 + 2 * 3); mode.round_stage_t = 9999.0; mode.push_state()
	var isl: Vector3 = Game.world.map.board_spot()
	_look(isl + Vector3(0, 0.1, 0), pad + Vector3(0, 6, 0))   # from the island over the drowned valley to the boatyard
	await _wait(1.5); await _snap("sea_high", 2)
	mode.stage = 4; mode.round_stage_t = 0.1; await _wait(1.0); await _snap("storm_start", 1)
	await _wait(6.5); await _snap("storm_later", 1)
	mode.round_stage_t = 9999.0
	for p: PlayerInfo in mode.members():
		if p != me: p.health = 0; p.alive = false
	await _wait(1.0)
	mode.time_up()
	await _wait(2.5); await _snap("end", 1)
	await _wait(2.0); await _snap("end_later", 1)

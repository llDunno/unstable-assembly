extends Node
## Wave 9 (arena and hiding modes): pictures of the moments that matter in one round, staged on a real listen host with fake players.
## One mode per run, 1920x1080 on the invisible desktop (add --no-vsync after the double dash):
##   ./gd shot 170 --resolution 1920x1080 -- --no-vsync --no-save --seed=4242 --name=Player100 --port=34560 --test=res://tests/pl2a_shots.gd \
##        --host --map=arena --mode=koth --out=<absolute dir> [--pl-role=hider|seeker] [--pl-prefix=name]
## Pictures: <out>/<prefix>_<moment>.png. The moments are listed in the match below; each is the state a player needs to read.
const SEED := 20261223
var out := ""
var ui: CanvasLayer
var saved: Array[String] = []
var fails := 0
var reseed := true

func _init() -> void:
	seed(SEED)
	Config.settings.set_value("user", "hints_done", true)

func _ready() -> void:
	out = str(Config.args.get("out", ProjectSettings.globalize_path("res://../shots/pl2a")))
	DirAccess.make_dir_recursive_absolute(out)
	get_tree().create_timer(float(Config.args.get("pl-limit", 165.0))).timeout.connect(func(): print("[pl2a] FAIL timeout, saved ", saved); get_tree().quit(1))
	for c in get_parent().get_children(): if c is CanvasLayer: ui = c
	var win := get_window()
	win.borderless = true; win.mode = Window.MODE_WINDOWED; win.position = Vector2i.ZERO; win.size = Vector2i(1920, 1080)
	_run.call_deferred()

func _process(_dt: float) -> void:
	if reseed: seed(SEED)

func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _snap(name_: String, frames := 3) -> void:
	await _frames(frames)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := "%s/%s_%s.png" % [out, str(Config.args.get("pl-prefix", Config.args.get("mode", "mode"))), name_]
	img.save_png(path)
	saved.append(name_)
	print("[pl2a] saved %s %dx%d" % [name_, img.get_width(), img.get_height()])

func _ingame() -> void:
	while Game.world == null or Game.me() == null or not Game.me().ready or Game.world.players.local == null or ui == null or ui.state != "game":
		await get_tree().process_frame

func _until(cond: Callable, seconds: float) -> bool:
	var t := Time.get_ticks_msec()
	while not cond.call():
		await get_tree().process_frame
		if Time.get_ticks_msec() - t > seconds * 1000.0: return false
	return true

## Feet at `pos`, eyes towards `at`.
func _look(pos: Vector3, at: Vector3, pitch := NAN) -> void:
	var l: LocalController = Game.world.players.local
	Game.world.players.teleport(Game.me(), Transform3D(Basis(), pos))
	var d := at - (pos + Vector3.UP * 1.62)
	l.yaw = atan2(-d.x, -d.z)
	l.pitch = pitch if not is_nan(pitch) else atan2(d.y, Vector2(d.x, d.z).length())

func _fake_players(n: int) -> void:
	var names := ["Ada", "Bolt", "Cleo", "Dax"]
	for i in n:
		var p := PlayerInfo.new()
		p.id = 3001 + i; p.name = names[i % names.size()]; p.uid = "pl2abot%d" % i; p.alias = "pl2aalias%d" % i; p.ping = 20 + i * 15
		Game.players[p.id] = p
		Game._enter(p)

func _put(id: int, pos: Vector3, yaw := 0.0) -> void:
	Game.world.players.teleport(Game.players[id], Transform3D(Basis(Vector3.UP, yaw), pos))

func _done() -> void:
	print("[pl2a] ", "PASS" if fails == 0 else "FAIL", " ", saved.size(), " pictures")
	get_tree().quit(0 if fails == 0 else 1)

func _to_play(mode: RoundMode) -> bool:
	if await _until(func(): return mode.phase == GameMode.Phase.WARMUP and mode.time_left > 0.0, 25.0):
		await _until(func(): return mode.phase != GameMode.Phase.WARMUP, 25.0)
	if mode.phase == GameMode.Phase.BUILD:
		await _wait(1.0); await _snap("build", 1)
		mode.time_left = 2.0 * Config.rule_scale; mode.push_state()
	return await _until(func(): return mode.phase == GameMode.Phase.PLAY, 30.0)

func _run() -> void:
	await _ingame()
	var w: World = Game.world
	var mode: RoundMode = w.mode as RoundMode
	var id := str(Config.args.get("mode", ""))
	await _wait(1.5)
	var role := str(Config.args.get("pl-role", ""))
	if id in ["prophunt", "hideseek"]:   # the one who was a seeker last time is drawn last: with the two fakes marked, the local player seeks
		var me_id := Game.me().id
		var marked: Array = [me_id] if role == "hider" else [3001, 3002]
		if id == "prophunt": PropHunt.last_seekers = marked
		else: HideSeek.last_seekers = marked
	_fake_players(maxi(3, mode.min_players()) - Game.players.size())
	if not await _to_play(mode): print("[pl2a] FAIL never reached PLAY"); fails += 1; await _snap("stuck"); _done(); return
	reseed = false
	await _wait(0.5)
	match id:
		"koth": await _koth(mode as KingHill)
		"gungame": await _gungame(mode as GunGame)
		"brawl": await _brawl(mode)
		"fortwars": await _fortwars(mode as FortWars)
		"skystack": await _skystack(mode as SkyStack)
		"prophunt", "hideseek": await _hiding(mode)
	_done()

func _koth(m: KingHill) -> void:
	var z := m.zone
	_look(z + Vector3(0, 0.1, 17), z + Vector3(0, 2, 0))
	await _wait(1.4); await _snap("free")
	_look(z + Vector3(3.0, 0.1, 0), z + Vector3(-6, 3, -6))   # inside the ring, alone: the player holds it
	await _wait(2.2); await _snap("held")
	_put(3001, z + Vector3(-2.5, 0.1, -2.0))                   # a second one inside: contested
	await _wait(1.6); await _snap("contested")
	_put(3001, z + Vector3(0, 0.1, 30))
	_look(z + Vector3(0, 0.1, 17), z + Vector3(0, 2, 0))
	m._move_in = m.sc(9.0)
	await _wait(1.8); await _snap("moves_soon")

func _gungame(m: GunGame) -> void:
	_look(Vector3(64, 16, 64), Vector3(64, 17.5, 50))
	await _wait(0.8)
	m._set_level(Game.me(), 4)
	m._set_level(Game.players[3001], 6)                        # a leader to point at
	_put(3001, Vector3(64, 16, 52), PI)
	await _wait(1.6); await _snap("leader")
	m._set_level(Game.me(), 7)
	await _wait(0.5); await _snap("level_up")

func _brawl(m) -> void:
	var pk: Dictionary = m.pickups[1]
	_look(pk.pos + Vector3(7, -0.5, 4), pk.pos + Vector3(0, 0.9, 0))
	await _wait(1.4); await _snap("pickup")
	m.add_score(Game.me(), 4); m.add_score(Game.players[3001], 6)
	m._lead_t = 0.0
	await _wait(2.4); await _snap("score")

func _fortwars(m: FortWars) -> void:
	var me := Game.me()
	var own := m.core_center(me.team)
	var foe := m.core_center(3 - me.team)
	var toward := 1.0 if me.team == 1 else -1.0
	_look(Vector3(own.x + toward * 9.0, 16, own.z), own + Vector3(0, 0.5, 0))
	await _wait(1.4); await _snap("own_core")
	_look(Vector3(foe.x - toward * 14.0, 16, foe.z), foe + Vector3(0, 0.5, 0))
	m.damage_core(3 - me.team, 14, me.id)
	await _wait(1.2); await _snap("enemy_core")
	m.damage_core(me.team, 6, 3001)                            # the other team hits yours: a line says so
	await _wait(0.8); await _snap("own_core_hit")
	await _tab("tab")                                          # the Tab list keeps its Red and Blue blocks (with the core health)
	var team := me.team
	Game.set_team(me, 0)                                       # nobody's side: the words over the cores must not say ENEMY
	_look(Vector3(foe.x - toward * 14.0, 16, foe.z), foe + Vector3(0, 0.5, 0))
	await _wait(1.2); await _snap("spectator")
	Game.set_team(me, team)

func _tab(name_: String) -> void:
	ui.scoreboard.refresh(); ui.scoreboard.visible = true
	await _wait(0.6); await _snap(name_)
	ui.scoreboard.visible = false

func _skystack(m: SkyStack) -> void:
	await _wait(9.0)                                           # two props have fallen by now
	_look(m.pad_center(Game.me()) + Vector3(0, 0.1, 2.6), m.pad_center(Game.me()) + Vector3(0, 0.4, 0))
	await _wait(3.0); await _snap("stack")
	m.heights[3001] = 3.4; Game.players[3001].score = 34
	await _wait(1.0); await _snap("stack2")

func _hiding(m: RoundMode) -> void:
	var me := Game.me()
	print("[pl2a] local team ", me.team, " (1 hider, 2 seeker) phase ", m.phase)
	await _wait(1.0); await _snap("play_a", 1)
	await _wait(3.0); await _snap("play_b", 1)
	if m is PropHunt and me.team == 1:
		Game.world.players.set_disguise(me, "proto_barrel_a")
		await _wait(1.0); await _snap("disguised", 1)
	await _tab("tab")                                          # hiders and seekers in their own blocks
	m.time_up()
	await _wait(2.6); await _snap("end", 1)

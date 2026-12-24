extends Node
## Wave 8, party: one Heist round played by script with three bots and the local player, pictured at the moments that matter (build, ready, the way in, the crack, the watching deck).
##   ./gd shot 170 --resolution 1280x720 -- --no-vsync --no-save --seed=4242 --name=Player100 --test=res://tests/pl2p_round.gd --host --map=vault_row --mode=heist --port=34538 \
##        --out=<absolute dir> --pl-prefix=night            (--map=vault_row_day for the day)
## Prints "[pl2p] round ..." lines and writes <out>/<prefix>_<moment>.png. The local player is on team 1 (red) and breaks into the blue vault first.
var out := ""
var prefix := ""
var ui: CanvasLayer
var fails := 0

func _init() -> void:
	seed(20261222)
	Config.settings.set_value("user", "hints_done", true)
	Config.settings.set_value("user", "quality", 1)
	Config.settings.set_value("user", "quality_auto", false); Config.settings.set_value("user", "gfx_checked", true)

func _ready() -> void:
	out = str(Config.args.get("out", ProjectSettings.globalize_path("res://../shots/pl2p")))
	prefix = str(Config.args.get("pl-prefix", "round"))
	DirAccess.make_dir_recursive_absolute(out)
	get_tree().create_timer(160.0).timeout.connect(func(): print("[pl2p] FAIL timeout"); get_tree().quit(1))
	for c in get_parent().get_children(): if c is CanvasLayer: ui = c
	var win := get_window(); win.borderless = true; win.mode = Window.MODE_WINDOWED; win.position = Vector2i.ZERO
	var wh := str(Config.args.get("pl-size", "1280x720")).split("x"); win.size = Vector2i(int(wh[0]), int(wh[1]))
	_run.call_deferred()

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _until(cond: Callable, seconds: float) -> bool:
	var t := Time.get_ticks_msec()
	while not cond.call():
		await get_tree().process_frame
		if Time.get_ticks_msec() - t > seconds * 1000.0: return false
	return true

func _snap(name_: String) -> void:
	for i in 3: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [out, prefix, name_])
	print("[pl2p] round saved ", name_)

func _look(pos: Vector3, at: Vector3) -> void:
	var l: LocalController = Game.world.players.local
	Game.world.players.teleport(Game.me(), Transform3D(Basis(), pos))
	var d := at - (pos + Vector3.UP * 1.62)
	l.yaw = atan2(-d.x, -d.z); l.pitch = atan2(d.y, Vector2(d.x, d.z).length())

func _run() -> void:
	while Game.world == null or Game.me() == null or not Game.me().ready or Game.world.players.local == null or ui == null or ui.state != "game": await get_tree().process_frame
	var w: World = Game.world
	var m := w.mode as HeistMode
	await _wait(1.0)
	var names := ["Ada", "Bolt", "Cleo"]
	for i in 3:
		var p := PlayerInfo.new(); p.id = 3001 + i; p.name = names[i]; p.uid = "pl2pbot%d" % i; p.alias = "pl2pbot%d" % i; p.ping = 20
		Game.players[p.id] = p; Game._enter(p)
	print("[pl2p] round map=", Game.map_id, " teams ", m.members(1).size(), " ", m.members(2).size(), " me team ", Game.me().team)
	if not await _until(func(): return m.phase == GameMode.Phase.BUILD, 40.0): print("[pl2p] FAIL no build"); get_tree().quit(1); return
	await _wait(1.0)
	var v := HeistLayout.vault_min(Game.me().team)
	_look(Vector3(v.x + 15.5, 5, v.z + 26), Vector3(v.x + 15.5, 9, v.z + 3)); await _wait(0.8); await _snap("build")
	# a small vault of the own team: a wall of planks with a gap, so the picture has something to look at
	for x in range(v.x + 8, v.x + 24): for y in range(5, 9): if x < v.x + 14 or x > v.x + 17: w.voxels.set_block(Vector3i(x, y, v.z + 20), Registry.block_id("planks"))
	await _wait(0.5)
	_look(Vector3(v.x + 15.5, 5, v.z + 28), Vector3(v.x + 15.5, 6, v.z + 10)); await _wait(0.6); await _snap("build_wall")
	m.time_left = 1.0 * Config.rule_scale; m.push_state()
	if not await _until(func(): return m.stage == "ready", 40.0): print("[pl2p] FAIL no ready stage, stage=", m.stage); get_tree().quit(1); return
	await _wait(0.5); await _snap("ready")
	if not await _until(func(): return m.stage == "attack", 15.0): print("[pl2p] FAIL no attack"); get_tree().quit(1); return
	await _wait(0.6); await _snap("attack_start")
	var tv := HeistLayout.vault_min(m.target())
	_look(Vector3(tv.x + 15.5, 5, tv.z + 22), Vector3(tv.x + 16.0, 6.5, tv.z + 4)); await _wait(0.8); await _snap("way_in")
	var core := HeistLayout.core_center(m.target())
	var cam := Camera3D.new(); cam.fov = 70.0; w.add_child(cam)   # a camera of its own: the real one is carried to the balcony the moment the break-in ends
	cam.global_position = core + Vector3(2.2, 2.0, 6.0); cam.look_at(core + Vector3(0, 0.8, 0), Vector3.UP); cam.current = true
	_look(Vector3(core.x + 0.5, 5, core.z + 1.2), core + Vector3(0, 0.5, 0))
	cam.current = true
	var a0 := Time.get_ticks_msec()
	await _until(func(): return m.times[m.attackers] >= 0.0 or m.attackers == 2, 6.0)
	await _wait(0.12); await _snap("crack_a")
	await _wait(0.4); await _snap("crack_b")
	if int(Config.args.get("probe", 0)) == 1:
		cam.global_position = core + Vector3(2.2, 2.0, 6.0); cam.look_at(core + Vector3(0, 0.8, 0), Vector3.UP); cam.current = true
		Fx._sparks(w, core, Vector3.UP, 80.0, 60, 10.0, 1.3, Color(0.6, 0.8, 1.0))
		await _wait(0.15); await _snap("probe_a")
	cam.queue_free()
	if not await _until(func(): return m.stage == "attack" and m.attackers == 2, 20.0): print("[pl2p] FAIL second attack not on, stage=", m.stage); get_tree().quit(1); return
	await _wait(1.0)
	_look(HeistLayout.deck_xf(Game.me().team, 0).origin, Vector3(tv.x + 15.5, 6, tv.z + 16)); await _wait(0.6); await _snap("deck")
	print("[pl2p] round PASS")
	get_tree().quit(0)

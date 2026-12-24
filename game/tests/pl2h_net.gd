extends Node
## Polish wave 8, team hold: the Flood HUD of a REMOTE client with the real interface. On a joiner PlayerInfo.position of oneself stays (0,0,0), so the warning
## "The storm strikes dry land" must come from the local controller. A dedicated server on Tidewater, stage 5, a client with the interface on the boatyard.
## Run through tests/pl2h_net.sh. --role=server | client
var role := "server"
var _done := false
var _spawned := false

func _ready() -> void:
	role = str(Config.args.get("role", "server"))
	get_tree().create_timer(50.0).timeout.connect(func(): _finish(false, "timeout"))
	if role == "server":
		if not "scratch" in OS.get_user_data_dir(): _finish(false, "not an isolated data folder"); return
		Game.player_changed.connect(_on_player)
		Game.player_removed.connect(func(_p): _finish(true, "the client left"))
	else:
		if not "scratch" in OS.get_user_data_dir(): _finish(false, "not an isolated data folder"); return
		Game.session_ready.connect(func(): _client.call_deferred())
		Game.session_ended.connect(func(r): _finish(false, "session ended: " + r))

func _on_player(p: PlayerInfo) -> void:
	if not p.ready or _spawned: return
	_spawned = true
	var m := Game.world.mode as FloodMode
	m.force_phase(GameMode.Phase.PLAY)
	m.round_stage_t = 1e9
	m.stage = FloodMode.LAND_STAGE   # the storm strikes dry land from here; the sea stays at the valley floor, so the boatyard is dry
	m.push_state()
	var keep := Timer.new(); keep.wait_time = 0.3; keep.autostart = true; add_child(keep)
	keep.timeout.connect(func(): m._land.clear(); m.stage = FloodMode.LAND_STAGE; m.round_stage_t = 1e9)   # the test is about the words, not the damage

func _wait(cond: Callable, secs: float) -> bool:
	var t := 0.0
	while t < secs:
		if cond.call(): return true
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	return false

func _check(ok: bool, what: String) -> void:
	print("[pl2h_net:", role, "] ", "ok   " if ok else "FAIL ", what)
	if not ok: _finish(false, what)

func _warn_text(s: GameScreen) -> String:
	var p: PanelContainer = s._warns.get("sea")
	if p == null or not is_instance_valid(p): return ""
	return ((p.get_child(0) as HBoxContainer).get_child(1) as Label).text

func _client() -> void:
	var w := Game.world
	var m := w.mode as FloodMode
	var me := Game.me()
	_check(not Net.is_server() and m != null, "a remote client in Flood")
	_check(await _wait(func(): return int(m.cs.get("stage", 0)) >= FloodMode.LAND_STAGE and int(Game.mode_state.get("phase", 0)) == GameMode.Phase.PLAY and m.crew_of_peer(me.id) >= 0, 20.0), "the client sees stage %d in play" % FloodMode.LAND_STAGE)
	_check(await _wait(func(): return w.players.local != null and w.players.local.alive and GameScreen.current != null and w.get_node_or_null("FloodHud") != null, 20.0), "the client has a body and the HUD")
	var lc: LocalController = w.players.local
	await get_tree().create_timer(2.0).timeout
	print("[pl2h_net:client] me.position=", me.position, " controller=", lc.global_position, " sea=", m.sea.level, " dry_at(controller)=", m.dry_at(lc.global_position))
	_check(m.dry_at(lc.global_position), "the controller stands on dry land")
	var s := GameScreen.current
	_check(await _wait(func(): return "storm" in _warn_text(s), 8.0), "the warning 'The storm strikes dry land' is on the screen of the remote client (\"%s\")" % _warn_text(s))
	_finish(true, "all checks passed on the client")

func _finish(ok: bool, why: String) -> void:
	if _done: return
	_done = true
	print("[pl2h_net:", role, "] ", "DONE ok" if ok else "DONE FAIL", " - ", why)
	get_tree().create_timer(0.3).timeout.connect(func(): get_tree().quit(0 if ok else 1))

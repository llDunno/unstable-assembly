extends Node
## H test: the server scores the moments of B4 and the client keeps the best one for the end screen. A listen host in a round
## mode; fake players and props make each trigger happen. Run: ./gd run -- --no-ui --no-save --host --map=arena --mode=brawl
## --port=26140 --test=res://tests/h_highlight.gd
var hub: ReplayHub
var srv: ReplayServer
var got := {}                     ## kind -> true (what the client received)
var _t := 0.0

func _ready() -> void:
	get_tree().create_timer(80.0).timeout.connect(func() -> void: _finish(false, "timeout"))
	if Game.me() != null and Game.me().ready: _go.call_deferred()
	else: Game.session_ready.connect(_go)

func _go() -> void:
	hub = ReplayHub.new(); add_child(hub)
	await get_tree().process_frame
	hub._on_ready()
	srv = Game.world.get_node("ReplayServer")
	var orig: Callable = Net._client_h[ReplayMsg.HIGHLIGHT]
	Net._client_h[ReplayMsg.HIGHLIGHT] = func(d: Array) -> void: got[d[0]] = d; orig.call(d)
	await get_tree().create_timer(2.0).timeout
	var w := Game.world
	var base := w.players.local.global_position
	# multi-kill: three kills by one player within 5 s
	var me: PlayerInfo = Game.me()
	for i in 3:
		me.kills += 1
		await get_tree().create_timer(0.3).timeout
	# explosion by blocks: 40 blocks removed in one frame
	var cells := []
	for x in 6: for y in 3: for z in 3: cells.append(Vector3i(base) + Vector3i(4 + x, 0 + y, 4 + z))
	for c: Vector3i in cells: w.voxels.set_block(c, 1, 0)
	await get_tree().create_timer(0.3).timeout
	w.voxels.set_blocks(cells, 0, 0)
	await get_tree().create_timer(0.5).timeout
	# collapse: props leave their rest a few at a time
	var props := []
	for i in 16: props.append(w.props.spawn("proto_box_a", Transform3D(Basis(), base + Vector3(-6 + (i % 4) * 1.2, 2.0 + (i / 4) * 1.1, 6 + (i % 3) * 1.2))))
	await get_tree().create_timer(3.5).timeout
	for i in props.size():
		var p: Prop = props[i]
		if p != null: p.sleeping = false; p.linear_velocity = Vector3(5, 3, 0)
		if i % 3 == 2: await get_tree().create_timer(0.12).timeout
	await get_tree().create_timer(1.0).timeout
	# punt kill: a prop thrown from 30 m kills a player
	var vic := PlayerInfo.new(); vic.id = 900; vic.name = "Victim"; vic.ready = true; vic.alive = true; vic.position = base + Vector3(10, 0, 10)
	var thrower := PlayerInfo.new(); thrower.id = 901; thrower.name = "Thrower"; thrower.ready = true; thrower.alive = true; thrower.position = base + Vector3(40, 0, 10)
	Game.players[900] = vic; Game.players[901] = thrower
	await get_tree().create_timer(0.2).timeout
	var pp: Prop = w.props.spawn("proto_box_a", Transform3D(Basis(), vic.position + Vector3(0, 1.0, 0)))
	pp.last_toucher = 901; pp.sleeping = false; pp.linear_velocity = Vector3(0, 0, 9)
	await get_tree().create_timer(0.15).timeout
	vic.alive = false
	await get_tree().create_timer(0.3).timeout
	# tall stack reported by another module
	ReplayServer.report(w, "tall_stack", base, [1], "Ana took the height record")
	# decider: a kill right before the round ends
	me.kills += 1
	await get_tree().create_timer(0.3).timeout
	w.mode.end_round({"title": "Done", "text": "", "winners": [1]}, 60.0)
	await get_tree().create_timer(1.0).timeout
	var want := ["multikill", "explosion", "collapse", "punt_kill", "tall_stack", "decider"]
	var missing := []
	for k in want: if not got.has(k): missing.append(k)
	var kinds := srv.sent.map(func(e: Array) -> String: return e[1])
	print("[h] server scored: ", kinds, "  client got: ", got.keys())
	var scores_ok := true
	for k in got: if int(got[k][1]) != int(ReplayMsg.SCORES[k]): scores_ok = false
	# the end screen replays the best moment (punt kill, score 8)
	await get_tree().create_timer(5.0).timeout
	var best_ok: bool = hub.best.get("kind", "") == "punt_kill" and hub.best.get("data") != null
	print("[h] best of the round: %s (score %s)" % [hub.best.get("kind", "none"), hub.best.get("score", 0)])
	hub._on_state({"phase": GameMode.Phase.END, "mode": "brawl"})
	await get_tree().process_frame
	var view_ok := hub.end_view != null
	await get_tree().create_timer(1.0).timeout
	hub._on_state({"phase": GameMode.Phase.PLAY, "mode": "brawl"})
	await get_tree().process_frame
	view_ok = view_ok and hub.end_view == null
	_finish(missing.is_empty() and scores_ok and best_ok and view_ok, "missing=%s scores=%s best=%s view=%s" % [missing, scores_ok, best_ok, view_ok])

func _finish(ok: bool, why: String) -> void:
	print("[test] ", "PASS" if ok else "FAIL", " ", why)
	get_tree().quit(0 if ok else 1)

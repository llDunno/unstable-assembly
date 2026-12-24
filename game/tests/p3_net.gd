extends Node
## P3 arcade and watchdog over the network: a dedicated server on the Arcade Plaza, a client that sits on the Pong seat and plays (its keys
## travel to the chip, the picture comes back), is told by the watchdog that its machine slows the server, and a late joiner that sees the
## game in progress. Run through tests/p3_net.sh. --role=server | client | late
var role := "server"
var _done := false
var _client_peer := 0
var _late_peer := 0
var _checks := 0
var _pong_chip: Gadget

func _ready() -> void:
	role = str(Config.args.get("role", "server"))
	get_tree().create_timer(70.0).timeout.connect(func(): _finish(false, "timeout"))
	if role == "server":
		Game.player_changed.connect(_on_player)
		Game.player_removed.connect(_on_removed)
	else:
		Game.session_ready.connect(func(): _client.call_deferred())
		Game.session_ended.connect(func(r: String): if role == "client": _finish(true, "server closed (%s)" % r) else: _finish(false, "session ended: " + r))

func wait(s: float) -> void:
	for i in maxi(1, roundi(s * 60.0)): await get_tree().physics_frame

func _until(cond: Callable, secs: float) -> bool:
	var t := 0.0
	while t < secs:
		if cond.call(): return true
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	return false

func _check(ok: bool, what: String) -> bool:
	_checks += 1
	print("[p3_net:", role, "] ", "ok   " if ok else "FAIL ", what)
	if not ok: _finish(false, what)
	return ok

func _finish(ok: bool, why: String) -> void:
	if _done: return
	_done = true
	print("[p3_net:", role, "] ", "PASS" if ok else "FAIL", " ", why, " (", _checks, " checks)")
	get_tree().quit(0 if ok else 1)

func _count(buf: PixelBuffer, color: int) -> int:
	var n := 0
	for v in buf.px: if v == color: n += 1
	return n

func _pong_screen(w: World) -> int:
	var best := 0
	for pid: int in w.props.props:
		var p := w.props.get_prop(pid)
		if p.def_id == "gadget_pixelscreen" and (best == 0 or p.global_position.x < w.props.get_prop(best).global_position.x): best = pid
	return best

# --- server ----------------------------------------------------------------------------------------------------
func _on_player(p: PlayerInfo) -> void:
	if not p.ready or not p.alive: return
	var w := Game.world
	if p.name.begins_with("PLate"): _late_peer = p.id; return
	if _client_peer != 0: return
	_client_peer = p.id
	var seat: Prop
	for pid: int in w.logic.gadgets:
		var pr := w.props.get_prop(pid)
		if pr != null and pr.def_id == "gadget_controlseat" and (seat == null or pr.global_position.x < seat.global_position.x): seat = pr
	w.players.teleport(p, Transform3D(Basis(), seat.global_position + Vector3(0, -0.3, -1.0)))
	await wait(0.5)
	print("[p3_net] server seats the client: ", w.vehicles.enter(p, seat))
	for pid: int in w.logic.gadgets: if w.logic.gadgets[pid].kind == "chip" and w.props.get_prop(pid).global_position.x < 50.0: _pong_chip = w.logic.gadgets[pid]
	# the machine the watchdog will name, once the game is on
	while _pong_chip == null or _pong_chip.state_t == null or str(_pong_chip.state_t.hash.get("mode", "")) != "play": await wait(0.3)
	var ids: Array[int] = []
	for i in 24:
		var b := w.props.spawn("proto_box_a", Transform3D(Basis(), Vector3(80 + (i % 6) * 0.45, 14.0 + (i / 6) * 0.45, 80)), p.id, false)
		b.can_sleep = false; ids.append(b.pid)
	for i in range(1, ids.size()): w.constraints.add("weld", ids[i - 1], ids[i], {}, p.id)
	await wait(0.4)
	w.watchdog.manual_ms = 40.0
	w.watchdog.advance(4.0, 40.0)
	print("[p3_net] server: watchdog told the owner: ", w.watchdog.calm.keys())

func _on_removed(p: PlayerInfo) -> void:
	if p.id == _late_peer:
		var w := Game.world
		var held := 0
		for pr: Prop in w.props.props.values(): if pr.def_id == "proto_box_a" and pr.freeze: held += 1
		print("[p3_net] server: late joiner left; watchdog state ", Game.world.watchdog.calm.keys())
		_finish(Game.world.watchdog.calm.size() == 1, "late joiner left, the watchdog still holds its step")

# --- clients ---------------------------------------------------------------------------------------------------
func _client() -> void:
	var w := Game.world
	var lm := w.logic
	var noticed := []
	w.ping.noticed.connect(func(text: String, _kind: int, _pos: Vector3): noticed.append(text))
	if not await _until(func(): return lm.arcade.pics.size() >= 3, 12.0):
		_check(false, "the three pictures never arrived (%d)" % lm.arcade.pics.size()); return
	var pong := _pong_screen(w)
	var buf: PixelBuffer = lm.arcade.pics.get(pong)
	if role == "late":
		_check(buf != null, "the late joiner has the Pong picture")
		_check(await _until(func(): return _count(lm.arcade.pics.get(pong), 12) > 4, 8.0), "it shows the game in play (paddles)")
		_check(lm.arcade.pics.size() == 3, "and the other two cabinets as well")
		var views := 0
		for pr: Prop in w.props.props.values(): if pr.get_node_or_null("ArcadeScreen") != null: views += 1
		_check(views >= 3, "the screens have their views (%d)" % views)
		await wait(0.5)
		_finish(true, "late join shows the same arcade"); return
	# the chips of a place nobody is near sleep (factory/anchors.gd chip_may_run): the title is drawn a moment after the first player arrives
	await _until(func(): return _count(lm.arcade.pics.get(pong), 10) > 8, 8.0)
	buf = lm.arcade.pics.get(pong)
	_check(buf != null and _count(buf, 10) > 8, "the Pong picture shows its yellow title (%d pixels)" % _count(buf, 10))
	var views := 0
	for pr: Prop in w.props.props.values(): if pr.get_node_or_null("ArcadeScreen") != null: views += 1
	_check(views >= 3, "the screen props carry views (%d)" % views)
	_check(await _until(func(): return w.vehicles.my_pid() != 0, 8.0), "the server seated this client on the control seat")
	lm.arcade.set_process(false)            # no mouse in a headless client: send the keys by hand
	Net.to_server(ArcadeHub.SEAT_IN, [0.0, 0.0, 2, 0.0, 0.0])
	for i in 6:
		await wait(0.25)
		Net.to_server(ArcadeHub.SEAT_IN, [0.0, 0.0, 2 if i < 2 else 0, 0.0, 0.0])
	_check(await _until(func(): return _count(lm.arcade.pics.get(pong), 12) > 4, 8.0), "Fire travelled to the chip and the game came back as a picture (paddles: %d pixels)" % _count(lm.arcade.pics.get(pong), 12))
	print("[p3_net:client] seated, waiting")
	var slow := func() -> String:
		for t: String in noticed: if t.contains("slowly"): return t
		return ""
	_check(await _until(func(): return slow.call() != "", 20.0), "the watchdog told this client its machine is slow")
	var msg: String = slow.call()
	_check(msg.contains("Nothing is deleted") and msg.contains("PClient"), "in plain words, by name: %s" % msg.substr(0, 90))
	_check(noticed.any(func(t: String) -> bool: return t.contains("Control seat")), "and the control seat told it which keys to use")
	await wait(1.0)
	var held := 0
	for pr: Prop in w.props.props.values(): if pr.def_id == "proto_box_a": held += 1
	_check(held == 24, "the machine is still there, all %d parts" % held)
	await get_tree().create_timer(30.0).timeout
	_finish(true, "client done")

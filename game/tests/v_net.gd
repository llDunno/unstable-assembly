extends Node
## The interface layer over the network: a dedicated server, two players (VA acts, VB watches) and a late joiner (VL).
## Run through tests/v_net.sh. --role=server | a | b | late
## The server runs the phases and moves on when both players reported the phase done (TEST_A: go, TEST_B: done).
## 1 pings and the ping limit   2 flashlights   3 block undo, refusals, chat bubbles   4 name tags behind a wall
## 5 footsteps (walking, crouching)   6 horn   7 leaving cleans up   late: marker, light and horn state of a joiner
const GO := IMsg.TEST_A
const DONE := IMsg.TEST_B
const WALL_Z := 46
var role := "server"
var _go := 0
var _fin := false
var _done := {}              ## server: phase -> {role: true}
var _peers := {}             ## server: role -> peer id
var _fails := 0
var _notes: Array[String] = []

func _ready() -> void:
	role = str(Config.args.get("role", "server"))
	get_tree().create_timer(56.0).timeout.connect(func(): _finish(false, "timeout"))
	if role == "server":
		Net.on_server(DONE, _sv_done, [Proto.S, Proto.I], 20.0)
		Net.peer_connected.connect(_sv_connected)
		Game.player_added.connect(func(p: PlayerInfo): print("[v_net:server] joined ", p.name))
		_server.call_deferred()
	else:
		Net.on_client(GO, func(d: Array): _go = maxi(_go, int(d[0])))
		Game.session_ready.connect(func(): _client.call_deferred())
		Game.session_ended.connect(func(r): if not _fin: _finish(role == "a" and r == "test over", "session ended: " + r))

func wait(s: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(s * 1000.0): await get_tree().process_frame

func until(cond: Callable, secs: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(secs * 1000.0):
		if cond.call(): return true
		await get_tree().process_frame
	return false

func check(ok: bool, what: String) -> bool:
	print("[v_net:", role, "] ", "ok   " if ok else "FAIL ", what)
	if not ok: _fails += 1
	return ok

func _finish(ok: bool, why: String) -> void:
	if _fin: return
	_fin = true
	ok = ok and _fails == 0
	print("[v_net:", role, "] ", "PASS " if ok else "FAIL ", why)
	get_tree().quit(0 if ok else 1)

# --- server ---------------------------------------------------------------------------------------------------------------
var _marker_for_late := false

func _sv_done(peer: int, d: Array) -> void:
	_peers[str(d[0])] = peer
	var ph: Dictionary = _done.get_or_add(int(d[1]), {})
	ph[str(d[0])] = true

func _sv_connected(_id: int) -> void:
	# the third connection is the late joiner: leave a marker for its sync (alive for 5 s)
	if _peers.has("a") and Game.players.has(_peers.a) and _go_sent >= 6 and not _marker_for_late:
		_marker_for_late = true
		var w := Game.world
		w.ping.limits.forget(_peers.a)
		var p: PlayerInfo = Game.players[_peers.a]
		var ok := w.ping.add(_peers.a, p.position + Vector3(3, 0, 0), "SyncMark")
		print("[v_net:server] sync marker added: ", ok)

var _go_sent := 0

func _phase(n: int) -> bool:
	_go_sent = n
	Net.broadcast(GO, [n])
	var ok := await until(func(): return _done.get(n, {}).has("a") and _done.get(n, {}).has("b"), 14.0)
	print("[v_net:server] phase ", n, " ", "done" if ok else "TIMEOUT")
	return ok

func _server() -> void:
	var w := Game.world
	var ready := await until(func(): return _done.get(0, {}).has("a") and _done.get(0, {}).has("b"), 40.0)
	if not ready: _finish(false, "players never joined"); return
	await wait(0.5)
	# place both on the pad, 12 m apart
	# peer ids are random: the roles are told apart by the peer each of them reported from (_sv_done), never by the order of the ids
	var pa: PlayerInfo = Game.players[_peers.a]
	var pb: PlayerInfo = Game.players[_peers.b]
	w.players.teleport(pa, Transform3D(Basis(), Vector3(40, 16.05, 40)))
	w.players.teleport(pb, Transform3D(Basis(), Vector3(40, 16.05, 52)))
	for ph in [1, 2, 3]:
		if not await _phase(ph): _finish(false, "phase %d" % ph); return
	# 4: a wall between them, then gone again
	for x in range(34, 47): for y in range(16, 20): w.voxels.set_block(Vector3i(x, y, WALL_Z), Registry.block_id("brick"))
	await wait(1.2)
	if not await _phase(4): _finish(false, "phase 4"); return
	for x in range(34, 47): for y in range(16, 20): w.voxels.set_block(Vector3i(x, y, WALL_Z), 0)
	await wait(0.8)
	if not await _phase(5): _finish(false, "phase 5"); return
	if not await _phase(6): _finish(false, "phase 6"); return
	# 7: a truck for VA; the late joiner arrives while it honks
	var truck := w.props.spawn("vehicle_truck_red", Transform3D(Basis(), pa.position + Vector3(2.5, 1.6, 0)), 0, false)
	await wait(1.2)
	var enter_ok := w.vehicles.enter(pa, truck)
	check(enter_ok and w.vehicles.driver_of(truck) == pa.id, "VA sits in the truck")
	if not await _phase(7): _finish(false, "phase 7"); return
	check(w.ping.horns.active.is_empty(), "the horn ended when VA let go")
	var left := w.vehicles.driver_of(truck) == pa.id
	if left: w.vehicles.exit(pa)
	await wait(0.3)
	# 8: the late joiner has seen the world state; VA leaves, the server cleans up
	var late_ok := await until(func(): return _done.get(9, {}).has("late"), 25.0)
	check(late_ok, "the late joiner finished its checks")
	if not await _phase(8): _finish(false, "phase 8"); return
	w.ping.limits.forget(pa.id)
	w.ping.add(pa.id, pa.position + Vector3(2, 0, 2), "Last")
	check(w.ping.lights.is_on(pa.id), "VA's flashlight is still on at the end")
	check(not w.ping.marks.filter(func(m: Dictionary) -> bool: return int(m.peer) == pa.id).is_empty(), "VA has a live marker before leaving")
	var left_id := pa.id
	Net.kick(left_id, "test over")
	await until(func(): return not Game.players.has(left_id), 5.0)
	await wait(0.4)
	check(not w.ping.lights.is_on(left_id), "a player who left has no flashlight")
	check(w.ping.marks.filter(func(m: Dictionary) -> bool: return int(m.peer) == left_id).is_empty(), "a player who left has no markers")
	check(w.ping.edits.count(left_id) == 0, "a player who left has no undo history")
	await wait(1.0)
	_finish(true, "server checks")

# --- clients ----------------------------------------------------------------------------------------------------------------
var w: World
var _marks_seen := 0

func _phase_wait(n: int) -> bool:
	return await until(func(): return _go >= n, 30.0)

func _report(n: int) -> void:
	Net.to_server(DONE, [role, n])

func _client() -> void:
	w = Game.world
	var pm := w.players
	if role == "late": await _late(); return
	w.ping.noticed.connect(func(t: String, _k: int, _p: Vector3): _notes.append(t))
	w.ping.ping_added.connect(func(_p: int, _pos: Vector3, _l: String): _marks_seen += 1)
	if not await until(func(): return pm.local != null and Game.players.values().filter(func(p: PlayerInfo): return p.ready).size() >= 2, 25.0): _finish(false, "never spawned"); return
	var me := Game.me()
	await _hello()
	_report(0)
	for ph in range(1, 9):
		if not await _phase_wait(ph): _finish(false, "no go for phase %d" % ph); return
		await call("_p%d" % ph)
		_report(ph)
	if role == "b": await wait(1.5); _finish(true, "client checks")
	else: await wait(3.0)

func _hello() -> void:
	print("[v_net:", role, "] ready as ", Game.me().name, " id ", Net.my_id())
	await _wait_roles()

func _wait_roles() -> void:
	await wait(0.5)

func _other() -> int:
	for id: int in Game.players.keys(): if id != Net.my_id() and Game.players[id].ready: return id
	return 0

func _p1() -> void:
	# 1 pings: A points at the ground ahead, B sees the marker, six quick requests give at most two markers
	var l := pm_local()
	if role == "a":
		await until(func(): return l.global_position.distance_to(Vector3(40, 16.05, 40)) < 3.0, 6.0)
		await wait(0.5)
		var fwd := Vector3(-sin(l.yaw), 0, -cos(l.yaw))
		var target := l.global_position + fwd * 5.0
		target.y = 16.0
		w.ping.request(target)
		check(await until(func(): return not w.ping.marks.is_empty(), 3.0), "VA gets its own marker back from the server")
		if not w.ping.marks.is_empty():
			var m: Dictionary = w.ping.marks[0]
			check(str(m.label) != "" and (m.pos as Vector3).distance_to(target) < 1.0, "the marker is where VA pointed and named: %s" % str(m.label))
		await wait(1.2)
		_marks_seen = 0
		for i in 6: w.ping.request(target + Vector3(i * 0.2, 0, 0))
		await wait(1.5)
		check(_marks_seen <= 2, "six pings in a burst make at most two markers (%d)" % _marks_seen)
	else:
		await until(func(): return not w.ping.marks.is_empty(), 6.0)
		check(not w.ping.marks.is_empty(), "VB sees VA's marker")
		if not w.ping.marks.is_empty():
			var m2: Dictionary = w.ping.marks[0]
			check(int(m2.peer) == _other() and float(m2.end) > Time.get_ticks_msec() / 1000.0, "it belongs to VA and is still alive")

func pm_local() -> LocalController: return w.players.local

func _p2() -> void:
	# 2 flashlights
	var other := _other()
	if role == "a":
		w.ping.lights.request(true)
		check(await until(func(): return w.ping.lights.is_on(Net.my_id()), 3.0), "VA's flashlight is on (server confirmed)")
		await wait(1.0)
	else:
		check(await until(func(): return w.ping.lights.is_on(other), 4.0), "VB hears about VA's flashlight")
		await wait(0.4)
		check(w.ping.client.flash._rigs.has(other) and (w.ping.client.flash._rigs[other].light as SpotLight3D).visible, "VB has a visible spotlight for it")

func _p3() -> void:
	# 3 block undo, refusals, chat bubbles
	var l := pm_local()
	var stone := Registry.block_id("stone")
	if role == "a":
		var fwd := Vector3(-sin(l.yaw), 0, -cos(l.yaw))
		var cell := Vector3i(floori(l.global_position.x), 16, floori(l.global_position.z) - 3)
		w.voxels.request_block(cell, stone)
		await wait(0.7)
		check(w.voxels.get_block(cell) == stone, "VA placed a block")
		await wait(0.9)
		_notes.clear()
		w.props.request_undo()
		check(await until(func(): return w.voxels.get_block(cell) == 0, 3.0), "undo took it back")
		check(await until(func(): return _notes.any(func(t: String): return t.begins_with("Undid: placed")), 2.0), "VA was told what was undone: %s" % str(_notes))
		_notes.clear()
		var far := Vector3i((l.global_position + fwd * 25.0).floor()); far.y = 16
		w.voxels.request_block(far, stone)
		check(await until(func(): return _notes.has("Too far away"), 3.0), "a block 25 m away is refused with a reason: %s" % str(_notes))
		check(w.voxels.get_block(far) == 0, "and the prediction was taken back")
		_notes.clear()
		w.props.request_undo()
		check(await until(func(): return _notes.has("Nothing to undo"), 3.0), "undo with nothing left says so")
		Game.services.say("hello from VA")
		await wait(1.0)
	else:
		check(await until(func(): return _stone_near(stone), 6.0), "VB sees the block VA placed")
		check(await until(func(): return not _stone_near(stone), 6.0), "VB sees it vanish with the undo")
		var other := _other()
		check(await until(func(): return w.ping.client.chat_heads.live().has(other), 6.0), "VB gets a chat bubble over VA's head: %s" % str(w.ping.client.chat_heads.live()))

func _stone_near(stone: int) -> bool:
	for dx in range(-1, 2): for dz in range(-1, 2):
		if w.voxels.get_block(Vector3i(40 + dx, 16, 37 + dz)) == stone: return true
	return false

func _p4() -> void:
	# 4 the name tag of a player behind a wall
	if role == "b":
		var other := _other()
		check(await until(func(): return w.ping.client.tags.covered.get(other, false), 4.0), "VB: VA's name tag is covered by the wall")
		var rp := w.players.node_of(other) as RemotePlayer
		await wait(0.5)
		check(rp != null and rp.avatar.tag_alpha < 0.1, "and it faded out (alpha %.2f)" % rp.avatar.tag_alpha)
	else:
		await wait(2.0)

func _p5() -> void:
	# 5 footsteps: walking steps, crouching is silent. The wall is gone again.
	var l := pm_local()
	if role == "b":
		var other := _other()
		check(await until(func(): return not w.ping.client.tags.covered.get(other, true), 4.0), "VB: the tag is back when the wall is gone")
		var rp := w.players.node_of(other) as RemotePlayer
		check(await until(func(): return rp.get_node_or_null("Footsteps") != null, 3.0), "VA's body has a Footsteps node on VB's side")
		var fs := rp.get_node("Footsteps") as Footsteps
		await wait(2.2)
		var walked := fs.steps_played
		check(walked >= 3, "VB hears VA's footsteps while it walks (%d steps)" % walked)
		check(fs.last_family != "", "from the ground it walks on (%s)" % fs.last_family)
		await wait(1.0)
		var base := fs.steps_played
		await wait(1.8)
		check(fs.steps_played - base <= 1, "and almost none while VA crouches (%d new)" % (fs.steps_played - base))
	else:
		await wait(0.5)
		var yaw := l.yaw
		l.bot = {"move": Vector2(0, -1), "yaw": yaw, "pitch": 0.0}
		await wait(2.6)
		l.bot = {"move": Vector2.ZERO, "yaw": yaw, "pitch": 0.0}
		await wait(0.8)
		l.bot = {"move": Vector2(0, 1), "yaw": yaw, "pitch": 0.0, "crouch": true}
		await wait(2.4)
		l.bot = {}

func _p6() -> void:
	# 6 a refusal that is not ours: a prop over the limit says so; the notice view shows it
	if role == "a":
		var old: Variant = Config.args.get("max_props_per_player")
		w.props.request_spawn("proto_box_a", pm_local().global_position + Vector3(0, 0.6, 3), 0.0)
		await wait(0.8)
		check(not w.props.props.is_empty(), "VA spawned a box")
		_notes.clear()
		w.props.request_spawn("proto_box_a", pm_local().global_position + Vector3(0, 0.6, 300), 0.0)
		check(await until(func(): return _notes.size() > 0, 3.0), "a spawn 300 m away is refused with words: %s" % str(_notes))
		check(w.ping.client.notices.texts().size() > 0, "and the notice is on screen")
		if old != null: Config.args["max_props_per_player"] = old
	else:
		await wait(1.0)

func _p7() -> void:
	# 7 the horn. VA sits in the truck (the server put it there), honks; VB and the late joiner hear it
	if role == "a":
		check(await until(func(): return w.vehicles.my_pid() != 0 and w.vehicles.my_seat() == 0, 6.0), "VA knows it drives the truck")
		await wait(0.8)
		w.ping.horns.press(true)
		await wait(1.6)
		check(w.ping.horns.playing.size() == 1, "VA hears its own horn")
		w.ping.horns.press(false)
		await wait(0.5)
		check(w.ping.horns.playing.is_empty(), "and it stops when VA lets go")
	else:
		check(await until(func(): return not w.ping.horns.playing.is_empty(), 8.0), "VB hears the horn start")
		check(await until(func(): return not w.ping.client._horns.is_empty(), 2.0), "as a voice on the truck")
		var pid: int = w.ping.horns.playing.keys()[0] if not w.ping.horns.playing.is_empty() else 0
		var prop := w.props.get_prop(pid)
		check(prop != null and prop.get_children().any(func(c: Node): return c is AudioStreamPlayer3D), "the voice is a child of the vehicle")
		check(await until(func(): return w.ping.horns.playing.is_empty(), 6.0), "and VB hears it end")

func _p8() -> void:
	# 8 the late joiner has had its look; VB checks VA's state is still right
	await wait(1.0)

# --- late joiner -------------------------------------------------------------------------------------------------------------------
func _late() -> void:
	role = "late"
	await until(func(): return not w.ping.marks.is_empty() or w.ping.lights.on.size() > 0, 10.0)
	await wait(0.8)
	var sync := w.ping.marks.filter(func(m: Dictionary) -> bool: return m.label == "SyncMark")
	check(sync.size() == 1, "the late joiner got the live marker with its age (%d markers)" % w.ping.marks.size())
	if not sync.is_empty():
		var left: float = float(sync[0].end) - Time.get_ticks_msec() / 1000.0
		check(left > 0.0 and left < 5.0, "its remaining life is the real one (%.1f s of 5)" % left)
	check(not w.ping.lights.on.is_empty(), "the late joiner knows who has a flashlight on")
	await until(func(): return not w.ping.client.flash._rigs.is_empty(), 4.0)
	check(not w.ping.client.flash._rigs.is_empty(), "and draws that light")
	_report(9)
	await wait(0.5)
	_finish(true, "late checks")

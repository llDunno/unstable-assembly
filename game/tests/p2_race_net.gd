extends Node
## Team P2: the circuit race over the network. A dedicated server builds, puts on the grid and releases the cars; a client sees the standings,
## the gates, its own car moving and a reset (U) putting it back; a late joiner gets a car and a place in the standings at once.
## Run through tests/p2_race_net.sh. --role=server | client | late
var role := "server"
var _done := false
var _spawned := false
var _left := 0
var _drive := false

func _ready() -> void:
	role = str(Config.args.get("role", "server"))
	get_tree().create_timer(58.0).timeout.connect(func(): _finish(false, "timeout"))
	if role == "server":
		Game.player_changed.connect(_on_player)
		Game.player_removed.connect(func(_p): _left += 1; if _left >= 2 and not _done: _finish(true, "both clients left"))
	else:
		Game.session_ready.connect(func(): _client.call_deferred())
		Game.session_ended.connect(func(r): _finish(false, "session ended: " + r))

func _on_player(p: PlayerInfo) -> void:
	if not p.ready or _spawned: return
	_spawned = true
	var w := Game.world
	var m := w.mode as RaceMode
	m.force_phase(GameMode.Phase.BUILD)
	get_tree().create_timer(2.0).timeout.connect(func():
		m.force_phase(GameMode.Phase.PLAY); print("[p2net] server: race phase"))
	get_tree().create_timer(5.0).timeout.connect(func(): _drive = true)
	get_tree().create_timer(9.0).timeout.connect(func(): _drive = false)

func _physics_process(_dt: float) -> void:
	if role != "server" or not _drive or Game.world == null: return
	var m := Game.world.mode as RaceMode
	for p: PlayerInfo in m.members():
		var c := m.chassis_of(p)
		var sim := Game.world.vehicles.sim_of(c) if c != null else null
		if sim != null and p.vehicle == c.pid: sim.set_input(1.0, 0.0, false)   # wave 8: also after the reset, so the retry can be timed to a moving car

func _wait(cond: Callable, secs: float) -> bool:
	var t := 0.0
	while t < secs:
		if cond.call(): return true
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	return false

func _check(ok: bool, what: String) -> void:
	print("[p2net:", role, "] ", "ok   " if ok else "FAIL ", what)
	if not ok: _finish(false, what)

func _client() -> void:
	var w := Game.world
	var m := w.mode as RaceMode
	var me := Game.me()
	_check(m != null and m.track != null and m.track.gate_count() == 9 and w.get_node_or_null("RaceClient") != null, "the client built the same track (9 gates) and has the race HUD")
	_check(InputMap.has_action("race_reset"), "the reset key is an input action")
	_check(await _wait(func(): return m.cs.has("order") and m.cs.order.size() >= 1, 20.0), "the mode state carries the standings")
	_check(await _wait(func(): return bool(m.cs.get("go", false)), 20.0), "the lights went out for the client")
	var found := []
	_check(await _wait(func():
		for p: Prop in w.props.props.values(): if p.def_id == "vehicle_cart" and p.owner_peer == me.id: found.assign([p])
		return not found.is_empty(), 10.0), "the client has its own cart")
	var car: Prop = found[0]
	if role == "late":
		var row_ok := false
		for r: Array in m.cs.order: if int(r[0]) == me.id: row_ok = true
		_check(row_ok, "the late joiner is in the standings")
		await get_tree().create_timer(1.0).timeout
		_finish(true, "all checks passed on late")
		return
	var p0 := car.global_position
	_check(await _wait(func(): return car.global_position.distance_to(p0) > 16.0, 15.0), "the car moves on the client (%.0f m)" % car.global_position.distance_to(p0))
	var far := car.global_position
	var gate0: Vector3 = m.track.gates[0].pos
	var t_key := Time.get_ticks_msec()
	Net.to_server(RaceMsg.RESET, [])
	_check(await _wait(func(): return car.global_position.distance_to(gate0) < 6.0 and car.global_position.distance_to(far) > 8.0, 10.0), "U puts the car back at the last gate (%.1f m from it)" % car.global_position.distance_to(gate0))
	var t_placed := Time.get_ticks_msec() - t_key
	var at := car.global_position
	var moved := await _wait(func(): return car.global_position.distance_to(at) > 1.5, 6.0)
	var t_moving := Time.get_ticks_msec() - t_key
	print("[p2net:", role, "] retry over the network (one local client): key to the car at the gate %d ms, to moving %d ms" % [t_placed, t_moving])
	_check(moved and t_moving < 2000, "retry: from the reset key to a moving car in under 2 s (%d ms)" % t_moving)
	_check(await _wait(func(): return m.cs.order.size() >= 2, 25.0), "the standings show the late joiner too (%d racers)" % m.cs.order.size())
	_finish(true, "all checks passed on client")

func _finish(ok: bool, why: String) -> void:
	if _done: return
	_done = true
	print("[p2net:", role, "] ", "DONE ok" if ok else "DONE FAIL", " - ", why)
	get_tree().create_timer(0.3).timeout.connect(func(): get_tree().quit(0 if ok else 1))

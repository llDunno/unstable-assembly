extends Node
## Depth wave 2 over the network (dedicated server, a client who acts, a late joiner): the client climbs a ladder, walks through a bush and
## rides a moving plank, all through the real movement path and the server's movement check (no correction allowed); the server's text on
## a gravestone, a car's headlights and the bush reach the client and the late joiner. Run through tests/g1_net.sh. --role=server | client | late
const LADDER_AT := Vector3(29.5, 1.0, 31.5)
const BUSH_FROM := Vector3(21.0, 1.0, 40.5)
const PLANK_AT := Vector3(45.5, 3.1, 60.5)
var role := "server"
var _done := false
var _stage := -1
var _plank: Prop
var _t := 0.0
var _tp := 0.0
var _hash := ""

func _ready() -> void:
	role = str(Config.args.get("role", "server"))
	get_tree().create_timer(80.0).timeout.connect(func(): _finish(false, "timeout"))
	if role == "server":
		Game.player_changed.connect(_on_player)
	else:
		Game.session_ready.connect(func(): _client.call_deferred())
		Game.session_ended.connect(func(r): _finish(false, "session ended: " + r))

func _say(msg: String) -> void: print("[g1_net:", role, "] ", msg)

func _until(cond: Callable, secs: float) -> bool:
	var t := 0.0
	while t < secs:
		if cond.call(): return true
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	return false

func _check(ok: bool, what: String) -> bool:
	_say(("ok   " if ok else "FAIL ") + what)
	if not ok: _finish(false, what)
	return ok

func _find(def: String) -> Prop:
	for p: Prop in Game.world.props.props.values(): if p.def_id == def: return p
	return null

# --- server ---------------------------------------------------------------------------------------------

func _on_player(p: PlayerInfo) -> void:
	if not p.ready or _stage >= 0: return
	var w := Game.world
	var v := w.voxels
	var stone := Registry.block_id("stone"); var ladder := Registry.block_id("ladder")
	for x in range(0, 90): for z in range(0, 90): v.set_block(Vector3i(x, 0, z), stone)
	for x in range(30, 34): for z in range(30, 34): for y in range(1, 6): v.set_block(Vector3i(x, y, z), stone)
	for y in range(1, 6): v.set_block(Vector3i(29, y, 31), ladder)
	var grave := w.props.spawn("halloween_gravestone", Transform3D(Basis(), Vector3(21.0, 0.6 + 1.0, 44.5)), 0, true)
	w.verbs.text.set_text(grave.pid, "Here lies the test")
	w.props.spawn("city_bush", Transform3D(Basis(), Vector3(24.5, 1.95, 40.5)), 0, true)
	var car := w.props.spawn("vehicle_car_sedan", Transform3D(Basis(Vector3.UP, PI), Vector3(70.0, 1.4, 20.0)), 0, true)
	w.ping.headlights._put(car.pid, true)
	Net.broadcast(Headlights.STATE, [car.pid, true, w.session])
	_plank = w.props.spawn("dungeon_floor_dirt_large", Transform3D(Basis(), PLANK_AT - Vector3(0, 0.08, 0)), 0, false)   # not frozen: only awake props are sent
	_plank.gravity_scale = 0.0; _plank.mass = 100000.0; _plank.axis_lock_angular_x = true; _plank.axis_lock_angular_y = true; _plank.axis_lock_angular_z = true
	w.ping.headlights.idle_off = 1.0e9
	_stage = 0
	_say("built")

func _physics_process(dt: float) -> void:
	if role != "server" or _stage < 0 or Game.players.is_empty(): return
	var w := Game.world
	var p: PlayerInfo = null
	for q: PlayerInfo in Game.players.values(): if q.ready and not q.name.begins_with("GLate"): p = q
	if p == null: return
	if _stage >= 2 and is_instance_valid(_plank):
		_t += dt
		_plank.sleeping = false
		_plank.linear_velocity = Vector3(3.2 * cos(_t * 0.8), (PLANK_AT.y - 0.08 - _plank.global_position.y) * 4.0, (PLANK_AT.z - _plank.global_position.z) * 4.0)
	if _stage == 0 and p.alive:
		_tp += dt
		if _tp > 1.0:
			_tp = 0.0
			w.players.teleport(p, Transform3D(Basis(Vector3.UP, -PI * 0.5), LADDER_AT))   # until it has taken: the first teleport may land before the spawn
		if p.position.distance_to(LADDER_AT) < 1.5: _stage = 10   # arrived at the ladder
	if _stage == 10 and p.position.y > 5.9:
		_stage = 12
		_say("ladder climbed (y %.2f)" % p.position.y)
		get_tree().create_timer(2.0).timeout.connect(func() -> void:   # the client checks twice a second: give it time to see the top
			_stage = 1
			w.players.teleport(p, Transform3D(Basis(Vector3.UP, -PI * 0.5), BUSH_FROM)))
	elif _stage == 1 and p.position.distance_to(BUSH_FROM) < 1.5: _stage = 11
	elif _stage == 11 and p.position.x > 26.5:
		_stage = 13
		_say("bush passed")
		get_tree().create_timer(1.5).timeout.connect(func() -> void:
			_stage = 2
			w.players.teleport(p, Transform3D(Basis(Vector3.UP, 0.0), _plank.global_position + Vector3(0, 0.15, 0)))
			_say("the player stands on the plank")
			get_tree().create_timer(8.0).timeout.connect(func() -> void:
				_stage = 3
				w.sim.set_frozen(true, "G1")
				_hash = _fingerprint(w)
				print("[g1_net:server] FINGERPRINT ", _hash))
			get_tree().create_timer(40.0).timeout.connect(func() -> void: _finish(_stage == 3 and _hash != "", "server done")))

func _fingerprint(w: World) -> String:
	var grave := _find("halloween_gravestone")
	var car := _find("vehicle_car_sedan")
	return "text=%s lights=%s soft=%d" % [str(w.verbs.text.texts.get(grave.pid, "")), str(w.ping.headlights.is_on(car.pid)), w.matter.soft.props.size()]

# --- clients ----------------------------------------------------------------------------------------------

func _client() -> void:
	var w := Game.world
	var lc := w.players.local
	if not await _until(func(): return _find("halloween_gravestone") != null and _find("city_bush") != null and _find("vehicle_car_sedan") != null and _find("dungeon_floor_dirt_large") != null, 30.0):
		_finish(false, "the scene never arrived"); return
	var grave := _find("halloween_gravestone"); var car := _find("vehicle_car_sedan"); var bush := _find("city_bush")
	var want_text := "Here lies the test" if role == "client" else "A client wrote this bhere/b"
	if not _check(await _until(func(): return str(w.verbs.text.texts.get(grave.pid, "")) == want_text, 6.0), "the text of the gravestone arrived (%s)" % want_text): return
	_check(await _until(func(): return grave.get_node_or_null("Writing") != null, 3.0), "and stands on the stone")
	_check(await _until(func(): return w.ping.headlights.is_on(car.pid), 5.0), "the car's headlights are on")
	_check(await _until(func(): return w.matter.soft.props.has(bush.pid), 3.0), "the bush is soft here")
	if role == "late":
		_check(await _until(func(): return w.ping.client.headlights._rigs.has(car.pid), 3.0) and (w.ping.client.headlights._rigs[car.pid] as HeadlightView.Rig).heads.size() == 2, "the late joiner draws the headlamps")
		var fp := _fingerprint(w)
		print("[g1_net:late] FINGERPRINT ", fp)
		_finish(true, "late joiner saw the world as it is"); return
	# the ladder, through the real movement path
	if not _check(await _until(func(): return lc != null and lc.global_position.distance_to(LADDER_AT) < 1.0, 10.0), "the player stands at the ladder"): return
	await get_tree().create_timer(0.5).timeout
	var corr := lc.corr_echo
	lc.bot = {"yaw": -PI * 0.5, "pitch": 0.0, "move": Vector2(0, -1)}
	if not _check(await _until(func(): return lc.global_position.y > 5.9 and lc.global_position.x > 29.9, 12.0), "forward climbs the ladder and tops out (%s)" % [lc.global_position]): return
	lc.bot = {"yaw": -PI * 0.5, "pitch": 0.0}   # stand still on the platform until the server moves us on
	_check(lc.corr_echo == corr, "the server did not correct the climb")
	# the bush
	if not _check(await _until(func(): return lc.global_position.distance_to(BUSH_FROM) < 1.0, 10.0), "the player stands before the bush"): return
	await get_tree().create_timer(0.5).timeout
	Net.to_server(PropText.SET, [grave.pid, "A client wrote this [b]here[/b]"])   # four metres from the stone: in reach
	_check(await _until(func(): return str(w.verbs.text.texts.get(grave.pid, "")) == "A client wrote this bhere/b", 4.0), "text a client writes comes back cleaned from the server (%s)" % str(w.verbs.text.texts.get(grave.pid, "")))
	corr = lc.corr_echo
	lc.bot = {"yaw": -PI * 0.5, "pitch": 0.0, "move": Vector2(0, -1)}
	if not _check(await _until(func(): return lc.global_position.x > 26.5, 10.0), "forward walks through the bush (%s)" % [lc.global_position]): return
	_check(lc.corr_echo == corr, "and the server does not mind")
	# the plank
	lc.bot = {"yaw": 0.0, "pitch": 0.0}
	var plank := _find("dungeon_floor_dirt_large")
	if not _check(await _until(func(): return lc.is_on_floor() and lc.ride.prop == plank, 10.0), "the player stands on the plank and knows it"): return
	corr = lc.corr_echo
	var x0 := plank.global_position.x
	var best_gap := 0.0; var moved := 0.0
	for i in 70:
		await get_tree().create_timer(0.1).timeout
		best_gap = maxf(best_gap, absf(lc.global_position.x - plank.global_position.x))
		moved = maxf(moved, absf(plank.global_position.x - x0))
	_check(moved > 2.0 and best_gap < 1.2, "the plank carried the player over %.1f m (never more than %.2f m off the centre)" % [moved, best_gap])
	_check(lc.corr_echo == corr, "and the server never corrected the ride")
	print("[g1_net:client] stages done, waiting for the late joiner")
	if not _check(await _until(func(): return Game.players.values().any(func(q: PlayerInfo) -> bool: return q.name.begins_with("GLate") and q.ready), 40.0), "the late joiner arrived"): return
	await get_tree().create_timer(4.0).timeout
	_finish(true, "client done")

func _finish(ok: bool, why: String) -> void:
	if _done: return
	_done = true
	print("[g1_net:", role, "] ", "PASS " if ok else "FAIL ", why)
	get_tree().quit(0 if ok else 1)

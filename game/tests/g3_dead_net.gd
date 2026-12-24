extends Node
## Deadlands on the Frontier over the network (team G3): dedicated server, a bot, a late joiner. The bots report what they see: the tower and its
## lamps when the columns stream in (glow lights of later columns), the dead around them, the lamps gone again when they walk away.
## bash game/tests/g3_dead_net.sh [port]
const CMD := 552     # test-only: server -> bot [cmd, args]
const REP := 553     # test-only: bot -> server [kind, PackedInt32Array]
var _fails := 0
var _replies := {}

func _ready() -> void:
	Net.on_client(CMD, _cl_cmd)
	Net.on_server(REP, func(peer: int, d: Array) -> void: _replies[str(d[0]) + str(peer)] = d[1], [Proto.S, TYPE_PACKED_INT32_ARRAY], 30.0, false)
	get_tree().create_timer(float(Config.args.get("limit", 175))).timeout.connect(func() -> void: print("[g3n] FAIL timeout"); get_tree().quit(1))
	if Config.is_dedicated(): _server()

func _check(ok: bool, what: String) -> void:
	print("[g3n] ", "ok   " if ok else "FAIL ", what)
	if not ok: _fails += 1

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

# --- bot -----------------------------------------------------------------------------------------------------
func _cl_cmd(d: Array) -> void:
	var w := Game.world
	match d[0]:
		"look":   # d[1..3] = a cell on the tower pad; reports [block there, lamps known to GlowLights, npc views, columns in memory, hud mode phase]
			var gl: GlowLights = w.find_child("GlowLights", true, false)
			var near := 0
			if gl != null: for c: Vector3i in gl._cells: if Vector3(c).distance_to(Vector3(d[1], d[2], d[3])) < 24.0: near += 1
			var out := PackedInt32Array([w.voxels.get_block(Vector3i(d[1], d[2], d[3])), near if gl != null else -1, w.npcs._views.size(), w.voxels.streamer.cols.size(), 1 if w.mode.phase == GameMode.Phase.PLAY else 0])
			Net.to_server(REP, ["look", out])
		"bye": get_tree().quit(0)

# --- server ---------------------------------------------------------------------------------------------------
func _ready_peers() -> Array:
	var out := []
	for p: PlayerInfo in Game.players.values(): if p.ready and p.alive: out.append(p.id)
	return out

func _ask(peer: int, cell: Vector3i) -> PackedInt32Array:
	_replies.erase("look" + str(peer))
	Net.send(peer, CMD, ["look", cell.x, cell.y, cell.z])
	var t0 := Time.get_ticks_msec()
	while not _replies.has("look" + str(peer)) and Time.get_ticks_msec() - t0 < 8000: await _wait(0.1)
	return _replies.get("look" + str(peer), PackedInt32Array([-1, -1, -1, -1, -1]))

func _go(w: World, p: PlayerInfo, at: Vector3) -> void:
	w.players.teleport(p, Transform3D(Basis(), at))
	var t0 := Time.get_ticks_msec()
	while not w.voxels.streamer.collision_ready(at) and Time.get_ticks_msec() - t0 < 40000: await _wait(0.3)
	await _wait(5.0)

func _server() -> void:
	for i in 20: await get_tree().process_frame
	var w := Game.world
	var mode = w.mode
	_check(w.voxels.streaming and mode.id == "deadlands", "Deadlands on a streamed Frontier, dedicated server")
	while _ready_peers().is_empty(): await _wait(0.5)
	var a: int = _ready_peers()[0]
	var pa: PlayerInfo = Game.players[a]
	var t0 := Time.get_ticks_msec()
	while mode.phase != GameMode.Phase.PLAY and Time.get_ticks_msec() - t0 < 60000: await _wait(0.5)
	_check(mode.phase == GameMode.Phase.PLAY, "the round starts")
	await _wait(6.0)
	var radio: Vector3 = w.map.points("radio")[0]
	var pad := Vector3i(floori(radio.x), floori(radio.y) - 1, floori(radio.z))
	var ra := await _ask(a, pad)
	_check(ra[2] >= 1, "player A sees the dead near the spawn (%d views)" % ra[2])
	_check(ra[0] != Registry.block_id("cobble"), "the tower is not in view at the spawn (block %d)" % ra[0])
	await _go(w, pa, radio + Vector3(0, 3.0, 5))
	ra = await _ask(a, pad)
	_check(ra[0] == Registry.block_id("cobble"), "A sees the tower pad after the columns streamed in (block %d)" % ra[0])
	_check(ra[1] >= 2, "and the lamps of the tower and its console glow (GlowLights knows %d)" % ra[1])
	# the late joiner arrives while A stands at the tower
	while _ready_peers().size() < 2: await _wait(0.5)
	var b: int = _ready_peers()[1]
	var pb: PlayerInfo = Game.players[b]
	await _go(w, pb, radio + Vector3(3, 3.0, 0))
	var rb := await _ask(b, pad)
	_check(rb[0] == Registry.block_id("cobble") and rb[1] >= 2, "the late joiner sees the tower and %d lamps too" % rb[1])
	# A walks away
	var to_mid := (Vector3(512, 0, 512) - Vector3(radio.x, 0, radio.z)).normalized()
	var far := radio + to_mid * 330.0
	far.y = w.map.surface_y(far.x, far.z) + 2.0
	await _go(w, pa, far)
	await _wait(3.0)
	ra = await _ask(a, pad)
	_check(ra[1] == 0, "far away, A has dropped the lamps of the columns it let go (%d left)" % ra[1])
	_check(ra[3] < 900, "A keeps %d columns in memory" % ra[3])
	for peer in _ready_peers(): Net.send(peer, CMD, ["bye"])
	await _wait(1.0)
	print("[g3n] net ", "PASS" if _fails == 0 else "FAIL (%d)" % _fails)
	get_tree().quit(_fails)

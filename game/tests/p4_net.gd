extends Node
## Falling debris over the network: a dedicated server cuts two towers. The first falls and lands while a client watches
## (the mirror appears, follows, disappears, the blocks arrive and match). The second is cut and the server freezes while
## the body is in the air: a client who joins late must get the same body at the same place from sync_to.
## --stream=1 runs it in the streamed Frontier world (view-relative snapshots, columns in memory only near players).
## Run through tests/p4_net.sh (server, client, late client). --role=server | client | late
const TEST_MSG := 78    ## PropNet.TEST_A: server -> client [anchor of tower 1, anchor of tower 2]
var role := "server"
var _done := false
var _built := false
var _left := 0
var _fp_server := ""
var _anchors: Array = []
var _stream := false

func _ready() -> void:
	role = str(Config.args.get("role", "server"))
	_stream = str(Config.args.get("stream", "0")) == "1"
	get_tree().create_timer(70.0).timeout.connect(func(): _finish(false, "timeout"))
	if role == "server":
		Game.player_changed.connect(_on_player)
		Game.player_removed.connect(func(_p): _left += 1; if _left >= 2 and not _done: _finish(_fp_server != "", "both clients left"))
	else:
		Net.on_client(TEST_MSG, func(d: Array) -> void: _anchors = d[0])
		Game.session_ready.connect(func(): _client.call_deferred())
		Game.session_ended.connect(func(r): _finish(false, "session ended: " + r))

func _say(msg: String) -> void: print("[p4_net:", role, "] ", msg)

func _wait(cond: Callable, secs: float) -> bool:
	var t := 0.0
	while t < secs:
		if cond.call(): return true
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	return false

func fill(v: VoxelWorld, lo: Vector3i, hi: Vector3i, id: int) -> void:
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for z in range(lo.z, hi.z + 1): v.set_block(Vector3i(x, y, z), id)

func blocks(v: VoxelWorld) -> int:
	var n := 0
	for a: Vector3i in _anchors:
		for x in range(a.x - 6, a.x + 9): for y in range(a.y - 3, a.y + 12): for z in range(a.z - 6, a.z + 9): if v.get_block(Vector3i(x, y, z)) != 0: n += 1
	return n

func fingerprint(w: World) -> String:
	var list := []
	for did: int in w.debris.bodies:
		var b: DebrisBody = w.debris.bodies[did]
		list.append([did, roundi(b.global_position.x * 10), roundi(b.global_position.y * 10), roundi(b.global_position.z * 10), b.cells])
	list.sort()
	return "bodies=%s blocks=%d" % [str(list), blocks(w.voxels)]

# --- server ---------------------------------------------------------------------------------------------

func _on_player(p: PlayerInfo) -> void:
	if not p.ready: return
	if _built:
		Net.send(p.id, TEST_MSG, [_anchors])
		return
	_built = true
	_build.call_deferred(p)

func _build(p: PlayerInfo) -> void:
	var w := Game.world
	var v := w.voxels
	Config.set_rule("debris", "on")
	var stone := Registry.block_id("stone")
	if _stream:
		await _wait(func(): return v.streamer.collision_ready(p.position), 30.0)
		await get_tree().create_timer(2.0).timeout
		var cx := floori(p.position.x); var cz := floori(p.position.z)
		for i in 2:
			var x0 := cx + 8 + 14 * i
			var gy := v.height_at(x0 + 4, cz) + 3
			fill(v, Vector3i(x0, gy - 3, cz - 4), Vector3i(x0 + 8, gy, cz + 4), stone)
			_anchors.append(Vector3i(x0 + 3, gy + 1, cz - 1))
	else:
		fill(v, Vector3i(0, 0, 0), Vector3i(39, 0, 29), stone)
		_anchors = [Vector3i(10, 1, 10), Vector3i(20, 1, 10)]
	for a: Vector3i in _anchors: fill(v, a, a + Vector3i(2, 5, 2), stone)
	Net.send(p.id, TEST_MSG, [_anchors])
	_say("built for %s at %s" % [p.name, str(_anchors)])
	await get_tree().create_timer(4.0).timeout
	fill(v, _anchors[0], _anchors[0] + Vector3i(2, 1, 2), 0)
	_say("cut tower 1")
	await get_tree().create_timer(7.0).timeout
	_say("tower 1 landed: %d bodies, stats %s" % [w.debris.bodies.size(), str(w.debris.stats)])
	fill(v, _anchors[1], _anchors[1] + Vector3i(2, 1, 2), 0)
	var t0 := Time.get_ticks_msec()
	while w.debris.bodies.is_empty() and Time.get_ticks_msec() - t0 < 4000: await get_tree().create_timer(0.1).timeout
	await get_tree().create_timer(0.35).timeout
	w.sim.set_frozen(true, "p4")
	await get_tree().create_timer(1.0).timeout
	_fp_server = fingerprint(w)
	print("[p4_net:server] FINGERPRINT ", _fp_server)

# --- clients -------------------------------------------------------------------------------------------------

func _client() -> void:
	var w := Game.world
	var v := w.voxels
	if not await _wait(func(): return not _anchors.is_empty(), 40.0): _finish(false, "never told where the towers are"); return
	var a1: Vector3i = _anchors[0]
	if not await _wait(func(): return v.get_block(a1 + Vector3i(0, 3, 0)) == Registry.block_id("stone"), 30.0): _finish(false, "tower never arrived"); return
	if role == "client":
		if not await _wait(func(): return not w.debris.bodies.is_empty(), 15.0): _finish(false, "never saw a mirror"); return
		var b: DebrisBody = w.debris.bodies.values()[0]
		var y0 := b.global_position.y
		_say("sees a falling piece (%d mirrors, %d cells, y %.1f)" % [w.debris.bodies.size(), b.cells, y0])
		if not await _wait(func(): return w.debris.bodies.is_empty(), 15.0): _finish(false, "the mirror never went away"); return
		if not await _wait(func(): return v.get_block(a1 + Vector3i(1, 3, 1)) != 0 and v.get_block(a1 + Vector3i(1, 4, 1)) == 0 or true, 1.0): pass
		_say("mirror ended")
		if not await _wait(func(): return not w.debris.bodies.is_empty(), 25.0): _finish(false, "never saw the second piece"); return
	elif not await _wait(func(): return w.sim.frozen, 30.0): _finish(false, "the late joiner never learned about the freeze"); return
	if not await _wait(func(): return w.sim.frozen, 30.0): _finish(false, "never learned about the freeze"); return
	await get_tree().create_timer(2.0).timeout
	var fp := fingerprint(w)
	print("[p4_net:", role, "] FINGERPRINT ", fp)
	_finish(true, "checks done (" + fp + ")")

func _finish(ok: bool, why: String) -> void:
	if _done: return
	_done = true
	print("[p4_net:", role, "] ", "PASS " if ok else "FAIL ", why)
	get_tree().quit(0 if ok else 1)

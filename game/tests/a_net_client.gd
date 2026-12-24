extends Node
## Client half of the voxel network test. --role=edit | late | drop (see tests/a_net.sh).
##   edit: compares hashes, then makes valid and invalid edits and checks the server's answers.
##   late: joins while the server is editing, must end with the server's hash and the edit made by "edit".
##   drop: leaves in the middle of the download; the server must carry on.
const MSG_PROBE_R := 36
const MSG_HASH := 37
const MSG_TP := 38
const MSG_PROBE := 39

const G := 18   ## surface height of the meadow clearing

var _role := ""
var _left := false
var _t_session := 0
var _t_ready := 0
var _t_last := 0
var _fails := 0
var _server_hash := -1
var _probe := {}
var _denied := 0

func _check(ok: bool, what: String) -> void:
	print("[a_net_client:%s] " % _role, "ok   " if ok else "FAIL ", what)
	if not ok: _fails += 1

func _ready() -> void:
	_role = Config.args.get("role", "edit")
	get_tree().create_timer(45.0).timeout.connect(func() -> void: print("[a_net_client:%s] FAIL timeout" % _role); get_tree().quit(1))
	Net.on_client(MSG_HASH, func(d: Array) -> void: _server_hash = d[0])
	Net.on_client(MSG_PROBE_R, func(d: Array) -> void: _probe[d[0]] = d[1])
	Game.session_started.connect(func() -> void: _t_session = Time.get_ticks_msec())
	Game.loading_progress.connect(func(f: float) -> void: if f >= 1.0: _t_last = Time.get_ticks_msec())
	if _role == "drop":
		Game.loading_progress.connect(func(f: float) -> void:
			if f > 0.1 and f < 1.0 and not _left:
				_left = true
				print("[a_net_client:drop] leaving at %d%%" % int(f * 100)); get_tree().quit(0))
	else:
		Game.session_ready.connect(func() -> void: _t_ready = Time.get_ticks_msec(); _run.call_deferred())
	Game.session_ended.connect(func(r: String) -> void: print("[a_net_client:%s] FAIL session ended: %s" % [_role, r]); get_tree().quit(1))

func _ask(c: Vector3i) -> int:
	_probe.erase(c)
	Net.to_server(MSG_PROBE, [c], Proto.CH_WORLD)
	var t0 := Time.get_ticks_msec()
	while not _probe.has(c) and Time.get_ticks_msec() - t0 < 3000: await get_tree().process_frame
	return _probe.get(c, -999)

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _run() -> void:
	var v := Game.world.voxels
	var t0 := Time.get_ticks_msec()
	while _server_hash < 0 and Time.get_ticks_msec() - t0 < 8000: await get_tree().process_frame
	print("[a_net_client:%s] full world synced and acknowledged in %d ms (%d ms until the last chunk arrived)" % [_role, _t_ready - _t_session, _t_last - _t_session])
	while not v.is_idle(): await get_tree().process_frame
	print("[a_net_client:%s] client collision and meshes complete %d ms after the last chunk" % [_role, Time.get_ticks_msec() - _t_last])
	var meshes := 0; var bodies := 0
	for c in v.get_children():
		if c is MeshInstance3D: meshes += 1
		elif c is StaticBody3D and c.get_meta("kind", "") == "block": bodies += 1
	_check(_role == "late" or (meshes > 100 and bodies > 100), "client built %d chunk meshes and %d collision bodies" % [meshes, bodies])
	_check(_server_hash == v.content_hash(), "content_hash equals the server's after the download (%d)" % _server_hash)
	v.block_changed.connect(func(_c: Vector3i, _o: int, _n: int, by: int) -> void: if by == 0: _denied += 1)
	var brick := Registry.block_id("brick"); var stone := Registry.block_id("stone")
	var c1 := Vector3i(66, G, 64)
	var c3 := Vector3i(62, G - 1, 64)
	if _role == "late":
		_check(v.get_block(c1) == brick, "late client sees the brick placed by the first client")
		_check(v.get_block(c3) == 0 and v.get_block(c3 + Vector3i.DOWN) != 0, "late client sees the hole")
		_finish(); return
	var h := v.height_at(64, 64)
	_check(h == G, "clearing is at height %d" % h)
	Net.to_server(MSG_TP, [Vector3(64.5, h, 64.5)], Proto.CH_WORLD)
	await _wait(0.3)
	# valid place and break
	v.request_block(c1, brick)
	_check(v.get_block(c1) == brick, "placement is predicted at once")
	v.request_block(c3, 0)
	await _wait(0.5)
	_check(await _ask(c1) == brick and v.get_block(c1) == brick, "server accepted the placement")
	_check(await _ask(c3) == 0 and v.get_block(c3) == 0, "server accepted the break")
	# invalid: out of reach
	var far := Vector3i(100, v.height_at(100, 64), 64)
	v.request_block(far, stone)
	_check(v.get_block(far) == stone, "far placement predicted")
	await _wait(0.5)
	_check(v.get_block(far) == 0 and await _ask(far) == 0, "out of reach: denied and reverted")
	# invalid: placing into a solid cell, placing a hidden block, breaking bedrock (stand next to it)
	var solid := Vector3i(64, h - 1, 64)
	var before := v.get_block(solid)
	v.request_block(solid, stone)
	await _wait(0.3)
	_check(v.get_block(solid) == before and await _ask(solid) == before, "placing into a solid block is denied")
	var core := Registry.block_id("core_red")
	var c4 := Vector3i(65, h, 65)
	v.request_block(c4, core)
	await _wait(0.4)
	_check(v.get_block(c4) == 0 and await _ask(c4) == 0, "placing a hidden block (core) is denied")
	Net.to_server(MSG_TP, [Vector3(64.5, -1.0, 64.5)], Proto.CH_WORLD)
	await _wait(0.3)
	var bed := Vector3i(64, 0, 64)
	v.request_block(bed, 0)
	await _wait(0.4)
	_check(v.get_block(bed) == Registry.block_id("bedrock") and await _ask(bed) == Registry.block_id("bedrock"), "bedrock cannot be broken even in reach")
	Net.to_server(MSG_TP, [Vector3(64.5, h, 64.5)], Proto.CH_WORLD)
	await _wait(0.3)
	# bad payload: counts as a violation but must not hurt
	Net.to_server(Proto.BLOCK_REQ, [1, "x"], Proto.CH_WORLD)
	# server side rate limit (raw requests, no prediction): 34 in one frame against a burst of 26
	await _ask(Vector3i(-1, -1, -1))
	for i in 34: Net.to_server(Proto.BLOCK_REQ, [Vector3i(60 + i % 7, h + 2 + i / 7, 60), stone], Proto.CH_WORLD)
	await _wait(0.8)
	var applied: int = await _ask(Vector3i(-1, -1, -1))
	_check(applied >= 20 and applied < 34, "rate limit: %d of 34 burst requests applied" % applied)
	await _wait(2.5)   # let the server's token bucket refill
	# client side throttle keeps prediction and server in step
	for i in 40: v.request_block(Vector3i(60 + i % 7, h + 8 + i / 7, 61), stone)
	await _wait(1.5)
	_check(await _ask(Vector3i(-3, -3, -3)) == v.content_hash(), "hash equal after a burst of predicted edits")
	# the item handler: LMB breaks, RMB places, out of reach and bedrock do nothing
	var hd := Game.world.handler_for("block:brick") as BlockHandler
	_check(hd != null and not Game.world.handler_for("tool:physgun") is BlockHandler, "BlockHandler is registered for block: items only")
	hd.select("block:brick")
	var hc := Vector3i(61, G, 66)
	var aim := {"kind": "block", "cell": hc + Vector3i.DOWN, "place": hc, "dist": 3.0}
	hd.tick(0.016, aim)
	hd.secondary(true); hd.secondary(false)
	hd.tick(0.2, aim)   # the row of one cell (a click) is placed on the next tick (comfort layer, BlockHandler._drain)
	_check(v.get_block(hc) == brick, "handler RMB places the item's block")
	await _wait(0.4)
	_check(await _ask(hc) == brick, "server accepted the handler's placement")
	hd.tick(0.016, {"kind": "block", "cell": hc, "place": hc + Vector3i.UP, "dist": 3.0})
	hd.primary(true); hd.primary(false)
	_check(v.get_block(hc) == 0, "handler LMB breaks the aimed block")
	hd.tick(0.016, {"kind": "block", "cell": Vector3i(64, 0, 64), "place": Vector3i(64, 1, 64), "dist": 3.0})
	hd.primary(true); hd.primary(false)
	_check(v.get_block(Vector3i(64, 0, 64)) != 0, "handler does not break bedrock")
	hd.tick(0.016, {"kind": "block", "cell": hc + Vector3i.DOWN, "place": hc, "dist": 9.0})
	hd.secondary(true); hd.secondary(false)
	_check(v.get_block(hc) == 0, "handler ignores targets beyond reach")
	await _wait(0.4)
	# TNT
	var tnt := Registry.block_id("tnt")
	var c5 := Vector3i(63, v.height_at(63, 63), 63)
	v.request_block(c5, tnt)
	await _wait(0.4)
	_check(await _ask(c5) == tnt, "TNT placed")
	v.request_block(c5, 0)
	await _wait(2.3)
	_check(await _ask(Vector3i(-2, -2, -2)) == 1, "breaking TNT made the server explode once")
	_check(await _ask(Vector3i(-3, -3, -3)) == v.content_hash(), "final hash equals the server's")
	_finish()

func _finish() -> void:
	print("[a_net_client:%s] " % _role, "PASS" if _fails == 0 else "FAIL (%d)" % _fails)
	get_tree().quit(_fails)

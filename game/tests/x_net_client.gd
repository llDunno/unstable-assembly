extends Node
## Client half of x_net.sh. --role=idle | admin (becomes admin, then /trust Alice) | lock (wrong-password lockout) | stale (hostile server data)
var _role := ""
var _ended: Array = []
var _port := 0
var _fails := 0

func _in_game() -> bool: return Game.me() != null and Game.me().ready and Game.world != null

func _check(ok: bool, what: String) -> void:
	print("[xnet-%s] %s%s" % [_role, "ok   " if ok else "FAIL ", what])
	if not ok: _fails += 1

func _until(pred: Callable, timeout := 15.0) -> bool:
	var t := 0.0
	while not pred.call() and t < timeout:
		await get_tree().create_timer(0.05).timeout; t += 0.05
	return pred.call()

func _ready() -> void:
	_role = str(Config.args.get("role", "idle"))
	get_tree().create_timer(100.0).timeout.connect(func() -> void: print("[xnet-%s] timeout" % _role); get_tree().quit(1))
	Game.session_ended.connect(func(r: String) -> void: _ended.append(r))
	_port = int(str(Config.args.connect).split(":")[1])
	match _role:
		"admin": await _admin()
		"lock": await _lock()
		"stale": await _stale()
		_: await get_tree().create_timer(float(Config.args.get("seconds", 30))).timeout
	print("[xnet-%s] client done, failures=%d" % [_role, _fails])
	get_tree().quit(1 if _fails > 0 else 0)

func _again(pw := "") -> void:
	Game.leave("", false)
	await get_tree().create_timer(0.25).timeout
	_ended.clear()
	Game.join_game("127.0.0.1", _port, pw)

func _admin() -> void:
	await _until(_in_game)
	await get_tree().create_timer(2.5).timeout
	Game.services.say("/admin secret")
	await _until(func() -> bool: return Game.me().admin, 5.0)
	Game.services.say("/trust Alice")
	await get_tree().create_timer(5.0).timeout

## Wrong admin passwords across reconnects, then wrong join passwords across reconnects.
func _lock() -> void:
	await _until(_in_game)
	for i in 5:
		Game.services.say("/admin guess%d" % i)
		await get_tree().create_timer(0.9).timeout
	_check(await _until(func() -> bool: return not _ended.is_empty(), 5.0) and "admin" in str(_ended[0]), "5 wrong admin passwords get the player kicked: %s" % str(_ended))
	await _again("pw1")
	await _until(_in_game, 10.0)
	var joined := _in_game()
	Game.services.say("/admin secret")
	var got := await _until(func() -> bool: return Game.me() != null and Game.me().admin or not _ended.is_empty(), 5.0)
	_check(joined and not (Game.me() != null and Game.me().admin) and got and "admin" in str(_ended[0] if not _ended.is_empty() else ""), "after reconnecting the right admin password is still refused: %s" % str(_ended))
	# server password
	var reasons: Array = []
	for i in 7:
		await _again("wrong%d" % i)
		await _until(func() -> bool: return not _ended.is_empty() or _in_game(), 8.0)
		reasons.append(str(_ended[0]) if not _ended.is_empty() else "joined")
	print("[xnet-lock] join reasons: ", reasons)
	_check(reasons.slice(0, 5).all(func(r: String) -> bool: return r == "Wrong password"), "the first five wrong passwords are only refused")
	_check(reasons.slice(5).all(func(r: String) -> bool: return r.begins_with("Too many wrong passwords")), "after that the address is locked out")
	await _again("pw1")
	await _until(func() -> bool: return not _ended.is_empty() or _in_game(), 8.0)
	_check(not _in_game() and not _ended.is_empty() and str(_ended[0]).begins_with("Too many"), "even the right password is refused while locked: %s" % str(_ended))

## One BLOCK_SETW edit triple (chunk index, cell index in the chunk, id).
func _edit(vx: VoxelWorld, c: Vector3i, id: int) -> PackedInt32Array:
	return PackedInt32Array([vx.chunk_at(c), (c.y & 15) * 256 + (c.z & 15) * 16 + (c.x & 15), id])

## Messages a hostile or lagging server could send.
func _stale() -> void:
	await _until(_in_game, 30.0)
	await get_tree().create_timer(2.0).timeout
	var w := Game.world
	var vx := w.voxels
	var sess := w.session
	_check(sess > 0, "the client world knows its session number (%d)" % sess)
	var c := Vector3i(60, 40, 60)
	var before := vx.get_block(c)
	vx._cl_block_setw([1, _edit(vx, c, 5), sess - 1])
	_check(vx.get_block(c) == before, "BLOCK_SETW of an old session is dropped")
	vx._cl_block_setw([1, _edit(vx, c, 5), sess])
	_check(vx.get_block(c) == 5, "BLOCK_SETW of this session is applied")
	var acks := vx._ack_due
	vx._cl_chunk([0, PackedByteArray(), sess - 1])
	_check(vx._ack_due == acks, "CHUNK of an old session is dropped")
	var entry := [99999, 0, Transform3D(Basis(), Vector3(60, 41, 60)), 0, false, 0, 0, Vector3.ZERO, ""]
	w.props._cl_add([false, [entry], sess - 1])
	_check(not w.props.props.has(99999), "prop ADD of an old session is dropped")
	w.props._cl_add([false, [entry], sess])
	_check(w.props.props.has(99999), "prop ADD of this session is applied")
	w.props._cl_del([99999, false, sess - 1])
	_check(w.props.props.has(99999), "prop DEL of an old session is dropped")
	w.props._cl_del([99999, false, sess])
	_check(not w.props.props.has(99999), "prop DEL of this session is applied")
	# one message with 2000 entries must not stall the client or create 2000 views
	var list := []
	for i in 2000: list.append([i + 1, i % 5, Vector3(60 + i % 40, 20, 60 + (i / 40) % 40), 0.0])
	var t0 := Time.get_ticks_msec()
	w.npcs._cl_add([list])
	var ms := Time.get_ticks_msec() - t0
	_check(w.npcs._views.size() <= NpcManager.MAX_NPCS and ms < 3000, "2000 NPC entries: %d views, %d ms" % [w.npcs._views.size(), ms])
	var loot := []
	for i in 1000: loot.append([i + 1, "ammo:light", 5, Vector3(60, 41, 60), Vector3(60, 41, 60)])
	w.items._cl_add([true, loot])
	_check(w.items._loot.size() <= ItemManager.MAX_LOOT and w.items._loot.size() <= 60, "1000 loot entries in one message: %d kept" % w.items._loot.size())

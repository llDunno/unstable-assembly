extends Node
## A BLOCK_DENY that was sent in an earlier session and arrives after the new world exists must not touch the new world (tests/q2_stale_deny.sh).
## Server: a cell is dug out in session 1 (the client has it as air), the session changes (the fresh map has the block again), then the server sends the
## late answer of the old session. The client must still hold the block; a deny of the current session must still be applied.
## Dedicated server: ./gd run -- --server --port=P --no-save --map=flatgrass --test=res://tests/q2_stale_deny.gd ; client: --no-ui --connect=127.0.0.1:P --test=...
const ASK := 628       ## S->C [cell] (test-only message id)
const REPORT := 629    ## C->S [block id the client holds at the cell]
var _fails := 0
var _answer := -999
var _cell := Vector3i(30, 15, 30)

func _check(ok: bool, what: String) -> void:
	print("[q2_deny] ", "ok   " if ok else "FAIL ", what)
	if not ok: _fails += 1

func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func() -> void: print("[q2_deny] FAIL timeout"); get_tree().quit(1))
	if Config.is_dedicated():
		Net.on_server(REPORT, func(_peer: int, d: Array) -> void: _answer = d[0], [Proto.I], 20.0)
		_server.call_deferred()
	else:
		Net.on_client(ASK, func(d: Array) -> void:
			var c: Vector3i = d[0]
			Net.to_server(REPORT, [Game.world.voxels.get_block(c)], Proto.CH_WORLD))
		Game.session_ended.connect(func(_r: String) -> void: get_tree().quit(0))   # the server is done

func _ask(peer: int) -> int:
	_answer = -999
	Net.send(peer, ASK, [_cell])
	var t0 := Time.get_ticks_msec()
	while _answer == -999 and Time.get_ticks_msec() - t0 < 4000: await get_tree().process_frame
	return _answer

func _player_ready() -> PlayerInfo:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 30000:
		for p: PlayerInfo in Game.players.values(): if p.ready and Game.world != null and Game.world.voxels != null and p.id in Net.peers(): return p
		await get_tree().process_frame
	return null

func _server() -> void:
	var p := await _player_ready()
	_check(p != null, "a client is in the game")
	if p == null: get_tree().quit(1); return
	var v := Game.world.voxels
	for y in range(40, 0, -1): if BlockTable.solid[v.get_block(Vector3i(_cell.x, y, _cell.z))] == 1: _cell.y = y; break
	var solid := v.get_block(_cell)
	_check(solid != 0, "a solid block to dig out at %s" % _cell)
	var s1 := Game.session_number()
	v.set_block(_cell, 0, 0)
	await get_tree().create_timer(1.0).timeout
	_check(await _ask(p.id) == 0, "session %d: the client sees the cell dug out" % s1)
	Game.change_session(Game.map_id, Game.mode_id)
	_check(Game.session_number() == s1 + 1, "session %d started" % Game.session_number())
	p = await _player_ready()
	_check(p != null, "the client is back in the game")
	if p == null: get_tree().quit(1); return
	await get_tree().create_timer(1.5).timeout
	v = Game.world.voxels
	var there := await _ask(p.id)
	_check(v.get_block(_cell) == solid and there == solid, "the new world has the block again on both sides (server %s, client %s)" % [Registry.block(v.get_block(_cell)).name, Registry.block(there).name])
	Net.send(p.id, Proto.BLOCK_DENY, [_cell, 0, s1], Proto.CH_WORLD)   # the old session's answer, late
	await get_tree().create_timer(1.0).timeout
	var held := await _ask(p.id)
	_check(held == solid, "a deny of the old session is ignored (client holds %s)" % Registry.block(held).name)
	Net.send(p.id, Proto.BLOCK_DENY, [_cell, 0, Game.session_number()], Proto.CH_WORLD)   # one of this session still works
	await get_tree().create_timer(1.0).timeout
	_check(await _ask(p.id) == 0, "a deny of the current session is applied")
	print("[q2_deny] ", "PASS" if _fails == 0 else "FAIL")
	get_tree().quit(0 if _fails == 0 else 1)

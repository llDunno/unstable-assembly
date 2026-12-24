extends Node
## The comfort layer over the network: a dedicated server, a client and a late client. The server fixes the hour (23:00); the client
## sits down (emote), builds four blocks by hand and the server puts them back with a rollback; the late client, who joins after that,
## must see the same hour (and a night sky), the held sit pose of the first client and no blocks. Run through tests/g2_net.sh.
## --role=server | client | late
var role := "server"
var _done := false
var _a := 0
var _stage := 0
var _server_fp := ""
var _left := 0

func _ready() -> void:
	role = str(Config.args.get("role", "server"))
	get_tree().create_timer(58.0).timeout.connect(func(): _finish(false, "timeout"))
	if role == "server":
		Game.player_changed.connect(_on_player)
		Game.player_removed.connect(func(_p): _left += 1; if _left >= 2 and not _done: _finish(_server_fp != "", "both clients left"))
	else:
		Game.session_ready.connect(func(): _client.call_deferred())
		Game.session_ended.connect(func(r): _finish(false, "session ended: " + r))

func _say(msg: String) -> void: print("[g2_net:", role, "] ", msg)

func _wait(cond: Callable, secs: float) -> bool:
	var t := 0.0
	while t < secs:
		if cond.call(): return true
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	return false

func _above(w: World) -> int:
	var n := 0
	for x in range(40, 91): for z in range(40, 91): for y in range(1, 4): if w.voxels.get_block(Vector3i(x, y, z)) != 0: n += 1
	return n

## peer -> emote id of everybody who plays one, as this role sees it (the server: what it relays; a client: what the avatars show).
func _emotes(w: World) -> Dictionary:
	var out := {}
	if Net.is_server():
		for peer: int in w.players._sp:
			var id := Emotes.of_flags((w.players._sp[peer] as ServerPlayer).extra)
			if id != 0: out[peer] = id
	else:
		for peer: int in w.players._remotes:
			var r: RemotePlayer = w.players._remotes[peer]
			if r.avatar != null and r.avatar._emote_id != 0: out[peer] = r.avatar._emote_id
		if w.players.local != null and w.players.local.emote != 0: out[Net.my_id()] = w.players.local.emote
	return out

func _fp(w: World) -> String:
	var held := []
	var all := _emotes(w)
	for peer: int in all: held.append("%d:%d" % [peer, all[peer]])
	held.sort()
	return "hour=%.1f held=%s above=%d" % [w.ping.clock.hour, ",".join(held), _above(w)]

# --- server ----------------------------------------------------------------------------------------------

func _on_player(p: PlayerInfo) -> void:
	if not p.ready or _stage != 0 or p.id == 1: return
	_stage = 1; _a = p.id
	var w := Game.world
	for x in range(40, 91): for z in range(40, 91): w.voxels.set_block(Vector3i(x, 0, z), Registry.block_id("stone"))
	w.ping.clock.set_hour(23.0)
	_say("floor built, hour 23 for " + p.name)
	_server_run.call_deferred()

func _server_run() -> void:
	var w := Game.world
	var got := await _wait(func() -> bool: return _emotes(w).get(_a, -1) == 7 and w.ping.journal.entries.filter(func(e: Array) -> bool: return int(e[4]) == _a and int(e[5]) == EditLog.CAUSE_HAND).size() >= 4, 25.0)
	_say("client sat and built: %s, journal %d entries" % [got, w.ping.journal.entries.size()])
	if not got: _finish(false, "the client never sat and built"); return
	await get_tree().create_timer(1.5).timeout
	var plan := w.ping.journal.rollback(_a, 5.0)
	_say("rollback plan: %d cells, %d blocked" % [plan.cells.size(), plan.blocked])
	var res: Array = await w.ping.journal.done
	_say("rolled back %d, skipped %d" % [res[0], res[1]])
	_stage = 2
	# the late client joins now (the shell starts it); wait for it, give it time to settle, then freeze the picture
	var late := await _wait(func() -> bool: return Game.players.values().filter(func(q: PlayerInfo) -> bool: return q.ready).size() >= 2, 40.0)
	await get_tree().create_timer(5.0).timeout
	_stage = 3
	_server_fp = _fp(w)
	_say("late joined: %s; fingerprint %s" % [late, _server_fp])
	print("[g2_net:server] FINGERPRINT ", _server_fp)

# --- clients ---------------------------------------------------------------------------------------------

func _client() -> void:
	var w := Game.world
	var me := Net.my_id()
	var ok := await _wait(func() -> bool: return is_equal_approx(w.ping.clock.hour, 23.0), 12.0)
	_say("hour arrived: %s (%.1f)" % [ok, w.ping.clock.hour])
	if not ok: _finish(false, "no hour"); return
	var gfx := w.get_node_or_null("Gfx") as GfxEnv
	var night := await _wait(func() -> bool: return gfx != null and gfx.sun.light_energy < 0.05, 8.0)
	print("[g2_net:", role, "] NIGHT ", night)
	if role == "late":
		await get_tree().create_timer(3.0).timeout
		var held_ok := await _wait(func() -> bool: return _emotes(w).size() == 1 and _emotes(w).values()[0] == 7, 15.0)
		_say("held pose of the first client seen: %s %s" % [held_ok, str(_emotes(w))])
		var rp := w.players.node_of(_emotes(w).keys()[0]) as RemotePlayer if not _emotes(w).is_empty() else null
		var sits := await _wait(func() -> bool: return rp != null and is_instance_valid(rp.avatar) and rp.avatar._emote_id == 7, 8.0) if rp != null else false
		print("[g2_net:late] SITS ", sits)
		await get_tree().create_timer(2.0).timeout
		var fp := _fp(w)
		print("[g2_net:late] FINGERPRINT ", fp)
		_finish(night and held_ok and sits, "late client done")
		return
	# the first client sits, builds four blocks, sees them go
	await _wait(func() -> bool: return w.players.local != null and w.players.local.is_on_floor(), 15.0)
	await get_tree().create_timer(1.0).timeout
	w.players.local.set_emote(7)
	var sat := await _wait(func() -> bool: return _emotes(w).get(me, -1) == 7, 8.0)
	_say("sitting: %s" % sat)
	var feet := w.players.local.global_position
	var base := Vector3i(floori(feet.x) + 2, floori(feet.y + 0.1), floori(feet.z))
	var stone := Registry.block_id("stone")
	var cells: Array[Vector3i] = []
	for i in 4: cells.append(base + Vector3i(0, 0, i - 1))
	for c in cells:
		w.voxels.request_block(c, stone)
		await get_tree().create_timer(0.15).timeout
	var built := await _wait(func() -> bool: return cells.all(func(c: Vector3i) -> bool: return w.voxels.get_block(c) == stone), 8.0)
	_say("built four blocks at %s: %s" % [str(base), built])
	var gone := await _wait(func() -> bool: return cells.all(func(c: Vector3i) -> bool: return w.voxels.get_block(c) == 0), 25.0)
	_say("the server rolled them back: %s" % gone)
	var held: bool = _emotes(w).get(me, -1) == 7
	await _wait(func() -> bool: return Game.players.values().filter(func(q: PlayerInfo) -> bool: return q.ready).size() >= 2, 40.0)   # the late client joins meanwhile
	await get_tree().create_timer(9.0).timeout
	var fp := _fp(w)
	print("[g2_net:client] FINGERPRINT ", fp)
	_finish(sat and built and gone and held and night, "client done")

func _finish(ok: bool, why: String) -> void:
	if _done: return
	_done = true
	_say("%s: %s" % ["PASS" if ok else "FAIL", why])
	get_tree().quit(0 if ok else 1)

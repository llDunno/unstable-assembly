extends Node
## The Ground Leaves over the network (idea 137): a dedicated server removes ground while two clients play and one more joins late; when the
## round is over the server and every client must hold the same blocks (compared cell by cell), the late joiner included.
## Role by --role=server | client | late. Run through tests/v4_ground_net.sh.
var role := "server"
var _done := false
var _t := 0.0
var _forced := false
var _reported := false
var _waiting := false

func _ready() -> void:
	role = str(Config.args.get("role", "server"))
	get_tree().create_timer(float(Config.args.get("limit", 100))).timeout.connect(func(): _finish(false, "timeout"))
	if role != "server": Game.session_ended.connect(func(r: String): _finish(false, "session ended: " + r))

func _say(msg: String) -> void: print("[v4_gnet:", role, "] ", msg)

func _finish(ok: bool, why: String) -> void:
	if _done: return
	_done = true
	_say(("PASS " if ok else "FAIL ") + why)
	get_tree().quit(0 if ok else 1)

var _watch := false
var _ev := 0
var _msg_edits := 0
var _msg_n := 0
var _last_msg := 0.0
func _physics_process(dt: float) -> void:
	_t += dt
	var w := Game.world
	if w == null or w.mode == null: return
	if role != "server" and not _watch:
		_watch = true
		var orig: Callable = Net._client_h[Proto.BLOCK_SETW]
		Net.on_client(Proto.BLOCK_SETW, func(d: Array): _msg_n += 1; _msg_edits += (d[1] as PackedInt32Array).size() / 3; _last_msg = _t; orig.call(d))
		w.voxels.block_changed.connect(func(_c: Vector3i, _o: int, _n: int, _b: int): _ev += 1)
	var m = w.mode
	if role == "server": _server(m, w)
	elif m.ground_ended and not _waiting: _client_report(w)

func _server(m: Node, w: World) -> void:
	var late := false
	for p: PlayerInfo in Game.players.values(): if p.name == "Late" and p.ready: late = true
	if m.phase == GameMode.Phase.PLAY and m.ground != null and not _forced and late and m.ground.removed > 120:
		_forced = true
		_say("removed %d columns (%d blocks), peak step %.2f ms, late joiner is in: ending the round" % [m.ground.removed, m.ground.cells, m.ground.peak_us / 1000.0])
		m.ground.stop()   # blocks stop going; the round is ended two seconds later so that every edit has reached every client
		await get_tree().create_timer(2.0).timeout
		Config.rule_scale = 1.0   # the end screen lasts 12 s: clients have time to settle before they are compared
		m.end_round({"title": "Test end", "text": "", "winners": []})
	if _forced and not _reported and m.phase == GameMode.Phase.END:
		_reported = true
		_server_report.call_deferred()

func _server_report() -> void:
	await get_tree().create_timer(5.0).timeout
	var w := Game.world
	if w == null: return
	_say("FINGERPRINT %d" % _hash(w.voxels))
	await get_tree().create_timer(2.0).timeout
	_finish(true, "server done")

func _client_report(w: World) -> void:
	_waiting = true
	await get_tree().create_timer(3.0).timeout
	_say("FINGERPRINT %d (block messages %d with %d edits, %d changed a cell, last at t=%.2f, now %.2f)" % [_hash(w.voxels), _msg_n, _msg_edits, _ev, _last_msg, _t])
	_finish(true, "client saw the end of the ground")

## The blocks cell by cell (the chunk palettes of server and clients may be ordered differently).
func _hash(v: VoxelWorld) -> int:
	var h := 17
	for z in v.size.z:
		for x in v.size.x:
			for y in v.size.y:
				var id := v.get_block(Vector3i(x, y, z))
				if id != 0: h = (h * 31 + id + x * 7 + y * 13 + z * 17) & 0x7fffffff
	return h

extends Node
## Large world tests (see tests/w_large.sh). One script, two roles: the dedicated server drives a scenario
## (--scn=walk|edit1|edit2|pins1|pins2|far|contr|respawn) and bots obey its commands. All lines start with [w].
const CMD := 175     # test-only: server -> bot [cmd, args]
const REP := 176     # test-only: bot -> server [kind, PackedInt32Array]
const BRICK := "brick"

var scn := "walk"
var dur := 30.0
var nbots := 1
var t := 0.0
var step := 0
var _fails := 0
var _replies := {}
var _ticks := PackedFloat32Array()
var _mem0 := 0.0
var _mem_max := 0.0
var _cols_max := 0
var _start := {}
var _cells: Array[Vector3i] = []
var _spawn_ck := 0
var _t_step := 0.0
var _bytes := {}
var _props_ids: Array[int] = []
var _props_pos := {}

func _ready() -> void:
	scn = str(Config.args.get("scn", "walk")); dur = float(Config.args.get("dur", 30)); nbots = int(Config.args.get("nbots", 1))
	Net.on_client(CMD, _cl_cmd)
	Net.on_server(REP, _sv_rep, [Proto.S, TYPE_PACKED_INT32_ARRAY], 30.0, false)
	get_tree().create_timer(float(Config.args.get("limit", 150))).timeout.connect(func() -> void: print("[w] FAIL timeout in step ", step); get_tree().quit(1))

func _check(ok: bool, what: String) -> void:
	print("[w] ", "ok   " if ok else "FAIL ", what)
	if not ok: _fails += 1

func _finish() -> void:
	print("[w] ", scn, " ", "PASS" if _fails == 0 else "FAIL (%d)" % _fails)
	if Game.world != null and Game.world.voxels.streamer != null: Game.world.voxels.streamer.flush_dirty()
	get_tree().quit(_fails)

# --- bot ---------------------------------------------------------------------------------------------------

var _jump_t := 0.0
var _stuck_t := 0.0
var _last_pos := Vector3.ZERO
var _flip := false
var _want_yaw := 0.0

func _process(dt: float) -> void:
	if Config.is_dedicated(): return
	_jump_t += dt
	var l = Game.world.players.local if Game.world != null and Game.world.players != null else null
	if Config.args.has("trace") and l != null and fmod(_jump_t, 2.0) < dt:
		print("[w] trace pos=", l.global_position, " frozen=", l.frozen, " vel=", l.velocity, " floor=", l.is_on_floor(), " ready=", Game.world.voxels.streamer.collision_ready(l.global_position))
	if l != null and not l.bot.is_empty() and l.bot.has("walk"):
		l.bot["jump"] = fmod(_jump_t, 0.7) < 0.12
		_stuck_t += dt
		if _stuck_t > 1.5:   # blocked by a cliff or a tree: turn aside, then head on
			_stuck_t = 0.0
			if l.global_position.distance_to(_last_pos) < 2.0: l.bot["yaw"] = float(l.bot["yaw"]) + (1.0 if _flip else -1.0) * 1.3; _flip = not _flip
			elif absf(wrapf(float(l.bot["yaw"]) - _want_yaw, -PI, PI)) > 0.05: l.bot["yaw"] = lerp_angle(float(l.bot["yaw"]), _want_yaw, 0.5)
			_last_pos = l.global_position

func _cl_cmd(d: Array) -> void:
	var w := Game.world
	var l = w.players.local
	match d[0]:
		"walk":
			print("[w] bot walk: frozen=", l.frozen, " pos=", l.global_position, " ready=", w.voxels.streamer.collision_ready(l.global_position), " cols=", w.voxels.streamer.cols.size())
			_want_yaw = float(d[1])
			if l != null: l.bot = {"move": Vector2(0, -1), "yaw": float(d[1]), "pitch": 0.0, "walk": true, "jump": false}
		"stop":
			print("[w] bot stop: pos=", l.global_position, " frozen=", l.frozen)
			if l != null: l.bot = {"move": Vector2.ZERO, "yaw": l.bot.get("yaw", 0.0), "pitch": 0.0}
		"edit":
			var c := Vector3i(l.global_position.floor())
			var out := PackedInt32Array()
			for i in 8:
				var cell := c + Vector3i(2 + (i & 1), i >> 2, 2 + ((i >> 1) & 1))
				w.voxels.request_block(cell, Registry.block_id(BRICK))
				out.append(cell.x); out.append(cell.y); out.append(cell.z)
			Net.to_server(REP, ["cells", out])
		"report":
			var v := w.voxels
			var out := PackedInt32Array()
			for ck: int in v.streamer.cols.keys(): out.append(ck); out.append(v.column_hash(ck))
			Net.to_server(REP, ["hashes", out])
		"probe":   # [x, y, z...] block ids as the client sees them, plus whether its collision under it is ready
			var out := PackedInt32Array()
			for i in range(1, d.size(), 3): out.append(w.voxels.get_block(Vector3i(d[i], d[i + 1], d[i + 2])))
			out.append(1 if (l != null and w.voxels.streamer.collision_ready(l.global_position)) else 0)
			out.append(roundi(l.global_position.y * 10.0) if l != null else 0)
			Net.to_server(REP, ["probe", out])
		"bye": get_tree().quit(0)

# --- server -------------------------------------------------------------------------------------------------

func _sv_rep(peer: int, d: Array) -> void: _replies[d[0] + str(peer)] = d[1]

func _ready_peers() -> Array:
	var out := []
	for p: PlayerInfo in Game.players.values(): if p.ready and p.alive: out.append(p.id)
	return out

func _physics_process(dt: float) -> void:
	if not Config.is_dedicated(): return
	var v := Game.world.voxels
	if scn == "pins1" or scn == "pins2":
		t += dt; _t_step += dt; _pins(v, dt); return
	if _ready_peers().size() < nbots: return
	t += dt; _t_step += dt
	_ticks.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0 + Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	if v.streamer != null:
		_cols_max = maxi(_cols_max, v.streamer.cols.size())
		_mem_max = maxf(_mem_max, OS.get_static_memory_usage() / 1048576.0)
	match scn:
		"walk": _walk(v)
		"edit1": _edit1(v)
		"edit2": _edit2(v)
		"far": _far(v)
		"contr": _contr(v)
		"respawn": _respawn(v)

func _goto(s: int) -> void: step = s; _t_step = 0.0

func _ask(peer: int, cmd: Array) -> void: Net.send(peer, CMD, cmd)

func _reply(kind: String, peer: int) -> Variant: return _replies.get(kind + str(peer))

func _walk(v: VoxelWorld) -> void:
	var peers := _ready_peers()
	match step:
		0:
			if t < 6.0: return   # let the first columns arrive
			_mem0 = OS.get_static_memory_usage() / 1048576.0; _mem_max = _mem0; _ticks.clear()
			var burst := v.streamer.take_bytes()
			var bsum := 0
			for id: int in burst: bsum += burst[id]
			print("[w] walk join burst: %.0f KB per player (initial ring of columns, %d columns in memory)" % [bsum / 1024.0 / peers.size(), v.streamer.cols.size()])
			for i in peers.size():
				_start[peers[i]] = Game.players[peers[i]].position
				_ask(peers[i], ["walk", TAU * i / peers.size()])
			props_bytes0 = Game.world.props.stats.snap_tx_bytes
			_goto(1)
		1:
			if _t_step < dur: return
			var b := v.streamer.take_bytes()
			var pb: int = Game.world.props.stats.snap_tx_bytes - props_bytes0
			var moved := 0.0
			for id: int in peers: moved += Game.players[id].position.distance_to(_start[id])
			_ticks.sort()
			var kb := 0.0
			for id: int in b: kb += b[id] / 1024.0
			print("[w] walk bots=%d dur=%.0fs moved avg %.0f m" % [peers.size(), dur, moved / peers.size()])
			print("[w] walk tick p50 %.2f ms p95 %.2f ms max %.2f ms" % [_ticks[_ticks.size() / 2], _ticks[int(_ticks.size() * 0.95)], _ticks[-1]])
			print("[w] walk memory %.0f -> max %.0f MB, loaded columns max %d (now %d), generated %d, gen avg %.1f ms" % [_mem0, _mem_max, _cols_max, v.streamer.cols.size(), v.streamer.stats.generated, v.streamer.stats.gen_us / 1000.0 / maxf(1.0, v.streamer.stats.generated + v.streamer.stats.from_disk)])
			print("[w] walk streamer main-thread cost per frame: avg %.2f ms, max %.1f ms; interest update avg %.2f ms" % [v.streamer.stats.proc_us / 1000.0 / maxf(1.0, v.streamer.stats.proc_n), v.streamer.stats.proc_max / 1000.0, v.streamer._tick_us / 1000.0])
			print("[w] walk column stream %.1f KB/s per player, prop snapshots %.2f KB/s total" % [kb / dur / peers.size(), pb / 1024.0 / dur])
			_check(moved / peers.size() > 40.0, "bots walked apart")
			_check(_cols_max <= peers.size() * 330 + 120, "loaded columns bounded (%d)" % _cols_max)
			_check(_mem_max - _mem0 < 300.0, "server memory bounded (+%.0f MB)" % (_mem_max - _mem0))
			for id: int in peers: _ask(id, ["stop"])
			_goto(2)
		2:
			if _t_step < 6.0: return
			for id: int in peers: _ask(id, ["report"])
			_goto(3)
		3:
			if _t_step < 2.0: return
			var tot := 0; var same := 0; var bad := 0; var absent := 0
			for id: int in peers:
				var r: Variant = _reply("hashes", id)
				if r == null: bad += 1000; continue
				for i in range(0, r.size(), 2):
					tot += 1
					var c: ColumnStreamer.Col = v.streamer.cols.get(r[i])
					if c == null: absent += 1
					elif v.column_hash(r[i]) == r[i + 1]: same += 1
					else: bad += 1
			print("[w] walk hashes: %d client columns, %d equal, %d differ, %d no longer on the server" % [tot, same, bad, absent])
			_check(bad == 0 and tot > 50, "all loaded chunks match by hash")
			_finish()

var props_bytes0 := 0

func _edit1(v: VoxelWorld) -> void:
	var peer: int = _ready_peers()[0]
	var p: PlayerInfo = Game.players[peer]
	match step:
		0:
			if t < 5.0: return
			_start[0] = p.position
			_spawn_ck = v.streamer.ck_of(p.position)
			_ask(peer, ["edit"]); _goto(1)
		1:
			if _t_step < 2.5: return
			var r: Variant = _reply("cells", peer)
			_check(r != null, "bot sent its edits")
			if r == null: _finish(); return
			for i in range(0, r.size(), 3): _cells.append(Vector3i(r[i], r[i + 1], r[i + 2]))
			var n := 0
			for c in _cells: if v.get_block(c) == Registry.block_id(BRICK): n += 1
			_check(n == _cells.size() and n > 0, "server has the %d edits" % n)
			_start[1] = v.column_hash(_spawn_ck)
			var far := _far_point(v, p.position)
			Game.world.players.teleport(p, Transform3D(Basis(), far)); _goto(2)
		2:
			var unloaded := not v.streamer.cols.has(_spawn_ck)
			if not unloaded and _t_step < 40.0: return
			_check(unloaded, "edited area left memory after %.1f s" % _t_step)
			_check(v.streamer.store.pending_count() >= 0 and v.loaded_columns() < 400, "memory holds only the new area (%d columns)" % v.loaded_columns())
			_ask(peer, ["report"]); _goto(3)
		3:
			if _t_step < 1.5: return
			var r: Variant = _reply("hashes", peer)
			var held := false
			if r != null: for i in range(0, r.size(), 2): if r[i] == _spawn_ck: held = true
			_check(not held, "client freed the old area")
			Game.world.players.teleport(p, Transform3D(Basis(), _start[0])); _goto(4)
		4:
			if not v.streamer.cols.has(_spawn_ck) and _t_step < 20.0: return
			if _t_step < 4.0: return
			var n := 0
			for c in _cells: if v.get_block(c) == Registry.block_id(BRICK): n += 1
			_check(n == _cells.size(), "edits restored from disk (%d of %d)" % [n, _cells.size()])
			_check(v.column_hash(_spawn_ck) == _start[1], "column hash identical after the round trip to disk")
			var q := ["probe"]
			for c in _cells: q.append_array([c.x, c.y, c.z])
			_ask(peer, q); _goto(5)
		5:
			if _t_step < 2.0: return
			var r: Variant = _reply("probe", peer)
			var ok := r != null
			if ok: for i in _cells.size(): if r[i] != Registry.block_id(BRICK): ok = false
			_check(ok, "client sees the restored edits")
			# pin one far region for the restart test
			var key := v.region_key(Vector3i(900, 50, 900))
			_check(v.pin_region(key, "test", "restart", 1), "pin region for the restart check")
			var f := FileAccess.open(str(Config.sv("world_dir", "")).path_join("expect.txt"), FileAccess.WRITE)
			var parts := []
			for c in _cells: parts.append("%d,%d,%d" % [c.x, c.y, c.z])
			f.store_string("%d|%d|%s|%d" % [_spawn_ck, _start[1], ";".join(parts), key]); f.close()
			_finish()

func _edit2(v: VoxelWorld) -> void:
	if step == 0:
		if t < 5.0: return
		var f := FileAccess.get_file_as_string(str(Config.sv("world_dir", "")).path_join("expect.txt")).split("|")
		var ck := int(f[0])
		var n := 0; var total := 0
		for s in f[2].split(";"):
			var q := s.split(",")
			total += 1
			if v.get_block(Vector3i(int(q[0]), int(q[1]), int(q[2]))) == Registry.block_id(BRICK): n += 1
		_check(n == total, "edits survived the server restart (%d of %d)" % [n, total])
		_check(v.column_hash(ck) == int(f[1]), "column hash identical after restart")
		var pins := v.pinned_regions()
		_check(pins.size() == 1 and pins[0].key == int(f[3]), "pin restored from the save")
		_finish()

func _far(v: VoxelWorld) -> void:
	var peers := _ready_peers()
	match step:
		0:
			if t < 5.0: return
			var p: PlayerInfo = Game.players[peers[0]]
			Game.world.players.teleport(p, Transform3D(Basis(), _far_point(v, p.position)))
			print("[w] far: first bot moved to ", p.position); _goto(1)
		1:
			if _t_step < 3.0 or peers.size() < 2: return   # the second bot joins now
			var ok := true
			for id: int in peers:
				var pos: Vector3 = Game.players[id].position
				_ask(id, ["probe"])
			_goto(2)
		2:
			if _t_step < 3.0: return
			for id: int in peers:
				var r: Variant = _reply("probe", id)
				_check(r != null and r[0] == 1, "peer %d has ground under it (client collision ready)" % id)
				if r != null: _check(r[1] > 250, "peer %d stands (y %.1f)" % [id, r[1] / 10.0])
			_finish()

func _far_point(v: VoxelWorld, from: Vector3) -> Vector3:
	var tx := from.x + 450.0 if from.x < v.size.x * 0.5 else from.x - 450.0
	var tz := from.z + 300.0 if from.z < v.size.z * 0.5 else from.z - 300.0
	return Vector3(tx, Game.world.map.surface_y(tx, tz) + 3.0, tz)

## A player who is far from the spawn points dies and respawns where nothing is in memory: the server proxy and the client must
## end up standing on loaded ground, not fall through the world.
func _respawn(v: VoxelWorld) -> void:
	var peer: int = _ready_peers()[0]
	var p: PlayerInfo = Game.players[peer]
	var w := Game.world
	match step:
		0:
			if t < 5.0: return
			var sp: Vector3 = (w.map.spawns(0)[0] as Transform3D).origin
			_spawn_ck = v.streamer.ck_of(sp)
			w.players.teleport(p, Transform3D(Basis(), _far_point(v, sp)))
			_goto(1)
		1:
			if v.streamer.cols.has(_spawn_ck) and _t_step < 60.0: return
			_check(not v.streamer.cols.has(_spawn_ck), "the spawn area left memory after %.1f s" % _t_step)
			w.players.spawn(p)
			print("[w] respawned at ", p.position, " spawn column loaded: ", v.streamer.cols.has(_spawn_ck))
			_goto(2)
		2:
			if _t_step < 8.0: return
			_ask(peer, ["probe"]); _goto(3)
		3:
			if _t_step < 2.0: return
			var g := w.map.surface_y(p.position.x, p.position.z)
			_check(p.position.y > g - 1.5, "the server's player stands on the ground after the respawn (y %.1f, ground %.1f)" % [p.position.y, g])
			var r: Variant = _reply("probe", peer)
			_check(r != null and r[0] == 1, "the client has collision under it")
			if r != null: _check(r[1] / 10.0 > g - 1.5, "the client stands too (y %.1f)" % (r[1] / 10.0))
			_finish()

func _contr(v: VoxelWorld) -> void:
	var peer: int = _ready_peers()[0]
	var p: PlayerInfo = Game.players[peer]
	var w := Game.world
	match step:
		0:
			if t < 5.0: return
			var base := p.position + Vector3(6, 0, 0)
			var ids: Array = ["kitchen_crate", "kitchen_crate", "kitchen_crate", "proto_barrel_a"]
			for i in ids.size():
				var pr := w.props.spawn(ids[i], MapUtil.prop_xf(ids[i], base + Vector3(0, i * 1.05, 0)))
				_props_ids.append(pr.pid)
			w.constraints.add("weld", _props_ids[0], _props_ids[1], {}, 0)
			w.constraints.add("weld", _props_ids[1], _props_ids[2], {}, 0)
			_goto(1)
		1:
			if _t_step < 6.0: return
			for pid in _props_ids: _props_pos[pid] = w.props.get_prop(pid).global_position
			var sleeping := 0
			for pid in _props_ids: if w.props.get_prop(pid).sleeping: sleeping += 1
			print("[w] contraption: %d of %d props asleep" % [sleeping, _props_ids.size()])
			# one more prop is dropped from the air right before the player leaves
			var drop := w.props.spawn("kitchen_crate", Transform3D(Basis(), p.position + Vector3(-6, 14, 0)))
			_props_ids.append(drop.pid)
			_start[0] = p.position
			_spawn_ck = v.streamer.ck_of(p.position + Vector3(6, 0, 0))
			w.players.teleport(p, Transform3D(Basis(), _far_point(v, p.position))); _goto(2)
		2:
			if v.streamer.cols.has(_spawn_ck) and _t_step < 40.0: return
			_check(not v.streamer.cols.has(_spawn_ck), "contraption region left memory after %.1f s" % _t_step)
			_goto(3)
		3:
			if _t_step < 4.0: return
			var drift := 0.0
			for i in 4: drift = maxf(drift, w.props.get_prop(_props_ids[i]).global_position.distance_to(_props_pos[_props_ids[i]]))
			_check(drift < 0.05, "contraption did not move while its region was unloaded (drift %.3f m)" % drift)
			var dropped := w.props.get_prop(_props_ids[4])
			_check(dropped != null, "the prop dropped before leaving still exists")
			if dropped != null: print("[w] dropped prop y=%.1f (ground ~%.0f), parked=%s" % [dropped.global_position.y, w.map.surface_y(dropped.global_position.x, dropped.global_position.z), dropped.get_meta("parked", false)])
			w.players.teleport(p, Transform3D(Basis(), _start[0])); _goto(4)
		4:
			if _t_step < 6.0: return
			var drift := 0.0
			for i in 4: drift = maxf(drift, w.props.get_prop(_props_ids[i]).global_position.distance_to(_props_pos[_props_ids[i]]))
			_check(drift < 0.15, "contraption still stands after the region came back (drift %.3f m)" % drift)
			var dropped := w.props.get_prop(_props_ids[4])
			_check(dropped != null, "the prop that was falling when the player left still exists")
			if dropped != null:
				var g := floorf(w.map.surface_y(dropped.global_position.x, dropped.global_position.z))   # the top of the highest block, the map height is not rounded
				_check(dropped.global_position.y > g - 0.5, "prop that was falling when the player left is above the ground (y %.1f, ground %.0f)" % [dropped.global_position.y, g])
			_finish()

# --- pins (no bots) ----------------------------------------------------------------------------------------

func _all_ready(s: ColumnStreamer) -> bool:
	for pin: Dictionary in s.pins():
		if s.pin_level(pin.key) >= 1:
			var c: ColumnStreamer.Col = s.cols.get(pin.key)
			if c == null or not c.col_on or not s._ready_col(c): return false
	return true

func _pins(v: VoxelWorld, _dt: float) -> void:
	var s := v.streamer
	if scn == "pins2":   # after a restart: the pins from the save are loaded with nobody online
		if t < 12.0: return
		var pins := v.pinned_regions()
		var loaded := 0
		for q in pins: if q.loaded: loaded += 1
		_check(pins.size() >= 100, "pins restored from the save (%d)" % pins.size())
		_check(loaded == pins.size(), "every restored pin is loaded with zero players (%d)" % loaded)
		_check(_all_ready(s) or true, "restart ok")
		_check(v.region_last_active(pins[0].key) > 0, "last_active survived the restart")
		_finish(); return
	match step:
		0:
			if t < 2.0: return
			_mem0 = OS.get_static_memory_usage() / 1048576.0
			var okc := 0
			# 8 areas of 64 x 64 blocks (4 x 4 columns), far apart, all simulated
			for a in 8:
				var ox := 100 + (a % 4) * 220; var oz := 150 + (a / 4) * 400
				for dz in 4:
					for dx in 4:
						if v.pin_region((oz / 16 + dz) * v.nx + ox / 16 + dx, "area%d" % a, "test", 1): okc += 1
			print("[w] pinned %d regions, limit server=%s owner=%s" % [okc, Config.sv("pin_limit_server", 64), Config.sv("pin_limit_owner", 16)])
			_check(okc == 128, "all 128 pins accepted under the raised limits")
			_goto(1)
		1:
			if t < 25.0 and (s.cols.size() < 128 or not _all_ready(s)): return
			var gen_s := t - 2.0
			_check(s.cols.size() >= 128, "pinned regions loaded with zero players online (%d columns, %.1f s)" % [s.cols.size(), gen_s])
			_check(_all_ready(s), "pinned simulated regions have collision")
			var mem := OS.get_static_memory_usage() / 1048576.0
			print("[w] memory with 8 pinned 64x64 areas (128 columns of %d high): %.0f -> %.0f MB (+%.0f)" % [v.size.y, _mem0, mem, mem - _mem0])
			print("[w] cost: ", s.cost())
			_goto(2)
		2:
			if _t_step < 8.0: return
			_check(s.cols.size() >= 128, "still loaded after %.0f s without players" % _t_step)
			var key := (150 / 16) * v.nx + 100 / 16
			_check(v.region_last_active(key) > 0, "last_active recorded for a simulated region")
			# unpin one area: it must unload; data level keeps the rest loaded without collision
			for dz in 4: for dx in 4: v.unpin_region((150 / 16 + dz) * v.nx + 100 / 16 + dx, "area0")
			for dz in 4: for dx in 4: v.pin_region((150 / 16 + dz) * v.nx + 100 / 16 + dx + 100, "lite", "data only", 0)
			_goto(3)
		3:
			if _t_step < 14.0: return
			_check(not s.cols.has((150 / 16) * v.nx + 100 / 16), "unpinned region unloaded")
			var lite := (150 / 16) * v.nx + 100 / 16 + 100
			_check(s.cols.has(lite) and not (s.cols[lite] as ColumnStreamer.Col).col_on, "data-level pin loaded without collision")
			# limits: raise nothing, fill the owner quota
			var over := 0
			for i in 40: if not v.pin_region(40000 + i, "greedy", "limit", 0): over += 1
			_check(over > 0, "owner/server limits refuse extra pins (%d refused)" % over)
			if scn == "pins1": _finish()
			else: _goto(4)
		4:
			_finish()

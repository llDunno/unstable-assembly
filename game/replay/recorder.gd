class_name ReplayRecorder
extends Node
## OWNER H. Keeps the last 45 to 60 s of what this client already knows: it samples the local copy of the world at
## 30 Hz (players, props, vehicles, camera), logs block, prop, constraint and player changes as they happen, and taps the
## client message handlers for effects and sounds. No GPU read-back, no extra network traffic. Chat is never touched.
## Works the same for a remote client and for a listen host.
signal key_added
signal sampled(t: float)   ## after every frame (tests compare the world with the recording here)
const SAMPLE_DT := 1.0 / ReplayMsg.HZ
const POS_EPS := 0.004
const ROT_DOT := 0.999995

var allow := true                      ## server setting allow_recording; false = nothing is kept
var running := false
var stats := {"samples": 0, "total_us": 0, "max_us": 0, "key_us": 0, "frame_bytes": 0}
var _world: World
var _t_base := 0
var _acc := 0.0
var _keys: Array[Dictionary] = []
var _times := PackedFloat64Array()
var _frames: Array[PackedByteArray] = []
var _events: Array = []
var _last_xf := {}                     ## pid -> Transform3D
var _last_q := {}                      ## pid -> Quaternion
var _tint := {}                        ## pid -> int
var _cons := {}                        ## cid -> true
var _looks := {}                 ## peer -> [outfit bytes, team colour], see _note_look
var _pinfo := {}                       ## peer -> Array (see _info_of)
var _blk := PackedInt32Array()
var _blk_wide := false                 ## the batch in _blk holds (cell, id) pairs, for block ids above 255
var _blk_t := 0.0
var _next_key := 0.0
var _taps := {}                        ## msg -> Callable installed in Net
var _n := 0
var _stride := 1                       ## props are written every _stride-th frame

func now() -> float: return (Time.get_ticks_usec() - _t_base) / 1000000.0

## Begin recording the given world. Safe to call again for a new world (the old buffer is dropped).
func start(w: World) -> void:
	stop()
	_world = w
	if not allow or Net.is_dedicated(): return
	if w.voxels.streaming: return   # replays keep whole 128 x 48 x 128 keyframes: not offered in streamed large worlds
	_t_base = Time.get_ticks_usec(); _acc = 0.0; _next_key = 0.0; running = true
	stats = {"samples": 0, "total_us": 0, "max_us": 0, "key_us": 0, "frame_bytes": 0}
	w.voxels.block_changed.connect(_on_block)
	w.props.prop_added.connect(_on_prop_added)
	w.props.prop_removed.connect(_on_prop_removed)
	_install_taps()

func stop() -> void:
	running = false
	if _world != null and is_instance_valid(_world):
		if _world.voxels and _world.voxels.block_changed.is_connected(_on_block): _world.voxels.block_changed.disconnect(_on_block)
		if _world.props and _world.props.prop_added.is_connected(_on_prop_added): _world.props.prop_added.disconnect(_on_prop_added)
		if _world.props and _world.props.prop_removed.is_connected(_on_prop_removed): _world.props.prop_removed.disconnect(_on_prop_removed)
	_world = null
	clear()

func clear() -> void:
	_keys.clear(); _times = PackedFloat64Array(); _frames.clear(); _events.clear()
	_last_xf.clear(); _last_q.clear(); _tint.clear(); _cons.clear(); _pinfo.clear(); _blk = PackedInt32Array()

func buffered_seconds() -> float:
	return _times[_times.size() - 1] - _keys[0].t if not _keys.is_empty() and _times.size() > 0 else 0.0

func memory_bytes() -> int:
	var n := 0
	for f in _frames: n += f.size()
	for k in _keys:
		for c: PackedByteArray in k.chunks: n += c.size()
		n += (k.props as Array).size() * 120 + (k.cons as Array).size() * 200
	return n + _events.size() * 150 + _times.size() * 8

# --- taps on the client message handlers ---------------------------------------------------------------------------------
func _install_taps() -> void:
	for msg: int in [PMsg.FX, PMsg.SHOT_FX, PMsg.DEATH, PropNet.FX, EMsg.SFX, NpcManager.ADD, NpcManager.SNAP, NpcManager.DEAD, NpcManager.EVT,
			ItemManager.LOOT_ADD, ItemManager.LOOT_DEL, WeaponNet.PROJ_ADD, WeaponNet.PROJ_END, WeaponNet.SWING]:
		var cur: Variant = Net._client_h.get(msg)
		if cur == null or cur == _taps.get(msg): continue
		var orig: Callable = cur
		var tap := func(d: Array) -> void:
			_on_msg(msg, d)
			if orig.is_valid(): orig.call(d)
		_taps[msg] = tap
		Net._client_h[msg] = tap

func _on_msg(msg: int, d: Array) -> void:
	if not running: return
	match msg:
		PMsg.FX: _ev("fx", [d[0], d[1], d[2]])
		PMsg.SHOT_FX: _ev("shot", [d[0], d[1], d[2], d[3]])
		PMsg.DEATH: _ev("death", [d[0], d[1], d[2]])
		PropNet.FX: _ev("pfx", [d[0], d[1], d[2]])
		EMsg.SFX: _ev("sfx", [d[0], d[1]])
		NpcManager.ADD:
			for e: Array in d[0]: _ev("zadd", [e[0], e[1], e[2], e[3]])
		NpcManager.SNAP: _ev("zsnap", [d[0]])
		NpcManager.DEAD: _ev("zdead", [d[0], d[2]])
		NpcManager.EVT: _ev("zevt", [d[0], d[1]])
		ItemManager.LOOT_ADD:
			for e: Array in d[1]: _ev("ladd", [e[0], e[1], e[3]])
		ItemManager.LOOT_DEL: _ev("ldel", [d[0]])
		WeaponNet.PROJ_ADD:
			var def := WeaponNet.def_of(d[1])
			var thrown: bool = def.get("type", "") == "thrown"
			_ev("jadd", [d[0], d[2], d[3], thrown, WeaponNet.GRAVITY_GRENADE if thrown else float(def.get("grav", 6.0))])
		WeaponNet.PROJ_END: _ev("jend", [d[0], d[1]])
		WeaponNet.SWING: _ev("swing", [d[0], d[2] if d.size() > 2 else false])

func _ev(kind: String, args: Array) -> void:
	_events.append([now(), kind] + args)

## Your own shots: the server never sends your own SHOT_FX back, so the weapon handler reports them here
## (same fields as SHOT_FX: [shooter, end, weapon id, impact normal]).
func local_shot(end: Vector3, wid: int, normal: Vector3) -> void:
	if running: _ev("shot", [Net.my_id(), end, wid, normal])

## Called by the hub when the server reports a highlight.
func mark(kind: String, score: int, text: String, pos: Vector3) -> void:
	if running: _ev("hl", [kind, score, text, pos])

# --- change logs --------------------------------------------------------------------------------------------------------
func _on_block(c: Vector3i, _old: int, new_id: int, _by: int) -> void:
	if not running: return
	var wide := new_id > 255
	if wide != _blk_wide: _flush_blocks()
	if _blk.is_empty(): _blk_t = now()
	_blk_wide = wide
	var cell := (c.y * 128 + c.z) * 128 + c.x
	if wide: _blk.append(cell); _blk.append(new_id)   # a batch of wide ids holds (cell, id) pairs
	else: _blk.append((cell << 8) | new_id)

func _flush_blocks() -> void:
	if _blk.is_empty(): return
	_events.append([_blk_t, "blkw" if _blk_wide else "blk", _blk]); _blk = PackedInt32Array()

func _on_prop_added(p: Prop) -> void:
	if not running or _last_xf.has(p.pid): return
	var xf := p.global_transform
	_last_xf[p.pid] = xf; _last_q[p.pid] = xf.basis.get_rotation_quaternion(); _tint[p.pid] = p.tint
	_ev("padd", [p.pid, p.def_id, p.tint, xf.origin, _last_q[p.pid]])

func _on_prop_removed(p: Prop) -> void:
	if not running or not _last_xf.has(p.pid): return
	_last_xf.erase(p.pid); _last_q.erase(p.pid); _tint.erase(p.pid)
	_ev("pdel", [p.pid])

static func _info_of(p: PlayerInfo) -> Array: return [p.id, p.name, p.skin, p.team, p.disguise]

# --- sampling ---------------------------------------------------------------------------------------------------------
func _process(dt: float) -> void:
	if not running or _world == null or not is_instance_valid(_world): return
	_acc += dt
	if _acc < SAMPLE_DT: return
	_acc = fmod(_acc, SAMPLE_DT)
	var t0 := Time.get_ticks_usec()
	_sample()
	var us := Time.get_ticks_usec() - t0
	stats.samples += 1; stats.total_us += us; stats.max_us = maxi(stats.max_us, us)

func _sample() -> void:
	var t := now()
	var w := _world
	if w.players == null or w.props == null: return
	_flush_blocks()
	_track_infos(t)
	_track_cons(t)
	if _keys.is_empty() or t >= _next_key:
		var k0 := Time.get_ticks_usec()
		_make_key(t)
		stats.key_us = Time.get_ticks_usec() - k0
	# players
	var players := []
	var cam: Variant = null
	var fov := 80.0
	var local: LocalController = w.players.local
	var me := Net.my_id()
	if local != null and is_instance_valid(local) and local.is_inside_tree():
		var fl := local.body_flags()
		fl |= local._held_kind() << PMsg.HELD_SHIFT
		players.append({"id": me, "pos": local.global_position, "vel": local.velocity, "yaw": local._seat_yaw if local.seat != null else local.yaw, "pitch": local.pitch, "flags": fl})
		cam = local.cam.global_transform; fov = local.cam.fov
	for r: RemotePlayer in w.players._remotes.values():
		if is_instance_valid(r) and r.visible: players.append({"id": r.peer, "pos": r.pos, "vel": r.vel, "yaw": r.yaw, "pitch": r.avatar.aim_pitch if r.avatar else 0.0, "flags": r.flags})
	# props that moved since the last frame; with a lot of them moving, every 2nd or 3rd frame carries them (they are interpolated)
	var pb := StreamPeerBuffer.new()
	var n_props := 0
	_n += 1
	if _n % _stride == 0:
		for p: Prop in w.props.props.values():
			var xf := p.global_transform
			var last: Variant = _last_xf.get(p.pid)
			if last == null:
				_on_prop_added(p); continue
			if xf == last: continue
			var q := xf.basis.get_rotation_quaternion()
			if xf.origin.distance_squared_to((last as Transform3D).origin) < POS_EPS * POS_EPS and absf(q.dot(_last_q[p.pid])) > ROT_DOT: continue
			_last_xf[p.pid] = xf; _last_q[p.pid] = q
			ReplayData.put_prop(pb, p.pid, xf.origin, q)
			n_props += 1
			if _tint[p.pid] != p.tint:
				_tint[p.pid] = p.tint; _ev("ptint", [p.pid, p.tint])
		_stride = 1 if n_props < 110 else (2 if n_props < 240 else 3)
	var veh := []
	if w.vehicles != null:
		for pid: int in w.vehicles._views.keys():
			var v: Dictionary = w.vehicles._views[pid]
			if absf(float(v.speed)) > 0.02 or absf(float(v.steer)) > 0.01: veh.append([pid, v.speed, v.steer])
	var fr := ReplayData.encode_frame(cam, fov, players, pb.data_array, n_props, veh)
	_times.append(t); _frames.append(fr); stats.frame_bytes += fr.size()
	sampled.emit(t)

func _track_infos(t: float) -> void:
	for p: PlayerInfo in Game.players.values():
		if not p.ready: continue
		var a := _info_of(p)
		if _pinfo.get(p.id) != a:
			_pinfo[p.id] = a
			_note_look(p.id)
			_events.append([t, "pinfo"] + a)
	for id: int in _pinfo.keys():
		if not Game.players.has(id):
			_pinfo.erase(id); _events.append([t, "pgone", id])

func _track_cons(t: float) -> void:
	var cm := _world.constraints
	if cm == null: return
	for cid: int in cm.cons.keys():
		if not _cons.has(cid):
			var c: ConstraintManager.Con = cm.cons[cid]
			_cons[cid] = true
			_events.append([t, "cadd", cid, c.kind, c.a, c.b, c.params.duplicate(true)])
	for cid: int in _cons.keys():
		if not cm.cons.has(cid):
			_cons.erase(cid); _events.append([t, "cdel", cid])

## One chunk of a keyframe: 4096 bytes, or 8192 bytes (16 bit ids, little endian) for a chunk whose ids need a palette.
func _chunk_bytes(ch: VoxelWorld.Chunk) -> PackedByteArray:
	if ch.pal.is_empty() or ch.data.is_empty(): return ch.data.duplicate()   # packed arrays are shared: without a copy later edits would change the past
	var out := PackedByteArray(); out.resize(8192)
	for k in 4096:
		var id := ch.pal[ch.data[k]]
		out[k * 2] = id & 255; out[k * 2 + 1] = id >> 8
	return out

func _make_key(t: float) -> void:
	var w := _world
	var chunks: Array = []
	for ch: VoxelWorld.Chunk in w.voxels._chunks: chunks.append(_chunk_bytes(ch))
	var props := []
	for p: Prop in w.props.props.values():
		var xf := p.global_transform
		props.append([p.pid, p.def_id, p.tint, xf.origin, xf.basis.get_rotation_quaternion()])
		if not _last_xf.has(p.pid):
			_last_xf[p.pid] = xf; _last_q[p.pid] = xf.basis.get_rotation_quaternion(); _tint[p.pid] = p.tint
	var cons := []
	for c: ConstraintManager.Con in w.constraints.cons.values(): cons.append([c.id, c.kind, c.a, c.b, c.params.duplicate(true)])
	_keys.append({"t": t, "chunks": chunks, "props": props, "cons": cons, "infos": _pinfo.values().duplicate(true), "extra": _extras()})
	_next_key = t + ReplayMsg.KEY_EVERY
	while _keys.size() > ReplayMsg.KEY_KEEP: _keys.pop_front()
	var t_old: float = _keys[0].t
	var lo := 0; var hi := _times.size()
	while lo < hi:
		var mid := (lo + hi) >> 1
		if _times[mid] < t_old: lo = mid + 1
		else: hi = mid
	if lo > 0:
		_times = _times.slice(lo); _frames = _frames.slice(lo)
		var ei := 0
		while ei < _events.size() and float(_events[ei][0]) < t_old: ei += 1
		if ei > 0: _events = _events.slice(ei)
	key_added.emit()

## Zombies, loot and projectiles alive right now, so a clip that starts here already holds them (later changes are events).
func _extras() -> Dictionary:
	var w := _world
	var zs := []; var loot := []; var projs := []
	if w.npcs != null:
		for id: int in w.npcs._views.keys():
			var v: NpcView = w.npcs._views[id]
			if is_instance_valid(v) and not v.dead: zs.append([id, NpcKinds.index(v.kind), v.position, v.rotation.y])
	if w.items != null:
		for l: ItemManager.Loot in w.items._loot.values(): loot.append([l.id, l.item, l.pos])
	if w.combat != null and w.combat.weapons != null:
		for id: int in w.combat.weapons._views.keys():
			var v: Dictionary = w.combat.weapons._views[id]
			if is_instance_valid(v.node): projs.append([id, (v.node as Node3D).global_position, v.vel, v.thrown, v.grav])
	return {"npcs": zs, "loot": loot, "projs": projs}

# --- output -------------------------------------------------------------------------------------------------------------
## What a player looks like on this screen (outfit, uniform), kept for the clip: also of players who left since.
func _note_look(id: int) -> void:
	var v := WardrobeHub.view(id)
	_looks[id] = [(v.outfit as Outfit).to_bytes(), v.team_color]

func _meta() -> Dictionary:
	for id: int in Game.players: _note_look(id)
	return {"map": Game.map_id, "mode": Game.mode_id, "me": Net.my_id(), "project": BYTheme.game_name(),
		"version": ProjectSettings.get_setting("application/config/version", ""), "created": Time.get_unix_time_from_system(),
		"hide_default": hide_names_default(), "looks": _looks.duplicate(true)}

## Names are hidden by default on servers joined from the public list, and shown on LAN and password servers.
static func hide_names_default() -> bool:
	if not Net.is_remote_client(): return false
	if str(Game._hello[4] if Game._hello.size() > 4 else "") != "": return false
	var peer := (Net.multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(1)
	var ip := peer.get_remote_address() if peer != null else ""
	if ip == "" or ip.begins_with("127.") or ip.begins_with("10.") or ip.begins_with("192.168.") or ip.begins_with("169.254.") or ip == "::1" or ip.begins_with("fe80"):
		return false
	if ip.begins_with("172."):
		var second := int(ip.split(".")[1]) if ip.split(".").size() > 1 else 0
		if second >= 16 and second <= 31: return false
	return true

## The last `seconds` as a ReplayData (starts at an earlier keyframe, meta.t_in marks the wanted start). Null when
## nothing is buffered.
func extract(seconds := ReplayMsg.CLIP_SECONDS, t_end := -1.0) -> ReplayData:
	if _keys.is_empty() or _times.is_empty(): return null
	var end := _times[_times.size() - 1] if t_end < 0.0 else minf(t_end, _times[_times.size() - 1])
	var start := maxf(end - seconds, _keys[0].t)
	var k: Dictionary = _keys[0]
	for kk in _keys: if kk.t <= start: k = kk
	_flush_blocks()
	var m := _meta()
	m["t_in"] = start; m["t_out"] = end
	return ReplayData.slice(k, _times, _frames, _events, end, m)

## Highlight events recorded in the buffer: [[t, kind, score, text, pos]].
func highlights() -> Array:
	var out := []
	for e: Array in _events: if e[1] == "hl": out.append([e[0], e[2], e[3], e[4], e[5]])
	return out

func highlights_since(t: float) -> Array:
	return highlights().filter(func(h: Array) -> bool: return float(h[0]) >= t)

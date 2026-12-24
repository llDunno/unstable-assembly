class_name HoloHub
extends Node
## Team V6 (Tabletop Replay Hologram), as a child of the LogicManager (`world.logic.holo`). Server: takes a clip from a player standing at a
## replay table (checks the recording switch, the distance, the size, the format), keeps at most one clip per table and MAX_TABLES clips in
## all, tells every player (paced, so a joining player is never flooded) and keeps one shared playback clock per table. Client: collects the
## parts, shows the clip as a HoloView above the table and builds clips from the replay recorder. A clip carries no names and no
## addresses; names show only when the sender allowed them (and the viewer's own wardrobe rules decide the look).
const TOP_FALLBACK := 0.5       ## height of the table top above the prop's centre when the definition has no size

var world: World
var lm: LogicManager
var panel: HoloPanel
var tables := {}                ## server: pid -> {id, bytes, by, by_peer, dur, base_elapsed, base_time, paused, speed, names}
var views := {}                 ## client: pid -> HoloView
var recorder_override: ReplayRecorder   ## tests: the recorder to build from when the interface root made none
var clips_in := 0               ## client: complete clips received (tests read this)
var stats := {"check_us": 0, "unpack_us": 0}
var _sv := false
var _next_id := 1
var _asm := {}                  ## server: peer -> {pid, id, parts, got, buf, names}
var _put_t := {}                ## server: peer -> time of the last put
var _out := {}                  ## server: peer -> Array of [msg, data, bytes] waiting to go out
var _credit := {}               ## server: peer -> bytes the peer may be sent right now
var _synced := {}
var _resync := 0.0
var _rx := {}                   ## client: pid -> {id, parts, got, buf, by}
var _clips := {}                ## client: pid -> {id, clip, by}
var _state := {}                ## client: pid -> {id, elapsed, at, paused, speed, names}
var _building := false

func setup(manager: LogicManager) -> void:
	lm = manager; world = manager.world
	_sv = Net.is_server()
	Net.on_server(HoloMsg.PUT, _sv_put, [Proto.I, Proto.I, Proto.I, Proto.I, Proto.BYTES, Proto.B], 12.0)
	Net.on_server(HoloMsg.CTL, _sv_ctl, [Proto.I, Proto.S, Proto.F], 6.0)
	Net.on_client(HoloMsg.CLIP, _cl_clip)
	Net.on_client(HoloMsg.STATE, _cl_state)
	Net.on_client(HoloMsg.OPEN, _cl_open)
	Net.on_client(HoloMsg.NOTE, _cl_note)
	if _sv: Game.player_changed.connect(_on_player)
	world.props.prop_removed.connect(_prop_removed)
	if Net.is_client() and not Net.is_dedicated():
		world.props.prop_added.connect(func(p: Prop) -> void: _try_view(p.pid))
		panel = HoloPanel.new(); panel.name = "HoloPanel"; add_child(panel); panel.setup(self)

var _up: Array = []          ## client: upload parts waiting to be sent
var _up_credit := 3.0
var _up_wait := 0.0         ## client: when to give up waiting for the server's answer to an upload (0: not waiting)

func _gadget(pid: int) -> Gadget:
	var g: Gadget = lm.gadgets.get(pid)
	return g if g != null and g.kind == GateKinds.TABLE else null

func _now() -> float: return Time.get_ticks_msec() / 1000.0

static func allowed() -> bool: return bool(Config.sv("allow_recording", true))

# --- server -------------------------------------------------------------------------------------------
func _near(peer: int, pid: int) -> bool:
	var p: PlayerInfo = Game.players.get(peer); var pr := world.props.get_prop(pid)
	return p != null and p.ready and p.alive and pr != null and pr.global_position.distance_to(p.position + Vector3.UP) <= HoloMsg.REACH

func _note(peer: int, text: String) -> void: Net.send(peer, HoloMsg.NOTE, [world.session, text])

## E on a table.
func on_use(p: PlayerInfo, g: Gadget) -> bool:
	var t: Dictionary = tables.get(g.pid, {})
	Net.send(p.id, HoloMsg.OPEN, [world.session, g.pid, not t.is_empty(), str(t.get("by", "")), t.is_empty() or _may_clear(p.id, g, t)])
	return true

## Who may take a recording off a table or put another one over it: the table's owner, the one who put it there, an admin.
func _may_clear(peer: int, g: Gadget, t: Dictionary) -> bool:
	return peer == g.owner or peer == int(t.get("by_peer", -1)) or lm.perm.is_admin(Game.players.get(peer))

func _sv_put(peer: int, d: Array) -> void:
	var pid: int = d[0]; var id: int = d[1]; var part: int = d[2]; var parts: int = d[3]; var bytes: PackedByteArray = d[4]
	if _gadget(pid) == null or not _near(peer, pid): return
	if not allowed():
		_asm.erase(peer); _note(peer, "This server does not allow recordings, so the table stays empty."); return
	if parts < 1 or parts > HoloMsg.MAX_PARTS or part < 0 or part >= parts or bytes.is_empty(): _asm.erase(peer); return
	var a: Dictionary = _asm.get(peer, {})
	if part == 0:
		if _now() - float(_put_t.get(peer, -99.0)) < HoloMsg.PUT_COOLDOWN: _note(peer, "Wait a moment before the next recording."); return
		if tables.has(pid) and not _may_clear(peer, _gadget(pid), tables[pid]): _note(peer, "Somebody else's recording is on this table. Its owner, the one who put it there or an admin has to clear it first."); return
		if not tables.has(pid) and tables.size() >= HoloMsg.MAX_TABLES: _note(peer, "This world already shows %d recordings. Clear one first." % HoloMsg.MAX_TABLES); return
		a = {"pid": pid, "id": id, "parts": parts, "got": 0, "buf": PackedByteArray(), "names": bool(d[5])}
		_asm[peer] = a
	elif a.is_empty() or a.pid != pid or a.id != id or a.parts != parts or a.got != part: _asm.erase(peer); return
	var grown: PackedByteArray = a.buf
	grown.append_array(bytes)
	a.buf = grown
	a.got = part + 1
	if grown.size() > HoloClip.MAX_BYTES: _asm.erase(peer); _note(peer, "That recording is too big for a table."); return
	if a.got < parts: return
	_asm.erase(peer)
	_put_t[peer] = _now()
	var buf: PackedByteArray = a.buf
	var want_names: bool = a.names
	var me: WeakRef = weakref(self)
	WorkerThreadPool.add_task(func() -> void:     # checking a clip takes a few frames' worth of time: not on the server tick
		var t0 := Time.get_ticks_usec()
		var clip := HoloClip.decode(buf, true)
		var hub: Object = me.get_ref()
		if hub == null: return
		hub.stats.check_us = Time.get_ticks_usec() - t0
		hub._checked.call_deferred(peer, pid, buf, clip.duration() if clip != null else -1.0, clip != null and clip.names and want_names))

func _checked(peer: int, pid: int, buf: PackedByteArray, dur: float, names: bool) -> void:
	if dur < 0.0: _note(peer, "That recording is not usable."); return
	if _gadget(pid) == null or not allowed(): return
	if not tables.has(pid) and tables.size() >= HoloMsg.MAX_TABLES: _note(peer, "This world already shows %d recordings. Clear one first." % HoloMsg.MAX_TABLES); return
	var pl: PlayerInfo = Game.players.get(peer)
	if tables.has(pid) and not _may_clear(peer, _gadget(pid), tables[pid]): _note(peer, "Somebody else put a recording there first."); return
	store(pid, buf, dur, pl.name if pl != null and names else "", peer, names)
	_note(peer, "It is on the table.")

## Keeps `bytes` (a clip already checked) on table `pid` and tells everybody. The server's own entry point; tests call it too.
func store(pid: int, bytes: PackedByteArray, dur: float, by: String, by_peer: int, names: bool) -> void:
	_next_id += 1
	tables[pid] = {"id": _next_id, "bytes": bytes, "by": by, "by_peer": by_peer, "dur": dur, "base_elapsed": 0.0, "base_time": _now(), "paused": false, "speed": 1.0, "names": names}
	for peer: int in Game.players: if Game.players[peer].ready: _queue(peer, pid)

func _queue(peer: int, pid: int) -> void:
	var t: Dictionary = tables[pid]
	var q: Array = _out.get_or_add(peer, [])
	var bytes: PackedByteArray = t.bytes
	var parts := maxi(1, ceili(float(bytes.size()) / HoloMsg.PART))
	for i in parts:
		var chunk := bytes.slice(i * HoloMsg.PART, mini(bytes.size(), (i + 1) * HoloMsg.PART))
		q.append([HoloMsg.CLIP, [world.session, pid, t.id, i, parts, chunk, t.by], chunk.size()])
	q.append([HoloMsg.STATE, _state_msg(pid), 40])

func _elapsed(t: Dictionary) -> float:
	return float(t.base_elapsed) if t.paused else float(t.base_elapsed) + (_now() - float(t.base_time)) * float(t.speed)

func _state_msg(pid: int) -> Array:
	var t: Dictionary = tables[pid]
	return [world.session, pid, t.id, _elapsed(t), t.paused, t.speed, t.names]

func _sv_ctl(peer: int, d: Array) -> void:
	var pid: int = d[0]
	var g := _gadget(pid)
	if g == null or not tables.has(pid) or not _near(peer, pid): return
	var t: Dictionary = tables[pid]
	var now := _now()
	match str(d[1]):
		"restart": t.base_elapsed = 0.0; t.base_time = now
		"pause":
			t.base_elapsed = _elapsed(t); t.base_time = now; t.paused = not t.paused
		"speed":
			if not (is_equal_approx(d[2], 1.0) or is_equal_approx(d[2], 0.5) or is_equal_approx(d[2], 0.25)): return
			t.base_elapsed = _elapsed(t); t.base_time = now; t.speed = float(d[2])
		"clear":
			var p: PlayerInfo = Game.players.get(peer)
			if not (peer == g.owner or peer == int(t.by_peer) or lm.perm.is_admin(p)): _note(peer, "Only the table's owner, the one who put the recording there, or an admin can clear it."); return
			_drop(pid); return
		_: return
	Net.broadcast(HoloMsg.STATE, _state_msg(pid))

func _drop(pid: int) -> void:
	if not tables.has(pid): return
	var id: int = tables[pid].id
	tables.erase(pid)
	for peer: int in _out.keys(): _out[peer] = (_out[peer] as Array).filter(func(m: Array) -> bool: return not (m[0] == HoloMsg.CLIP and m[1][1] == pid))
	Net.broadcast(HoloMsg.STATE, [world.session, pid, 0, 0.0, true, 1.0, false])

func _prop_removed(p: Prop) -> void:
	if _sv: _drop(p.pid)
	views.erase(p.pid); _clips.erase(p.pid); _state.erase(p.pid); _rx.erase(p.pid)

func _on_player(p: PlayerInfo) -> void:
	if not p.ready or _synced.has(p.id): return
	_synced[p.id] = true
	for pid: int in tables: _queue(p.id, pid)

func player_left(peer: int) -> void:
	_synced.erase(peer); _out.erase(peer); _asm.erase(peer); _credit.erase(peer)

func _physics_process(dt: float) -> void:
	if not _sv: return
	if not tables.is_empty() and not allowed():     # the host switched recording off: what was shown goes, and nothing is sent to anybody later
		for pid: int in tables.keys(): _drop(pid)
	for peer: int in _out.keys():
		var q: Array = _out[peer]
		var credit: float = minf(float(_credit.get(peer, 0.0)) + HoloMsg.SYNC_BYTES_PER_SEC * dt, 60000.0)
		while not q.is_empty() and (credit >= float(q[0][2]) or credit >= 4000.0):
			var m: Array = q.pop_front()
			credit -= float(m[2])
			Net.send(peer, m[0], m[1])
		_credit[peer] = credit
		if q.is_empty(): _out.erase(peer)
	_resync += dt
	if _resync >= HoloMsg.RESYNC:
		_resync = 0.0
		for pid: int in tables: Net.broadcast(HoloMsg.STATE, _state_msg(pid))

func clip_count() -> int: return tables.size()
func bytes_held() -> int:
	var n := 0
	for t: Dictionary in tables.values(): n += (t.bytes as PackedByteArray).size()
	return n

# --- client -------------------------------------------------------------------------------------------
func _cl_clip(d: Array) -> void:
	if int(d[0]) != world.session: return
	var pid: int = d[1]; var id: int = d[2]; var part: int = d[3]; var parts: int = d[4]
	if parts < 1 or parts > HoloMsg.MAX_PARTS: return
	var r: Dictionary = _rx.get(pid, {})
	if part == 0: r = {"id": id, "parts": parts, "got": 0, "buf": PackedByteArray(), "by": str(d[6])}; _rx[pid] = r
	elif r.is_empty() or r.id != id or r.got != part: _rx.erase(pid); return
	var grown: PackedByteArray = r.buf
	grown.append_array(d[5])
	r.buf = grown
	r.got = part + 1
	if r.got < parts: return
	_rx.erase(pid)
	var buf: PackedByteArray = r.buf
	var by: String = r.by
	var me: WeakRef = weakref(self)
	WorkerThreadPool.add_task(func() -> void:     # unpacking (the blocks, a few thousand moves) runs beside the game, not in a frame
		var t0 := Time.get_ticks_usec()
		var clip := HoloClip.decode(buf)
		var hub: Object = me.get_ref()
		if hub == null: return
		hub.stats.unpack_us = Time.get_ticks_usec() - t0
		hub._unpacked.call_deferred(pid, id, clip, by))

func _unpacked(pid: int, id: int, clip: HoloClip, by: String) -> void:
	if clip == null: return
	if _clips.has(pid) and int(_clips[pid].id) > id: return      # an older clip arrived late
	clips_in += 1
	_clips[pid] = {"id": id, "clip": clip, "by": by}
	if views.has(pid): (views[pid] as HoloView).free_view(); views.erase(pid)
	_try_view(pid)

func _cl_state(d: Array) -> void:
	if int(d[0]) != world.session: return
	var pid: int = d[1]
	if int(d[2]) == 0:
		_clips.erase(pid); _state.erase(pid)
		if views.has(pid): (views[pid] as HoloView).free_view(); views.erase(pid)
		return
	_state[pid] = {"id": int(d[2]), "elapsed": float(d[3]), "at": _now(), "paused": bool(d[4]), "speed": float(d[5]), "names": bool(d[6])}
	if views.has(pid): (views[pid] as HoloView).set_names(bool(d[6]))

func _cl_open(d: Array) -> void:
	if int(d[0]) != world.session or panel == null: return
	panel.open_table(int(d[1]), bool(d[2]), str(d[3]), bool(d[4]))

func _cl_note(d: Array) -> void:
	if int(d[0]) != world.session: return
	_up_wait = 0.0
	if panel != null: panel.say(str(d[1]))
	else: print("[holo] ", d[1])

func _try_view(pid: int) -> void:
	if views.has(pid) or not _clips.has(pid) or Net.is_dedicated(): return
	var pr := world.props.get_prop(pid)
	if pr == null or not is_instance_valid(pr): return
	var v := HoloView.new()
	pr.add_child(v)
	var top := float((pr.def.get("size", [1, 1, 1]) as Array)[1]) * 0.5 if pr.def.has("size") else TOP_FALLBACK
	v.setup(_clips[pid].clip, Vector3(0, top, 0))
	v.names_on = bool(_state.get(pid, {}).get("names", false))
	v.set_names(v.names_on)
	views[pid] = v

## Seconds into the clip that the shared clock shows for table `pid` now (the clip loops with a short rest at the end).
func clock_of(pid: int) -> float:
	var s: Dictionary = _state.get(pid, {})
	var c: Dictionary = _clips.get(pid, {})
	if s.is_empty() or c.is_empty() or int(s.id) != int(c.id): return 0.0
	var dur: float = (c.clip as HoloClip).duration()
	var e: float = float(s.elapsed) if s.paused else float(s.elapsed) + (_now() - float(s.at)) * float(s.speed)
	return minf(fposmod(e, dur + 2.0), dur)

func _process(dt: float) -> void:
	for pid: int in views.keys():
		var v: HoloView = views[pid]
		if is_instance_valid(v) and not v.far: v.show_at(clock_of(pid), dt)     # a far view stays idle
	_pump_up(dt)
	if _up_wait > 0.0 and _now() > _up_wait: _up_wait = 0.0; say("The server did not answer.")

## Client: makes a clip of the last `seconds` of what this client saw and puts it on table `pid`.
func put_from_recorder(pid: int, seconds: float, names: bool, focus: Variant = null) -> void:
	if _building: return
	var rec := recorder_override
	if rec == null and ReplayHub.instance != null: rec = ReplayHub.instance.recorder
	if rec == null or not rec.running or (recorder_override == null and not ReplayHub.recording_allowed()):
		say("Recording is off here, so there is nothing to show."); return
	var d := rec.extract(seconds)
	if d == null: say("Nothing recorded yet, try again in a moment."); return
	_building = true
	var allow_names := names and not ReplayRecorder.hide_names_default()
	var me: WeakRef = weakref(self)       # the world may be gone when the worker is done
	var task := WorkerThreadPool.add_task(func() -> void:
		var clip := HoloClip.from_replay(d, seconds, allow_names, focus)
		var bytes := clip.encode() if clip != null else PackedByteArray()
		var hub: Object = me.get_ref()
		if hub != null: hub._built.call_deferred(pid, bytes, allow_names))
	if task < 0: _building = false

func _built(pid: int, bytes: PackedByteArray, names: bool) -> void:
	_building = false
	if bytes.is_empty(): say("There was nothing to see where the action was."); return
	send_clip(pid, bytes, names)

## Client: sends finished clip bytes to the server in parts.
func send_clip(pid: int, bytes: PackedByteArray, names: bool) -> void:
	var parts := maxi(1, ceili(float(bytes.size()) / HoloMsg.PART))
	if parts > HoloMsg.MAX_PARTS: say("That recording is too big for a table."); return
	var id := randi() % 100000 + 1
	for i in parts: _up.append([pid, id, i, parts, bytes.slice(i * HoloMsg.PART, mini(bytes.size(), (i + 1) * HoloMsg.PART)), names])
	_up_wait = _now() + 10.0 + float(parts) / HoloMsg.UP_PARTS_PER_SEC
	_pump_up(0.0)

## Sends queued upload parts at a steady pace (a burst of 3 at most).
func _pump_up(dt: float) -> void:
	_up_credit = minf(_up_credit + dt * HoloMsg.UP_PARTS_PER_SEC, 3.0)
	while not _up.is_empty() and _up_credit >= 1.0:
		_up_credit -= 1.0
		Net.to_server(HoloMsg.PUT, _up.pop_front())

func control(pid: int, action: String, value := 0.0) -> void:
	Net.to_server(HoloMsg.CTL, [pid, action, value])

func say(text: String) -> void:
	if panel != null: panel.say(text)
	else: print("[holo] ", text)

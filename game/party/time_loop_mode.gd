class_name TimeLoopMode
extends RoundMode
## Team V5, mode 88 Time Loop Co-op. Every 30 seconds time resets: everybody goes back to the start of the room, the doors close, and the run
## you just made is played back as a ghost beside you. Ghosts stand on plates and step on pads exactly as they did, so a room that needs four
## bodies can be solved by one player and three earlier selves. Eight designed rooms (party/tl_rooms.gd); a room is solved when every living
## player stands on the exit in the same loop. One to four players. Players press `loop_skip` to end a loop early and `loop_clear` to restart
## the room without ghosts; both need every living player to agree.
## Server: positions are sampled at 10 Hz into recordings, plates, pads and doors are worked out from the live bodies and the ghosts of the
## loop clock, doors are real blocks. Clients only draw: TlGhosts plays the recordings from the same clock, TlHud shows the state.
## A ghost stays where its recording ended. The loop clock counts design seconds (Config.rule_scale only makes the loop pass faster).
const MAX_GHOSTS := 8
const SOLVE_PAUSE := 3.5
const FALL_COOLDOWN := 1.0
const MAX_CREW := 4                    ## the rooms are built for four bodies; further players watch
const IDLE_SECONDS := 60.0             ## a player who has not moved or voted for this long no longer holds up a vote or the exit

var room := 0
var loop_no := 1
var lt := 0.0                          ## seconds into the loop
var ghosts: Array[Dictionary] = []     ## {peer, name, data: PackedFloat32Array of x, y, z, yaw}
var cleared := 0
var room_loops: Array[int] = []        ## loops a cleared room needed (0 = not cleared)
var _loops_here := 0
var _rec := {}                         ## peer -> PackedFloat32Array being recorded
var _samples := 0
var _ctl := {}                         ## control id -> {on, until, occ, latched}
var _open := {}                        ## door id -> bool
var _skip := {}
var _clear := {}
var _pause := 0.0
var _fell := {}
var _chosen := false
var _clock := 0.0
var _last := {}                        ## peer -> {pos, yaw, at}: when the player last moved
# client copy of the state
var cs := {}
var cs_at := 0.0
var client_loop := 0                   ## the last TL_GHOSTS this client got (tests read these)
var client_rows: Array = []

func title() -> String: return "Time Loop Co-op"
func description() -> String: return "Every 30 seconds time resets and you play beside recordings of your earlier selves. Eight puzzle rooms that only ghosts can solve. One to four players."

## The players the rooms are made for: the first four. Others watch (they trigger no plate and are not recorded).
func crew() -> Array:
	return members().slice(0, MAX_CREW)

func is_crew(p: PlayerInfo) -> bool: return crew().has(p)

## The crew that is still playing: a player who stood still for IDLE_SECONDS is left out of votes and of the exit check (everybody idle: all of them count).
func active_crew() -> Array:
	var all := crew()
	var act := all.filter(func(p: PlayerInfo): return not is_idle(p))
	return act if not act.is_empty() else all

func is_idle(p: PlayerInfo) -> bool:
	var l: Dictionary = _last.get(p.id, {})
	return not l.is_empty() and _clock - float(l.at) > IDLE_SECONDS

func _watch_idle() -> void:
	for p: PlayerInfo in crew():
		var l: Dictionary = _last.get(p.id, {})
		if l.is_empty() or p.position.distance_to(l.pos) > 0.05 or absf(p.yaw - float(l.yaw)) > 0.02:
			_last[p.id] = {"pos": p.position, "yaw": p.yaw, "at": _clock}

func min_players() -> int: return 1
func supports_solo() -> bool: return true
func play_seconds() -> float: return float(Config.sv("timeloop_minutes", 25)) * 60.0
func rule_max_props() -> int: return 0
func rule_can_edit_block(_p: PlayerInfo, _c: Vector3i, _id: int) -> bool: return false
func rule_can_spawn_prop(_p: PlayerInfo, _id: String, _pos: Vector3) -> bool: return false
func allows_spawning(_p: PlayerInfo = null) -> bool: return false
func rule_can_use_tool(_p: PlayerInfo, _t: String, _pr: Node) -> bool: return false
func rule_can_use_weapon(_p: PlayerInfo) -> bool: return false
func rule_can_damage(_a: PlayerInfo, _v: PlayerInfo) -> bool: return false
func rule_respawn_delay(_p: PlayerInfo) -> float: return 1.0

func setup_client() -> void:
	Net.on_server(PartyMsg.TL_VOTE, _sv_vote, [Proto.I, Proto.S], 3.0)
	TlClient.attach(self)

func start() -> void:
	room_loops.resize(TlRooms.count()); room_loops.fill(0)
	objective = "Waiting for the loop to start"

# --- the run -------------------------------------------------------------------------------------------------
func play_started() -> void:
	cleared = 0; room_loops.fill(0); room = 0
	_begin_room()

## Script and test entry: start room i from the beginning (no ghosts, loop 1).
func enter_room(i: int) -> void:
	room = clampi(i, 0, TlRooms.count() - 1)
	_begin_room()

func _begin_room() -> void:
	ghosts.clear(); loop_no = 1; _loops_here = 1; _pause = 0.0
	var r := TlRooms.room(room)
	objective = "Reach the exit of every room: your earlier runs come back as echoes you can use"   # the room and the clock are in the panel under it
	_reset_loop()
	Game.announce("Room %d: %s" % [room + 1, r.name], Color(1, 0.8, 0.45), 2.5)

func _reset_loop() -> void:
	lt = 0.0; _samples = 0
	_skip.clear(); _clear.clear(); _fell.clear()
	_ctl.clear()
	for id: String in TlRooms.room(room).controls:
		_ctl[id] = {"on": false, "until": -1.0, "occ": false, "latched": false}
		TlRooms.set_control(world.voxels, room, TlRooms.room(room).controls[id], false)
	for d: Dictionary in TlRooms.room(room).get("doors", []):
		_open[d.id] = false
		TlRooms.set_door(world.voxels, room, d, false, TlRooms.b(str(d.color)), true)
	_rec.clear()
	var ms := members()
	for i in ms.size():
		if i >= MAX_CREW: break
		var p: PlayerInfo = ms[i]
		_rec[p.id] = PackedFloat32Array()
		_place(p, i)
	_send_ghosts(0)
	push_state()

func _place(p: PlayerInfo, slot: int) -> void:
	var at := TlRooms.start_pos(room, slot)
	world.players.teleport(p, MapUtil.face(at, at + Vector3(0, 0, 10)))

func pick_spawn(p: PlayerInfo) -> Transform3D:
	var slot := maxi(0, members().find(p))
	var at := TlRooms.start_pos(room, slot)
	return MapUtil.face(at, at + Vector3(0, 0, 10))

func spawned(p: PlayerInfo) -> void:
	Game.set_loadout(p, [])
	_last[p.id] = {"pos": p.position, "yaw": p.yaw, "at": _clock}
	if not is_crew(p): Game.announce("The rooms hold four. You are watching this one.", Color(1, 0.8, 0.45), 4.0, p.id)
	_send_ghosts(p.id)

func left(p: PlayerInfo) -> void:
	_skip.erase(p.id); _clear.erase(p.id); _last.erase(p.id); _check_votes()

func tick(dt: float) -> void:
	if phase != Phase.PLAY or world == null: return
	if _pause > 0.0:
		_pause -= dt
		if _pause <= 0.0: _next_room()
		return
	lt += dt / Config.rule_scale
	_clock += dt
	_watch_idle()
	_record()
	_logic()
	_falls()
	if _all_at_exit(): _solve(); return
	if lt >= TlRooms.LOOP_SECONDS: _end_loop()

# --- recording ---------------------------------------------------------------------------------------------------
func _record() -> void:
	while float(_samples) <= lt * TlRooms.SAMPLE_HZ and _samples < int(TlRooms.LOOP_SECONDS * TlRooms.SAMPLE_HZ):
		for peer: int in _rec:
			var p: PlayerInfo = Game.players.get(peer)
			var data: PackedFloat32Array = _rec[peer]
			if p != null and p.ready: data.append_array(PackedFloat32Array([p.position.x, p.position.y, p.position.z, p.yaw]))
			elif data.size() >= 4: data.append_array(data.slice(data.size() - 4))
			_rec[peer] = data
		_samples += 1

func _end_loop() -> void:
	for peer: int in _rec:
		var data: PackedFloat32Array = _rec[peer]
		if data.size() < 8: continue
		var p: PlayerInfo = Game.players.get(peer)
		ghosts.append({"peer": peer, "name": p.name if p != null else "Player", "data": data.duplicate()})
	while ghosts.size() > MAX_GHOSTS: ghosts.pop_front()
	loop_no += 1; _loops_here += 1
	_sfx("round_start")
	_reset_loop()

## Where a ghost is at loop time t: its sample, or the last one when the recording has ended.
static func ghost_pos(data: PackedFloat32Array, t: float) -> Vector3:
	var n := data.size() / 4
	if n == 0: return Vector3(-1000, -1000, -1000)
	var i := mini(int(t * TlRooms.SAMPLE_HZ), n - 1)
	return Vector3(data[i * 4], data[i * 4 + 1], data[i * 4 + 2])

# --- plates, pads and doors ------------------------------------------------------------------------------
## Every body: the living players and the ghosts, as positions in the room's local frame (x, z) with the height in y.
func _bodies() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for p: PlayerInfo in crew():
		if p.alive: out.append(_local3(p.position))
	for g: Dictionary in ghosts: out.append(_local3(ghost_pos(g.data, lt)))
	return out

func _local3(w: Vector3) -> Vector3:
	var l := TlRooms.local_of(room, w)
	return Vector3(l.x, w.y, l.y)

func _logic() -> void:
	var r := TlRooms.room(room)
	var bodies := _bodies()
	var active := {}
	for id: String in r.controls:
		var c: Dictionary = r.controls[id]
		var st: Dictionary = _ctl[id]
		var rect := TlRooms.plate_rect(c)
		var n := 0
		for b: Vector3 in bodies: if rect.has_point(Vector2(b.x, b.z)) and b.y < float(TlRooms.FLOOR_Y) + 2.5: n += 1
		var on := false
		match str(c.kind):
			"plate": on = n >= int(c.get("need", 1))
			"pulse":
				if n > 0 and not bool(st.occ): st.until = lt + float(c.hold)
				on = lt < float(st.until)
			"latch":
				if n > 0: st.latched = true
				on = bool(st.latched)
		st.occ = n > 0
		active[id] = on
		if on != bool(st.on):
			st.on = on
			TlRooms.set_control(world.voxels, room, c, on)
	for d: Dictionary in r.get("doors", []):
		var want := TlRooms.rule_holds(d.rule, active)
		if want == bool(_open[d.id]): continue
		if not want and str(d.get("kind", "gate")) == "gate" and _someone_in(d): continue   # a gate never closes on a body
		_open[d.id] = want
		TlRooms.set_door(world.voxels, room, d, want, TlRooms.b(str(d.color)), true)
		_sfx("hit" if want else "countdown", 0, TlRooms.world_pos(room, Vector2(float(d.box[0]) + 2.0, float(d.box[1]))))

func _someone_in(d: Dictionary) -> bool:
	var b: Array = d.box
	for p: PlayerInfo in members():
		var l := TlRooms.local_of(room, p.position)
		if l.x > float(b[0]) - 0.5 and l.x < float(b[2]) + 1.5 and l.y > float(b[1]) - 0.5 and l.y < float(b[3]) + 1.5 and p.position.y < float(TlRooms.FLOOR_Y) + 4.5: return true
	return false

func door_open(id: String) -> bool: return bool(_open.get(id, false))
func control_on(id: String) -> bool: return bool(_ctl.get(id, {}).get("on", false))

## A body in a pit goes back to the start (the recording keeps what happened, so does the ghost).
func _falls() -> void:
	var ms := crew()
	for i in ms.size():
		var p: PlayerInfo = ms[i]
		if not p.alive or p.position.y >= TlRooms.FALL_Y: continue
		if lt - float(_fell.get(p.id, -9.0)) < FALL_COOLDOWN: continue
		_fell[p.id] = lt
		_place(p, i)
		Game.announce("Back to the start", Color(1, 0.6, 0.4), 1.2, p.id)

func _all_at_exit() -> bool:
	var rect := TlRooms.exit_box(room)
	var n := 0
	for p: PlayerInfo in active_crew():
		if not p.alive: continue
		var l := TlRooms.local_of(room, p.position)
		if not rect.has_point(l) or p.position.y > float(TlRooms.FLOOR_Y) + 2.5: return false
		n += 1
	return n > 0

# --- solving -----------------------------------------------------------------------------------------------------
func _solve() -> void:
	var r := TlRooms.room(room)
	cleared += 1
	room_loops[room] = _loops_here
	var par := int(r.par)
	var pts := 100 + maxi(0, par + 3 - _loops_here) * 10
	for p: PlayerInfo in crew(): add_score(p, pts)
	var verdict := "par" if _loops_here == par else ("under par" if _loops_here < par else "%d over par" % (_loops_here - par))
	Game.announce("%s cleared in %d loop%s (%s)" % [r.name, _loops_here, "" if _loops_here == 1 else "s", verdict], Color(0.6, 1, 0.6), 3.0)
	_sfx("round_win")
	_pause = SOLVE_PAUSE
	push_state()

func _next_room() -> void:
	room += 1
	if room >= TlRooms.count():
		room = TlRooms.count() - 1
		_finish()
		return
	_begin_room()

func _finish() -> void:
	var lines := []
	var total := 0
	for i in TlRooms.count():
		var l := room_loops[i]
		total += l
		var medal := "gold" if l > 0 and l <= int(TlRooms.room(i).par) else ("silver" if l > 0 and l <= int(TlRooms.room(i).par) + 2 else "bronze")
		lines.append("%s: %d (%s)" % [TlRooms.room(i).name, l, medal])
	Game.services.submit_record("loop_total", members(), float(total))
	end_round({"title": "The loop is closed", "text": "All %d rooms in %d loops.   %s" % [TlRooms.count(), total, "   ".join(lines.slice(0, 4))], "winners": members().map(func(p: PlayerInfo): return p.id)})

func time_up() -> void:
	var total := 0
	for l: int in room_loops: total += l
	end_round({"title": "Out of time", "text": "%d of %d rooms cleared in %d loops. The loop keeps its secrets." % [cleared, TlRooms.count(), total], "winners": [], "lost": true})

# --- votes -----------------------------------------------------------------------------------------------------------
func _sv_vote(peer: int, d: Array) -> void:
	if phase != Phase.PLAY or _pause > 0.0 or not Game.is_ready(peer) or d[0] != world.session: return
	var what := str(d[1])
	_last[peer] = {"pos": Game.players[peer].position, "yaw": Game.players[peer].yaw, "at": _clock}
	if not crew().any(func(p: PlayerInfo): return p.id == peer): return
	if what == "skip": _skip[peer] = true
	elif what == "clear": _clear[peer] = true
	else: return
	_check_votes()
	push_state()

func _check_votes() -> void:
	if phase != Phase.PLAY or _pause > 0.0: return
	var ms := active_crew()
	if ms.is_empty(): return
	if ms.all(func(p: PlayerInfo): return _clear.has(p.id)):
		ghosts.clear(); loop_no = 1; _loops_here += 1; _reset_loop(); return
	if ms.all(func(p: PlayerInfo): return _skip.has(p.id)): _end_loop()

## Test and script entry: the same as every living player pressing the key.
func vote_all(what: String) -> void:
	for p: PlayerInfo in crew(): _sv_vote(p.id, [world.session, what])

# --- ghosts on the wire --------------------------------------------------------------------------------------------------
static func pack(data: PackedFloat32Array) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(data.size() * 2)
	for i in data.size(): out.encode_s16(i * 2, clampi(roundi(data[i] * (1000.0 if i % 4 == 3 else 32.0)), -32768, 32767))
	return out

static func unpack(bytes: PackedByteArray) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(bytes.size() / 2)
	for i in out.size(): out[i] = float(bytes.decode_s16(i * 2)) / (1000.0 if i % 4 == 3 else 32.0)
	return out

func _send_ghosts(peer: int) -> void:
	var rows := []
	for g: Dictionary in ghosts: rows.append([g.peer, g.name, pack(g.data)])
	var msg := [world.session, loop_no, lt, rows]
	if peer == 0: Net.broadcast(PartyMsg.TL_GHOSTS, msg)
	else: Net.send(peer, PartyMsg.TL_GHOSTS, msg)

# --- state ------------------------------------------------------------------------------------------------------------
func state() -> Dictionary:
	var s := super()
	if not Net.is_server() or world == null: return s
	var ms := active_crew()
	s["tl"] = {"room": room, "rooms": TlRooms.count(), "loop": loop_no, "lt": lt, "len": TlRooms.LOOP_SECONDS, "ghosts": ghosts.size(), "cleared": cleared,
		"skip": _skip.size(), "clear": _clear.size(), "need": ms.size(), "solved": _pause > 0.0, "par": int(TlRooms.room(room).par), "scale": Config.rule_scale,
		"loops": room_loops.duplicate(), "my_skip": _skip.keys(), "my_clear": _clear.keys()}
	return s

## Client: ask the server to end the loop ("skip") or restart the room ("clear").
func ask(what: String) -> void: Net.to_server(PartyMsg.TL_VOTE, [world.session, what])

func client_state(s: Dictionary) -> void:
	cs = s.get("tl", {}); cs_at = Time.get_ticks_msec() / 1000.0

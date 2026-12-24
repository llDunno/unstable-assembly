extends Node
## Team V5: every room of Time Loop Co-op is solved by its own recorded solution, played through the real mode (recording, ghosts, plates, pads,
## doors that are blocks), and cannot be solved by the last loop alone. Two rooms are also solved by two players. Also: skip and restart votes,
## the ghost cap, the pit, a gate that waits for a body in its way, the wire format of a recording.
## ./gd run -- --host --map=echo_works --mode=timeloop --port=33720 --no-ui --no-save --test=res://tests/v5_rooms.gd
const T := preload("res://tests/b_util.gd")
const DT := 0.05
var w: World
var m: TimeLoopMode
var a: PlayerInfo
var b: PlayerInfo
var bad := ""

func _ready() -> void:
	get_tree().create_timer(110.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "v5_rooms"))
	await get_tree().process_frame
	w = Game.world; m = w.mode as TimeLoopMode; a = Game.players[1]
	T.ok(m != null and TlRooms.count() >= 8, "Time Loop is the mode and has %d rooms" % TlRooms.count())
	T.ok(m.min_players() == 1 and m.supports_solo(), "one player is enough")
	m.force_phase(GameMode.Phase.PLAY)
	await get_tree().process_frame
	T.ok(m.phase == GameMode.Phase.PLAY and m.room == 0 and m.loop_no == 1, "the run starts in room 1, loop 1")
	for i in TlRooms.count():
		await _room(i)
	T.ok(m.phase == GameMode.Phase.END and m.cleared == TlRooms.count() or m.cleared >= TlRooms.count(), "all rooms cleared (%d)" % m.cleared)
	m.force_phase(GameMode.Phase.PLAY)
	b = PlayerInfo.new(); b.id = 41; b.name = "Mate"; b.ready = true; b.alive = true; Game.players[41] = b
	m.joined(b)
	for i in [1, 6]: await _room2(i)
	await _room4()
	Game.players.erase(41); Game.players.erase(42); Game.players.erase(43)
	m.force_phase(GameMode.Phase.PLAY)
	await _misc()
	T.finish(get_tree(), "v5_rooms")

func _walk_ok(room: int, l: Vector2) -> bool:
	var o := TlRooms.origin(room)
	var cx := o.x + int(floorf(l.x)); var cz := o.z + int(floorf(l.y))
	var v := w.voxels
	return v.is_solid(Vector3i(cx, TlRooms.FLOOR_Y, cz)) and not v.is_solid(Vector3i(cx, TlRooms.FLOOR_Y + 1, cz)) and not v.is_solid(Vector3i(cx, TlRooms.FLOOR_Y + 2, cz))

## One loop: every player follows its path; returns true when the room was solved in this loop. Paths are lists of waypoints.
func _loop(room: int, players: Array, paths: Array, tag: String) -> bool:
	var t := 0.0
	var start_loop := m.loop_no
	var last: Array[Vector2] = []
	for k in players.size(): last.append(TlRooms.START + Vector2((float(k) - float(players.size() - 1) * 0.5) * 1.3, 0.0))
	var stuck := {}
	while t < TlRooms.LOOP_SECONDS + 0.2:
		if m.loop_no != start_loop or m._pause > 0.0: break
		for k in players.size():
			var l: Vector2 = TlRooms.path_pos(paths[k], t, TlRooms.START + Vector2((float(k) - float(players.size() - 1) * 0.5) * 1.3, 0.0))
			if stuck.has(k) or not _walk_ok(room, l):   # a closed door stops the walker for the rest of the loop
				if bad == "": bad = "%s: blocked at %.1f s at (%.1f, %.1f)" % [tag, t, l.x, l.y]
				stuck[k] = true; l = last[k]
			last[k] = l
			(players[k] as PlayerInfo).position = TlRooms.world_pos(room, l)
		m.tick(DT); t += DT
	return m._pause > 0.0

func _room(i: int) -> void:
	var r := TlRooms.room(i)
	var sol: Array = r.solution[0]
	m.enter_room(i)
	# the last loop alone cannot be solved: the first path of a fresh room
	bad = ""
	var alone := _loop(i, [a], [sol.back()], "alone %s" % r.name)
	T.ok(not alone and bad != "", "%s: the winning path is no use without ghosts (%s)" % [r.name, bad])
	m.enter_room(i)
	bad = ""
	var solved := false
	for k in sol.size():
		solved = _loop(i, [a], [sol[k]], "%s loop %d" % [r.name, k + 1])
		if k < sol.size() - 1: T.ok(not solved, "%s: loop %d does not solve it early" % [r.name, k + 1])
		await get_tree().process_frame
	T.ok(solved and bad == "", "%s is solved by %d loops of one player (par %d)%s" % [r.name, sol.size(), r.par, "" if bad == "" else " " + bad])
	T.ok(m.room_loops[i] == int(r.par) and sol.size() == int(r.par), "%s: %d loops used, par %d" % [r.name, m.room_loops[i], r.par])
	T.ok(m.ghosts.size() == sol.size() - 1, "%s: %d ghosts stood beside the last run" % [r.name, m.ghosts.size()])
	for n in 90: m.tick(DT)
	if i < TlRooms.count() - 1: T.ok(m.room == i + 1 and m.loop_no == 1 and m.ghosts.is_empty(), "%s: the next room begins clean" % r.name)

func _room2(i: int) -> void:
	var r := TlRooms.room(i)
	var loops: Array = r.solution2
	m.enter_room(i)
	bad = ""
	var solved := false
	for k in loops.size():
		solved = _loop(i, [a, b], loops[k], "%s two players loop %d" % [r.name, k + 1])
		await get_tree().process_frame
	T.ok(solved and bad == "", "%s is solved by two players in %d loops%s" % [r.name, loops.size(), "" if bad == "" else " " + bad])
	for n in 90: m.tick(DT)

## Four players, the most the mode is made for: two hold the plates of Two Keys in the first loop, then all four walk through together.
func _room4() -> void:
	var extra: Array[PlayerInfo] = []
	for id in [42, 43]:
		var p := PlayerInfo.new(); p.id = id; p.name = "Mate%d" % id; p.ready = true; p.alive = true; Game.players[id] = p; extra.append(p)
		m.joined(p)
	m.enter_room(1)
	bad = ""
	var ps: Array = [a, b, extra[0], extra[1]]
	_loop(1, ps, [[[5.5, 7.5, -1]], [[21.5, 7.5, -1]], [], []], "four players loop 1")
	var solved := _loop(1, ps, [[[13.0, 14.5, 5.0], [10.5, 31.0]], [[13.0, 14.5, 5.0], [12.0, 31.0]], [[13.0, 14.5, 5.0], [14.0, 31.0]], [[13.0, 14.5, 5.0], [16.0, 31.0]]], "four players loop 2")
	T.ok(solved and bad == "", "four players solve Two Keys in 2 loops, all four on the exit%s" % ("" if bad == "" else " " + bad))
	T.ok(m.ghosts.size() == 4, "and four ghosts stood beside them (%d)" % m.ghosts.size())
	for n in 90: m.tick(DT)

func _misc() -> void:
	# the recording survives the wire
	var data := PackedFloat32Array([10.5, 5.0, 33.25, 1.5, 11.0, 5.0, 33.0, -1.2])
	var back := TimeLoopMode.unpack(TimeLoopMode.pack(data))
	T.ok(back.size() == 8 and absf(back[0] - 10.5) < 0.04 and absf(back[2] - 33.25) < 0.04 and absf(back[7] + 1.2) < 0.002, "a recording survives the byte format")
	T.ok(TimeLoopMode.ghost_pos(PackedFloat32Array(), 3.0).y < -500.0 and TimeLoopMode.ghost_pos(data, 99.0).x == 11.0, "a ghost stays where its recording ends")
	# votes: skip ends the loop, clear restarts the room, a late request is ignored
	m.enter_room(0)
	for n in 20: m.tick(DT)
	var l0 := m.loop_no
	m.vote_all("skip")
	T.ok(m.loop_no == l0 + 1 and m.lt < 0.1, "everybody asking for the next loop ends the loop (%d -> %d)" % [l0, m.loop_no])
	m.vote_all("clear")
	T.ok(m.loop_no == 1 and m.ghosts.is_empty(), "everybody asking to restart the room clears the ghosts")
	# the ghost cap
	for n in m.MAX_GHOSTS + 3:
		a.position = TlRooms.world_pos(0, Vector2(5.5, 7.5))
		for k in 5: m.tick(DT)
		m.vote_all("skip")
	T.ok(m.ghosts.size() == m.MAX_GHOSTS, "at most %d ghosts are kept (%d)" % [m.MAX_GHOSTS, m.ghosts.size()])
	# a pit sends the player back to the start
	m.enter_room(5)
	a.position = TlRooms.world_pos(5, Vector2(5.5, 9.5)) - Vector3(0, 1.5, 0)
	m.tick(DT)
	T.ok(TlRooms.local_of(5, a.position).distance_to(TlRooms.START) < 4.0 and a.position.y >= 4.9, "a body in a pit is back at the start")
	# a gate does not close on a body
	m.enter_room(0)
	var plate := TlRooms.world_pos(0, Vector2(5.5, 7.5))
	a.position = plate
	for n in 6: m.tick(DT)
	T.ok(m.door_open("d1") and m.control_on("A"), "standing on the plate opens the gate and lights the plate")
	var gate: Dictionary = TlRooms.room(0).doors[0]
	a.position = TlRooms.world_pos(0, Vector2(13.0, 16.5))
	m.tick(DT)
	T.ok(m.door_open("d1"), "the gate stays open while somebody is in it")
	a.position = TlRooms.world_pos(0, Vector2(13.0, 12.0))
	m.tick(DT)
	T.ok(not m.door_open("d1") and w.voxels.is_solid(Vector3i(TlRooms.origin(0).x + 12, 5, TlRooms.origin(0).z + 16)), "and closes (as blocks) once the way is clear")
	T.ok(gate.id == "d1", "door data is readable")
	# the crew: four play, the rest watch; a player who stands still no longer holds up the votes
	m.enter_room(0)
	var extra: Array[PlayerInfo] = []
	for i in 5:
		var e := PlayerInfo.new(); e.id = 51 + i; e.name = "Extra%d" % i; e.ready = true; e.alive = true; Game.players[e.id] = e; extra.append(e)
		m.joined(e); m.on_player_spawned(e)
	T.ok(m.crew().size() == 4 and m.crew().has(a) and not m.crew().has(extra[4]) and not m.is_crew(extra[3]), "six players: the first four are the crew")
	m.tick(DT)
	var l1 := m.loop_no
	m._sv_vote(extra[4].id, [w.session, "skip"])
	T.ok(not m._skip.has(extra[4].id) and m._skip.size() == 0, "a spectator's vote does not count")
	m.vote_all("skip")
	T.ok(m.loop_no == l1 + 1, "the four of the crew end the loop (%d -> %d)" % [l1, m.loop_no])
	m._clock += 500.0
	for pl: PlayerInfo in m.crew(): m._last[pl.id].at = m._clock - (0.0 if pl == a else 100.0)
	T.ok(m.is_idle(m.crew()[1]) and not m.is_idle(a) and m.active_crew() == [a], "three players who stood still for a minute are idle")
	var l2 := m.loop_no
	m._sv_vote(a.id, [w.session, "skip"])
	T.ok(m.loop_no == l2 + 1, "the one active player ends the loop alone; the idle ones do not hold it up")
	a.position = TlRooms.world_pos(0, TlRooms.exit_box(0).get_center())
	m.tick(DT)
	T.ok(m.state().tl.need == 1, "the state counts the active crew only")
	for e: PlayerInfo in extra: Game.players.erase(e.id)
	# state for the clients
	var st := m.state()
	T.ok(st.has("tl") and int(st.tl.rooms) == TlRooms.count() and st.tl.has("lt"), "the mode state carries the loop for the HUD")

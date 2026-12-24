extends Node
## Zombies, drones and the sea on a streamed world over the network (team G3). One script, two roles: the dedicated server drives
## the scenario, the bots (clients) answer questions about what they see. A second bot joins late. All lines start with [g3].
## bash game/tests/g3_net.sh [port]
const CMD := 550     # test-only: server -> bot [cmd, args]
const REP := 551     # test-only: bot -> server [kind, PackedInt32Array]
var _fails := 0
var _replies := {}
var _hits := 0
var _w: World

func _ready() -> void:
	Net.on_client(CMD, _cl_cmd)
	Net.on_server(REP, func(peer: int, d: Array) -> void: _replies[str(d[0]) + str(peer)] = d[1], [Proto.S, TYPE_PACKED_INT32_ARRAY], 30.0, false)
	get_tree().create_timer(float(Config.args.get("limit", 200))).timeout.connect(func() -> void: print("[g3] FAIL timeout"); get_tree().quit(1))
	if Config.is_dedicated(): _server()

func _check(ok: bool, what: String) -> void:
	print("[g3] ", "ok   " if ok else "FAIL ", what)
	if not ok: _fails += 1

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

# --- bot ------------------------------------------------------------------------------------------------------
func _cl_cmd(d: Array) -> void:
	var w := Game.world
	match d[0]:
		"look":   # d[1] = server positions of the walkers (cm) and the drone: count the views near each
			var out := PackedInt32Array()
			var views: Dictionary = w.npcs._views
			var near := 0
			var ps: PackedInt32Array = d[1]
			for i in range(0, ps.size(), 3):
				var p := Vector3(ps[i], ps[i + 1], ps[i + 2]) / 100.0
				for v: NpcView in views.values():
					if v.position.distance_to(p) < 3.0: near += 1; break
			out.append(views.size()); out.append(near)
			var drones: Dictionary = w.mode.drones._views if w.mode.drones != null else {}
			var dn := 0
			var dp: PackedInt32Array = d[2]
			for i in range(0, dp.size(), 3):
				var p := Vector3(dp[i], dp[i + 1], dp[i + 2]) / 100.0
				for v: Dictionary in drones.values():
					if (v.node as Node3D).global_position.distance_to(p) < 6.0: dn += 1; break
			out.append(drones.size()); out.append(dn)
			Net.to_server(REP, ["look", out])
		"bye": get_tree().quit(0)

# --- server -----------------------------------------------------------------------------------------------------
func _ready_peers() -> Array:
	var out := []
	for p: PlayerInfo in Game.players.values(): if p.ready and p.alive: out.append(p.id)
	return out

func _server() -> void:
	for i in 20: await get_tree().process_frame
	_w = Game.world
	var v := _w.voxels
	_check(v.streaming, "a streamed world %s on a dedicated server" % str(v.size))
	while _ready_peers().is_empty(): await _wait(0.5)
	var a: int = _ready_peers()[0]
	await _wait(4.0)
	var pa: PlayerInfo = Game.players[a]
	var walkers: Array[Npc] = []
	for i in 5:
		var spot := _w.npcs.find_spawn(pa.position, 18.0, 45.0)
		var z := _w.npcs.spawn("walker", spot, {"idle": true}) if spot != Vector3.INF else null
		if z != null: walkers.append(z)
	_check(walkers.size() == 5, "five idle walkers around the first player")
	var drone: Drone = _w.mode.drones.spawn(pa.position + Vector3(110, 14, 40)) if _w.mode.drones != null else null
	_check(drone != null, "a drone 117 m from the first player")
	await _wait(3.0)
	await _look(a, walkers, drone, 5, "player A sees the walkers and the drone")
	_check(_w.npcs.snap_count > 0, "the server sent %d walker snapshots (%d bytes)" % [_w.npcs.snap_count, _w.npcs.snap_bytes])
	# the second player joins late
	while _ready_peers().size() < 2: await _wait(0.5)
	var b: int = _ready_peers()[1]
	await _wait(5.0)
	var pb: PlayerInfo = Game.players[b]
	_check(pb.position.distance_to(pa.position) < 40.0, "the late joiner stands near the others")
	await _look(b, walkers, drone, 5, "the late joiner sees the walkers and the drone")
	# A walks 450 m away: its views of the walkers and the drone go, B keeps them
	var far := pa.position + Vector3(450, 0, 0)
	for off in [Vector3(450, 0, 0), Vector3(-450, 0, 0), Vector3(0, 0, 450), Vector3(0, 0, -450), Vector3(400, 0, 300), Vector3(-400, 0, -300), Vector3(-400, 0, 300), Vector3(400, 0, -300)]:
		var cand: Vector3 = pa.position + off
		if cand.x > 60.0 and cand.z > 60.0 and cand.x < v.size.x - 60 and cand.z < v.size.z - 60 and _w.map.surface_y(cand.x, cand.z) > v.sea + 3.0: far = cand; break   # dry land, so walkers can stand there
	far.y = _w.map.surface_y(far.x, far.z) + 2.0
	_w.players.teleport(pa, Transform3D(Basis(), far))
	var t0 := Time.get_ticks_msec()
	while not v.streamer.collision_ready(far) and Time.get_ticks_msec() - t0 < 40000: await _wait(0.3)
	await _wait(4.0)
	var ra := await _look(a, walkers, drone, 0, "A, far away, sees none of them", false)
	_check(ra[0] == 0 and ra[2] == 0, "A has no walker view (%d) and no drone view (%d)" % [ra[0], ra[2]])
	_check(_w.npcs.count() == 5, "the walkers stay while player B is near (%d)" % _w.npcs.count())
	# one dies: B sees it go
	walkers[0].take_damage(99999.0, b)
	await _wait(5.0)
	walkers.remove_at(0)
	await _look(b, walkers, drone, 4, "B sees four walkers after one died")
	# a third player joins late at spawn, 450 m from A: walkers near A must not appear as frozen ghosts there, now or after they die
	var far_walkers: Array[Npc] = []
	for i in 40:
		if far_walkers.size() >= 3: break
		var fs := _w.npcs.find_spawn(pa.position, 8.0 + i, 30.0 + i)
		var fz := _w.npcs.spawn("walker", fs, {"idle": true}) if fs != Vector3.INF else null
		if fz != null: far_walkers.append(fz)
	_check(far_walkers.size() == 3, "three idle walkers around A, far away (%d)" % far_walkers.size())
	print("[g3] far ready")
	var t2 := Time.get_ticks_msec()
	while _ready_peers().size() < 3 and Time.get_ticks_msec() - t2 < 90000: await _wait(0.5)
	_check(_ready_peers().size() >= 3, "the third player joined")
	var c: int = _ready_peers()[_ready_peers().size() - 1]
	await _wait(6.0)
	var rc := await _look(c, far_walkers, null, 0, "C", false)
	var seen_c: int = rc[0]
	_check(rc[1] == 0 and seen_c <= walkers.size(), "late joiner C, 450 m from A, has no views of A's walkers (views %d, matched %d, near it %d)" % [seen_c, rc[1], walkers.size()])
	for z in far_walkers: z.take_damage(99999.0, b)
	await _wait(5.0)
	rc = await _look(c, far_walkers, null, 0, "C", false)
	_check(rc[0] <= walkers.size(), "C has no leftover views after A's walkers died (views %d)" % rc[0])
	# a hunting zombie reaches B and hurts it
	_w.npcs.hit_player.connect(func(_n: Npc, _p: PlayerInfo, _d: int) -> void: _hits += 1)
	var hs := _w.npcs.find_spawn(pb.position, 12.0, 16.0)
	var hunter := _w.npcs.spawn("runner", hs, {"breaks": false})
	_check(hunter != null, "a runner is sent after B")
	var t1 := Time.get_ticks_msec()
	while _hits == 0 and Time.get_ticks_msec() - t1 < 25000: await _wait(0.3)
	_check(_hits > 0, "the runner reached player B and attacked it (%d hits; the sandbox rules may keep the damage off, health %d)" % [_hits, pb.health])
	for peer in _ready_peers(): Net.send(peer, CMD, ["bye"])
	await _wait(1.0)
	print("[g3] net ", "PASS" if _fails == 0 else "FAIL (%d)" % _fails)
	get_tree().quit(_fails)

func _look(peer: int, walkers: Array[Npc], drone: Drone, want_near: int, what: String, check := true) -> Array:
	var ps := PackedInt32Array()
	for z in walkers:
		if is_instance_valid(z) and z.alive: ps.append(roundi(z.pos.x * 100)); ps.append(roundi(z.pos.y * 100)); ps.append(roundi(z.pos.z * 100))
	var dp := PackedInt32Array()
	if drone != null and is_instance_valid(drone): dp.append(roundi(drone.global_position.x * 100)); dp.append(roundi(drone.global_position.y * 100)); dp.append(roundi(drone.global_position.z * 100))
	_replies.erase("look" + str(peer))
	Net.send(peer, CMD, ["look", ps, dp])
	var t0 := Time.get_ticks_msec()
	while not _replies.has("look" + str(peer)) and Time.get_ticks_msec() - t0 < 8000: await _wait(0.1)
	var r: PackedInt32Array = _replies.get("look" + str(peer), PackedInt32Array([-1, -1, -1, -1]))
	if check:
		_check(r[1] == want_near and r[0] >= want_near and r[3] == (1 if drone != null else 0), "%s (views %d, matched %d of %d, drone views %d matched %d)" % [what, r[0], r[1], want_near, r[2], r[3]])
	return [r[0], r[1], r[2], r[3]]

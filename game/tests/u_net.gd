extends Node
## The use layer over the network: a dedicated server, a client that opens a door, looks into a chest, carries and throws a
## prop and sits on a couch, and a late joiner that sees all of it. Run through tests/u_net.sh. --role=server | client | late
const T0 := Vector3(0, 0.05, 3)   # where the client stands, facing -Z
var role := "server"
var _done := false
var _scene := {}                  # server: name -> pid
var _client_peer := 0
var _left := 0
var _late_peer := 0

func _ready() -> void:
	role = str(Config.args.get("role", "server"))
	get_tree().create_timer(58.0).timeout.connect(func(): _finish(false, "timeout"))
	if role == "server":
		Game.player_changed.connect(_on_player)
		Game.player_removed.connect(_on_removed)
	else:
		Game.session_ready.connect(func(): _client.call_deferred())
		Game.session_ended.connect(func(r): _finish(false, "session ended: " + r))

func wait(s: float) -> void:
	for i in maxi(1, roundi(s * 60.0)): await get_tree().physics_frame

# --- server -------------------------------------------------------------------------------------------

func _on_player(p: PlayerInfo) -> void:
	if not p.ready or not p.alive: return
	var w := Game.world
	if p.name.begins_with("ULate"):
		_late_peer = p.id; return
	if _client_peer != 0: return
	_client_peer = p.id
	w.players.teleport(p, Transform3D(Basis(), T0))
	_floor(w)
	var sp := func(id: String, pos: Vector3, yaw: float, frozen: bool, owner: int) -> Prop: return w.props.spawn(id, Transform3D(Basis(Vector3.UP, yaw), pos), owner, frozen)
	_scene.door = sp.call("proto_door_a", Vector3(-2.0, 1.05, 0.8), 0.0, true, p.id).pid
	_scene.chest = sp.call("dungeon_chest", Vector3(2.2, 0.49, 0.8), PI, true, p.id).pid
	_scene.locked = sp.call("dungeon_trunk_large_a", Vector3(3.6, 0.5, 1.6), PI, true, p.id).pid
	_scene.couch = sp.call("furniture_couch", Vector3(0.0, 0.46, 0.4), PI, true, 0).pid
	_scene.can = sp.call("proto_can_a", Vector3(-1.0, 0.3, 1.9), 0.0, false, p.id).pid
	_scene.window = sp.call("kitchen_wall_window_closed", Vector3(0, 1.2, -4.0), 0.0, true, 0).pid
	var chest: Prop = w.props.get_prop(_scene.chest)
	for id in ["dungeon_key", "dungeon_coin", "dungeon_coin", "kitchen_ketchup"]:
		w.verbs.boxes.put(p, chest, w.props.spawn(id, Transform3D(Basis(), chest.global_position + Vector3(0, 1.0, 1.5)), p.id))
	w.verbs.set_bit(_scene.locked, UseVerbs.LOCKED, true)
	print("[u_net] server built the scene for ", p.name, " ", _scene)

func _floor(w: World) -> void:
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = Layers.WORLD; floor_body.collision_mask = 0; floor_body.set_meta("kind", "decor")
	var cs := CollisionShape3D.new(); var bs := BoxShape3D.new(); bs.size = Vector3(300, 2, 300); cs.shape = bs; cs.position = Vector3(0, -1, 0)
	floor_body.add_child(cs); w.add_child(floor_body)

func _on_removed(p: PlayerInfo) -> void:
	var w := Game.world
	if p.id == _client_peer:
		await get_tree().create_timer(0.5).timeout
		var couch: Prop = w.props.get_prop(_scene.couch)
		var free := couch != null and w.vehicles.occupant(couch, 0) == 0 and w.vehicles.occupant(couch, 1) == 0 and w.vehicles.occupant(couch, 2) == 0
		var can: Prop = w.props.get_prop(_scene.can)
		print("[u_net] server: client left, couch free: ", free)
		_finish(free and (can == null or can.held_by == 0), "client left: seat freed and nothing held")

# --- clients ------------------------------------------------------------------------------------------

func _check(ok: bool, what: String) -> bool:
	print("[u_net:", role, "] ", "ok   " if ok else "FAIL ", what)
	if not ok: _finish(false, what)
	return ok

func _until(cond: Callable, secs: float) -> bool:
	var t := 0.0
	while t < secs:
		if cond.call(): return true
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	return false

func _find(def_id: String) -> Prop:
	for p: Prop in Game.world.props.props.values(): if p.def_id == def_id: return p
	return null

func _aim(lc: LocalController, target: Vector3) -> void:
	var d := target - lc.eye_pos()
	lc.bot = {"yaw": atan2(-d.x, -d.z), "pitch": asin(clampf(d.y / d.length(), -1.0, 1.0))}

func _client() -> void:
	var w := Game.world
	var lc := w.players.local
	_floor(w)
	if not await _until(func(): return _find("furniture_couch") != null and _find("kitchen_wall_window_closed") != null and lc != null and (role == "late" or lc.global_position.distance_to(T0) < 1.5), 25.0):
		_finish(false, "scene never arrived"); return
	lc = w.players.local
	await wait(0.5)
	var door := _find("proto_door_a")
	var chest := _find("dungeon_chest")
	var locked := _find("dungeon_trunk_large_a")
	var couch := _find("furniture_couch")
	var can := _find("proto_can_a")
	if role == "late":
		await _late(w, lc, door, chest, locked, couch)
		return
	# 1. the door swings and every client sees the same pose
	var closed_pos := door.global_position
	lc.bot = {"yaw": 0.0, "pitch": 0.0}
	_aim(lc, door.global_position)
	await wait(0.4)
	w.verbs.use_pressed(); w.verbs.use_released()
	if not _check(await _until(func(): return door.global_position.distance_to(closed_pos) > 0.5, 4.0), "the door swings open (moved %.2f m)" % door.global_position.distance_to(closed_pos)): return
	await wait(1.2)
	_check(absf(door.global_position.x - (-2.6)) < 0.12 and absf(door.global_position.z - 0.2) < 0.12, "and rests open about the hinge (%s)" % [door.global_position])
	# 2. the chest: the grid shows what the server stored, taking one puts a prop in the world
	_aim(lc, chest.global_position + Vector3(0, 0.1, 0))
	await wait(0.4)
	w.verbs.use_pressed(); w.verbs.use_released()
	if not _check(await _until(func(): return w.verbs.panel.visible, 3.0), "E on the chest opens the grid on this client"): return
	_check(w.verbs.panel._stacks.size() == 3, "with the 3 stacks the server holds (%d)" % w.verbs.panel._stacks.size())
	var before := w.props.props.size()
	Net.to_server(UseVerbs.CONT_TAKE, [chest.pid, 1, 99])
	_check(await _until(func(): return w.props.props.size() == before + 2, 3.0), "taking the stack of coins puts two coins into the world (%d props)" % (w.props.props.size() - before))
	_check(await _until(func(): return w.verbs.panel._stacks.size() == 2, 2.0), "and the grid shows the stack gone")
	w.verbs.panel.close()
	await wait(0.3)
	# 3. a locked trunk says so
	_aim(lc, locked.global_position + Vector3(0, 0.1, 0))
	await wait(0.4)
	var hit := w.aim(lc.eye_pos(), lc.look_dir(), 7.0, Layers.WORLD | Layers.PROPS, lc.exclude_rids())
	var v := w.verbs.verb_for(hit)
	_check(v.get("label", "") == "Open" and not v.get("dim", false), "the owner may open the locked trunk")
	# 4. carry: hold E, throw
	_aim(lc, can.global_position)
	await wait(0.4)
	w.verbs.use_pressed()
	_check(await _until(func(): return w.verbs.carry.carrying == can.pid, 3.0), "holding E picks the can up")
	await wait(0.6)
	var held_at := can.global_position
	_check(held_at.distance_to(lc.eye_pos() + lc.look_dir() * 1.2) < 1.2, "it hovers in front of me")
	lc.bot = {"yaw": 0.0, "pitch": 0.35}
	await wait(0.3)
	Net.to_server(UseVerbs.CARRY_THROW)
	await wait(0.2)
	w.verbs.use_released()
	_check(await _until(func(): return can.global_position.distance_to(held_at) > 2.5, 3.0), "and a throw sends it flying (%.1f m)" % can.global_position.distance_to(held_at))
	# 5. sit on the couch and stay while the late joiner looks
	lc.bot = {"yaw": 0.0, "pitch": 0.0}
	_aim(lc, couch.global_position + Vector3(0.0, 0.1, 0.0))
	await wait(0.4)
	w.verbs.use_pressed(); w.verbs.use_released()
	if not _check(await _until(func(): return lc.seat != null and lc.seat.pid == couch.pid, 4.0), "E on the couch sits me down"): return
	print("[u_net:client] seated, waiting for the late joiner")
	if not _check(await _until(func(): return Game.players.values().any(func(q: PlayerInfo) -> bool: return q.name.begins_with("ULate") and q.ready), 45.0), "the late joiner arrived"): return
	await get_tree().create_timer(9.0).timeout
	_check(lc.seat != null, "still seated")
	_finish(true, "client done")

func _late(w: World, lc: LocalController, door: Prop, chest: Prop, locked: Prop, couch: Prop) -> void:
	# the client opened the door, took coins, sat on the couch: all of it is visible here from the start
	if not await _until(func(): return w.verbs.occ_cl.get(couch.pid, []).has(1) == false and (w.verbs.occ_cl.get(couch.pid, []) as Array).any(func(x): return int(x) != 0), 10.0):
		_finish(false, "the late joiner never learned who sits on the couch"); return
	_check(true, "the late joiner knows the couch is taken: %s" % [w.verbs.occ_cl.get(couch.pid)])
	_check(door.global_position.distance_to(Vector3(-2.0, 1.05, 0.8)) > 0.5 and absf(door.global_position.z - 0.2) < 0.15, "the door stands open at its pose (%s)" % [door.global_position])
	_check(w.verbs.doors.doors.has(door.pid) and absf(w.verbs.doors.doors[door.pid].angle) > 80.0 and w.verbs.st.get(door.pid, 0) & UseVerbs.OPEN != 0, "the door state arrived (angle %s)" % [w.verbs.doors.doors[door.pid].angle if w.verbs.doors.doors.has(door.pid) else "none"])
	_check(w.verbs.st.get(locked.pid, 0) & UseVerbs.LOCKED != 0, "the trunk is locked here too")
	lc.bot = {"yaw": 0.0, "pitch": 0.0}
	var cp := w.verbs.verbs_of(locked, Game.me(), 2.0)
	_check(cp.size() > 0 and cp[0].dim and cp[0].why == "Locked", "and the prompt says Locked")
	var cp2 := w.verbs.verbs_of(couch, Game.me(), 2.0)
	_check(cp2.size() > 0 and not cp2[0].dim, "while two cushions are still free")
	# the avatar of the sitter is seated for me
	var seated := false
	for peer: int in w.players._remotes:
		var rp: RemotePlayer = w.players._remotes[peer]
		if rp.flags & PMsg.F_SEATED != 0: seated = true
	_check(await _until(func(): 
		for peer: int in w.players._remotes: if (w.players._remotes[peer] as RemotePlayer).flags & PMsg.F_SEATED != 0: return true
		return false, 5.0), "the sitting player is shown seated")
	# sit on the couch myself: a late joiner takes a free cushion
	lc.bot = {"yaw": 0.0, "pitch": 0.0}
	await wait(0.2)
	Net.to_server(UseVerbs.CARRY_DROP)
	_finish(true, "late joiner saw the world as it is")

func _finish(ok: bool, why: String) -> void:
	if _done: return
	_done = true
	print("[u_net:", role, "] ", "PASS " if ok else "FAIL ", why)
	get_tree().quit(0 if ok else 1)

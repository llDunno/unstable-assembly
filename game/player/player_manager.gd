class_name PlayerManager
extends Node3D
## OWNER C. Player bodies: local controller, remote avatars, server proxies, spawning, movement checks.
const EYE := 1.62
const HEIGHT := 1.8
const RADIUS := 0.35
signal local_spawned
signal local_died(attacker_name: String, cause: String)

var world: World
var local: LocalController          ## client only
var _sp := {}                       ## server: peer -> ServerPlayer
var _remotes := {}                  ## client: peer -> RemotePlayer
var _snap_n := 0

func setup(w: World) -> void:
	world = w
	Net.on_server(PMsg.STATE, _sv_state, [Proto.V3, Proto.V3, Proto.F, Proto.F, Proto.I, Proto.I], 40.0)
	Net.on_server(PMsg.USE, _sv_use, [], 4.0)
	Net.on_server(PMsg.USE_AIM, _sv_use_aim, [Proto.F, Proto.F], 8.0)
	Net.on_server(PMsg.NOCLIP, _sv_noclip, [Proto.B], 4.0)
	Net.on_server(PMsg.ACT, _sv_act, [Proto.I, Proto.I], 8.0)
	Net.on_client(PMsg.ACT, _cl_act)
	Net.on_client(PMsg.SNAP, _cl_snap)
	Net.on_client(PMsg.CORRECT, _cl_correct)
	Net.on_client(PMsg.SPAWN, _cl_spawn)
	Net.on_client(PMsg.DEATH, _cl_death)
	Net.on_client(PMsg.IMPULSE, func(d: Array): if local: local.apply_impulse(d[0]))
	Net.on_client(PMsg.FROZEN, func(d: Array): if local: local.frozen = d[0])
	Net.on_client(PMsg.NOCLIP, func(d: Array): if local: local.set_noclip(d[0]))
	Net.on_client(PMsg.VEHICLE, _cl_vehicle)
	Game.player_removed.connect(_on_removed)

## [height, radius] of the hitbox of a player disguised as prop `id`.
static func disguise_dims(id: String) -> Vector2:
	var s := Registry.prop_size(id)
	var r := clampf(maxf(s.x, s.z) * 0.5, 0.2, 1.5)
	return Vector2(clampf(s.y, r * 2.0 + 0.05, 3.0), r)

# --- server API -------------------------------------------------------------------
func spawn(p: PlayerInfo) -> void:
	if not Net.is_server(): return
	var sp := _record(p.id)
	var xf := world.mode.pick_spawn(p)
	var f := xf.basis * Vector3.FORWARD
	p.position = xf.origin; p.yaw = atan2(-f.x, -f.z); p.pitch = 0.0
	p.alive = true; p.health = 100; p.noclip = false
	sp.respawn_at = -1.0; sp.frozen = false; sp.corr_id += 1; sp.crouch = false
	_resize(p, sp)
	sp.reset_motion(p.position); sp.set_proxy_enabled(true)
	var items := world.mode.get_loadout(p)
	if not items.is_empty(): Game.set_loadout(p, items)
	Net.broadcast(PMsg.SPAWN, [p.id, p.position, p.yaw, sp.corr_id])
	Game.push_info(p)
	world.mode.on_player_spawned(p)

func _record(peer: int) -> ServerPlayer:
	if not _sp.has(peer): _sp[peer] = ServerPlayer.new(peer, world)
	return _sp[peer]

func _resize(p: PlayerInfo, sp: ServerPlayer) -> void:
	if p.disguise != "":
		var d := disguise_dims(p.disguise); sp.set_size(d.x, d.y)
	else:
		sp.set_size(PMsg.CROUCH_H if sp.crouch else PMsg.STAND_H, PMsg.RADIUS)

func despawn(peer: int) -> void:
	var sp: ServerPlayer = _sp.get(peer)
	if sp == null: return
	sp.free_proxy(); _sp.erase(peer)

func kill(p: PlayerInfo, att: PlayerInfo, cause: String) -> void:
	if not Net.is_server() or not p.alive: return
	var sp := _record(p.id)
	p.alive = false; p.health = 0; p.deaths += 1
	var hide := world.mode.hides_killer(p)
	if att != null and att != p and not hide: att.kills += 1; att.score += 1; Game.push_info(att)
	world.tools.release(p.id)
	if p.vehicle != 0: world.vehicles.exit(p)
	sp.set_proxy_enabled(false)
	var delay := world.mode.respawn_delay(p)
	sp.respawn_at = Time.get_ticks_msec() / 1000.0 + delay if delay >= 0.0 else -1.0
	Game.push_info(p)
	Net.broadcast(PMsg.DEATH, [p.id, att.id if att != null and not hide else 0, cause, delay])
	world.mode.on_player_killed(p, att, cause)

func teleport(p: PlayerInfo, xf: Transform3D) -> void:
	if not Net.is_server(): return
	var sp := _record(p.id)
	var f := xf.basis * Vector3.FORWARD
	p.position = xf.origin; p.yaw = atan2(-f.x, -f.z)
	sp.corr_id += 1
	sp.reset_motion(p.position)
	Net.send(p.id, PMsg.CORRECT, [p.position, Vector3.ZERO, p.yaw, sp.corr_id])

func impulse(p: PlayerInfo, v: Vector3) -> void:
	if not Net.is_server() or not p.alive: return
	_record(p.id).add_boost(v)
	Net.send(p.id, PMsg.IMPULSE, [v])

func set_frozen(p: PlayerInfo, on: bool) -> void:
	if not Net.is_server(): return
	_record(p.id).frozen = on
	Net.send(p.id, PMsg.FROZEN, [on])

func set_disguise(p: PlayerInfo, prop_id: String) -> void:
	if not Net.is_server(): return
	p.disguise = prop_id
	_resize(p, _record(p.id))
	Game.push_info(p)

func eye(p: PlayerInfo) -> Vector3: return p.position + Vector3.UP * EYE
func look(p: PlayerInfo) -> Vector3: return Basis.from_euler(Vector3(p.pitch, p.yaw, 0)) * Vector3.FORWARD

func body_rid(peer: int) -> RID:
	var sp: ServerPlayer = _sp.get(peer)
	if sp != null: return sp.proxy.get_rid()
	return local.get_rid() if local != null and peer == Net.my_id() else RID()

func overlaps_player(box: AABB) -> bool:
	for sp: ServerPlayer in _sp.values():
		var p: PlayerInfo = Game.players.get(sp.peer)
		if p != null and p.alive and sp.aabb(p.position).intersects(box): return true
	return false

func local_aim() -> Dictionary: return local.aim() if local != null else {}
func camera() -> Camera3D: return local.cam if local != null else null

func node_of(peer: int) -> Node3D:
	if peer == Net.my_id(): return local
	return _remotes.get(peer)

func server_player(peer: int) -> ServerPlayer: return _sp.get(peer)

func sync_to(peer: int) -> void:
	for sp: ServerPlayer in _sp.values():
		var p: PlayerInfo = Game.players.get(sp.peer)
		if p == null or not p.alive: continue
		Net.send(peer, PMsg.SPAWN, [p.id, p.position, p.yaw, sp.corr_id])
		if p.vehicle != 0: Net.send(peer, PMsg.VEHICLE, [p.id, p.vehicle])

# --- server tick -----------------------------------------------------------------------
func _physics_process(dt: float) -> void:
	if Net.is_server(): _server_tick(dt)

func _server_tick(dt: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	for sp: ServerPlayer in _sp.values():
		var p: PlayerInfo = Game.players.get(sp.peer)
		if p == null: continue
		if p.alive:
			if p.vehicle != sp.seen_vehicle: _vehicle_changed(p, sp)
			elif p.vehicle != 0 and Engine.get_physics_frames() % 30 == 0: _sync_exceptions(p, sp)   # a weld made while sitting counts too
			if p.vehicle != 0:
				var prop := world.props.get_prop(p.vehicle)
				if prop != null:
					var seat_xf := world.vehicles.seat_transform(prop, p.seat)
					var face := seat_xf.basis * Vector3.FORWARD
					p.position = seat_xf.origin; p.yaw = atan2(-face.x, -face.z)   # others see the sitter turned like the seat
			sp.record(p.position)
			sp.chase_proxy(p.position, dt)
			if p.position.y < PMsg.VOID_Y: kill(p, null, "void")
		elif sp.respawn_at >= 0.0 and now >= sp.respawn_at:
			spawn(p)
	_snap_n += 1
	if _snap_n >= 3:
		_snap_n = 0
		_send_snapshot()

func set_seated(peer: int, on: bool) -> void:
	var sp: ServerPlayer = _sp.get(peer)
	if sp != null: sp.set_seated(on)

var _exc := {}   ## peer -> pids the sitter's body does not collide with (the seat and everything welded to it)

func _sync_exceptions(p: PlayerInfo, sp: ServerPlayer) -> void:
	var want: Array = world.constraints.connected_props(p.vehicle) if p.vehicle != 0 else []
	var have: Array = _exc.get(p.id, [])
	for pid: int in have:
		if pid in want: continue
		var o := world.props.get_prop(pid)
		if o != null: sp.proxy.remove_collision_exception_with(o)
	for pid: int in want:
		if pid in have: continue
		var o2 := world.props.get_prop(pid)
		if o2 != null: sp.proxy.add_collision_exception_with(o2)
	if want.is_empty(): _exc.erase(p.id)
	else: _exc[p.id] = want

func _vehicle_changed(p: PlayerInfo, sp: ServerPlayer) -> void:
	var left := sp.seen_vehicle != 0 and p.vehicle == 0
	_sync_exceptions(p, sp)   # a sitter's body is inside the seat: it must not push the raft, the couch or the machine the seat is welded to
	sp.seen_vehicle = p.vehicle
	sp.set_seated(p.vehicle != 0)
	Net.broadcast(PMsg.VEHICLE, [p.id, p.vehicle])
	if left:
		sp.corr_id += 1
		sp.reset_motion(p.position)
		Net.send(p.id, PMsg.CORRECT, [p.position, Vector3.ZERO, p.yaw, sp.corr_id])
	else:
		sp.air_peak = p.position.y

func _send_snapshot() -> void:
	if Proto.large:   # interest management: each viewer gets the players near it, positions relative to the viewer
		for peer: int in Net.peers() + ([1] if not Net.is_dedicated() else []):
			var v: PlayerInfo = Game.players.get(peer)
			if v != null and v.ready: _send_snapshot_to(peer, v.position)
		return
	var b := StreamPeerBuffer.new()
	var n := 0
	for sp: ServerPlayer in _sp.values():
		var p: PlayerInfo = Game.players.get(sp.peer)
		if p == null or not p.ready: continue
		_put_player(b, sp, p)
		n += 1
		if n >= 150: break
	if n > 0: Net.broadcast(PMsg.SNAP, [b.data_array], Proto.CH_SNAP)

func _send_snapshot_to(peer: int, viewer: Vector3) -> void:
	var b := StreamPeerBuffer.new()
	Proto.begin_view(viewer); Proto.write_origin(b)
	var n := 0
	for sp: ServerPlayer in _sp.values():
		var p: PlayerInfo = Game.players.get(sp.peer)
		if p == null or not p.ready or sp.peer == peer or not Proto.near(viewer, p.position): continue
		_put_player(b, sp, p)
		n += 1
		if n >= 150: break
	Proto.end_view()
	if n > 0: Net.send(peer, PMsg.SNAP, [b.data_array], Proto.CH_SNAP)

## One player record of a snapshot: id, position, velocity, yaw, pitch and the 32 bit state flags (PMsg).
func _put_player(b: StreamPeerBuffer, sp: ServerPlayer, p: PlayerInfo) -> void:
	var fl := sp.held << PMsg.HELD_SHIFT
	if sp.grounded: fl |= PMsg.F_GROUND
	if sp.crouch: fl |= PMsg.F_CROUCH
	if sp.sprint: fl |= PMsg.F_SPRINT
	if p.alive: fl |= PMsg.F_ALIVE
	if p.noclip: fl |= PMsg.F_NOCLIP
	if p.vehicle != 0:
		fl |= PMsg.F_SEATED | ((p.seat & PMsg.SEAT_MASK) << PMsg.SEAT_SHIFT)
		var seat_prop := world.props.get_prop(p.vehicle)
		if seat_prop != null:
			if Seats.is_floor(seat_prop.def_id, p.seat): fl |= PMsg.F_SIT_FLOOR
			if Seats.is_lie(seat_prop.def_id, p.seat): fl |= PMsg.F_LIE
			if p.seat == 0 and Registry.prop(seat_prop.def_id).get("vehicle", false): fl |= PMsg.F_DRIVER
	elif p.alive:
		if sp.climbing: fl |= PMsg.F_CLIMB
		sp.swimming = Swim.swimming(world, p.position, sp.swimming, sp.height)
		if sp.swimming: fl |= PMsg.F_SWIM
		fl |= sp.extra
	if world.tools != null and world.tools.held.has(p.id): fl |= PMsg.F_CARRY
	b.put_u32(p.id)
	Proto.put_pos(b, p.position)
	for i in 3: b.put_16(clampi(roundi(sp.vel[i] * 100.0), -32000, 32000))
	b.put_u16(roundi(wrapf(p.yaw, 0.0, TAU) / TAU * 65535.0) & 0xffff)
	b.put_8(clampi(roundi(p.pitch / 1.5708 * 127.0), -127, 127))
	b.put_u32(fl)

# --- server handlers ---------------------------------------------------------------------------
func _sv_state(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	var sp: ServerPlayer = _sp.get(peer)
	if p == null or sp == null or not p.alive or p.vehicle != 0: return
	if d[5] < sp.corr_id: return
	var now := Time.get_ticks_msec() / 1000.0
	var dt := clampf(now - sp.last_t, 0.002, ServerPlayer.MAX_GAP)
	sp.last_t = now
	var pos: Vector3 = d[0]
	var fl: int = d[4]
	var crouch := fl & PMsg.F_CROUCH != 0
	sp.climbing = fl & PMsg.F_CLIMB != 0   # validate() reads it
	var why: String = world.mode.validate_move(sp, p, pos, d[1], dt) if world.mode.has_method("validate_move") else sp.validate(world, p, pos, fl & PMsg.F_GROUND != 0, crouch, fl & PMsg.F_SPRINT != 0, dt)
	if why != "":
		_correct(p, sp, why); return
	p.position = pos
	p.yaw = d[2]; p.pitch = clampf(d[3], -1.6, 1.6)
	sp.vel = (d[1] as Vector3).limit_length(60.0)
	sp.grounded = fl & PMsg.F_GROUND != 0; sp.sprint = fl & PMsg.F_SPRINT != 0
	sp.held = (fl >> PMsg.HELD_SHIFT) & PMsg.HELD_MASK
	sp.extra = fl & PMsg.EXTRA_MASK
	if sp.extra & (15 << PMsg.EMOTE_SHIFT) != 0 and not world.mode.can_use_verb(p, "emote", null): sp.extra &= ~(15 << PMsg.EMOTE_SHIFT)   # the mode forbids emotes
	if crouch != sp.crouch:
		sp.crouch = crouch; _resize(p, sp)
	if p.noclip or sp.climb_ok or Swim.chest_wet(world, pos, sp.height): sp.air_peak = pos.y   # water breaks every fall
	elif sp.on_ground:
		var drop := sp.air_peak - pos.y
		sp.air_peak = pos.y
		if drop > PMsg.FALL_SAFE and not sp.on_bounce:
			world.combat.damage(p, roundi((drop - PMsg.FALL_SAFE) * 8.0), null, "fall")
	else:
		sp.air_peak = maxf(sp.air_peak, pos.y)

## A body action (reload, melee, throw, interact) of a player: everybody else plays it.
func _sv_act(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null or not p.alive or d[0] < 1 or d[0] > HumanMotion.ACT_MAX or d[0] == HumanMotion.ACT_HIT: return
	Net.broadcast(PMsg.ACT, [peer, d[0], clampi(d[1], 0, 255)], Proto.CH_CTRL, peer)

## Server: tells everybody that `vic` was hit by something travelling along `dir` (zero = unknown), so the victim reels the right way.
func announce_hit(vic: PlayerInfo, dir: Vector3, amount: int, cause: String) -> void:
	if not Net.is_server(): return
	var code := -1
	if dir.length_squared() > 0.01:
		var from := (-dir).rotated(Vector3.UP, -vic.yaw)
		var oct := roundi(atan2(-from.x, -from.z) / (TAU / 8.0)) & 7
		code = oct
		if amount >= 35 or cause == "explosion": code |= 8
	Net.broadcast(PMsg.ACT, [vic.id, HumanMotion.ACT_HIT, code])

## Client: the own body plays the action at once and the server relays it to the others.
func local_act(kind: int, arg := 0) -> void:
	if local != null: local.avatar.act(kind, arg)
	Net.to_server(PMsg.ACT, [kind, arg])

func _cl_act(d: Array) -> void:
	if Net.is_dedicated() or d.size() < 3: return
	var av: Avatar = null
	if d[0] == Net.my_id():
		if local != null: av = local.avatar
	else:
		var n := node_of(d[0]) as RemotePlayer
		if n != null: av = n.avatar
	if av != null: av.act(int(d[1]), int(d[2]))

func _correct(p: PlayerInfo, sp: ServerPlayer, why: String) -> void:
	var free := _free_spot(p.position)
	if free != p.position:   # buried by blocks or by leaving noclip: lift out instead of correcting forever
		p.position = free; sp.reset_motion(free)
	sp.corr_id += 1
	print("[player] corrected %s: %s" % [p.name, why])
	Net.send(p.id, PMsg.CORRECT, [p.position, Vector3.ZERO, p.yaw, sp.corr_id])

## The position itself, or the first two free cells above it when it is inside solid blocks.
func _free_spot(pos: Vector3) -> Vector3:
	var c := Vector3i(floori(pos.x), floori(pos.y + 0.3), floori(pos.z))
	if not world.voxels.is_solid(c) and not world.voxels.is_solid(c + Vector3i.UP): return pos
	while c.y < world.voxels.size.y and (world.voxels.is_solid(c) or world.voxels.is_solid(c + Vector3i.UP)): c.y += 1
	return Vector3(pos.x, c.y, pos.z)

var _use_aim := {}   ## peer -> [yaw, pitch, msec]: the view at the last E press

func _sv_use_aim(peer: int, d: Array) -> void:
	_use_aim[peer] = [wrapf(float(d[0]), -PI, PI), clampf(float(d[1]), -1.6, 1.6), Time.get_ticks_msec()]

func _sv_use(peer: int, _d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	var sp: ServerPlayer = _sp.get(peer)
	if p == null or sp == null or not p.alive: return
	var dir := look(p)
	var ua: Array = _use_aim.get(peer, [])
	if not ua.is_empty() and Time.get_ticks_msec() - int(ua[2]) < 400:   # the view the player had when E went down, not the one of the last state message
		dir = Basis.from_euler(Vector3(float(ua[1]), float(ua[0]), 0)) * Vector3.FORWARD
	_use_aim.erase(peer)
	var hit := world.aim(eye(p), dir, 7.0, Layers.WORLD | Layers.PROPS, [sp.proxy.get_rid()])
	# The E order: leave the seat, logic gadgets, forge, verbs (which hand switches to PropMatter), take a seat, the mode.
	if p.vehicle != 0:
		world.vehicles.exit(p); return
	if world.logic.on_use(p, hit): return
	if world.forge.on_use(p, hit): return
	if world.verbs.on_use(p, hit): return
	if hit.get("kind", "") == "prop":
		var prop := world.props.get_prop(int(hit.ref))
		if prop != null and world.vehicles.enter(p, prop): return
	world.mode.on_use(p, hit)

func _sv_noclip(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null or not p.alive: return
	var want: bool = d[0] and p.vehicle == 0 and world.mode.can_noclip(p)
	var was := p.noclip
	p.noclip = want
	var sp: ServerPlayer = _sp.get(peer)
	if was and not want and sp != null:   # keep the speed of flight as momentum instead of calling it a cheat
		sp.ground_y = p.position.y; sp.bonus += PMsg.NOCLIP_SPEED * 2.0 * 1.5
		sp.add_boost(sp.vel)   # and the rise it carries: leaving a climb at 14 m/s goes 5 m higher before it falls, which the height check called flying (item 49)
	if was and not want and world.voxels.is_solid(Vector3i(p.position.floor())):
		teleport(p, Transform3D(Basis.from_euler(Vector3(0, p.yaw, 0)), Vector3(p.position.x, world.voxels.height_at(floori(p.position.x), floori(p.position.z)) + 0.05, p.position.z)))
	Net.send(peer, PMsg.NOCLIP, [want])

# --- client ----------------------------------------------------------------------------------
func _ensure_local() -> LocalController:
	if local == null or not is_instance_valid(local):
		local = LocalController.new(); local.pm = self; add_child(local)
	return local

func _remote(peer: int) -> RemotePlayer:
	var r: RemotePlayer = _remotes.get(peer)
	if r == null:
		r = RemotePlayer.new(peer); add_child(r); _remotes[peer] = r
	return r

func _on_removed(p: PlayerInfo) -> void:
	var r: RemotePlayer = _remotes.get(p.id)
	if r != null: r.queue_free(); _remotes.erase(p.id)
	_use_aim.erase(p.id)

func _cl_snap(d: Array) -> void:
	if Net.is_dedicated(): return
	var b := StreamPeerBuffer.new(); b.data_array = d[0]
	Proto.read_origin(b)
	while b.get_available_bytes() >= 23:
		var peer := b.get_u32()
		var pos := Proto.get_pos(b)
		var vel := Vector3(b.get_16(), b.get_16(), b.get_16()) * 0.01
		var yaw := b.get_u16() / 65535.0 * TAU
		var pitch := b.get_8() / 127.0 * 1.5708
		var fl := b.get_u32()
		if peer == Net.my_id() or not Game.players.has(peer): continue
		_remote(peer).push(pos, vel, wrapf(yaw, -PI, PI), pitch, fl)
	Proto.end_view()

func _cl_correct(d: Array) -> void:
	if local != null: local.place(d[0], d[2], d[3], d[1])

func _cl_spawn(d: Array) -> void:
	if Net.is_dedicated(): return
	if d[0] == Net.my_id():
		_ensure_local().respawn(d[1], d[2], d[3])
		local_spawned.emit()
	elif Game.players.has(d[0]):
		# a spawn is broadcast to everybody: out of interest it must not make a body appear
		_remote(d[0]).reset(d[1], d[2], local == null or not is_instance_valid(local) or Proto.near(local.global_position, d[1]))

func _cl_death(d: Array) -> void:
	if Net.is_dedicated(): return
	var vic: PlayerInfo = Game.players.get(d[0])
	var att: PlayerInfo = Game.players.get(d[1])
	var att_name := att.name if att != null else ""
	world.combat.kill_feed.emit(att_name, vic.name if vic != null else "?", d[2])
	if d[0] == Net.my_id():
		if local != null: local.die()
		Sfx.play("death")
		local_died.emit(att_name, d[2])
	else:
		var n := node_of(d[0])
		if n != null: Sfx.play("death", n.global_position)

var seat_of := {}   ## client: peer -> prop id of what the player sits on

func _cl_vehicle(d: Array) -> void:
	if int(d[1]) == 0: seat_of.erase(d[0])
	else: seat_of[d[0]] = int(d[1])
	if local != null and d[0] == Net.my_id(): local.seat_pid = d[1]

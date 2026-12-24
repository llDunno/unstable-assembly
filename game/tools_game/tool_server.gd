class_name ToolServer
extends Node
## OWNER B. Server side of the tools; also registers the client ItemHandlers for "tool:" and "prop:" items.
const RANGE := PropNet.TOOL_RANGE
const GRAV_DIST := 2.6
const GRAV_MAX_MASS := 60.0
const GROUP_MAX := 24
const FREEZE_EASE := 0.22
const PUNT_SPEED := 18.0
const PUNT_REACH := 8.0
const PUNT_CD_MS := 400
const GRAV_REACH := 20.0
const FLASH := 684                ## S->C [session, peer, tool index, pos]: another player's tool click, seen from the tool in his hand (BeamFx.flash)
const FLASH_TOOLS := ["weld", "rope", "axis", "paint", "remover", "thruster"]
const FLASH_RATE := 4.0           ## clicks per second and player that are passed on (a burst of 3), so a held or hammered button never floods the others
const FLASH_RANGE := 70.0         ## only players this close to the spot are told

class Hold extends RefCounted:
	var pid := 0
	var local := Vector3.ZERO
	var dist := 5.0
	var kind := ""
	var ctrl := HoldCtrl.new()
	var members: Array[int] = []   ## welded group that moves with the prop; their gravity is off while held
	var group_t := 0.0
	var age := 0.0
	var eye_last := Vector3.ZERO
	var eye_vel := Vector3.ZERO
	var eye_t := 0.0

class Sel extends RefCounted:
	var tool := ""
	var pid := 0
	var local := Vector3.ZERO
	var normal := Vector3.UP

var world: World
var held := {}          ## peer -> Hold
var local_hold := 0     ## client: pid this client is holding according to the server
var beams: BeamFx
var feedback: ToolFeedback
var handler: ToolHandler    ## client: the handler of the tool items
var _aim := {}          ## peer -> [dir, dist, msec]
var _aimv := {}         ## peer -> angular velocity of the aim direction (rad/s, world axes)
var _aimf := {}         ## peer -> physics frame of the last aim message (hold timing counts physics frames, not wall time)
var _easing := {}       ## pid -> seconds left: a prop being frozen slows down first
var _sel := {}          ## peer -> Sel
var _thrust := {}
var _bucket := {}
var _punt_cd := {}
var _flash_bucket := {}
var _sel_prop := 0      ## client: highlighted selection

func setup(w: World) -> void:
	world = w
	Net.on_server(PropNet.TOOL_REQ, _sv_req, [Proto.S, Proto.S, Proto.I, Proto.V3, Proto.V3, Proto.F], 30.0)
	Net.on_server(PropNet.TOOL_AIM, _sv_aim, [Proto.V3, Proto.F], 45.0)
	Net.on_server(PropNet.THRUST, _sv_thrust, [Proto.B], 10.0)
	Net.on_client(PropNet.HELD, _cl_held)
	Net.on_client(PropNet.DENY, _cl_deny)
	Net.on_client(PropNet.THRUST_STATE, func(d: Array) -> void: world.constraints.set_thrusting(d[0], d[1]))
	Net.on_client(PropNet.SEL, _cl_sel)
	Net.on_client(FLASH, _cl_flash)
	if Net.is_client():
		handler = ToolHandler.new()
		for h: ItemHandler in [handler, PropHandler.new()]:
			h.set("world", w)
			w.add_handler(h)
		beams = BeamFx.new(); beams.world = w; add_child(beams)
		add_child(ThrustInput.new())
		feedback = ToolFeedback.new(); feedback.name = "Feedback"; add_child(feedback); feedback.setup(w)

func player_left(peer: int) -> void:
	release(peer)
	if _thrust.get(peer, false): _set_thrust(peer, false)
	_thrust.erase(peer); _sel.erase(peer); _aim.erase(peer); _aimv.erase(peer); _aimf.erase(peer); _bucket.erase(peer); _punt_cd.erase(peer); _flash_bucket.erase(peer)
	for k: String in _deny_at.keys(): if k.begins_with("%d:" % peer): _deny_at.erase(k)

## server: drop anything held (death, session end)
func release(peer: int) -> void:
	var h: Hold = held.get(peer)
	if h == null: return
	held.erase(peer)
	_end_group(h, true)
	var prop := world.props.get_prop(h.pid)
	if prop == null: return
	prop.held_by = 0; prop.grab_local = Vector3.ZERO; prop.held_kind = ""; prop.impact_grace = 0.4
	Net.broadcast(PropNet.HELD, [h.pid, 0, Vector3.ZERO, ""])
	world.props.fx("physgun_release", prop.global_position)

## server: a prop is about to be freed
func release_prop(pid: int) -> void:
	_easing.erase(pid)
	for peer: int in held.keys():
		if held[peer].pid == pid: _end_group(held[peer], false); held.erase(peer)
	for peer: int in _sel.keys():
		if _sel[peer].pid == pid: _sel.erase(peer); Net.send(peer, PropNet.SEL, [0])

## server: stops a pending ease-in freeze (undo); true if there was one
func cancel_ease(pid: int) -> bool:
	if not _easing.erase(pid): return false
	var prop := world.props.get_prop(pid)
	if prop: prop.gravity_scale = 1.0
	return true

func is_thrusting(peer: int) -> bool:
	if not _thrust.get(peer, false): return false
	var p := PropNet.player_info(peer)
	return p != null and p.alive

func holding(peer: int) -> int:
	var h: Hold = held.get(peer)
	return h.pid if h else 0

## A refused request says why in words, once per cause: the text is sent the first time, and a click that is refused again within DENY_GAP
## only gets the ring and the error sound (PropNet.DENY), so holding the button never fills the screen with the same sentence.
const DENY_GAP_MS := 2500
var _deny_at := {}   ## "peer:cause" -> msec of the last text sent

func _deny(peer: int, why := "", tool := "") -> void:
	var key := "%d:%s:%s" % [peer, why, tool if why == "mode" else ""]   # the "mode" text names the tool, so each tool has its own turn
	var now := Time.get_ticks_msec()
	if now - int(_deny_at.get(key, -100000)) < DENY_GAP_MS:
		Net.send(peer, PropNet.DENY, [why])
		return
	_deny_at[key] = now
	world.ping.refuse(peer, Refusals.tool(world, why, PropNet.player_info(peer), tool))

## server: the others see the short flash of a tool click (weld, rope, axis, paint, remove, thruster): from the tool in the hand of `peer` to the spot. Rate limited per
## player and sent only to the players near the spot; the player who clicked has had his own answer from the tool in his own hand (ToolFeedback).
func flash_for(peer: int, tool: String, pos: Vector3) -> void:
	var i := FLASH_TOOLS.find(tool)
	if i < 0 or not PropNet.take(_flash_bucket, peer, FLASH_RATE, 3.0): return
	for id: int in Game.players:
		var q: PlayerInfo = Game.players[id]
		if id == peer or q == null or not q.ready or q.position.distance_to(pos) > FLASH_RANGE: continue
		Net.send(id, FLASH, [world.session, peer, i, pos])

# --- server: input ---------------------------------------------------------------------
func _sv_aim(peer: int, d: Array) -> void:
	var dir: Vector3 = d[0]
	if dir.length() < 0.5: return
	var dist := clampf(d[1], 1.2, RANGE)
	var now := Time.get_ticks_msec()
	var f := Engine.get_physics_frames()
	var old: Array = _aim.get(peer, [])
	dir = dir.normalized()
	var gap: int = f - int(_aimf.get(peer, -100))
	if old.size() == 3 and gap >= 1 and gap < 9:
		var ax := (old[0] as Vector3).cross(dir)
		var w := ax.normalized() * (old[0] as Vector3).angle_to(dir) * 60.0 / float(gap) if ax.length() > 1e-6 else Vector3.ZERO
		_aimv[peer] = (_aimv.get(peer, Vector3.ZERO) as Vector3).lerp(w, 0.5)
	elif old.size() != 3 or gap >= 9: _aimv[peer] = Vector3.ZERO
	_aimf[peer] = f
	_aim[peer] = [dir, dist, now]
	var h: Hold = held.get(peer)
	if h and h.kind == "physgun": h.dist = dist

func _sv_thrust(peer: int, d: Array) -> void:
	_set_thrust(peer, d[0])

func _set_thrust(peer: int, on: bool) -> void:
	if _thrust.get(peer, false) == on: return
	_thrust[peer] = on
	Net.broadcast(PropNet.THRUST_STATE, [peer, on])

func _aim_dir(peer: int, p: PlayerInfo) -> Vector3:
	var a: Array = _aim.get(peer, [])
	if a.size() == 3 and Time.get_ticks_msec() - a[2] < 500: return a[0]
	return world.players.look(p)

func _sv_req(peer: int, d: Array) -> void:
	var p := PropNet.player_info(peer)
	if p == null or not p.alive: return
	var tool: String = d[0]; var action: String = d[1]
	if not Registry.TOOLS.has(tool): return
	if action == "release":
		var h: Hold = held.get(peer)
		if h and h.kind == tool: release(peer)
		return
	if not PropNet.take(_bucket, peer, 12.0, 12.0): return
	var pid: int = d[2]; var pos: Vector3 = d[3]; var normal: Vector3 = d[4]
	var eye := world.players.eye(p)
	var prop: Prop = null
	if pid != 0:
		prop = world.props.get_prop(pid)
		if prop == null: _deny(peer, "gone"); return
		if eye.distance_to(prop.global_position) > RANGE + prop.radius() + 2.0 or pos.distance_to(prop.global_position) > prop.radius() + 1.5:
			_deny(peer, "range"); return
	elif pos != Vector3.ZERO and eye.distance_to(pos) > RANGE + 2.0:
		_deny(peer, "range"); return
	if not world.mode.can_use_tool(p, tool, prop): _deny(peer, "mode", tool); return
	if prop != null and not world.props.may_modify(p, prop): _deny(peer, "owner"); return
	match tool:
		"physgun": _physgun(peer, p, action, prop, pos)
		"gravgun": _gravgun(peer, p, action, prop, pos)
		"weld", "rope", "axis": _link_tool(peer, p, tool, action, prop, pos, normal)
		"thruster": _thruster(peer, p, action, prop, pos, normal, d[5])
		"remover": _remover(peer, p, action, prop)
		"paint": _paint(peer, p, action, prop, int(d[5]))

func _physgun(peer: int, p: PlayerInfo, action: String, prop: Prop, pos: Vector3) -> void:
	match action:
		"primary":
			if prop != null: _grab(peer, p, prop, pos, "physgun")
		"secondary":
			var target: Prop = prop
			var h: Hold = held.get(peer)
			if h: target = world.props.get_prop(h.pid)
			if target == null or target.user_frozen: return
			release(peer)
			world.props.push_undo(peer, {"k": "freeze", "ids": [target.pid], "old": [false]})
			_easing[target.pid] = FREEZE_EASE
			target.gravity_scale = 0.0
			world.props.fx("freeze", target.global_position)
		"reload":
			var ids: Array = []
			if prop != null: ids = world.constraints.connected_props(prop.pid)
			else:
				for o: Prop in world.props.props.values(): if o.owner_peer == peer: ids.append(o.pid)
			var changed: Array = []
			for pid: int in ids:
				var o: Prop = world.props.get_prop(pid)
				if o and o.user_frozen and world.props.may_modify(p, o): changed.append(pid)
			if changed.is_empty(): return
			world.props.push_undo(peer, {"k": "freeze", "ids": changed, "old": changed.map(func(_x): return true)})
			for pid: int in changed: world.props.set_user_frozen(world.props.get_prop(pid), false)
			world.props.fx("unfreeze", world.props.get_prop(changed[0]).global_position)

func _grab(peer: int, p: PlayerInfo, prop: Prop, pos: Vector3, kind: String) -> void:
	if prop.held_by != 0 and prop.held_by != peer: _deny(peer, "held"); return
	if prop.mass > float(Config.sv("physgun_max_mass", 3000.0)) or (kind == "gravgun" and (prop.mass > GRAV_MAX_MASS or prop.user_frozen)):
		_deny(peer, "heavy"); return
	release(peer)
	var h := Hold.new()
	h.pid = prop.pid; h.kind = kind
	if kind == "physgun":
		h.local = prop.to_local(pos)
		h.dist = clampf(world.players.eye(p).distance_to(pos), 1.2, RANGE)
		var a: Array = _aim.get(peer, [])
		if a.size() == 3 and Time.get_ticks_msec() - a[2] < 500: h.dist = a[1]
		if prop.user_frozen: world.props.set_user_frozen(prop, false)
	else:
		h.dist = GRAV_DIST
		h.ctrl.soft = true
	_easing.erase(prop.pid)
	var gp := prop.to_global(h.local)
	h.ctrl.begin(gp, world.players.eye(p).distance_to(gp))
	h.eye_last = world.players.eye(p)
	held[peer] = h
	_refresh_group(h, prop)
	prop.held_by = peer; prop.last_toucher = peer; prop.grab_local = h.local; prop.held_kind = kind
	prop.sleeping = false
	Net.broadcast(PropNet.HELD, [prop.pid, peer, h.local, kind])
	world.props.fx("physgun_grab", prop.global_position)

func _gravgun(peer: int, p: PlayerInfo, action: String, prop: Prop, pos: Vector3) -> void:
	var eye := world.players.eye(p)
	var h: Hold = held.get(peer)
	match action:
		"primary":
			var target: Prop = world.props.get_prop(h.pid) if h and h.kind == "gravgun" else prop
			if target == null: return
			if target.user_frozen: _deny(peer, "frozen"); return
			if h == null and eye.distance_to(pos) > PUNT_REACH: _deny(peer, "reach"); return
			var now := Time.get_ticks_msec()
			if now < _punt_cd.get(peer, 0): return
			_punt_cd[peer] = now + PUNT_CD_MS
			release(peer)
			var dir := _aim_dir(peer, p)
			target.sleeping = false
			target.last_toucher = peer; target.impact_grace = 0.2
			target.apply_central_impulse(dir * minf(target.mass, GRAV_MAX_MASS) * PUNT_SPEED)
			world.props.fx("punt", target.global_position)
		"secondary":
			if h != null and h.kind == "gravgun": release(peer); return
			if prop == null: return
			if eye.distance_to(pos) > GRAV_REACH: _deny(peer, "reach"); return
			_grab(peer, p, prop, pos, "gravgun")

func _link_tool(peer: int, p: PlayerInfo, tool: String, action: String, prop: Prop, pos: Vector3, normal: Vector3) -> void:
	if action == "reload" or action == "secondary": _clear_sel(peer); return
	if action != "primary": return
	var s: Sel = _sel.get(peer)
	if s != null and (s.tool != tool or world.props.get_prop(s.pid) == null): _clear_sel(peer); s = null
	if s == null:
		if prop == null: return
		s = Sel.new(); s.tool = tool; s.pid = prop.pid; s.local = prop.to_local(pos); s.normal = normal
		_sel[peer] = s
		Net.send(peer, PropNet.SEL, [prop.pid])
		world.props.fx("click", pos, Color.WHITE, peer)
		flash_for(peer, tool, pos)
		return
	var pa := world.props.get_prop(s.pid)
	var b := prop.pid if prop else 0
	if b == s.pid: _deny(peer, "same"); return
	var wa := pa.to_global(s.local)
	var params := {}
	if prop == null and world.voxels.is_solid(Vector3i((pos - normal * 0.01).floor())): params.cell = Vector3i((pos - normal * 0.01).floor())
	match tool:
		"weld": params.pos = (wa + pos) * 0.5 if prop else wa
		"axis":
			params.pos = wa
			params.axis = s.normal
		"rope":
			params.la = s.local
			params.lb = prop.to_local(pos) if prop else pos
	var cid := -1
	if tool == "weld": cid = MachineParts.mount(world, peer, pa, prop, params)   # a wheel or a lever welded to something hinges on its mount
	if cid == -1: cid = world.constraints.add(tool, s.pid, b, params, peer)
	elif cid > 0: world.ping.notify(peer, "Mounted: it turns freely about its axle.")
	_clear_sel(peer)
	if cid == 0: _deny(peer, "limit"); return
	world.props.push_undo(peer, {"k": "cons", "ids": [cid]})
	world.props.fx("rope" if tool == "rope" else "weld", wa)
	flash_for(peer, tool, pos)

func _clear_sel(peer: int) -> void:
	if _sel.erase(peer): Net.send(peer, PropNet.SEL, [0])

func _thruster(peer: int, _p: PlayerInfo, action: String, prop: Prop, pos: Vector3, normal: Vector3, power: float) -> void:
	if action != "primary" or prop == null: return
	if world.constraints.count_kind(peer, "thruster") >= ConstraintManager.MAX_THRUSTERS: _deny(peer, "limit"); return
	var inv := prop.global_transform.basis.inverse()
	var cid := world.constraints.add("thruster", prop.pid, 0, {"pos": prop.to_local(pos), "dir": -(inv * normal), "power": power}, peer)
	if cid == 0: _deny(peer, "limit"); return
	world.props.push_undo(peer, {"k": "cons", "ids": [cid]})
	world.props.fx("tool", pos)
	flash_for(peer, "thruster", pos)

func _remover(peer: int, _p: PlayerInfo, action: String, prop: Prop) -> void:
	if prop == null: return
	var pos := prop.global_position
	match action:
		"primary": world.props.remove(prop.pid)
		"secondary": world.constraints.remove_for_prop(prop.pid)
		_: return
	world.props.fx("remove", pos)
	flash_for(peer, "remover", pos)

func _paint(peer: int, _p: PlayerInfo, action: String, prop: Prop, index: int) -> void:
	if prop == null or (action != "primary" and action != "secondary"): return
	var to := clampi(index, 1, Prop.PALETTE.size()) if action == "primary" else 0
	if to == prop.tint: return
	world.props.push_undo(peer, {"k": "tint", "pid": prop.pid, "old": prop.tint})
	world.props.set_tint(prop, to)
	world.props.fx("click", prop.global_position)
	flash_for(peer, "paint", prop.global_position)

# --- server: holding ----------------------------------------------------------------------
func _physics_process(dt: float) -> void:
	if not Net.is_server(): return
	for peer: int in held.keys():
		var h: Hold = held.get(peer)
		if h == null: continue
		var p := PropNet.player_info(peer)
		var prop := world.props.get_prop(h.pid)
		if p == null or not p.alive or prop == null: release(peer); continue
		if world.players.eye(p).distance_to(prop.to_global(h.local)) > RANGE + 5.0: release(peer); continue
		_hold_step(peer, h, p, prop, dt)
	_ease_freezes(dt)

## The aim target seen from the server: the last message, extrapolated with the aim's own angular velocity until the
## next one arrives, then smoothed.
func _aim_now(peer: int, p: PlayerInfo, h: Hold, dt: float) -> Array:
	var now := Time.get_ticks_msec()
	var a: Array = _aim.get(peer, [])
	var dir := world.players.look(p)
	if a.size() == 3 and now - a[2] < 500:
		dir = a[0]
		var av: Vector3 = _aimv.get(peer, Vector3.ZERO)
		var age := float(Engine.get_physics_frames() - int(_aimf.get(peer, 0))) / 60.0
		if av.length() > 1e-4: dir = (Basis(av.normalized(), av.length() * minf(age, 0.08)) * dir).normalized()
	var eye := world.players.eye(p)
	h.eye_t += dt
	if eye != h.eye_last:
		var span := clampf(h.eye_t, 0.016, 0.15)
		h.eye_vel = h.eye_vel.lerp((eye - h.eye_last) / span, 0.5); h.eye_last = eye; h.eye_t = 0.0
	elif h.eye_t > 0.15: h.eye_vel = Vector3.ZERO
	return [eye + h.eye_vel * minf(h.eye_t, 0.07), dir, (_aimv.get(peer, Vector3.ZERO) as Vector3)]

func _hold_step(peer: int, h: Hold, p: PlayerInfo, prop: Prop, dt: float) -> void:
	h.age += dt; h.group_t += dt
	if h.group_t > 0.25: _refresh_group(h, prop)
	var aim := _aim_now(peer, p, h, dt)
	var eye: Vector3 = aim[0]
	var bob := Vector3(sin(h.age * 5.1) * 0.015, sin(h.age * 7.3) * 0.04, 0.0) * minf(1.0, h.age * 2.0) if h.kind == "gravgun" else Vector3.ZERO
	h.ctrl.mass = _group_mass(h)
	h.ctrl.feed(eye, aim[1], GRAV_DIST if h.kind == "gravgun" else h.dist, dt, bob)
	var target := HoldCtrl.clip(world, eye, h.ctrl.tp, prop.radius())
	var clipped := target.distance_to(h.ctrl.tp) > 0.01
	var grab := prop.to_global(h.local)
	var a := HoldCtrl.accel(grab, prop.linear_velocity, target, Vector3.ZERO if clipped else h.ctrl.tv, h.ctrl.mass, dt)
	for pid: int in h.members:
		var m := world.props.get_prop(pid)
		if m == null or m.user_frozen: continue
		m.sleeping = false
		m.apply_central_impulse(a * m.mass * dt)
	prop.sleeping = false
	if h.members.size() <= 1:
		var k := 1.0 - exp(-dt * 6.0 / sqrt(1.0 + prop.mass / 300.0))
		prop.angular_velocity = prop.angular_velocity.lerp(Vector3(0.0, (aim[2] as Vector3).y * 0.9, 0.0), k)
	else:
		for pid: int in h.members:
			var m := world.props.get_prop(pid)
			if m: m.angular_velocity *= 0.9

func _group_mass(h: Hold) -> float:
	var m := 0.0
	for pid: int in h.members:
		var o := world.props.get_prop(pid)
		if o: m += o.mass
	return maxf(m, 1.0)

## The welded group moves as one unit: every body gets the same acceleration and no gravity, so no joint is strained.
func _refresh_group(h: Hold, prop: Prop) -> void:
	h.group_t = 0.0
	var want: Array = world.constraints.connected_props(h.pid)
	if want.size() > GROUP_MAX: want = [h.pid]
	for pid: int in h.members:
		if not want.has(pid):
			var o := world.props.get_prop(pid)
			if o: o.gravity_scale = 1.0
	h.members.clear()
	for pid: int in want:
		var o := world.props.get_prop(pid)
		if o == null or (o.user_frozen and pid != h.pid): continue
		o.gravity_scale = 0.0; h.members.append(pid)
	if not h.members.has(h.pid): prop.gravity_scale = 0.0; h.members.append(h.pid)

func _end_group(h: Hold, throw: bool) -> void:
	for pid: int in h.members:
		var o := world.props.get_prop(pid)
		if o == null: continue
		o.gravity_scale = 1.0
		if throw:
			o.linear_velocity = o.linear_velocity.limit_length(HoldCtrl.THROW_CAP)
			o.angular_velocity = o.angular_velocity.limit_length(10.0)
	h.members.clear()

## A prop that is being frozen eases to a stop first instead of stopping dead in mid air.
func _ease_freezes(dt: float) -> void:
	for pid: int in _easing.keys():
		var prop := world.props.get_prop(pid)
		if prop == null or prop.held_by != 0: _easing.erase(pid); continue
		_easing[pid] -= dt
		var k := exp(-dt * 16.0)
		prop.linear_velocity *= k; prop.angular_velocity *= k
		if _easing[pid] <= 0.0 or (prop.linear_velocity.length() < 0.05 and prop.angular_velocity.length() < 0.05):
			_easing.erase(pid)
			prop.gravity_scale = 1.0
			world.props.set_user_frozen(prop, true)

# --- client -------------------------------------------------------------------------------------
func _cl_held(d: Array) -> void:
	var prop := world.props.get_prop(d[0])
	if prop == null: return
	if not Net.is_server():
		prop.held_by = d[1]; prop.grab_local = d[2]; prop.held_kind = d[3]
	prop.end_pred()
	prop.smooth_visual(false)
	if d[1] != 0:
		prop.set_highlight(1)
		if beams: beams.set_hold(d[0], d[1], d[3])
		if d[1] == Net.my_id():
			local_hold = d[0]
			if Net.is_server(): prop.smooth_visual(true)
			if not Net.is_server() and (d[3] == "physgun" or d[3] == "gravgun"):
				var hp := HoldPredict.new()
				hp.start(prop, world, d[3], prop.global_transform)
				prop.begin_pred(hp)
	else:
		prop.set_highlight(2 if d[0] == _sel_prop else 0)
		if beams: beams.clear(d[0])
		if local_hold == d[0]: local_hold = 0

## client: another player's tool click. Cosmetic, so a listen host shows it too (the actor never gets it).
func _cl_flash(d: Array) -> void:
	if Net.is_dedicated() or beams == null or d.size() < 4 or d[0] != world.session or int(d[1]) == Net.my_id(): return
	var i := int(d[2])
	var l := world.players.local
	if i < 0 or i >= FLASH_TOOLS.size() or l == null or l.global_position.distance_to(d[3]) > FLASH_RANGE + 20.0: return
	beams.flash(int(d[1]), d[3], ToolView.TOOL_COLORS.get(FLASH_TOOLS[i], Color.WHITE))

func _cl_deny(d: Array) -> void:
	if feedback != null: feedback.refused(str(d[0]) if not d.is_empty() else "")
	else: Sfx.play("error")

## client: the tool view in hand, if any
func current_view() -> ToolView:
	return handler.view if handler != null and is_instance_valid(handler.view) else null

## client: PropManager passes on the effects the server plays for tool actions (a spark at the target)
func on_fx(name_: String, pos: Vector3) -> void:
	if feedback != null: feedback.success(name_, pos)

func _cl_sel(d: Array) -> void:
	if d[0] == 0 and feedback != null: feedback.clear_pending()
	var old := world.props.get_prop(_sel_prop)
	if old and old.held_by == 0: old.set_highlight(0)
	_sel_prop = d[0]
	var p := world.props.get_prop(_sel_prop)
	if p: p.set_highlight(2)

func _unhandled_input(ev: InputEvent) -> void:
	if world == null or not Net.is_client() or Game.world != world or not ev.is_action_pressed("undo"): return
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Game.is_ready(Net.my_id()): world.props.request_undo()

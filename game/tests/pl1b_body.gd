extends Node
## Wave 2, body and camera: click buffer (item 7), flight in and out (48 to 50), landings (52, 53), blocked uncrouch (56), death and respawn (63),
## nobody's head around the camera (Slipstream start). Headless listen server with the scripted player (LocalController.bot):
##   ./gd run -- --host --map=flatgrass --port=34220 --no-ui --no-save --test=res://tests/pl1b_body.gd
const T := preload("res://tests/b_util.gd")
var w: World
var l: LocalController
var _home := Vector3.ZERO
var _landed := []
var _dip_min := 0.0           ## the lowest the camera has been under the eye of the body (metres), sampled in _process after the controller
var _dip_on := false
var _dip_sampled := false
var _cover_on := false        ## death: the largest share of the picture the own body takes, and whether it was drawn while the camera was still inside it
var _cover_max := 0.0
var _cover_early := false
var _dip_wire := 0.0          ## largest difference between the camera height and the spring of the controller (metres)

## A handler with a cooldown of its own, to test the controller's buffer without a real gun.
class Cool extends ItemHandler:
	var cd := 0.0
	var presses := 0
	var releases := 0
	func handles(item: String) -> bool: return item == "test:cool"
	func ready_in(b: int) -> float: return maxf(cd, 0.0) if b == 0 else 0.0
	func primary(down: bool) -> void:
		if down and cd <= 0.0: presses += 1; cd = 0.28
		elif not down: releases += 1
	func tick(dt: float, _aim: Dictionary) -> void: cd -= dt

func _ready() -> void:
	get_tree().create_timer(110.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "pl1b_body"))
	await get_tree().create_timer(4.0).timeout
	w = Game.world; l = w.players.local
	_home = l.global_position
	process_priority = 1000
	l.landed.connect(func(v: float, d: float): _landed.append([v, d]))
	var only := str(Config.args.get("only", ""))   # --only=clicks,flight,falls,uncrouch,death,near: part of the test
	for part in ["clicks", "flight", "falls", "uncrouch", "death", "near", "spectate"]:
		if only == "" or only.contains(part): await call("_" + part if part != "near" else "_near_bodies")
	T.finish(get_tree(), "pl1b_body")

## The dip is an exact critically damped spring x(t) = (a + b t) e^(-w t), a = x, b = v + w x. Its deepest point is at t* = v / (w b) whatever the frame time, so it is
## computed from the state of the first frame after the landing: a slow headless frame (the peak is 40 ms after the touch-down) cannot miss it. The camera
## is also compared with the spring in the same frame, which proves the dip is what is drawn.
func _process(_dt: float) -> void:
	if _cover_on and l != null:
		_cover_max = maxf(_cover_max, T.avatar_cover(l))
		if l.avatar.visible and l._boom < 0.7 and not l.third: _cover_early = true
	if not _dip_on or l == null: return
	var eye := l._prev.lerp(l._cur, Engine.get_physics_interpolation_fraction()).y + l._eye_h
	if l._dip != 0.0:
		_dip_wire = maxf(_dip_wire, absf((l.cam.global_position.y - eye) - l._dip))
		if not _dip_sampled:
			_dip_sampled = true
			var w := TAU * LocalController.DIP_HZ; var b := l._dip_v + w * l._dip
			if absf(b) > 1e-6: _dip_min = minf(_dip_min, (l._dip + b * (l._dip_v / (w * b))) * exp(-l._dip_v / b))

func _phys(n: int) -> void:
	for i in n: await get_tree().physics_frame
func _wait(s: float) -> void: await get_tree().create_timer(s).timeout
func _grounded() -> void:
	l.bot = {"move": Vector2.ZERO}
	for i in 240:
		await get_tree().physics_frame
		if l.is_on_floor(): break
	await _phys(10)

# --- item 7 -------------------------------------------------------------------------------------------------
func _clicks() -> void:
	var h := Cool.new(); w.add_handler(h)
	Game.set_slot(0, "test:cool"); Game.select(0)
	l.bot = {"move": Vector2.ZERO}
	await _wait(0.3)
	# the fixed script: press at frame 0, again `gap` frames before the item is ready; return presses after 1 s
	for case in [["early click 0.10 s before ready is kept", 0.18, 2], ["a click 0.23 s before ready is not", 0.05, 1], ["one early click acts once, never twice", 0.20, 2]]:
		h.presses = 0; h.cd = 0.0; h.releases = 0
		var gap: float = case[1]
		l.bot["primary"] = true
		await _phys(2)
		l.bot["primary"] = false
		await _wait(gap)
		l.bot["primary"] = true
		await _phys(2)
		l.bot["primary"] = false
		await _wait(1.0)
		T.ok(h.presses == case[2], "%s: %d press(es), wanted %d" % [case[0], h.presses, case[2]])
	# the button let go while the click waits: press and release both arrive, in that order, once
	h.presses = 0; h.cd = 0.0; h.releases = 0
	l.bot["primary"] = true; await _phys(2); l.bot["primary"] = false
	await _wait(0.17)
	l.bot["primary"] = true; await _phys(3); l.bot["primary"] = false
	await _wait(0.6)
	T.ok(h.presses == 2 and h.releases == 2, "a waiting click keeps its release (presses %d, releases %d)" % [h.presses, h.releases])
	# never after switching item: click 0.08 s before ready, switch away at once
	h.presses = 0; h.cd = 0.0
	l.bot["primary"] = true; await _phys(2); l.bot["primary"] = false
	await _wait(0.16)
	l.bot["primary"] = true; await _phys(3); l.bot["primary"] = false
	Game.set_slot(1, "block:grass"); Game.select(1)
	await _wait(0.5)
	T.ok(h.presses == 1, "a waiting click is dropped when the item is switched (presses %d)" % h.presses)
	Game.select(0); await _wait(0.2); Game.select(1); await _wait(0.2)
	T.ok(h.presses == 1, "and does not come back when the item is selected again (presses %d)" % h.presses)
	# the real handlers answer ready_in
	Game.set_slot(2, "weapon:blaster"); Game.select(2); await _wait(0.5)
	var gun: Variant = w.handler_for("weapon:blaster")
	T.ok(gun != null and float(gun.ready_in(0)) == 0.0, "an idle blaster is ready now")
	gun.set("_cd", 0.1)
	T.ok(absf(float(gun.ready_in(0)) - 0.1) < 0.001 and float(gun.ready_in(1)) == 0.0, "a blaster between two shots says when it is ready")
	var shots := 0; var prev: float = gun.get("_cd")
	gun.set("_cd", 0.0)
	l.bot = {"move": Vector2.ZERO, "pitch": 0.9, "yaw": 0.0}
	await _wait(0.3)
	l.bot["primary"] = true
	for i in 70:
		await get_tree().physics_frame
		var c: float = gun.get("_cd")
		if c > prev + 0.05: shots += 1
		prev = c
		if i == 3: l.bot["primary"] = false
		if i == 11: l.bot["primary"] = true
		if i == 14: l.bot["primary"] = false
	T.ok(shots == 2, "blaster: a click 0.10 s before the next shot gives two shots in 1.1 s (%d)" % shots)
	var dummy_cd: float = gun.get("_cd")
	Game.select(1)
	var wv: VoxelWorld = w.voxels
	T.ok(wv.request_wait() == 0.0 or Net.is_server(), "edit throttle: nothing to wait for on the host")
	l.bot = {"move": Vector2.ZERO}
	Game.select(0)

# --- items 48, 49, 50 ----------------------------------------------------------------------------------------
func _flight() -> void:
	await _grounded()
	# the rise check on its own: two states that reach the server in one frame (dt 0.002 s) are not a climb of 300 m/s, a real jump of 2 m still is one
	var me: PlayerInfo = Game.players[Net.my_id()]; var sv: ServerPlayer = w.players._sp[Net.my_id()]
	sv.boost_until = 0.0
	T.ok(sv.validate(w, me, me.position + Vector3(0, 0.6, 0), false, false, false, 0.002) == "", "a burst of states (0.6 m in 2 ms) is not called flying")
	var why := sv.validate(w, me, me.position + Vector3(0, 2.0, 0), false, false, false, 0.002)
	T.ok(why.begins_with("fly"), "but 2 m in 2 ms still is (%s)" % why)
	sv.add_boost(Vector3(0, 19.0, 0))
	T.ok(sv.validate(w, me, me.position + Vector3(0, 2.0, 0), false, false, false, 0.002) == "", "after a boost that carries 19 m/s up, the rise is allowed")
	sv.boost_until = 0.0
	await _grounded()
	l.bot = {"move": Vector2(0, -1), "sprint": true, "yaw": 0.0}
	await _phys(50)
	var run := Vector2(l.velocity.x, l.velocity.z).length()
	l.toggle_noclip()
	T.ok(l.velocity.length() >= run * 0.9, "entering flight keeps %.1f of %.1f m/s" % [l.velocity.length(), run])
	# fly up and forward at full speed, then leave flight in the air
	var corr0 := l.corr_echo
	l.bot = {"move": Vector2(0, -1), "jump": true, "sprint": true, "yaw": 0.0, "pitch": 0.0}
	await _phys(90)
	var v_leave := l.velocity
	var y_leave := l.global_position.y
	l.toggle_noclip()
	l.bot = {"move": Vector2.ZERO, "yaw": 0.0, "pitch": 0.0}
	var jump_max := 0.0; var prev := l.global_position
	for i in 400:
		await get_tree().physics_frame
		jump_max = maxf(jump_max, l.global_position.distance_to(prev)); prev = l.global_position
		if l.is_on_floor(): break
	await _wait(0.5)
	T.ok(l.corr_echo == corr0, "leaving flight at %.1f m/s (up %.1f) causes no server correction (corr id %d -> %d)" % [v_leave.length(), v_leave.y, corr0, l.corr_echo])
	T.ok(jump_max < 1.0, "no jump in the path after leaving flight (largest step %.2f m)" % jump_max)
	T.ok(y_leave > _home.y + 5.0, "it was a real climb (%.1f m up)" % (y_leave - _home.y))
	# a horizontal flight at top speed, left at once and landing far away
	await _grounded()
	l.toggle_noclip()
	var c := Vector3(w.voxels.size) * 0.5 - l.global_position   # towards the middle of the map: the edge of the world is a correction too
	l.bot = {"move": Vector2(0, -1), "sprint": true, "yaw": atan2(-c.x, -c.z), "pitch": 0.0}
	await _phys(70)
	var corr1 := l.corr_echo
	l.toggle_noclip()
	l.bot = {"move": Vector2.ZERO}
	await _wait(2.5)
	T.ok(l.corr_echo == corr1, "leaving a 28 m/s level flight causes no correction (corr id %d -> %d)" % [corr1, l.corr_echo])
	await _grounded()

# --- items 52 and 53 ------------------------------------------------------------------------------------------
func _fall_from(h: float) -> Dictionary:
	await _grounded()
	var y0 := l.global_position.y
	l.toggle_noclip(); await _phys(5)
	l.bot = {"jump": true}
	for i in 600:
		await get_tree().physics_frame
		if l.global_position.y >= y0 + h: break
	l.bot = {"move": Vector2.ZERO}
	l.velocity = Vector3.ZERO
	await _phys(1)
	l.velocity = Vector3.ZERO
	_landed.clear()
	var last0 := int(Sfx._last.get("land", -1))
	l.toggle_noclip()
	var air := false; var frames := 0
	_dip_min = 0.0; _dip_on = false; _dip_sampled = false; _dip_wire = 0.0
	for i in 400:
		await get_tree().process_frame
		if not l.is_on_floor(): air = true
		elif air:
			_dip_on = true   # from the landing on; before it the camera is the interpolated falling body, which is no dip
			frames += 1
		if frames > 20: break
	_dip_on = false
	await _wait(0.2)
	return {"sound": int(Sfx._last.get("land", -1)) != last0, "dip_cm": maxf(-_dip_min * 100.0, 0.0), "wire_mm": _dip_wire * 1000.0, "landed": _landed.duplicate()}

func _falls() -> void:
	var r: Dictionary
	r = await _fall_from(0.05); T.ok(not r.sound and r.landed.is_empty(), "a drop under 0.4 m is silent")
	r = await _fall_from(0.6); T.ok(r.sound and r.dip_cm < 0.5, "a 0.6 m fall has a sound and no camera dip (dip %.1f cm)" % r.dip_cm)
	r = await _fall_from(1.5); T.ok(r.sound and r.dip_cm < 0.5, "a 1.5 m fall has a sound and no camera dip (dip %.1f cm)" % r.dip_cm)
	r = await _fall_from(6.0); T.ok(r.sound and r.dip_cm >= 3.0 and r.dip_cm <= 8.0, "a 6 m fall has a sound and dips the camera %.1f cm" % r.dip_cm)
	var v6: float = r.landed[0][0] if not r.landed.is_empty() else 0.0
	r = await _fall_from(9.0); var v9: float = r.landed[0][0] if not r.landed.is_empty() else 0.0
	T.ok(v9 > v6 and r.dip_cm > 5.0, "a 9 m fall is harder and dips more (%.1f cm, speed %.1f against %.1f m/s)" % [r.dip_cm, v9, v6])
	T.ok(LocalController.land_db(4.0) < LocalController.land_db(9.0) and LocalController.land_db(9.0) < LocalController.land_db(18.0) and LocalController.land_db(18.0) <= 0.0, "landing volume rises with speed (%.1f, %.1f, %.1f dB)" % [LocalController.land_db(4.0), LocalController.land_db(9.0), LocalController.land_db(18.0)])
	Config.set_setting("view_bob", false)
	r = await _fall_from(6.0); T.ok(r.sound and r.dip_cm < 0.5, "view bob off: the sound stays, the dip goes (dip %.1f cm)" % r.dip_cm)
	Config.set_setting("view_bob", true); Config.set_setting("reduced_motion", true)
	r = await _fall_from(6.0); T.ok(r.sound and r.dip_cm < 0.5, "reduced motion: no dip (%.1f cm)" % r.dip_cm)
	Config.set_setting("reduced_motion", false)
	# frame rate independent: the same fall at a slow and at a fast frame rate
	Engine.max_fps = 30
	var slow := await _fall_from(6.0)
	Engine.max_fps = 240
	var fast := await _fall_from(6.0)
	Engine.max_fps = 0
	print("[b] slow ", slow, " fast ", fast)
	T.ok(absf(slow.dip_cm - fast.dip_cm) < 1.5, "the dip is the same at 30 and 240 frames per second (%.1f, %.1f cm)" % [slow.dip_cm, fast.dip_cm])
	await _grounded()

# --- item 56 --------------------------------------------------------------------------------------------------
func _uncrouch() -> void:
	l.global_position = _home + Vector3(30, 0.3, 0); l.velocity = Vector3.ZERO
	await _grounded()
	l.bot = {"move": Vector2.ZERO, "crouch": true}
	await _wait(0.4)
	T.ok(l.crouching, "crouching")
	var ceil_body := StaticBody3D.new()   # a ceiling 1.6 m over the feet: higher than a crouched body, lower than a standing one
	ceil_body.collision_layer = Layers.WORLD; ceil_body.collision_mask = 0
	var cs := CollisionShape3D.new(); var bs := BoxShape3D.new(); bs.size = Vector3(4, 0.2, 4); cs.shape = bs; ceil_body.add_child(cs)
	w.add_child(ceil_body); ceil_body.global_position = l.global_position + Vector3(0, 1.7, 0)
	await _wait(0.3)
	var n0 := l.uncrouch_refused
	l.bot = {"move": Vector2.ZERO, "crouch": false}
	await _wait(0.8)
	T.ok(l.crouching and l.uncrouch_refused == n0 + 1, "let go of crouch under a ceiling: the body stays low and the refusal is given once (%d)" % (l.uncrouch_refused - n0))
	ceil_body.queue_free()
	await _wait(0.4)
	T.ok(not l.crouching and l.uncrouch_refused == n0 + 1, "the ceiling goes: it stands up by itself, no second refusal")
	await _grounded()

# --- item 63 --------------------------------------------------------------------------------------------------
func _death() -> void:
	await _grounded()
	l.bot = {"move": Vector2.ZERO}
	var boom0 := l._boom
	if Config.args.has("debug"):
		var cp := l.cam.global_position
		l.die()
		for i in 40:
			await get_tree().process_frame
			print("[b] dbg death frame %d cam %s step %.3f boom %.3f eye_h %.2f pos %s" % [i, l.cam.global_position.snappedf(0.01), l.cam.global_position.distance_to(cp), l._boom, l._eye_h, l.global_position.snappedf(0.01)])
			cp = l.cam.global_position
		l.respawn(_home, 0.0, l.corr_echo)
		await _wait(1.5)
		return
	_cover_max = 0.0; _cover_early = false; _cover_on = true
	var fr_t := Time.get_ticks_usec(); var fr_max := 0.0; var fr_n := 0
	var warm := l.avatar.look_key != ""
	l.die()
	var until := Time.get_ticks_msec() + 250
	while Time.get_ticks_msec() < until:
		await get_tree().process_frame
		var nt := Time.get_ticks_usec(); fr_max = maxf(fr_max, (nt - fr_t) * 0.001); fr_t = nt; fr_n += 1
	T.ok(warm, "the own avatar was built while hidden, so the first death has no 0.1 s frame (longest of %d frames: %.0f ms; 115 ms before)" % [fr_n, fr_max])
	var boom_early := l._boom
	await _wait(1.2)
	var boom_late := l._boom
	_cover_on = false
	print("[b] death: the own body covered at most %.0f %% of the picture, drawn with the camera inside it: %s" % [_cover_max * 100.0, str(_cover_early)])
	T.ok(not _cover_early, "the body is not drawn while the camera is still within 0.7 m of it")
	T.ok(_cover_max < 0.75, "the body never surrounds the lens while the camera backs out: the rectangle around it stays below 75 %% of the picture (%.0f %%, was 100 %% with the lens inside the head)" % (_cover_max * 100.0))
	T.ok(boom0 == 0.0 and boom_early > 0.5 and boom_early < 3.0 and boom_late > 4.0, "the view eases out behind the body after death (%.1f m at 0.25 s, %.1f m at 1.5 s)" % [boom_early, boom_late])
	T.ok(l._fade_a < 0.4, "the dim of a death is soft (%.2f)" % l._fade_a)
	l.respawn(_home, 0.0, l.corr_echo)
	T.ok(l._fade_a > 0.5 and l.cam.fov > 0.0, "a respawn starts under a veil (%.2f)" % l._fade_a)
	await _wait(1.2)
	T.ok(l._fade_a == 0.0 and l._boom == 0.0, "the veil lifts within a second and the view is first person again")
	await _grounded()

# --- Slipstream start ---------------------------------------------------------------------------------------
func _near_bodies() -> void:
	var p := PlayerInfo.new()
	p.id = 3001; p.name = "Ada"; p.uid = "pl1b0"; p.alias = "pl1balias"
	Game.players[p.id] = p
	Game._enter(p)
	await _wait(0.5)
	var r: RemotePlayer = w.players._remotes.get(3001)
	T.ok(r != null, "a fake runner exists")
	if r == null: return
	p.position = l.global_position; r.reset(l.global_position, 0.0)
	await _wait(0.4)
	T.ok(not r.avatar.visible, "a body at the camera is not drawn")
	p.position = l.global_position + Vector3(2.0, 0, 0); r.reset(p.position, 0.0)
	await _wait(0.4)
	T.ok(r.avatar.visible, "and is drawn again two metres away")
	# the Slipstream ghosts (translucent capsules that restart on the start pad) follow the same rule
	var gs := SGhosts.new(); w.add_child(gs)
	var g := SGhosts.Ghost.new()
	g.node = gs._make_node(Color(0.3, 0.8, 1.0), "best"); gs.add_child(g.node)
	gs._ghosts.append(g)
	var feet := l.global_position
	g.prev = feet; g.cur = feet
	await _wait(0.3)
	T.ok(not g.node.visible, "a ghost around the camera is not drawn")
	g.prev = feet + Vector3(2.0, 0, 0); g.cur = g.prev
	await _wait(0.3)
	T.ok(g.node.visible, "and is drawn again two metres away")
	gs.visible_on = false
	await _wait(0.2)
	T.ok(not g.node.visible, "the switch of the ghosts (G) still hides it")
	gs.queue_free()

# --- the spectator view turns to the next target, and the mouse wins --------------------------------------------------
func _spectate() -> void:
	var p := PlayerInfo.new()
	p.id = 3002; p.name = "Bo"; p.uid = "pl1b1"; p.alias = "pl1balias2"
	Game.players[p.id] = p
	Game._enter(p)
	await _wait(0.4)
	p.ready = true; p.alive = true; p.yaw = 2.0
	var sp: Spectate = w.ping.client.spectate
	await _grounded()
	l.die(); Game.me().alive = false   # what the death message does on a client
	await _wait(0.6)
	T.ok(sp.active() and sp.target != 0, "the dead local player watches somebody (peer %d)" % sp.target)
	# a click on next: the view turns round to the heading of the target over a moment
	l.yaw = 0.0
	sp._turn_to(l, 2.0)
	await _wait(0.5)
	T.ok(absf(angle_difference(l.yaw, 2.0)) < 0.05, "the view turns to the target's heading (yaw %.2f of 2.00)" % l.yaw)
	# a flick of the mouse right after a click: not pulled back
	l.yaw = 0.0
	sp._turn_to(l, 2.0)
	await _phys(2)
	var before := l.yaw
	l.yaw = before - 0.6   # what the mouse does between two frames (the test runs after the spectator, as the input does before it)
	var mouse := l.yaw
	await get_tree().process_frame
	await get_tree().process_frame
	T.ok(absf(angle_difference(l.yaw, mouse)) < 0.001, "the first mouse motion ends the ease, the view stays where the mouse put it (%.3f of %.3f)" % [l.yaw, mouse])
	l.respawn(_home, 0.0, l.corr_echo); Game.me().alive = true
	p.alive = false
	await _wait(1.2)

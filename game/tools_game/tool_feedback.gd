class_name ToolFeedback
extends Node
## OWNER B. Every click with a tool is answered at once on this client, before the server replies: gun parts and kick,
## a click or hum with a little pitch variation, muzzle glow, a short beam to the aim point and a reaction of the
## crosshair. The answer says what the click will do: it hits something useful, there is nothing there, it is not
## allowed, the target is too far, it waits for the second click (weld, rope, axis, wire: the first object is marked and a
## live line follows the aim), it worked (spark at the target) or the server refused it after the fact.
## Outcomes are decided from what this client knows (props, owners, mode rules); the server stays the judge.
enum Outcome { HIT, NONE, DENIED, FAR, WAIT, SUCCESS, REFUSED }
const COLORS := {
	Outcome.HIT: Color(0.55, 1.0, 0.75), Outcome.NONE: Color(0.75, 0.8, 0.85), Outcome.DENIED: Color(1.0, 0.3, 0.25),
	Outcome.FAR: Color(1.0, 0.72, 0.25), Outcome.WAIT: Color(0.5, 0.85, 1.0), Outcome.SUCCESS: Color(1.0, 1.0, 0.8),
	Outcome.REFUSED: Color(1.0, 0.3, 0.25)}
const LINK_TOOLS := ["weld", "rope", "axis"]
const SPARK_FX := ["weld", "rope", "remove", "freeze", "unfreeze", "punt", "tool", "physgun_grab"]
## Tools whose own handlers are in other systems (the fire starter, the bucket, the conveyor, the seed bag) get the same first answer as the tools of this file: hand,
## crosshair and sound at once. r: the tool uses R (so R is an action and not "nothing there"); model: a borrowed tool-gun in the hand when the tool has no model.
const FOREIGN := {"bucket": {"r": false, "model": false}, "flint": {"r": false, "model": false}, "belt": {"r": true, "model": true}, "seeds": {"r": true, "model": true}}
const COOLDOWN_SOUND_DB := -10.0

var world: World
var sound := ToolSound.new()
var hold := HoldSound.new()    ## hum and strain while a prop is held (audio/hold_sound.gd)
var reticle: ToolReticle
var pending := {}          ## link tools: {tool, pid, local} while the first object is chosen
var last_outcome := -1     ## the latest cue of any kind
var clicked := -1          ## outcome of the latest click
var wire_frame := -1       ## process frame of the latest wire cue (tests)
var _hover_pid := 0
var _line: MeshInstance3D
var _marker: MeshInstance3D
var _aim_to := Vector3.ZERO
var _aim_from := Vector3.ZERO
var _tool := ""
var _work_t := 0.0
var _hum := false
var _punt_until := 0   ## msec: the server drops a second punt inside this window, so the client shows no cue for it
var _item := ""         ## the item last seen in hand (borrowed models follow it)
var _none_ms := -10000      ## msec of the latest "nothing there" answer for a tool of another system (their server's "did nothing" error stays silent for it)
var _held_t := 0.0       ## seconds the main button has been down with nothing to do
var _pulse: HandPulse    ## the generic answer in the hand of a tool that has no model of its own
var _borrowed: ToolView  ## a tool-gun held for belt and seeds (and the wire tool: _wire_view)

func setup(w: World) -> void:
	world = w; hold.world = w
	add_child(sound)
	if Net.is_dedicated(): return
	reticle = ToolReticle.new(); add_child(reticle)
	_line = MeshInstance3D.new(); _line.mesh = ImmediateMesh.new(); _line.material_override = Fx.ribbon_material(1.3)
	_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; _line.top_level = true
	_line.custom_aabb = AABB(Vector3(-300, -300, -300), Vector3(600, 600, 600)); _line.visible = false
	add_child(_line)
	_marker = MeshInstance3D.new()
	var qm := QuadMesh.new(); qm.size = Vector2.ONE * 0.35
	var gm := StandardMaterial3D.new(); gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; gm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; gm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED; gm.albedo_texture = Fx.soft_texture()
	gm.no_depth_test = true
	qm.material = gm; _marker.mesh = qm; _marker.top_level = true; _marker.visible = false
	_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_marker)

# --- classification -----------------------------------------------------------------------------------
func _may(tool: String, prop: Prop) -> bool:
	var me := Game.me()
	if me == null or prop == null: return false
	if not world.props.may_modify(me, prop): return false
	return world.mode == null or world.mode.can_use_tool(me, tool, prop)

## A prop another player holds cannot be grabbed; a heavy one is refused (the server limit is only known on a host).
func _taken(tool: String, prop: Prop) -> bool:
	if prop.held_by != 0 and prop.held_by != Net.my_id(): return true
	return tool == "physgun" and Net.is_server() and prop.mass > float(Config.sv("physgun_max_mass", 3000.0))

func _prop_of(hit: Dictionary) -> Prop:
	return world.props.get_prop(hit.get("ref", 0)) if hit.get("kind", "") == "prop" else null

## What a click of `action` ("primary", "secondary", "reload") with `tool` would do on `hit` (a World.aim result).
func classify(tool: String, action: String, hit: Dictionary) -> int:
	var prop := _prop_of(hit)
	var dist: float = hit.get("dist", 0.0)
	var holding := world.tools.local_hold != 0
	# a mode that forbids the tool answers at once, also on empty air (the server refuses every request, prop or not)
	if not holding and tool != "wire" and world.mode != null and Game.me() != null and not world.mode.can_use_tool(Game.me(), tool, prop):
		return Outcome.DENIED
	match tool:
		"physgun":
			if action == "reload":
				return Outcome.HIT if (prop != null and prop.user_frozen and _may(tool, prop)) or _own_frozen() else Outcome.NONE
			if action == "secondary" and holding: return Outcome.HIT
			if action == "primary" and holding: return Outcome.NONE
			if prop == null: return Outcome.NONE
			if not _may(tool, prop) or _taken(tool, prop): return Outcome.DENIED
			return Outcome.HIT
		"gravgun":
			if action == "reload": return Outcome.NONE
			if holding: return Outcome.HIT
			if prop == null: return Outcome.NONE
			if not _may(tool, prop): return Outcome.DENIED
			if action == "secondary" and _taken(tool, prop): return Outcome.DENIED
			if dist > (ToolServer.PUNT_REACH if action == "primary" else ToolServer.GRAV_REACH): return Outcome.FAR
			return Outcome.DENIED if prop.mass > ToolServer.GRAV_MAX_MASS or prop.user_frozen else Outcome.HIT
		"weld", "rope", "axis":
			if action != "primary":
				return Outcome.HIT if not pending.is_empty() else Outcome.NONE   # cancel
			var block: bool = hit.get("kind", "") == "block" and tool != "axis"
			if pending.is_empty():
				if prop == null: return Outcome.NONE
				return Outcome.WAIT if _may(tool, prop) else Outcome.DENIED
			if prop != null:
				if prop.pid == int(pending.pid): return Outcome.DENIED
				return Outcome.HIT if _may(tool, prop) else Outcome.DENIED
			return Outcome.HIT if block else Outcome.NONE
		"thruster", "remover":
			if prop == null: return Outcome.NONE
			return Outcome.HIT if _may(tool, prop) else Outcome.DENIED
		"paint":
			if action == "reload": return Outcome.HIT
			if prop == null: return Outcome.NONE
			return Outcome.HIT if _may(tool, prop) else Outcome.DENIED
	return Outcome.NONE

func _own_frozen() -> bool:
	for p: Prop in world.props.props.values():
		if p.user_frozen and p.owner_peer == Net.my_id(): return true
	return false

# --- reactions --------------------------------------------------------------------------------------------
## Called on a button press. view: the ToolView of the tool in hand (may be null); from / dir: the aim.
func react(tool: String, action: String, hit: Dictionary, view: ToolView, from: Vector3, dir: Vector3) -> int:
	var o := classify(tool, action, hit)
	if tool == "gravgun" and action == "primary" and o == Outcome.HIT:
		var now := Time.get_ticks_msec()
		if now < _punt_until: return cooldown_cue(view)   # the server ignores a punt inside its cooldown: no recoil, no sound of success
		_punt_until = now + ToolServer.PUNT_CD_MS
	return react_as(o, tool, action, hit, view, from, dir)

## A click inside the cooldown of the punt (item 28, with the arc on the crosshair, item 14): the claws jolt shut and a dry low tick says "not yet". It is not the
## "nothing there" answer: that one is a light chirp and a pulse, and means there was nothing to act on.
func cooldown_cue(view: ToolView) -> int:
	last_outcome = Outcome.NONE; clicked = Outcome.NONE
	var anim: ToolGunAnim = view.gun.tool_anim if view != null and view.gun != null else null
	if anim != null: anim.cooldown()
	sound.play("click", "gravgun_cd", 0.6, COOLDOWN_SOUND_DB)
	if reticle: reticle.pulse(Color(1.0, 0.72, 0.25), 0.45)
	return Outcome.NONE

## The same, for tools that decide the outcome themselves (the wire tool).
func react_as(o: int, tool: String, action: String, hit: Dictionary, view: ToolView, from: Vector3, dir: Vector3) -> int:
	last_outcome = o; clicked = o
	var anim: ToolGunAnim = view.gun.tool_anim if view != null and view.gun != null else null
	var col: Color = COLORS[o]
	var to: Vector3 = hit.get("pos", from + dir * 6.0)
	if o == Outcome.NONE: to = from + dir * 5.0
	if anim != null:
		anim.react(o, action)
		if tool == "gravgun" and action == "primary" and o == Outcome.HIT: anim.punt()
	_sound(tool, action, o)
	var src := _source(view)
	if src != null:
		var tc: Color = ToolView.TOOL_COLORS.get(tool, Color.WHITE)
		var pulse_col := tc.lerp(col, 0.65 if o == Outcome.DENIED or o == Outcome.FAR else 0.0)
		if world.tools.beams: world.tools.beams.pulse(src, to, pulse_col, 0.1 if o != Outcome.NONE else 0.12, 0.8 if o == Outcome.NONE else 1.0, o == Outcome.NONE)
	elif view == null and _pulse != null: _pulse.pulse(col, 1.0 if o != Outcome.NONE else 0.6)   # a tool without a model of its own
	if reticle: reticle.pulse(col, 1.0 if o != Outcome.NONE else 0.5)
	if tool == "gravgun" and action == "primary" and o == Outcome.HIT: _camera_kick(0.012)
	# the link tools remember the first object
	if LINK_TOOLS.has(tool):
		if action == "primary" and o == Outcome.WAIT:
			var prop := _prop_of(hit)
			pending = {"tool": tool, "pid": prop.pid, "local": prop.to_local(hit.pos)}
			if anim: anim.set_pending(true)
		elif action != "primary" or pending.is_empty() or o == Outcome.HIT:
			clear_pending()
	return o

## Where a click's short beam starts: the muzzle of the tool in the camera, or the tool in the hand of the own body in third person (the camera model is hidden then).
func _source(view: ToolView) -> Node3D:
	var l := world.players.local
	if l != null and l.is_third() and l.avatar != null and l.avatar.visible: return l.avatar
	return view.muzzle if view != null and view.muzzle != null and view.is_inside_tree() else null

## The wheel turns the held distance (item 8, and 5 frames before): the claws slide in or out, a soft tick whose pitch is the distance, and a dull knock at the end of the range.
func wheel_cue(view: ToolView, dir: int, dist: float, moved: bool) -> void:
	var anim: ToolGunAnim = view.gun.tool_anim if view != null and view.gun != null else null
	if anim != null: anim.wheel(dir, moved)
	if moved: sound.play("snap", "wheel", lerpf(0.8, 1.5, clampf(log(dist / 1.2) / log(50.0), 0.0, 1.0)), -12.0)
	else: sound.play("click", "wheel_end", 0.55, -9.0)
	if reticle: reticle.pulse(Color(0.5, 0.85, 1.0), 0.35)

## True while the answer to a click at nothing was given a moment ago: a tool of another system whose server then says "did nothing" has no second error to add.
func quiet_deny() -> bool: return Time.get_ticks_msec() - _none_ms < 700

func clear_pending() -> void:
	pending = {}
	if _line: _line.visible = false
	if _marker: _marker.visible = false

func _sound(tool: String, action: String, o: int) -> void:
	var key := tool + str(o)
	match o:
		Outcome.HIT: sound.play("click", key, {"physgun": 0.95, "gravgun": 0.8, "weld": 1.2, "rope": 1.05, "axis": 1.1, "thruster": 0.85, "remover": 0.7, "paint": 1.35}.get(tool, 1.0), -4.0)
		Outcome.WAIT: sound.play("toggle", key, 1.25, -4.0)
		Outcome.NONE: sound.play("none", key, 1.0, -9.0)
		Outcome.DENIED: sound.play("deny", key, 1.0, -4.0)
		Outcome.FAR: sound.play("error", key, 0.7, -9.0)

func _camera_kick(amount: float) -> void:
	if Comfort.shake() <= 0.0: return
	var l := world.players.local
	if l != null: l.kick += amount * Comfort.shake()

## The server did it: a spark at the target. fx: PropNet.FX name.
func success(fx: String, pos: Vector3) -> void:
	if Net.is_dedicated() or not SPARK_FX.has(fx): return
	var l := world.players.local
	if l == null or l.global_position.distance_to(pos) > 45.0: return
	var col := Color(1.0, 0.85, 0.5)
	match fx:
		"weld", "rope": col = Color(1.0, 0.85, 0.3)
		"remove": col = Color(0.9, 0.9, 1.0)
		"freeze": col = Color(0.5, 0.9, 1.0)
		"unfreeze": col = Color(1.0, 0.7, 0.4)
		"punt": col = Color(1.0, 0.6, 0.2)
	Fx._sparks(world, pos, Vector3.UP, 120.0, int(8 * Quality.dust_scale()) + 2, 3.5, 0.3, col)
	if fx == "weld" or fx == "rope" or fx == "tool": Fx._flash(world, pos, col, 1.2, 2.5, 0.08)
	if reticle and fx != "physgun_grab": reticle.pulse(COLORS[Outcome.SUCCESS], 0.8)

## The server refused a request this client thought was fine (PropNet.DENY).
func refused(why: String) -> void:
	last_outcome = Outcome.REFUSED
	if why == "same" or why == "limit" or why == "gone": clear_pending()
	var view := world.tools.current_view()
	if view != null and view.gun != null and view.gun.tool_anim != null: view.gun.tool_anim.react(Outcome.REFUSED, "primary")
	sound.play("error", "refused", 0.85, -2.0)
	if reticle: reticle.pulse(COLORS[Outcome.REFUSED], 1.2)

# --- tools of other systems: the same first answer ------------------------------------------------------------------
## The press of the main button, the second button or R with the fire starter, the bucket, the conveyor or the seed bag is answered here, in the frame of the
## press: hand (their own model kicks; a tool-gun is borrowed for those without one, a glow where the others have none), crosshair and sound, and with nothing
## aimed at it is the very answer every other tool gives for "nothing there". What the click then does is the business of the tool's own handler and the server.
func _input(ev: InputEvent) -> void:
	if world == null or Net.is_dedicated() or ev.is_echo() or not ev.is_pressed() or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED: return
	var action := "primary" if ev.is_action_pressed("primary") else ("secondary" if ev.is_action_pressed("secondary") else ("reload" if ev.is_action_pressed("reload") else ""))
	if action == "": return
	var item := Game.item()
	if not item.begins_with("tool:") or not FOREIGN.has(item.get_slice(":", 1)): return
	var l := world.players.local
	if l == null or not l.alive or l.seat != null or l.frozen: return
	foreign(item.get_slice(":", 1), action)

## The first answer for a tool of another system. Public so a test can press without the input system.
func foreign(tool: String, action: String) -> int:
	var l := world.players.local
	if l == null: return -1
	var from := l.eye_pos(); var dir := l.look_dir()
	var hit := world.aim(from, dir, PropNet.TOOL_RANGE, Layers.WORLD | Layers.PROPS)
	var o := Outcome.HIT if not hit.is_empty() and (action != "reload" or FOREIGN[tool].r) else Outcome.NONE
	var view: ToolView = _borrowed if is_instance_valid(_borrowed) else null
	var r := react_as(o, tool, action, hit, view, from, dir)
	if o == Outcome.NONE: _none_ms = Time.get_ticks_msec()
	if view == null:   # the bucket and the fire starter move their own model; the glow is added to it
		var cam := world.players.camera()
		if cam != null:
			for c in cam.get_children(): if c is SimToolView: (c as SimToolView).use()
	return r

## Follows the item in hand: a borrowed tool-gun for the tools that have no model, the glow for those whose model is somebody else's.
func _process(_dt: float) -> void:
	_follow_item()
	_draw_link()

func _follow_item() -> void:
	if world == null or Net.is_dedicated(): return
	var item := Game.item()
	if item == _item: return
	_item = item
	if is_instance_valid(_borrowed): _borrowed.queue_free()
	_borrowed = null
	if is_instance_valid(_pulse): _pulse.queue_free()
	_pulse = null
	var tool := item.get_slice(":", 1) if item.begins_with("tool:") else ""
	if not FOREIGN.has(tool): return
	var cam := world.players.camera()
	if cam == null: _item = ""; return   # no camera yet: look again next frame
	if FOREIGN[tool].model:
		_borrowed = ToolView.new(); _borrowed.build(tool); cam.add_child(_borrowed)
	else:
		_pulse = HandPulse.new(); cam.add_child(_pulse)

# --- the wire tool (logic/wire_tool.gd) borrows the hand model and the cues ------------------------------------
var _wire_view: ToolView

func wire_select(on: bool) -> void:
	if on and (_wire_view == null or not is_instance_valid(_wire_view)):
		var cam := world.players.camera()
		if cam != null and not Net.is_dedicated():
			_wire_view = ToolView.new(); _wire_view.build("wire"); cam.add_child(_wire_view)
	elif not on:
		if is_instance_valid(_wire_view): _wire_view.queue_free()
		_wire_view = null
		deselect()

## outcome as ToolFeedback.Outcome; hit: the aim (World.aim result, may be empty)
func wire_cue(action: String, o: int, hit: Dictionary) -> void:
	var l := world.players.local
	if l == null: return
	wire_frame = Engine.get_process_frames()
	react_as(o, "wire", action, hit, _wire_view if is_instance_valid(_wire_view) else null, l.eye_pos(), l.look_dir())

func wire_tick(hit: Dictionary, o: int, pending_wire: bool, dt: float) -> void:
	var l := world.players.local
	if l == null: return
	_tool = "wire"
	var active := l.alive and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if reticle: reticle.set_hover(o if active else -1, ToolView.TOOL_COLORS["wire"])
	var view: ToolView = _wire_view if is_instance_valid(_wire_view) else null
	if view != null and view.gun != null and view.gun.tool_anim != null: view.gun.tool_anim.set_pending(pending_wire)

# --- continuous: hover, preview line, idle work ---------------------------------------------------------------
## Each physics frame while a tool is selected. hit: the aim ray; button: the main button is held.
func tick(tool: String, hit: Dictionary, view: ToolView, from: Vector3, dir: Vector3, button: bool, dt: float) -> void:
	if _tool != tool:
		_tool = tool; clear_pending(); _hover(0)
	_aim_from = from
	_aim_to = hit.get("pos", from + dir * 6.0)
	hold.tick(tool, dt)
	var o := classify(tool, "primary", hit)
	var l := world.players.local
	var active := l != null and l.alive and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if reticle: reticle.set_hover(o if active else -1, ToolView.TOOL_COLORS.get(tool, Color.WHITE))
	# a useful prop under the crosshair gets a soft outline
	var prop := _prop_of(hit)
	_hover(prop.pid if prop != null and active and (o == Outcome.HIT or o == Outcome.WAIT) else 0)
	# the button is down and nothing happens: keep the gun visibly working, quietly
	var anim: ToolGunAnim = view.gun.tool_anim if view != null and view.gun != null else null
	var working := button and active and world.tools.local_hold == 0 and (o == Outcome.NONE or o == Outcome.FAR)
	# a held thing that is blocked or too heavy (hold.strain, from where the prop is against where the aim wants it): the tool shivers and the beam shivers and thins
	var sk := hold.strain if world.tools.local_hold != 0 else 0.0
	if world.tools.beams: world.tools.beams.strain = sk
	if reticle: reticle.set_cooldown(clampf(float(_punt_until - Time.get_ticks_msec()) / float(ToolServer.PUNT_CD_MS), 0.0, 1.0) if tool == "gravgun" else 0.0)
	if anim:
		anim.set_working(working)
		anim.set_pending(not pending.is_empty())
		anim.set_strain(sk)
	if working:
		_work_t += dt; _held_t += dt
		var src := _source(view)
		if _work_t > (0.28 if Quality.level() >= 1 else 0.6) and src != null and world.tools.beams:
			_work_t = 0.0
			var to := from + dir * (3.0 + randf() * 2.0)
			world.tools.beams.pulse(src, to, ToolView.TOOL_COLORS.get(tool, Color.WHITE), 0.09, 0.45, true)
		if not _hum and _held_t > 0.4: _hum = true; Sfx.start_loop("tool_idle", "physgun_hum", null, -20.0)   # a click is the same short answer for every tool: the hum is for a button that stays down
	else:
		_held_t = 0.0; _work_t = 0.0
		if _hum: _hum = false; Sfx.stop_loop("tool_idle")

func _hover(pid: int) -> void:
	if pid == _hover_pid: return
	var old := world.props.get_prop(_hover_pid)
	if old != null and old.highlight() == 3: old.set_highlight(0)
	_hover_pid = pid
	var p := world.props.get_prop(pid)
	if p != null and p.highlight() == 0: p.set_highlight(3)

func deselect() -> void:
	_tool = ""; clear_pending(); _hover(0); hold.stop()
	if _hum: _hum = false; Sfx.stop_loop("tool_idle")
	if world.tools.beams: world.tools.beams.strain = 0.0
	if reticle: reticle.set_hover(-1, Color.WHITE); reticle.set_cooldown(0.0)

func _draw_link() -> void:
	if _line == null: return
	if pending.is_empty() or _tool != str(pending.tool):
		_line.visible = false; _marker.visible = false; return
	var prop := world.props.get_prop(int(pending.pid))
	if prop == null: clear_pending(); return
	var a := prop.to_global(pending.local as Vector3)
	var b := _aim_to
	var cam := get_viewport().get_camera_3d()
	var cp: Vector3 = cam.global_position if cam else a + Vector3.UP * 3.0
	var t := Time.get_ticks_msec() * 0.001
	var col: Color = ToolView.TOOL_COLORS.get(_tool, Color.WHITE)
	var pts := PackedVector3Array()
	var len := a.distance_to(b)
	var sag := minf(len * 0.18, 1.6) if _tool == "rope" else 0.0
	for i in 21:
		var k := float(i) / 20.0
		pts.append(a.lerp(b, k) + Vector3.DOWN * sag * 4.0 * k * (1.0 - k))
	var flick := 0.75 + 0.25 * sin(t * 18.0)
	Fx.ribbon_mesh(_line.mesh, pts, cp, 0.012, Color(col.r, col.g, col.b, 0.85 * flick) * 1.6, 0.0)
	_line.visible = len > 0.2
	_marker.visible = true
	_marker.global_position = a
	((_marker.mesh as QuadMesh).material as StandardMaterial3D).albedo_color = Color(col.r, col.g, col.b, 0.5 + 0.3 * sin(t * 8.0))
	_marker.scale = Vector3.ONE * (0.9 + 0.25 * sin(t * 8.0))

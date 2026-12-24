class_name Spectate
extends Control
## Client: dead players watch (docs/DEPTH.md item 268). While the local player is dead the camera follows a living player:
## left click for the next, right click for the previous, the mouse orbits. Where the mode lets players fly (`can_noclip`, the
## Sandbox) C switches to a free camera that flies with the movement keys (Sprint is faster, Crouch goes down). A mode that
## runs its own spectating (`spectates_itself`, Last Zone) keeps it. In team modes only teammates can be watched. A bar at the top
## says who it is. It runs after the controller each frame (process priority) and only moves the camera; nothing is sent.
## Keys are the actions primary, secondary, camera (C), jump, crouch, sprint and the movement actions.
const DIST := 3.2
const FREE_SPEED := 12.0
var world: World
var target := 0              ## peer being watched, 0 none
var free := false            ## the free camera is on
var _free_pos := Vector3.ZERO
var _cam_pos := Vector3.ZERO  ## the followed camera position, eased: it flows from the camera of the death view to the first target and from one target to the next
var _cam_live := false
var _ease_yaw := 0.0          ## seconds left of easing the view round to the new target's heading (a click on next or previous)
var _yaw_goal := 0.0
var _yaw_eased := 0.0         ## the yaw the ease left last frame: if the view is elsewhere now, the mouse moved it, and the ease stops
var _bar := UIKit.panel("Dark")
var _name := UIKit.label("", 26, BYTheme.TEXT, "OutlinedBody")
var _hint := UIKit.muted("", 18)

func _init() -> void:
	process_priority = 100
	UIKit.full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := UIKit.vbox(0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE; _hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.autowrap_mode = TextServer.AUTOWRAP_OFF
	v.add_child(_name); v.add_child(_hint)
	_bar.add_child(v)
	_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE)
	_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_bar.position.y = 90.0
	add_child(_bar)
	_bar.visible = false

## Peers the viewer may watch: living, ready, not the viewer; in a team mode only the viewer's team.
static func targets_for(w: World, viewer: PlayerInfo) -> Array[int]:
	var out: Array[int] = []
	for p: PlayerInfo in Game.players.values():
		if p.id == viewer.id or not p.alive or not p.ready or p.disguise != "": continue
		if w.mode.uses_teams() and viewer.team != 0 and p.team != viewer.team: continue
		out.append(p.id)
	out.sort()
	return out

## The next (dir 1) or previous (dir -1) target after `current` in `list`; the first one when `current` is not in it.
static func step(list: Array[int], current: int, dir: int) -> int:
	if list.is_empty(): return 0
	var i := list.find(current)
	return list[0] if i < 0 else list[posmod(i + dir, list.size())]

## Does this client spectate now (the player is dead and the mode leaves it to us)?
func active() -> bool:
	var me := Game.me()
	return me != null and not me.alive and me.ready and Game.is_ready(Net.my_id()) and not world.mode.spectates_itself()

func can_fly() -> bool:
	var me := Game.me()
	return me != null and world.mode.can_noclip(me)

func _process(dt: float) -> void:
	var l := world.players.local
	if l == null: return
	if not active():
		if _bar.visible: _bar.visible = false; target = 0; free = false
		_cam_live = false
		return
	var me := Game.me()
	var list := targets_for(world, me)
	if not list.has(target): target = step(list, target, 1) if not list.is_empty() else 0
	if target == 0 and not free: _bar.visible = false; return   # nobody to watch: the default body camera stays
	var playing := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if playing:
		if Input.is_action_just_pressed("primary") and not free: target = step(list, target, 1); _turn_to(l, _yaw_of(target))
		elif Input.is_action_just_pressed("secondary") and not free: target = step(list, target, -1); _turn_to(l, _yaw_of(target))
		elif Input.is_action_just_pressed("camera") and can_fly():
			free = not free
			if free: _free_pos = l.cam.global_position
	_bar.visible = true
	if free:
		if playing: _fly(l, dt)
		l.cam.global_transform = Transform3D(Basis.from_euler(Vector3(l.pitch, l.yaw, 0.0)), _free_pos)
		l.hide_near_bodies(_free_pos)   # flying through somebody is not looking out of his head
		_cam_live = false
		_name.text = "Free camera"
		_hint.text = "WASD fly   Jump up   Crouch down   Sprint faster   C back to players"
		return
	var head := _head_of(target)
	var look := Basis.from_euler(Vector3(l.pitch, l.yaw, 0.0))
	var back := look * Vector3.BACK
	var reach := DIST
	var hit := world.aim(head, back, DIST + 0.3, Layers.WORLD)
	if not hit.is_empty(): reach = maxf(0.3, float(hit.dist) - 0.3)
	if _ease_yaw > 0.0:   # the view turns to the new target's heading over a moment; the mouse wins: the first mouse motion ends the ease
		if absf(angle_difference(_yaw_eased, l.yaw)) > 0.0002: _ease_yaw = 0.0
		else:
			_ease_yaw -= dt
			l.yaw = lerp_angle(l.yaw, _yaw_goal, 1.0 - exp(-dt * 14.0))
			_yaw_eased = l.yaw
	var want := head + back * reach
	if not _cam_live: _cam_pos = l.cam.global_position; _cam_live = true   # start from where the death view was: no cut
	_cam_pos = want if Comfort.reduced_motion() else _cam_pos.lerp(want, 1.0 - exp(-dt * 9.0))   # about 0.25 s to settle; reduced motion cuts
	l.cam.global_transform = Transform3D(look, _cam_pos)
	var tp: PlayerInfo = Game.players.get(target)
	_name.text = "Watching %s" % (tp.name if tp != null else "nobody")
	_hint.text = "Click next   Right click previous" + ("   C free camera" if can_fly() else "")

func _turn_to(l: LocalController, yaw: float) -> void:
	if Comfort.reduced_motion(): l.yaw = yaw; return
	_yaw_goal = yaw; _ease_yaw = 0.35; _yaw_eased = l.yaw

func _yaw_of(peer: int) -> float:
	var p: PlayerInfo = Game.players.get(peer)
	return p.yaw if p != null else 0.0

func _head_of(peer: int) -> Vector3:
	var n := world.players.node_of(peer)
	var p: PlayerInfo = Game.players.get(peer)
	var feet: Vector3 = n.global_position if n != null else (p.position if p != null else Vector3.ZERO)
	return feet + Vector3.UP * 1.5

func _fly(l: LocalController, dt: float) -> void:
	var m := Input.get_vector("left", "right", "forward", "back")
	var look := Basis.from_euler(Vector3(l.pitch, l.yaw, 0.0))
	var v := look * Vector3(m.x, 0.0, m.y)
	v.y += float(Input.is_action_pressed("jump")) - float(Input.is_action_pressed("crouch"))
	_free_pos += v.limit_length(1.0) * FREE_SPEED * (3.0 if Input.is_action_pressed("sprint") else 1.0) * dt

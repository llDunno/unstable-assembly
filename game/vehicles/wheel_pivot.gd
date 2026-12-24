class_name WheelPivot
extends RefCounted
## Client side look of a wheels-anywhere build (the wheel gadget welded to a pallet, a sofa, a crate): its wheels are rigid bodies that only turn about the
## axle, so a build steers by trading speed between its sides. A wheel at the leading end of the build also swings its picture towards the bend, like the
## front wheels of a car (vehicles/wheel_rig.gd does the same for the registered vehicles). Only the picture moves: the body and its shape do not.
## The wheel's inputs arrive through the gadget's visible values ([Drive, Steer, Brake], robots/robot_kinds.gd "vis": "in").
const MAX := 0.5           ## rad at full Steer
const EASE := 12.0         ## per second
const AHEAD := 0.2         ## m: a wheel this far in front of the build's middle (along its rolling line) is a front wheel
const MIDDLE_EVERY := 0.5  ## s between two looks at which props belong to the build
var prop: Prop
var lm: LogicManager
var angle := 0.0           ## as drawn (radians, positive = left), for tests and pictures
var _rest: Transform3D
var _have_rest := false
var _lead := 1.0           ## +1: the end along the rolling line is the leading one, -1: the other end
var _last_pos := Vector3.ZERO
var _mid_t := -9.0
var _parts: Array = []

func _init(p: Prop, l: LogicManager) -> void:
	prop = p; lm = l
	_last_pos = p.global_position

## True when this wheel counts as a front wheel of its build right now.
func is_front() -> bool: return _offset_ahead() > AHEAD

func _offset_ahead() -> float:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _mid_t > MIDDLE_EVERY:   # which props belong to the build is looked up now and then, where they are every frame (the build moves)
		_mid_t = now
		_parts = lm.world.constraints.connected_props(prop.pid)
	var sum := Vector3.ZERO; var m := 0.0
	for pid: int in _parts:
		var o := lm.world.props.get_prop(pid)
		if o == null or o.user_frozen: continue   # (a mirror on a client is always "frozen" for the physics engine: user_frozen is the tool's)
		sum += o.global_position * o.mass; m += o.mass
	var mid := sum / m if m > 0.0 else prop.global_position
	return (prop.global_position - mid).dot(MachineParts.forward_world(prop)) * _lead

## Every rendered frame: ease the picture of the wheel towards the bend the build is taking.
func step(dt: float) -> void:
	var v: Array = lm.vis.get(prop.pid, [])
	var drive := float(v[0]) if v.size() > 0 else 0.0
	var steer := clampf(float(v[1]) if v.size() > 1 else 0.0, -1.0, 1.0)
	var f := MachineParts.forward_world(prop)
	var moved := (prop.global_position - _last_pos).dot(f)   # the leading end is the one the build moves towards
	_last_pos = prop.global_position
	if absf(moved) > 0.004: _lead = signf(moved)
	elif absf(drive) > 0.05: _lead = signf(drive)
	var want := -steer * MAX if is_front() else 0.0
	if absf(want) < 0.001 and absf(angle) < 0.002:
		if angle != 0.0: _draw(0.0)
		return
	angle += (want - angle) * minf(1.0, dt * EASE)
	_draw(angle)

func _draw(a: float) -> void:
	var vis: Node3D = prop._visual
	if vis == null: return
	var sm: bool = prop._smooth   # the host draws a moving body between two physics ticks (props/prop.gd): then the picture's own offset is _visual_local
	if not _have_rest: _rest = prop._visual_local if sm else vis.transform; _have_rest = true
	angle = a
	var b := prop.global_basis.orthonormalized()
	var t := Transform3D(b.inverse() * Basis(Vector3.UP, a) * b, Vector3.ZERO) * _rest
	if sm: prop._visual_local = t
	else: vis.transform = t

class_name Swim
extends RefCounted
## Swimming (docs/DEPTH.md item 227): in water that reaches the chest gravity is a sixth of normal, the speed is 3 m/s, jump
## swims up, crouch swims down, a jump at the surface hops out onto a ledge, falls into water never hurt and everything sounds
## muffled while the eyes are under. `step` is the movement of LocalController while `in_water`; the server asks `in_water` to
## let swimmers rise and to forgive the fall. Wading (water below the chest) only slows you down.
const SPEED := 3.0
const SPRINT := 4.2
const GRAVITY_SCALE := 0.15
const UP_SPEED := 3.0
const SINK_SPEED := 0.7
const ACCEL := 11.0
const HOP_RISE := 3.3          ## the rise of such a hop plus a margin: what the server forgives after leaving the water
const HOP := 11.0             ## a jump at the surface clears a ledge one block above the water
const WADE_SLOWDOWN := 0.72

## True when the chest of a body standing at `feet` (height `h`) is in water. The server lets such a body rise and fall freely.
static func chest_wet(world: World, feet: Vector3, h := PMsg.STAND_H) -> bool:
	return world.voxels.is_fluid(Vector3i(floori(feet.x), floori(feet.y + h * 0.5), floori(feet.z)))

## True when the shoulders are in water: deep enough to swim (a single block of water is only waded).
static func deep(world: World, feet: Vector3, h := PMsg.STAND_H) -> bool:
	return world.voxels.is_fluid(Vector3i(floori(feet.x), floori(feet.y + h * 0.65), floori(feet.z)))

## Swimming state of the next step: starts when the shoulders are wet, stays until the chest is dry.
static func swimming(world: World, feet: Vector3, was: bool, h := PMsg.STAND_H) -> bool:
	return deep(world, feet, h) or (was and chest_wet(world, feet, h))

## True when the knees are in water and the body is not swimming.
static func wading(world: World, feet: Vector3, swimming_now: bool) -> bool:
	return not swimming_now and world.voxels.is_fluid(Vector3i(floori(feet.x), floori(feet.y + 0.35), floori(feet.z)))

## Movement of a swimming body. Returns false when the controller is not in deep enough water (it walks instead).
static func step(c: LocalController, inp: Dictionary, dt: float) -> bool:
	if not c.in_water: return false
	var move: Vector2 = inp.get("move", Vector2.ZERO)
	var jump: bool = inp.get("jump", false)
	var dive: bool = inp.get("crouch", false)
	if c.frozen: move = Vector2.ZERO; jump = false; dive = false
	c.sprinting = false
	var fast: bool = inp.get("sprint", false) and move.y < -0.1
	var speed := SPRINT if fast else SPEED
	var look := Basis.from_euler(Vector3(c.pitch if c.underwater else 0.0, c.yaw, 0.0))
	var w3 := (look * Vector3(move.x, 0.0, move.y)).limit_length(1.0) * speed
	var hv := Vector3(c.velocity.x, 0.0, c.velocity.z).move_toward(Vector3(w3.x, 0.0, w3.z), ACCEL * dt)
	var vy := c.velocity.y
	var up := (UP_SPEED if jump else 0.0) - (UP_SPEED if dive else 0.0)
	if up != 0.0 or (c.underwater and absf(w3.y) > 0.01):
		vy = move_toward(vy, up + w3.y, ACCEL * dt)
	else:
		vy = maxf(vy - PMsg.GRAVITY * GRAVITY_SCALE * dt, -SINK_SPEED)
	if jump and not c.underwater and vy < HOP * 0.5: vy = HOP   # at the surface a jump hops out of the water
	c.velocity = Vector3(hv.x, vy, hv.z)
	c.floor_snap_length = 0.0
	c.move_and_slide()
	return true

# --- client effects ---------------------------------------------------------------------------------

## Tint, muffled sound and the splash when the body enters or leaves the water. A child of the use prompt layer.
class SwimFx extends CanvasLayer:
	const MUFFLE_HZ := 900.0
	var world: World
	var _tint: ColorRect
	var _wet := false
	var _bus := -1
	var _filter: AudioEffectLowPassFilter
	var _prev_vy := 0.0

	func _init() -> void:
		layer = 6

	func _ready() -> void:
		var root := Control.new()
		root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(root)
		_tint = ColorRect.new()
		_tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_tint.color = Color(0.08, 0.32, 0.5, 0.0)
		root.add_child(_tint)
		_bus = AudioServer.get_bus_index("SFX")
		if _bus >= 0:
			_filter = AudioEffectLowPassFilter.new(); _filter.cutoff_hz = 20000.0
			AudioServer.add_bus_effect(_bus, _filter)

	func _exit_tree() -> void:
		if _bus >= 0 and _filter != null:
			for i in AudioServer.get_bus_effect_count(_bus):
				if AudioServer.get_bus_effect(_bus, i) == _filter: AudioServer.remove_bus_effect(_bus, i); break

	func _process(dt: float) -> void:
		var lc: LocalController = world.players.local if world != null and world.players != null else null
		var under := lc != null and lc.alive and lc.underwater
		var wet := lc != null and lc.alive and lc.in_water
		_tint.color.a = move_toward(_tint.color.a, 0.3 if under else 0.0, dt * 1.8)
		if _filter != null: _filter.cutoff_hz = move_toward(_filter.cutoff_hz, MUFFLE_HZ if under else 20000.0, (60000.0 if under else 40000.0) * dt)
		if lc != null and wet != _wet:
			_wet = wet
			Sfx.play("land", null, -8.0)
			if absf(_prev_vy) > 3.0:
				Fx.dust(world, lc.global_position + Vector3.UP * (lc.height * 0.5), Color(0.75, 0.88, 0.95), 5, 0.45, 0.9, 0.6)
		if lc != null: _prev_vy = lc.velocity.y

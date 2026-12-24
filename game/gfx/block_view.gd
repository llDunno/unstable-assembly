class_name BlockView
extends Node3D
## First-person held block: a small cube with the block's real tiles in the lower right of the view, a child of the player
## camera. It rises when equipped, bobs a little while walking and swings on every place or break.

const REST := Vector3(0.27, -0.25, -0.5)
const SIZE := 0.11
const SWING := 0.2

var local: LocalController
var _mesh: MeshInstance3D
var _id := 0
var _equip := 1.0
var _swing := 1.0
var _swing_dir := 1.0
var _t := 0.0
var _recoil := 0.0
var cost_us := 0.0              ## smoothed microseconds per frame (tests read it)

func _init() -> void:
	name = "BlockView"
	_mesh = MeshInstance3D.new()
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)
	visible = false

func set_block(id: int) -> void:
	if id != _id or _mesh.mesh == null:
		_id = id
		_mesh.mesh = BlockFx.cube_mesh(id); _mesh.material_override = BlockFx.hand_material(id)
	_equip = 1.0

## A place or break: the cube pushes forward and down and returns. `kick` > 0 also nudges it back (a refused click).
func swing(kick := 0.0) -> void:
	_swing = 0.0; _swing_dir = -1.0 if _swing_dir > 0.0 else 1.0; _recoil = kick

func _process(dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	var shown := local != null and is_instance_valid(local) and local.alive and not local.is_third() and _id != 0
	if visible != shown: visible = shown
	if not shown: return
	_equip = move_toward(_equip, 0.0, dt * 4.5)
	_swing = minf(_swing + dt / SWING, 1.0)
	var speed := 0.0
	if local.is_on_floor(): speed = Vector2(local.velocity.x, local.velocity.z).length()
	_t += dt * (1.2 + speed * 1.2)
	var bob := clampf(speed / 8.0, 0.0, 1.0) * Comfort.bob()   # view bob switch and reduced motion
	var s := sin(_swing * PI)   # 0 -> 1 -> 0 over one swing
	var e := _equip * _equip
	position = REST + Vector3(sin(_t * 0.9) * 0.004 * (1.0 + bob * 3.0), absf(sin(_t * 1.8)) * 0.012 * bob - e * 0.3 - s * 0.07, -s * 0.16 + _recoil * s * 0.05)
	rotation = Vector3(deg_to_rad(-12.0 - s * 38.0 + e * 40.0), deg_to_rad(28.0 + s * 8.0 * _swing_dir), deg_to_rad(4.0 + s * 6.0))
	scale = Vector3.ONE * SIZE
	cost_us = lerpf(cost_us, float(Time.get_ticks_usec() - t0), 0.05)

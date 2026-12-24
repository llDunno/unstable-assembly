class_name DroneView
extends Node3D
## OWNER E. Client side picture of a drone: the model, smoothed towards the last received state.
const MODEL := "res://assets/models/drone/enemy-flying.glb"
var _pos := Vector3.ZERO
var _yaw := 0.0
var _model: Node3D

func _ready() -> void:
	var ps := load(MODEL) as PackedScene
	if ps:
		_model = ps.instantiate(); _model.scale = Vector3.ONE * 1.1; add_child(_model)
		_model.position = Vector3(0, -0.3, 0)
	_pos = global_position

func set_target(pos: Vector3, yaw: float, hp: float) -> void:
	_pos = pos; _yaw = yaw
	if _model: _model.scale = Vector3.ONE * (0.9 + 0.2 * hp)

func _process(dt: float) -> void:
	global_position = global_position.lerp(_pos, minf(1.0, dt * 14.0))
	rotation.y = lerp_angle(rotation.y, _yaw, minf(1.0, dt * 10.0))
	if _model: _model.rotation.z = sin(Time.get_ticks_msec() / 220.0) * 0.08

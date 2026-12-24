class_name WaterLook
extends RefCounted
## The material of water blocks (sim/water.gdshader). One shared instance; the quality level (Quality) picks how much
## of the effect is drawn: flat tint, depth tint, or refraction and shore foam.

static var _mat: ShaderMaterial

static func material() -> ShaderMaterial:
	if _mat != null: return _mat
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://sim/water.gdshader")
	_mat.render_priority = -1
	apply_quality()
	if not Config.setting_changed.is_connected(_on_setting): Config.setting_changed.connect(_on_setting)
	return _mat

static func apply_quality() -> void:
	if _mat != null: _mat.set_shader_parameter("q", Quality.level())

static func _on_setting(key: String) -> void:
	if Quality.is_key(key): apply_quality()

static func clear_cache() -> void: _mat = null

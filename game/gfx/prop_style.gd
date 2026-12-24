class_name PropStyle
extends RefCounted
## Central material pass for imported models (props, vehicles, characters, weapons): every StandardMaterial3D that
## enters the scene tree is swapped, per mesh surface, for a cached grading shader material (gfx/prop.gdshader).
## Explosive props get a red hazard paint job. GfxEnv connects `style_node` to SceneTree.node_added.
const SHADER_PATH := "res://gfx/prop.gdshader"
static var _cache := {}
static var _shaders := {}

## Which look an ancestor asks for: "" props, "vehicle", "character", "hazard".
static func _kind_of(n: Node) -> String:
	var p := n.get_parent()
	while p != null:
		if p is Prop:
			if (p as Prop).explosive: return "hazard"
			if (p as Prop).def.get("vehicle", false): return "vehicle"
			return ""
		if p is Avatar: return "character"
		p = p.get_parent()
	return ""

static func clear_cache() -> void:
	_cache.clear(); _shaders.clear()

static func style_node(n: Node) -> void:
	if not (n is MeshInstance3D): return
	var mi := n as MeshInstance3D
	if mi.mesh == null or mi.has_meta("gfx_styled"): return
	mi.set_meta("gfx_styled", true)
	var kind := _kind_of(mi)
	for s in mi.mesh.get_surface_count():
		var src := mi.mesh.surface_get_material(s) as BaseMaterial3D
		if src == null: continue
		mi.set_surface_override_material(s, _styled(src, kind, mi.mesh.get_aabb()))

static func _shader(scissor: bool, blend: bool, cull: int) -> Shader:
	var key := "%s%s%d" % [scissor, blend, cull]
	if _shaders.has(key): return _shaders[key]
	var mode := "cull_back" if cull == BaseMaterial3D.CULL_BACK else ("cull_disabled" if cull == BaseMaterial3D.CULL_DISABLED else "cull_front")
	mode += ", blend_mix, depth_draw_opaque" if blend else ""
	var sh := Shader.new()
	sh.code = (load(SHADER_PATH) as Shader).code.replace("shader_type spatial;", "shader_type spatial;\nrender_mode %s;" % mode)
	_shaders[key] = sh
	return sh

static func _styled(src: BaseMaterial3D, kind: String, aabb: AABB) -> Material:
	var key := "%d|%s" % [src.get_instance_id(), kind]
	if _cache.has(key): return _cache[key]
	var blend := src.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA or src.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	var m := ShaderMaterial.new()
	m.shader = _shader(src.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR, blend, src.cull_mode)
	if src.albedo_texture: m.set_shader_parameter("albedo_tex", src.albedo_texture)
	m.set_shader_parameter("albedo", src.albedo_color)
	m.set_shader_parameter("scissor", 1.0 if src.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR else 0.0)
	if src.emission_enabled:
		m.set_shader_parameter("emit", src.emission); m.set_shader_parameter("emit_energy", src.emission_energy_multiplier)
	match kind:
		"vehicle": m.set_shader_parameter("metal_amount", 0.35); m.set_shader_parameter("rough", 0.5); m.set_shader_parameter("gloss", 0.35); m.set_shader_parameter("gain", 0.86)
		"character": m.set_shader_parameter("rough", 0.78); m.set_shader_parameter("metal_amount", 0.3); m.set_shader_parameter("gain", 0.88); m.set_shader_parameter("sat", 0.8)
		"hazard":
			m.set_shader_parameter("hazard", 1.0)
			m.set_shader_parameter("band", Vector2(aabb.position.y + aabb.size.y * 0.36, aabb.position.y + aabb.size.y * 0.6))
	_cache[key] = m
	return m

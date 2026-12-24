class_name YFx
extends Node3D
## OWNER Y. Client visuals the two modes share: campfires with a flickering light and flames, supply beacons (a tall light
## column), markers and the zone wall. Everything is cosmetic and built from simple meshes; dedicated servers never make it.
const WALL_SHADER := """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform vec3 tint = vec3(0.3, 0.8, 1.0);
void fragment() {
	float h = clamp(UV.y, 0.0, 1.0);
	float bands = 0.5 + 0.5 * sin(UV.x * 140.0 + TIME * 0.8 + UV.y * 10.0);
	float rim = pow(1.0 - abs(2.0 * h - 1.0), 0.5);
	ALBEDO = tint * (0.55 + 0.45 * bands);
	ALPHA = clamp(0.38 + 0.3 * bands + 0.12 * rim, 0.0, 0.8);
	EMISSION = tint * 0.6 * bands;
}
"""
var _fires := {}        ## id -> {node, light, until}
var _beacons := {}      ## id -> Node3D
var _wall: MeshInstance3D
var _wall_mat: ShaderMaterial
var _t := 0.0

func _ready() -> void: name = "YFx"

# --- fire ------------------------------------------------------------------------------------------------------------------
func fire(id: int, pos: Vector3, seconds: float) -> void:
	end_fire(id)
	var n := Node3D.new(); n.position = pos
	var logs := MeshInstance3D.new(); var bm := CylinderMesh.new(); bm.top_radius = 0.07; bm.bottom_radius = 0.07; bm.height = 0.8
	var lm := StandardMaterial3D.new(); lm.albedo_color = Color(0.25, 0.15, 0.08); bm.material = lm; logs.mesh = bm
	logs.rotation_degrees = Vector3(0, 0, 90); logs.position.y = 0.1; n.add_child(logs)
	var logs2 := logs.duplicate() as MeshInstance3D; logs2.rotation_degrees = Vector3(0, 90, 90); n.add_child(logs2)
	var flame := MeshInstance3D.new(); var cm := CylinderMesh.new(); cm.top_radius = 0.0; cm.bottom_radius = 0.28; cm.height = 0.8; cm.radial_segments = 8
	var fm := StandardMaterial3D.new(); fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; fm.albedo_color = Color(1.0, 0.55, 0.15, 0.85)
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; cm.material = fm; flame.mesh = cm; flame.position.y = 0.5; n.add_child(flame)
	var light := OmniLight3D.new(); light.light_color = Color(1.0, 0.62, 0.3); light.omni_range = 15.0; light.light_energy = 2.4; light.position.y = 1.0
	light.omni_attenuation = 1.3; n.add_child(light)
	add_child(n)
	_fires[id] = {"node": n, "light": light, "flame": flame, "until": _t + seconds}

func end_fire(id: int) -> void:
	if _fires.has(id):
		(_fires[id].node as Node3D).queue_free(); _fires.erase(id)

func fire_count() -> int: return _fires.size()

# --- supply beacon -------------------------------------------------------------------------------------------------------------
func beacon(id: int, pos: Vector3, color: Color) -> void:
	end_beacon(id)
	var n := Node3D.new(); n.position = pos
	var col := MeshInstance3D.new(); var cm := CylinderMesh.new(); cm.top_radius = 0.18; cm.bottom_radius = 0.35; cm.height = 60.0
	var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.albedo_color = Color(color, 0.45)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD; cm.material = m
	col.mesh = cm; col.position.y = 30.0; col.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; n.add_child(col)
	var l := OmniLight3D.new(); l.light_color = color; l.omni_range = 9.0; l.light_energy = 1.6; l.position.y = 1.0; n.add_child(l)
	var goal := Sprite3D.new(); goal.texture = Marks.texture(Marks.Kind.GOAL); goal.billboard = BaseMaterial3D.BILLBOARD_ENABLED   # a goal is a diamond, seen through walls
	goal.fixed_size = true; goal.pixel_size = 0.0014; goal.position.y = 5.0; goal.no_depth_test = true; goal.render_priority = 6; n.add_child(goal)
	add_child(n)
	_beacons[id] = n

func move_beacon(id: int, pos: Vector3) -> void:
	if _beacons.has(id): (_beacons[id] as Node3D).position = pos

func end_beacon(id: int) -> void:
	if _beacons.has(id):
		(_beacons[id] as Node3D).queue_free(); _beacons.erase(id)

func beacon_count() -> int: return _beacons.size()

func clear() -> void:
	for id: int in _fires.keys(): end_fire(id)
	for id: int in _beacons.keys(): end_beacon(id)

# --- zone wall ----------------------------------------------------------------------------------------------------------------------
func set_wall(centre: Vector2, radius: float, color: Color) -> void:
	if _wall == null:
		_wall = MeshInstance3D.new(); _wall.name = "ZoneWall"
		var cm := CylinderMesh.new(); cm.top_radius = 1.0; cm.bottom_radius = 1.0; cm.height = 1.0; cm.radial_segments = 96; cm.rings = 1; cm.cap_top = false; cm.cap_bottom = false
		var sh := Shader.new(); sh.code = WALL_SHADER
		_wall_mat = ShaderMaterial.new(); _wall_mat.shader = sh; cm.material = _wall_mat
		_wall.mesh = cm; _wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; _wall.custom_aabb = AABB(Vector3(-200, -50, -200), Vector3(400, 200, 400))
		add_child(_wall)
	_wall.visible = radius > 0.0 and radius < 92.0
	_wall.position = Vector3(centre.x, 24.0, centre.y)
	_wall.scale = Vector3(maxf(radius, 0.01), 60.0, maxf(radius, 0.01))
	_wall_mat.set_shader_parameter("tint", Vector3(color.r, color.g, color.b))

func wall_radius() -> float: return _wall.scale.x if _wall != null and _wall.visible else -1.0

func _process(dt: float) -> void:
	_t += dt
	for id: int in _fires.keys():
		var f: Dictionary = _fires[id]
		if _t > float(f.until): end_fire(id); continue
		var fl := 1.0 + 0.18 * sin(_t * 17.0 + id) + 0.1 * sin(_t * 31.0)
		(f.light as OmniLight3D).light_energy = 2.4 * fl
		(f.flame as MeshInstance3D).scale = Vector3(1.0, fl, 1.0)

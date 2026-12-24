class_name MenuScene
extends Control
## Live 3D menu background in clean daylight with the game's own sky, sun, fog, tone mapping, prop materials and block
## textures: a textured concrete pad with a few real props (truck, crates, pallets, barrels), the real horizon ring, a very
## slow camera drift and a touch of depth of field. A dark gradient on the left keeps the menu text readable. Renders at reduced resolution and stops
## when hidden.
const CENTRE := Vector3(64, 16, 64)   ## the scene sits at the middle of a flat world so the real Horizon ring fits around it
const PIECES := [   # [prop id, x, z, yaw degrees, lift]: stacks share x and z; no two pieces overlap (tests/q_menu_layout.gd)
	["vehicle_truck_red", -1.2, -1.0, 28, 0.0],
	["kitchen_crate", 4.6, -2.2, -8, 0.0], ["kitchen_crate", 4.6, -2.2, 6, 0.48], ["kitchen_crate", 4.6, -2.2, -4, 0.96],
	["kitchen_crate", 6.4, -1.6, 22, 0.0], ["kitchen_crate", 6.4, -1.6, 38, 0.48],
	["proto_pallet_large", 3.2, 1.2, 78, 0.0], ["proto_pallet_small", 6.8, 2.0, 10, 0.0],
	["dungeon_barrel_large", 2.6, 4.6, 0, 0.0], ["dungeon_barrel_large", 4.3, 4.2, 40, 0.0],
	["proto_box_a", 0.8, 3.0, 24, 0.0], ["proto_box_b", 1.5, 3.9, -14, 0.0]]
const PAD := Vector3(26, 0.3, 18)
const PAD_AT := Vector2(1, 0.5)
var _cam: Camera3D
var _t := 0.0
var _dim: ColorRect

func _init() -> void:
	UIKit.full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := SubViewportContainer.new()
	box.stretch = true
	UIKit.full_rect(box)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][Quality.level()]
	box.add_child(vp)
	_environment(vp)
	_props(vp)
	_cam = Camera3D.new(); _cam.fov = 40.0; _cam.far = 3000.0
	var attr := CameraAttributesPractical.new()
	attr.dof_blur_far_enabled = true; attr.dof_blur_far_distance = 17.0; attr.dof_blur_far_transition = 16.0
	attr.dof_blur_amount = 0.05
	_cam.attributes = attr
	vp.add_child(_cam)
	_drift()
	_overlays()

const SHADER := """
shader_type canvas_item;
uniform vec2 dir = vec2(1.0, 0.0);
uniform float from_t = 0.0;
uniform float to_t = 1.0;
uniform vec4 col : source_color;
uniform float a0 = 0.95;
uniform float a1 = 0.0;
void fragment() {
	float t = clamp((dot(UV, dir) - from_t) / (to_t - from_t), 0.0, 1.0);
	t = t * t * (3.0 - 2.0 * t);
	float n = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	COLOR = vec4(col.rgb, mix(a0, a1, t) + (n - 0.5) / 255.0 * 2.0);
}
"""

func _overlays() -> void:
	add_child(_gradient(Vector2(1, 0), 0.0, 0.62, 0.93, 0.0))   # readable text on the left
	add_child(_gradient(Vector2(0, 1), 0.78, 1.0, 0.0, 0.35))   # soft floor at the bottom
	_dim = ColorRect.new()
	_dim.color = Color(BYTheme.INK, 0.0); _dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UIKit.full_rect(_dim)
	add_child(_dim)

## Full-screen gradient with a smoothstep falloff and 1/255 dither, so there is no visible banding.
func _gradient(dir: Vector2, from_t: float, to_t: float, a0: float, a1: float) -> ColorRect:
	var r := ColorRect.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UIKit.full_rect(r)
	var sh := Shader.new(); sh.code = SHADER
	var m := ShaderMaterial.new(); m.shader = sh
	m.set_shader_parameter("dir", dir); m.set_shader_parameter("from_t", from_t); m.set_shader_parameter("to_t", to_t)
	m.set_shader_parameter("col", BYTheme.INK); m.set_shader_parameter("a0", a0); m.set_shader_parameter("a1", a1)
	r.material = m
	return r

func set_dim(on: bool) -> void:
	create_tween().tween_property(_dim, "color:a", 0.6 if on else 0.0, 0.2)

## Same sky shader, mood, tone mapping, fog and sun as the game worlds (gfx/gfx_env.gd), in clear neutral daylight.
func _environment(vp: SubViewport) -> void:
	var m := LightLook.of("clear_day", {"cloud": 0.3, "fog_begin": 90.0, "fog_end": 2400.0})   # the same look as the daylight maps
	m.ground = (m.fog as Color).lerp(m.horizon, 0.3).darkened(0.05)
	_mood = m
	var sm := ShaderMaterial.new(); sm.shader = load("res://gfx/sky.gdshader")
	sm.set_shader_parameter("top_color", m.top); sm.set_shader_parameter("horizon_color", m.horizon); sm.set_shader_parameter("ground_color", m.ground)
	sm.set_shader_parameter("sun_color", m.sun_color); sm.set_shader_parameter("cloud_cover", m.cloud); sm.set_shader_parameter("cloud_light", m.cloud_light)
	sm.set_shader_parameter("cloud_shade", m.cloud_shade); sm.set_shader_parameter("sun_size", m.sun_size)
	var sky := Sky.new(); sky.sky_material = sm
	sky.process_mode = Sky.PROCESS_MODE_QUALITY; sky.radiance_size = Sky.RADIANCE_SIZE_256
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY; e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_color = m.ambient; e.ambient_light_sky_contribution = 0.22; e.ambient_light_energy = m.ambient_energy
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_AGX; e.tonemap_exposure = m.exposure; e.tonemap_white = m.white
	e.adjustment_enabled = true; e.adjustment_saturation = m.saturation; e.adjustment_contrast = m.contrast
	e.glow_enabled = Quality.glow(); e.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT; e.glow_hdr_threshold = 1.1; e.glow_intensity = 0.6
	e.ssao_enabled = Quality.ssao(); e.ssao_radius = 1.4; e.ssao_intensity = 2.2; e.ssao_power = 1.6; e.ssao_light_affect = 0.25
	e.fog_enabled = true; e.fog_mode = Environment.FOG_MODE_DEPTH; e.fog_light_color = m.fog; e.fog_sun_scatter = 0.12; e.fog_sky_affect = 0.0
	e.fog_depth_begin = m.fog_begin; e.fog_depth_end = m.fog_end; e.fog_depth_curve = m.fog_curve; e.fog_aerial_perspective = 0.12
	var we := WorldEnvironment.new(); we.environment = e
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = m.sun_deg; sun.light_energy = m.energy; sun.light_color = m.sun_color
	sun.light_angular_distance = 0.5; sun.shadow_enabled = Quality.shadows(); sun.shadow_blur = 1.2
	sun.shadow_normal_bias = 1.4; sun.shadow_bias = 0.04
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_split_1 = 0.06; sun.directional_shadow_split_2 = 0.18; sun.directional_shadow_split_3 = 0.45
	sun.directional_shadow_max_distance = 90.0
	vp.add_child(sun)
	Quality.apply_global()

var _mood := {}

## Image of one block texture tile (grass_top, concrete, ...) as a repeating texture with mipmaps.
func _tile(name: String) -> ImageTexture:
	var arr := BlockAtlas.texture_array()
	var i := BlockAtlas.tile_names().find(name)
	var im: Image = arr.get_layer_data(maxi(i, 0))
	if im == null: return null   # a headless client has no textures: the backdrop stays plain
	im.convert(Image.FORMAT_RGBA8)
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)

func _block_material(tile: String, tint := Color.WHITE, rough := 0.88) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _tile(tile); mat.albedo_color = tint
	mat.uv1_triplanar = true; mat.uv1_scale = Vector3.ONE   # one texture tile per metre, like the blocks in the game
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS_ANISOTROPIC
	mat.roughness = rough
	return mat

func _props(vp: SubViewport) -> void:
	var map := Registry.new_map("flatgrass")
	var horizon := Horizon.build(map, map.sky().merged({"ground": _mood.ground}, true))
	vp.add_child(horizon)
	var ground := MeshInstance3D.new()   # the 128 m square the horizon ring continues from
	var plane := BoxMesh.new(); plane.size = Vector3(128, 1, 128)
	ground.mesh = plane; ground.position = CENTRE + Vector3(0, -0.5, 0)
	ground.material_override = _block_material("grass_top", Color(0.92, 1.0, 0.9), 0.96)
	vp.add_child(ground)
	var slab := MeshInstance3D.new()   # the concrete pad
	var bm := BoxMesh.new(); bm.size = PAD
	slab.mesh = bm; slab.position = CENTRE + Vector3(PAD_AT.x, PAD.y * 0.5 - 0.02, PAD_AT.y)
	slab.material_override = _block_material("concrete")
	vp.add_child(slab)
	var rim := _block_material("metal", Color(0.85, 0.87, 0.9), 0.4)
	for r in [[Vector3(PAD.x + 0.4, 0.34, 0.2), Vector3(0, 0, PAD.z * 0.5 + 0.1)], [Vector3(PAD.x + 0.4, 0.34, 0.2), Vector3(0, 0, -PAD.z * 0.5 - 0.1)],
			[Vector3(0.2, 0.34, PAD.z), Vector3(PAD.x * 0.5 + 0.1, 0, 0)], [Vector3(0.2, 0.34, PAD.z), Vector3(-PAD.x * 0.5 - 0.1, 0, 0)]]:
		var b := MeshInstance3D.new(); var m := BoxMesh.new(); m.size = r[0]
		b.mesh = m; b.position = CENTRE + Vector3(PAD_AT.x, 0.15, PAD_AT.y) + r[1]; b.material_override = rim
		vp.add_child(b)
	for p in PIECES: _place(vp, p[0], CENTRE + Vector3(p[1], p[4] + PAD.y - 0.02, p[2]), p[3])

## Adds the prop with its base at `pos`; skips it when the model is not available. The game's prop material pass is
## applied by hand because there is no Prop node around the model.
func _place(vp: SubViewport, id: String, pos: Vector3, yaw: float) -> void:
	if not Registry.has_prop(id): return
	var v := Registry.prop_visual(id)
	if v.get_child_count() == 0: v.free(); return
	v.position = pos + Vector3.UP * Registry.prop_size(id).y * 0.5
	v.rotation_degrees.y = yaw
	vp.add_child(v)
	var kind := "vehicle" if Registry.prop(id).get("vehicle", false) else ""
	for mi: MeshInstance3D in v.find_children("*", "MeshInstance3D", true, false):
		mi.set_meta("gfx_styled", true)
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if src != null: mi.set_surface_override_material(s, PropStyle._styled(src, kind, mi.mesh.get_aabb()))

func _drift() -> void:
	var a := -0.3 + sin(_t * 0.035) * 0.28
	var target := CENTRE + Vector3(0.2, 2.1, 0.0)
	_cam.look_at_from_position(target + Vector3(sin(a) * 14.0, 4.2 + sin(_t * 0.05) * 0.3, cos(a) * 14.0), target)

func _process(dt: float) -> void:
	if not is_visible_in_tree(): return
	CloudClock.update(dt)
	if not Comfort.reduced_motion(): _t += dt   # reduced motion: the backdrop camera stands still
	_drift()

class_name GfxEnv
extends Node3D
## Sun, sky, environment, post effects and the horizon of one world, driven by MapDef.sky() (the "mood") and the
## quality level. Client only: World never creates it on a dedicated server.
## The values of every look live in gfx/light_look.gd (THE lighting rule); this is the clear day with the common keys, for code that wants "the default sky".
static var DEFAULT: Dictionary = LightLook.of("clear_day")
var world: Node3D
var mood: Dictionary
var env: Environment
var sun: DirectionalLight3D
var sky_mat: ShaderMaterial
var _ring: Horizon
var _far: FarTerrain
var dim := 0.0     ## 0..1 how much of its own light a roofed map has lost (the Bunker without power); a mode view sets it with set_dim

static func install(w: Node3D, map: MapDef) -> GfxEnv:
	var g := GfxEnv.new(); g.name = "Gfx"
	g.world = w
	var sk := map.sky()
	g.mood = sk if sk.has("look") else LightLook.of("clear_day", sk)   # a map that does not name a look gets the clear day, with its own land and sun azimuth only
	g.mood.ground = (g.mood.fog as Color).lerp(g.mood.horizon, 0.3).darkened(0.05)
	w.add_child(g)
	g._build(map)
	return g

func _build(map: MapDef) -> void:
	var m := mood
	sky_mat = ShaderMaterial.new(); sky_mat.shader = load("res://gfx/sky.gdshader")
	sky_mat.set_shader_parameter("top_color", m.top); sky_mat.set_shader_parameter("horizon_color", m.horizon)
	sky_mat.set_shader_parameter("ground_color", m.ground); sky_mat.set_shader_parameter("sun_color", m.sun_color)
	sky_mat.set_shader_parameter("cloud_cover", m.cloud); sky_mat.set_shader_parameter("cloud_light", m.cloud_light)
	sky_mat.set_shader_parameter("cloud_shade", m.cloud_shade); sky_mat.set_shader_parameter("sun_size", m.sun_size)
	var sky := Sky.new(); sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_QUALITY; sky.radiance_size = Sky.RADIANCE_SIZE_256
	env = Environment.new()
	env.background_mode = Environment.BG_SKY; env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = m.ambient; env.ambient_light_sky_contribution = 0.22; env.ambient_light_energy = m.ambient_energy
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = m.exposure; env.tonemap_white = m.white
	env.adjustment_enabled = true; env.adjustment_saturation = m.saturation; env.adjustment_contrast = m.contrast
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT; env.glow_hdr_threshold = 1.1; env.glow_intensity = 0.6
	env.glow_strength = 1.0; env.glow_bloom = 0.04
	env.fog_enabled = true; env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = m.fog; env.fog_sun_scatter = 0.12; env.fog_sky_affect = 0.0
	env.fog_depth_begin = m.fog_begin; env.fog_depth_end = m.fog_end; env.fog_depth_curve = m.fog_curve
	env.fog_aerial_perspective = 0.12
	if float(m.mist) > 0.0:
		env.fog_height = 17.5; env.fog_height_density = m.mist
	BlockAtlas.set_day_cap(bool(m.block_cap))
	var we := WorldEnvironment.new(); we.environment = env; we.name = "Env"; add_child(we)
	sun = DirectionalLight3D.new(); sun.name = "Sun"
	sun.rotation_degrees = m.sun_deg; sun.light_energy = m.energy; sun.light_color = m.sun_color
	sun.light_angular_distance = 0.7; sun.shadow_blur = m.shadow_blur; sun.shadow_opacity = m.shadow_opacity
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_split_1 = 0.06; sun.directional_shadow_split_2 = 0.18; sun.directional_shadow_split_3 = 0.45
	sun.directional_shadow_max_distance = m.shadow_far; sun.directional_shadow_fade_start = 0.85
	sun.shadow_normal_bias = 1.4; sun.shadow_bias = 0.04
	sun.directional_shadow_blend_splits = true
	add_child(sun)
	var vox := (world as World).voxels
	if vox.streaming: _make_far(map)
	else: _ring = Horizon.build(map, m); add_child(_ring)
	vox.configured.connect(func() -> void: _make_far(map))   # a client learns the world size after the world exists
	var gr := GrassDetail.new(); gr.world = world as World; add_child(gr)
	var gl := GlowLights.new(); gl.world = world as World; add_child(gl)
	Config.setting_changed.connect(_on_setting)
	get_tree().node_added.connect(PropStyle.style_node)
	_apply()

## Large worlds: far terrain from the map's own height function instead of the ring around 128 m.
func _make_far(map: MapDef) -> void:
	if not (world as World).voxels.streaming or _far != null: return
	if _ring != null: _ring.queue_free(); _ring = null
	_far = FarTerrain.build(map, world as World); add_child(_far)

func _exit_tree() -> void:
	if get_tree().node_added.is_connected(PropStyle.style_node): get_tree().node_added.disconnect(PropStyle.style_node)
	Fx.clear_cache(); PropStyle.clear_cache(); GunView.clear_cache()
	# A one-shot still playing when the process quits leaks its Ogg decoder; stop the pooled players and give the
	# mixer thread a moment to retire their playbacks.
	var any := false
	for pool: String in ["_p2", "_p3"]:
		for p in Sfx.get(pool):
			if is_instance_valid(p) and p.playing: any = true; p.stop()
	if any: OS.delay_msec(60)

## Roofed rooms only get light from their lamps: a mode that can switch them off dims the global ambient with this (0 = all lit, 1 = dead).
## Down to LightLook.DEAD_AMBIENT of the look's ambient, so the walls stay readable but a dead room looks different from a live one.
func set_dim(f: float) -> void:
	dim = clampf(f, 0.0, 1.0)
	if env != null: _apply_dim()

func _apply_dim() -> void:
	var k := lerpf(1.0, LightLook.DEAD_AMBIENT, dim)
	env.ambient_light_energy = float(mood.ambient_energy) * k
	env.sdfgi_energy = k   # on High the sky also reaches the rooms through SDFGI

func _process(dt: float) -> void: CloudClock.update(dt)

func _on_setting(k: String) -> void:
	if Quality.is_key(k): _apply()

func _apply() -> void:
	var l := Quality.level()
	Quality.apply_global()
	sun.shadow_enabled = Quality.shadows()
	sun.directional_shadow_mode = [DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS, DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS][l]
	sun.directional_shadow_max_distance = [90.0, 130.0, 170.0][l] * float(mood.shadow_far) / 160.0
	sun.light_angular_distance = [0.0, 0.35, 0.7][l]
	env.ssao_enabled = Quality.ssao()
	env.ssao_radius = 1.4; env.ssao_intensity = 2.2; env.ssao_power = 1.6; env.ssao_detail = 0.6; env.ssao_light_affect = 0.25
	env.ssil_enabled = Quality.ssil()
	env.ssil_radius = 4.0; env.ssil_intensity = 0.8
	env.sdfgi_enabled = Quality.sdfgi()
	env.sdfgi_use_occlusion = true; env.sdfgi_cascades = 4; env.sdfgi_min_cell_size = 0.35; env.sdfgi_read_sky_light = true
	env.sdfgi_bounce_feedback = 0.4; env.sdfgi_y_scale = Environment.SDFGI_Y_SCALE_75_PERCENT
	_apply_dim()
	env.glow_enabled = Quality.glow()
	env.volumetric_fog_enabled = Quality.volumetric()
	env.volumetric_fog_density = mood.volumetric; env.volumetric_fog_albedo = Color(0.95, 0.96, 1.0)
	env.volumetric_fog_length = 90.0; env.volumetric_fog_anisotropy = 0.5; env.volumetric_fog_gi_inject = 0.6
	env.volumetric_fog_detail_spread = 2.0; env.volumetric_fog_sky_affect = 0.0
	var vp := get_viewport()
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if Quality.fxaa() else Viewport.SCREEN_SPACE_AA_DISABLED
	vp.msaa_3d = Viewport.MSAA_2X if Quality.msaa() else Viewport.MSAA_DISABLED   # project.godot starts with 2x; Low (and the safe start) has none

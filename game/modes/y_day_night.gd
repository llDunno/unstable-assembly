class_name YDayNight
extends Node
## OWNER Y. Client side day and night for Deadlands, driven only by the public fields of the GfxEnv node of the world
## ("Gfx": env, sun, sky_mat, mood). It needs no change in gfx/. Call set_time(design seconds) every frame or on every clock message.
## A cycle is DAY seconds of light then NIGHT seconds of dark; the sun rises with `dawn_k` and the moon takes over at night.
const DAY := 720.0
const NIGHT := 240.0
const NIGHT_SKY := {"top": Color(0.015, 0.03, 0.09), "horizon": Color(0.07, 0.09, 0.19), "ground": Color(0.03, 0.03, 0.05),
	"ambient": Color(0.3, 0.38, 0.62), "fog": Color(0.05, 0.07, 0.13), "sun_color": Color(0.5, 0.6, 1.0), "cloud_light": Color(0.2, 0.25, 0.4), "cloud_shade": Color(0.05, 0.06, 0.1)}
var gfx: GfxEnv
var _moon: DirectionalLight3D
var _base := {}
var _t := 0.0
var _applied := -1.0e9   ## the design time the sky was last written for
const STEP := 0.5   ## design seconds: finer changes are invisible (the sun moves 0.07 degrees), and every write to the sky material makes the engine rebuild its lighting map

func attach(world: World) -> bool:
	gfx = world.get_node_or_null("Gfx") as GfxEnv
	if gfx == null: return false
	_applied = -1.0e9
	_base = gfx.mood.duplicate()
	_moon = DirectionalLight3D.new(); _moon.name = "Moon"; _moon.light_color = Color(0.55, 0.65, 1.0); _moon.light_energy = 0.0
	_moon.shadow_enabled = false; _moon.rotation_degrees = Vector3(-58, 40, 0)
	gfx.add_child(_moon)
	return true

## 0 = full night, 1 = full day, for `t` design seconds into the run.
static func daylight(t: float) -> float:
	var s := fposmod(t + 70.0, DAY + NIGHT)
	if s < 90.0: return s / 90.0
	if s < 670.0: return 1.0
	if s < 770.0: return 1.0 - (s - 670.0) / 100.0
	return 0.0

static func is_night(t: float) -> bool: return fposmod(t, DAY + NIGHT) >= DAY

func set_time(t: float) -> void:
	_t = t
	if gfx == null or not is_instance_valid(gfx): return
	if absf(t - _applied) < STEP: return   # called every frame: a clock that stands still (/hour) or moves a hair writes nothing
	_applied = t
	var k := smoothstep(0.0, 1.0, daylight(t))
	var u := clampf(fposmod(t + 70.0, DAY + NIGHT) / 760.0, 0.0, 1.0)
	var low := 1.0 - sin(PI * u)
	var sun_c: Color = _base.sun_color
	gfx.sun.rotation_degrees = Vector3(-(6.0 + 46.0 * sin(PI * u)), float(_base.sun_deg.y) + (u - 0.5) * 110.0, 0.0)
	gfx.sun.light_energy = float(_base.energy) * smoothstep(0.0, 0.45, k)
	gfx.sun.light_color = sun_c.lerp(Color(1.0, 0.5, 0.25), low * 0.7 * k)
	var sm := gfx.sky_mat
	sm.set_shader_parameter("top_color", NIGHT_SKY.top.lerp(_base.top, k))
	sm.set_shader_parameter("horizon_color", NIGHT_SKY.horizon.lerp((_base.horizon as Color).lerp(Color(1.0, 0.45, 0.25), low * 0.5), k))
	sm.set_shader_parameter("ground_color", NIGHT_SKY.ground.lerp(_base.ground, k))
	sm.set_shader_parameter("sun_color", NIGHT_SKY.sun_color.lerp(gfx.sun.light_color, k))
	sm.set_shader_parameter("cloud_light", NIGHT_SKY.cloud_light.lerp(_base.cloud_light, k))
	sm.set_shader_parameter("cloud_shade", NIGHT_SKY.cloud_shade.lerp(_base.cloud_shade, k))
	var e := gfx.env
	e.ambient_light_color = NIGHT_SKY.ambient.lerp(_base.ambient, k)
	e.ambient_light_energy = lerpf(0.5, float(_base.ambient_energy), k)
	e.fog_light_color = NIGHT_SKY.fog.lerp(_base.fog, k)
	e.fog_depth_begin = lerpf(30.0, float(_base.fog_begin), k)
	e.adjustment_saturation = lerpf(0.7, float(_base.saturation), k)
	_moon.light_energy = 0.55 * (1.0 - k)

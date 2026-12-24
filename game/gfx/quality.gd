class_name Quality
extends RefCounted
## Graphics quality level. Setting key "quality": 0 low, 1 medium, 2 high (default 2; gfx/first_run.gd picks one on the first run). Existing keys "shadows" and
## "ssao" are still respected on top of it. Anything reading it should also listen to Config.setting_changed.
const KEY := "quality"
const NAMES := ["Low", "Medium", "High"]
static var safe := false   ## safe graphics for this run (gfx/safe_start.gd): the lightest level whatever is saved, not stored
static var compat := false   ## the compatibility renderer (old graphics chips, "safe graphics" start of the packages): no SDFGI, SSIL, SSAO or volumetric fog exist there, so the lightest level is always used

static func level() -> int:
	return 0 if safe or compat else clampi(int(Config.setting(KEY, 2)), 0, 2)

static func shadows() -> bool: return bool(Config.setting("shadows", true)) and not safe and not compat
static func ssao() -> bool: return bool(Config.setting("ssao", true)) and level() >= 1
static func sdfgi() -> bool: return level() >= 2
static func ssil() -> bool: return level() >= 2
static func volumetric() -> bool: return level() >= 2
static func grass_detail() -> bool: return level() >= 2
static func glow() -> bool: return level() >= 1
static func fxaa() -> bool: return level() >= 1
static func msaa() -> bool: return level() >= 1   ## 2x multisampling of the main view: Medium and High as before, off on Low
static func dust_scale() -> float: return [0.4, 0.75, 1.0][level()]

static func is_key(k: String) -> bool: return k == KEY or k == "shadows" or k == "ssao"

## Pushes the global (server-wide) rendering settings for the current level.
static func apply_global() -> void:
	var l := level()
	RenderingServer.directional_shadow_atlas_set_size([2048, 4096, 8192][l], l >= 2)
	RenderingServer.directional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, RenderingServer.SHADOW_QUALITY_SOFT_HIGH][l])
	RenderingServer.positional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM][l])
	RenderingServer.environment_set_ssao_quality([RenderingServer.ENV_SSAO_QUALITY_LOW, RenderingServer.ENV_SSAO_QUALITY_MEDIUM, RenderingServer.ENV_SSAO_QUALITY_HIGH][l], true, 0.5, 2, 50.0, 300.0)
	RenderingServer.environment_set_ssil_quality(RenderingServer.ENV_SSIL_QUALITY_LOW, true, 0.5, 4, 50.0, 300.0)
	RenderingServer.environment_set_sdfgi_frames_to_converge(RenderingServer.ENV_SDFGI_CONVERGE_IN_10_FRAMES)
	RenderingServer.environment_set_sdfgi_ray_count(RenderingServer.ENV_SDFGI_RAY_COUNT_16)

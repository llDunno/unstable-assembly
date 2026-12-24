class_name Comfort
extends RefCounted
## Settings that make the game easier on the eyes and ears (docs/DEPTH.md items 254, 270, 271, 273; docs/POLISH.md 57, 95, 96):
## UI scale, how bright flashes may be, how much the camera shakes, view bob, reduced motion, the colour palette and captions.
## Everything reads them through these functions so a flash, a shake or a bit of motion that is added later only has to ask here.
## Settings: ui_scale (percent, 75 to 150), flash_level (percent), shake_level (percent; the old on/off key reduce_shake is read
## while shake_level has never been set), view_bob (bool), reduced_motion (bool), palette (0..2), captions.
## Later waves ask ONE function for "is motion calm": reduced_motion(). Use shake(), bob(), recoil(), fov_kick() for the amounts.
const SCALE_MIN := 75
const SCALE_MAX := 150
const SHAKE_DEG := 1.5          ## the largest turn of the camera a shake may make, in degrees (roll gets half)
const SHAKE_HZ := 22.0          ## how fast the shake noise moves
const RECOIL_CALM := 0.25       ## the visual kick of a gun, as a share, with reduced motion
const FLASH_GAP := 0.34         ## seconds between two full-screen flashes: at most 3 in any second
static var _noise: FastNoiseLite
static var _last_flash := {}    ## kind -> time of the last flash let through
static var clock_override := -1.0   ## tests: a made-up clock in seconds, -1 = the real one
static var gate_off := false        ## tests: let every flash through, to measure what the limiter prevents

## How bright flashes may be, 0 (none) to 1 (as designed). Muzzle flashes, explosion lights, screen flashes, break flashes.
static func flash() -> float:
	return clampf(float(Config.setting("flash_level", 100.0)) / 100.0, 0.0, 1.0)

## Switch for everything that moves the view or the interface without the player moving it. Later waves ask only this.
static func reduced_motion() -> bool:
	return bool(Config.setting("reduced_motion", false))

## The camera shake setting in percent. Old saves only know "reduced shake" on or off: on is 0 %, off is 100 %.
static func shake_level() -> float:
	if Config.settings.has_section_key("user", "shake_level"): return clampf(float(Config.setting("shake_level", 100.0)), 0.0, 100.0)
	return 0.0 if bool(Config.setting("reduce_shake", false)) else 100.0

## How much the camera shakes and flinches, 0 to 1. Every camera shake and kick multiplies by this; 0 removes it. Reduced motion is 0.
static func shake() -> float:
	return 0.0 if reduced_motion() else shake_level() / 100.0

## 1 when the held tool and gun may bob while walking and dip on a landing, else 0 (view bob off, or reduced motion).
static func bob() -> float:
	return 0.0 if reduced_motion() or not bool(Config.setting("view_bob", true)) else 1.0

## Share of the visual recoil of a gun that kicks the camera: 1, or RECOIL_CALM with reduced motion. (Aim never moves; this is only the view.)
static func recoil() -> float:
	return RECOIL_CALM if reduced_motion() else 1.0

## 1, or 0 with reduced motion: widening of the view with speed (sprint, fast flight, Slipstream) and the roll with it.
static func fov_kick() -> float:
	return 0.0 if reduced_motion() else 1.0

## Turns of the camera (radians: pitch, yaw, roll) for a shake of the given trauma (0..1) at time t in seconds. Smooth noise of
## the clock, so it looks the same at 30, 60 or 144 frames a second; the size is trauma squared times SHAKE_DEG, never more.
static func shake_angles(t: float, trauma: float) -> Vector3:
	if _noise == null:
		_noise = FastNoiseLite.new(); _noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH; _noise.frequency = 1.0; _noise.seed = 4177
	var k := clampf(trauma, 0.0, 1.0)
	var a := deg_to_rad(SHAKE_DEG) * k * k
	var x := t * SHAKE_HZ
	return Vector3(clampf(_noise.get_noise_2d(x, 3.0), -1.0, 1.0), clampf(_noise.get_noise_2d(x, 20.0), -1.0, 1.0), 0.5 * clampf(_noise.get_noise_2d(x, 37.0), -1.0, 1.0)) * a

## Asks whether a new full-screen flash may start now. At most three a second (WCAG 2.3.1), counted per kind: "screen" is anything
## that brightens the whole view (explosion light, electric shock), "edge" is the hurt vignette. A refused flash simply does not start.
static func flash_gate(kind := "screen") -> bool:
	if gate_off: return true
	var now := clock_override if clock_override >= 0.0 else Time.get_ticks_msec() / 1000.0
	if now - float(_last_flash.get(kind, -9.0)) < FLASH_GAP: return false
	_last_flash[kind] = now
	return true

static func ui_scale() -> float:
	return clampf(float(Config.setting("ui_scale", 100.0)), SCALE_MIN, SCALE_MAX) / 100.0

static func captions_on() -> bool:
	return bool(Config.setting("captions", false))

## Sets the window's UI scale from the setting. The 3D view is not scaled, only menus and the HUD.
static func apply_display() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null: return
	var f := ui_scale()
	if not is_equal_approx(tree.root.content_scale_factor, f): tree.root.content_scale_factor = f

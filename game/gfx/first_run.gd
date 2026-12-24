class_name GfxCheck
extends Node
## First-run graphics check (docs/POLISH_PLAN.md 5.2). It watches real frame times for about two seconds with vsync
## off (a vsync wait would hide the work), picks Low, Medium or High, and later steps down once more if the first world
## itself runs under 30 fps. One small piece on purpose: it is the seed of later automatic settings, so replace the
## numbers below or the whole file without touching the rest. The rest of the game only asks needed(), start(), watch()
## and listens to `finished(level, text)`.
##   Setting keys: "quality" (the level), "quality_auto" (true while the level was picked here, false once the player
##   picks one), "gfx_checked" (the check has run once).
signal finished(level: int, text: String)

const WARM := 0.4      ## seconds ignored at the start (shaders compile, the first frames are slow)
const SPAN := 2.0      ## seconds measured
const HIGH_MS := 9.0   ## the typical (75th percentile) frame time of the light menu scene that still earns High
const MEDIUM_MS := 17.0   ## ... Medium; slower picks Low
const FLOOR_FPS := 30.0   ## the first world has to run at least this fast, or the level goes one step down
const MIN_FRAMES := 15
const CALM_MS := 100.0   ## world mode: a frame under this is "running"; longer ones are loading hitches
const CALM_FRAMES := 10   ## ... and the measuring starts after this many calm frames in a row
const SETTLE_MAX := 12.0   ## ... or after this many seconds, whatever happens

var mode := "menu"   ## "menu" (pick a level) or "world" (step down while the world runs slow)
var _t := 0.0
var _frames: Array[float] = []
var _active := false
var _vsync := DisplayServer.VSYNC_ENABLED
var _max_fps := 0
var _tries := 0
var _warm := WARM
var _calm := 0
var _from := 0.0   ## when the measured window began (-1: a world still loading)
var _confirm := false   ## world mode: the first window was slow, a second one has to agree before a step down

## Pure: the level for these frame times in milliseconds.
static func pick(frame_ms: Array) -> int:
	if frame_ms.size() < 8: return 0   # fewer than 4 frames a second over the whole window: the lightest level
	var s := frame_ms.duplicate()
	s.sort()
	var p75: float = s[int(s.size() * 0.75)]
	return 2 if p75 <= HIGH_MS else (1 if p75 <= MEDIUM_MS else 0)

## Pure: frames per second of a run of frame times, by the typical (median) frame, so one loading hitch does not count as "0 fps".
static func fps_of(frame_ms: Array) -> float:
	if frame_ms.is_empty(): return 0.0
	var s := frame_ms.duplicate()
	s.sort()
	var m: float = s[s.size() / 2]
	return 0.0 if m <= 0.0 else 1000.0 / m

## Pure: the level after the first world ran at `fps` (one step down when below the floor, never below Low).
static func step_down(level: int, fps: float) -> int:
	return maxi(0, level - 1) if fps < FLOOR_FPS and level > 0 else level

static func level_name(l: int) -> String: return Quality.NAMES[clampi(l, 0, 2)]

## Pure: should the first-run check run? Never after the player chose a level, never twice, never in safe graphics.
static func should_run(has_level: bool, checked: bool, safe: bool) -> bool: return not has_level and not checked and not safe

## True when the check should run now (also never on a server or a headless run, or with --no-gfx-check).
static func needed() -> bool:
	if Config.is_dedicated() or DisplayServer.get_name() == "headless" or Config.args.has("no-gfx-check") or Quality.compat: return false
	return should_run(Config.settings.has_section_key("user", Quality.KEY), bool(Config.setting("gfx_checked", false)), Quality.safe)

## The player picked a level in Settings: from now on the level is theirs.
static func chosen_by_player() -> void:
	Config.set_setting("quality_auto", false)
	Config.set_setting("gfx_checked", true)

static func is_auto() -> bool: return bool(Config.setting("quality_auto", false))

## Measure for SPAN seconds (after WARM) and then pick a level. `world` mode only steps down.
func start(as_mode := "menu") -> void:
	mode = as_mode
	_confirm = false
	_t = 0.0; _frames.clear(); _tries += 1; _calm = 0
	if has_meta("last"): remove_meta("last")   # the first frame of a new run must not count the time since the last run
	_warm = WARM if mode == "menu" else 1.5   # a world has loading hitches to get past first
	_from = _warm if mode == "menu" else -1.0
	_active = true
	if mode == "menu" and DisplayServer.get_name() != "headless":
		_vsync = DisplayServer.window_get_vsync_mode(); _max_fps = Engine.max_fps
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED); Engine.max_fps = 0   # frame times that show the work, not the screen
	set_process(true)

func is_running() -> bool: return _active

func cancel() -> void:
	if _active: _restore()
	_active = false

func _restore() -> void:
	if mode == "menu" and DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(_vsync); Engine.max_fps = _max_fps

func _process(_dt: float) -> void:
	if not _active: return
	var now := Time.get_ticks_usec() / 1000000.0
	if has_meta("last"): feed(now - float(get_meta("last")))
	set_meta("last", now)

## One frame of `dt` seconds. _process calls it; tests call it with made-up frame times.
func feed(dt: float) -> void:
	if not _active: return
	_t += dt
	if _t < _warm: return
	if _from < 0.0:   # a world: measure only once it runs, not while it loads (the hitches would read as a slow machine)
		_calm = _calm + 1 if dt * 1000.0 < CALM_MS else 0
		if _calm < CALM_FRAMES and _t < SETTLE_MAX: return
		_from = _t
		return
	_frames.append(dt * 1000.0)
	if _t >= _from + SPAN and (_frames.size() >= MIN_FRAMES or _t >= _from + SPAN * 4.0): _conclude()   # a slow start must not end the window after one long frame

func _conclude() -> void:
	_active = false
	_restore()
	if mode == "menu":
		var level := pick(_frames)
		_apply(level)
		print("[gfx] menu check: %d frames, typical %.1f ms -> %s" % [_frames.size(), 1000.0 / maxf(fps_of(_frames), 0.001), level_name(level)])
		finished.emit(level, "Graphics: %s, picked for this computer. Settings, Video to change it." % level_name(level))
	else:
		var level := int(Config.setting(Quality.KEY, 2))
		var fps := fps_of(_frames)
		var lower := step_down(level, fps)
		if lower != level and not _confirm:   # one slow window can be the machine busy with something else: look again
			print("[gfx] world watch: %d frames, %.0f fps, looking once more" % [_frames.size(), fps])
			_confirm = true
			_active = true; _t = 0.0; _frames.clear(); _calm = 0; _from = -1.0; _warm = 0.5
			if has_meta("last"): remove_meta("last")
			return
		_confirm = false
		if lower == level:
			print("[gfx] world watch: %d frames, %.0f fps, %s stays" % [_frames.size(), fps, level_name(level)])
			Config.set_setting("gfx_watched", true)
			finished.emit(level, ""); return
		if lower == 0: Config.set_setting("gfx_watched", true)   # nothing lower to try
		_apply(lower)
		print("[gfx] world watch: %d frames, %.0f fps -> %s" % [_frames.size(), fps, level_name(lower)])
		var said := "under 1 frame" if fps < 1.0 else "at %d frames" % roundi(fps)
		finished.emit(lower, "The world ran %s a second, so graphics went down to %s. Settings, Video, Check again to retry." % [said, level_name(lower)])

func _apply(level: int) -> void:
	Config.set_setting("gfx_checked", true)
	Config.set_setting("quality_auto", true)
	Config.set_setting(Quality.KEY, level)

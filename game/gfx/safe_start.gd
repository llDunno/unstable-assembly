class_name StartGuard
extends Node
## Safe start (docs/POLISH_PLAN.md 5.2). Every start counts itself in user://start_guard.cfg and clears the count once it
## has drawn frames for a few seconds ("running"). When the last two starts never got there (a crash, a hang, a driver
## that gave up), the next start uses safe graphics: the lightest level, whatever is saved, plus a line that says so.
## --safe-graphics asks for the same by hand (the "safe graphics" start in the packages also picks the compatibility
## renderer, which old graphics chips need: see packaging/). A normal quit clears the count too.
const FILE := "user://start_guard.cfg"
const LIMIT := 2          ## unfinished starts in a row that make the next one safe
const RUN_SECONDS := 3.0  ## drawing frames this long counts as running
const RUN_FRAMES := 20

static var notice := ""   ## the line to show when this start is a safe one
static var pending_now := 0

## Pure: is the next start safe, given how many starts in a row did not finish?
static func decide(pending: int, forced: bool) -> bool: return forced or pending >= LIMIT

static func active() -> bool:
	if Config.is_dedicated() or Config.args.has("no-save") or Config.args.has("no-start-guard"): return false
	if Config.args.has("start-guard"): return true   # tests opt in
	return DisplayServer.get_name() != "headless" and not Config.args.has("test")

## Called once at boot, before any menu is built. Returns true when this start is a safe one.
static func begin() -> bool:
	var forced := Config.args.has("safe-graphics")
	var cf := ConfigFile.new()
	if active(): cf.load(FILE)
	var pending := int(cf.get_value("start", "pending", 0))
	var safe := decide(pending, forced)
	Quality.compat = DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_method() in ["gl_compatibility", "mobile"]
	Quality.safe = safe
	notice = ""
	if safe:
		notice = "Safe graphics, as you asked: the lightest settings are on." if forced and pending < LIMIT else \
			"The last %d starts did not finish, so this start uses safe graphics (the lightest settings). Settings, Video, Check again brings the normal ones back." % maxi(pending, LIMIT)
	if active():
		pending_now = pending + 1
		cf.set_value("start", "pending", pending_now)
		cf.save(FILE)
	if Quality.compat and notice == "": notice = "This computer runs the compatibility graphics mode, so the lightest settings are on."
	return safe or Quality.compat

## Marks this start as finished (also done by the node below after RUN_SECONDS of frames, or by a normal quit).
static func reached() -> void:
	if not active() or pending_now == 0: return
	pending_now = 0
	var cf := ConfigFile.new()
	cf.load(FILE)
	cf.set_value("start", "pending", 0)
	cf.save(FILE)

var _t := 0.0
var _n := 0
var _done := false

func _process(dt: float) -> void:
	if _done: return
	_t += dt; _n += 1
	if _t >= RUN_SECONDS and _n >= RUN_FRAMES:
		_done = true; reached(); set_process(false)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST: reached()   # the player closed the window: nothing went wrong

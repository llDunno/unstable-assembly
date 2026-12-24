class_name HoldToggle
## Hold or toggle (docs/DEPTH.md item 272). `apply(key, raw)` turns the raw state of a button into the state the game
## should act on: with the option "toggle_<key>" off it returns `raw`; with it on, every press flips a latch and the
## latch is returned. While `keep` is false for longer than `grace` seconds the latch ends by itself (sprint stops when you
## stop moving forward). Keys the game uses: crouch, sprint, grab, spawn. Client side; the state is per process.
static var _latched := {}
static var _prev := {}
static var _since := {}

static func is_toggle(key: String) -> bool: return bool(Config.setting("toggle_" + key, false))

static func apply(key: String, raw: bool, keep := true, grace := 0.0) -> bool:
	if not is_toggle(key):
		_latched[key] = false; _prev[key] = raw
		return raw
	var now := Time.get_ticks_msec() / 1000.0
	var pressed := raw and not bool(_prev.get(key, false))
	_prev[key] = raw
	if pressed:
		_latched[key] = not bool(_latched.get(key, false)); _since[key] = now
	if keep: _since[key] = now
	elif bool(_latched.get(key, false)) and now - float(_since.get(key, now)) > grace: _latched[key] = false
	return bool(_latched.get(key, false))

static func latched(key: String) -> bool: return bool(_latched.get(key, false))

## Drop every latch (death, respawn).
static func reset() -> void:
	_latched.clear(); _prev.clear(); _since.clear()

static func clear(key: String) -> void:
	_latched[key] = false

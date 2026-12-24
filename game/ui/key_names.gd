class_name KeyNames
extends RefCounted
## Names of keys for every text that tells the player what to press. Punctuation keys read as the sign ("; " not "Semicolon"),
## Escape and Backspace are short, and a text that says LMB or RMB follows the real binding: with the primary button rebound
## to F it says F. Every hint is built from this, never from a literal key.
const SIGNS := {KEY_SEMICOLON: ";", KEY_COMMA: ",", KEY_PERIOD: ".", KEY_SLASH: "/", KEY_BACKSLASH: "\\", KEY_BRACKETLEFT: "[",
	KEY_BRACKETRIGHT: "]", KEY_APOSTROPHE: "'", KEY_MINUS: "-", KEY_EQUAL: "=", KEY_QUOTELEFT: "`", KEY_ESCAPE: "Esc",
	KEY_BACKSPACE: "Backspace", KEY_PAGEUP: "Page up", KEY_PAGEDOWN: "Page down", KEY_QUOTEDBL: "\""}
const MOUSE := {MOUSE_BUTTON_LEFT: "LMB", MOUSE_BUTTON_RIGHT: "RMB", MOUSE_BUTTON_MIDDLE: "MMB", MOUSE_BUTTON_XBUTTON1: "Mouse 4", MOUSE_BUTTON_XBUTTON2: "Mouse 5",
	MOUSE_BUTTON_WHEEL_UP: "Wheel up", MOUSE_BUTTON_WHEEL_DOWN: "Wheel down"}
## The tokens a text may carry for a pointer action (the existing hint texts use them) and the action each one stands for.
const TOKENS := {"LMB": "primary", "RMB": "secondary", "MMB": "tertiary"}

## The name of a key. The binds are physical keys (the place on the keyboard), so the name is the one printed on that key of the keyboard in use:
## on an AZERTY keyboard the physical W is "Z". `physical: false` is for a logical keycode, which already is the printed one.
static func key(code: int, physical := true) -> String:
	if physical and code != 0 and DisplayServer.get_name() != "headless": code = _printed(code)   # the one place that knows the layout (the use prompt and the settings page both come here)
	if SIGNS.has(code): return SIGNS[code]
	return OS.get_keycode_string(code)

## The key as the layout in use prints it, for the keys the layout decides: letters, digits and punctuation. The numpad, the Windows and Menu keys and the
## other special keys keep their own name (the conversion gives Kp 8 the code of Up, and the Windows key none at all), and so does any key the layout maps to nothing.
static func _printed(code: int) -> int: return pick_printed(code, int(DisplayServer.keyboard_get_keycode_from_physical(code as Key)))

## `converted` is what the layout returned for the physical key `code`: it is taken only when it is a plain printed key.
static func pick_printed(code: int, converted: int) -> int:
	if code >= KEY_SPECIAL: return code
	if converted == 0 or converted >= KEY_SPECIAL or OS.get_keycode_string(converted) == "": return code
	return converted

## Short readable name of one input event: "E", "Shift", "LMB", "Mouse 4", ";".
static func event(ev: InputEvent) -> String:
	if ev is InputEventKey:
		var k := ev as InputEventKey
		return key(k.physical_keycode) if k.physical_keycode != 0 else key(k.keycode, false)
	if ev is InputEventMouseButton: return str(MOUSE.get((ev as InputEventMouseButton).button_index, "Mouse %d" % (ev as InputEventMouseButton).button_index))
	return ev.as_text().replace(" (Physical)", "")

## The key a player has for an action right now: the setting when there is one, else what the InputMap holds.
static func action(a: String) -> String:
	if InputSetup.KEYS.has(a) or ExtraInput.KEYS.has(a):
		var def: int = int(InputSetup.KEYS[a]) if InputSetup.KEYS.has(a) else int(ExtraInput.KEYS[a])
		return key(int(Config.setting("bind_" + a, def)))
	if InputMap.has_action(a):
		var ev := InputMap.action_get_events(a)
		if not ev.is_empty(): return event(ev[0])
	return a

## `text` with every {action} and every LMB / RMB / MMB token turned into the key the player really has.
static func apply(text: String) -> String:
	for a: String in InputSetup.KEYS: if text.contains("{%s}" % a): text = text.replace("{%s}" % a, key(int(Config.setting("bind_" + a, InputSetup.KEYS[a]))))
	for a: String in ExtraInput.KEYS: if text.contains("{%s}" % a): text = text.replace("{%s}" % a, key(int(Config.setting("bind_" + a, ExtraInput.KEYS[a]))))
	for a: String in ["primary", "secondary", "wheel_up"]:   # the pointer actions: whatever the InputMap holds (mouse today, taps later)
		if text.contains("{%s}" % a):
			var ev := InputMap.action_get_events(a) if InputMap.has_action(a) else []
			text = text.replace("{%s}" % a, ev[0].as_text().replace(" (Physical)", "") if not ev.is_empty() else a)
	for t: String in TOKENS:
		if text.contains(t): text = _token(text, t, str(TOKENS[t]))
	return text

static var _re := {}
static func _token(text: String, token: String, act: String) -> String:
	if not _re.has(token): _re[token] = RegEx.create_from_string("\\b%s\\b" % token)
	var name_ := token
	if InputMap.has_action(act):
		var ev := InputMap.action_get_events(act)
		if not ev.is_empty(): name_ = event(ev[0])
	return (_re[token] as RegEx).sub(text, name_, true)

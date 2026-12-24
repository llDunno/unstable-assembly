class_name ToolKeys
extends RefCounted
## Team P2 tool. The hint lines of the tools in plain words from the bound controls: "Left click grab   Right click freeze", or the key
## the player really has ("F grab" when the main button is rebound to F). Hints are written with the old tokens (LMB, RMB, MMB, {action});
## words() turns them. ui/key_names.gd stays the source of the key names; only the mouse buttons get words here instead of three letters.
## A punctuation key inside a sentence reads as its name ("hold Comma to line up"), not as a sign that vanishes between words. KeyNames keeps the signs for key caps.
const PUNCT := {KEY_COMMA: "Comma", KEY_PERIOD: "Period", KEY_SEMICOLON: "Semicolon", KEY_SLASH: "Slash", KEY_BACKSLASH: "Backslash", KEY_BRACKETLEFT: "Left bracket",
	KEY_BRACKETRIGHT: "Right bracket", KEY_APOSTROPHE: "Apostrophe", KEY_MINUS: "Minus", KEY_EQUAL: "Equals", KEY_QUOTELEFT: "Backtick"}
const MOUSE := {MOUSE_BUTTON_LEFT: "Left click", MOUSE_BUTTON_RIGHT: "Right click", MOUSE_BUTTON_MIDDLE: "Middle click"}

## The words for the control bound to a pointer action ("primary" -> "Left click", or "F" when it is rebound to a key).
static func button(action: String) -> String:
	if InputMap.has_action(action):
		var ev := InputMap.action_get_events(action)
		if not ev.is_empty():
			if ev[0] is InputEventMouseButton and MOUSE.has((ev[0] as InputEventMouseButton).button_index): return MOUSE[(ev[0] as InputEventMouseButton).button_index]
			return KeyNames.event(ev[0])
	return KeyNames.action(action)

## `text` with LMB, RMB and MMB in words and every {action} as its key. Safe to run twice.
static func words(text: String) -> String:
	for t: String in KeyNames.TOKENS:
		if text.contains(t): text = text.replace(t, button(str(KeyNames.TOKENS[t])))
	for src: Dictionary in [InputSetup.KEYS, ExtraInput.KEYS]:
		for a: String in src:
			if not text.contains("{%s}" % a): continue
			var code := int(Config.setting("bind_" + a, src[a]))
			if PUNCT.has(code): text = text.replace("{%s}" % a, PUNCT[code])
	return KeyNames.apply(text)

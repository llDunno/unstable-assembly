class_name ForgeInput
extends RefCounted
## Input actions of the modeler. Everything the editor reads goes through these actions (never raw keys or buttons), so the
## touch layout and rebinding can reuse them. Created once, in code, like InputSetup does for the game.
const KEYS := {"forge_move": KEY_G, "forge_scale": KEY_S, "forge_rotate": KEY_R, "forge_delete": KEY_DELETE, "forge_accept": KEY_ENTER,
	"forge_close": KEY_ESCAPE, "forge_nosnap": KEY_ALT, "forge_frame": KEY_F, "forge_toggle_mode": KEY_TAB, "forge_next_view": KEY_V,
	"forge_hide_ui": KEY_H, "forge_wire": KEY_W, "forge_sketch_line": KEY_L, "forge_sketch_rect": KEY_B, "forge_sketch_circle": KEY_C}
const MOUSE := {"forge_select": MOUSE_BUTTON_LEFT, "forge_orbit": MOUSE_BUTTON_RIGHT, "forge_pan": MOUSE_BUTTON_MIDDLE,
	"forge_zoom_in": MOUSE_BUTTON_WHEEL_UP, "forge_zoom_out": MOUSE_BUTTON_WHEEL_DOWN}

static func ensure() -> void:
	if InputMap.has_action("forge_select"): return
	for a: String in KEYS:
		InputMap.add_action(a)
		var e := InputEventKey.new(); e.physical_keycode = KEYS[a] as Key; InputMap.action_add_event(a, e)
	for a: String in MOUSE:
		InputMap.add_action(a)
		var e := InputEventMouseButton.new(); e.button_index = MOUSE[a] as MouseButton; InputMap.action_add_event(a, e)
	InputMap.add_action("forge_undo")
	var u := InputEventKey.new(); u.physical_keycode = KEY_Z; u.ctrl_pressed = true; InputMap.action_add_event("forge_undo", u)
	InputMap.add_action("forge_redo")
	var r := InputEventKey.new(); r.physical_keycode = KEY_Y; r.ctrl_pressed = true; InputMap.action_add_event("forge_redo", r)
	var r2 := InputEventKey.new(); r2.physical_keycode = KEY_Z; r2.ctrl_pressed = true; r2.shift_pressed = true; InputMap.action_add_event("forge_redo", r2)

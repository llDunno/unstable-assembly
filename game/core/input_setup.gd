class_name InputSetup
## All input actions, created in code. Rebinds are stored in settings as "bind_<action>".
const KEYS := {"forward": KEY_W, "back": KEY_S, "left": KEY_A, "right": KEY_D, "jump": KEY_SPACE, "sprint": KEY_SHIFT,
	"crouch": KEY_CTRL, "use": KEY_E, "reload": KEY_R, "spawn_menu": KEY_Q, "undo": KEY_Z, "noclip": KEY_V, "camera": KEY_C,
	"thrust": KEY_F, "chat": KEY_T, "scoreboard": KEY_TAB, "menu": KEY_ESCAPE, "net_overlay": KEY_F3, "vote": KEY_M,
	"drop": KEY_G, "inventory": KEY_I, "clip": KEY_F9, "wardrobe": KEY_O, "outfit_info": KEY_L, "store": KEY_N}
const MOUSE := {"primary": MOUSE_BUTTON_LEFT, "secondary": MOUSE_BUTTON_RIGHT, "wheel_up": MOUSE_BUTTON_WHEEL_UP, "wheel_down": MOUSE_BUTTON_WHEEL_DOWN}

## What a key that cannot be given to another action is used for ("" = free): 1 to 9 pick the hotbar slots, Enter opens the chat line. They are not in the
## settings list, so the rebinding check could not see them and one key could end up with two actions. F5 to F8 cast the rule ballot (modes/mx_client.gd).
static func fixed_use(key: int) -> String:
	if key >= KEY_1 and key <= KEY_9: return "the hotbar slot %d" % (key - KEY_1 + 1)
	if key == KEY_ENTER or key == KEY_KP_ENTER: return "opening the chat line"
	if key >= KEY_F5 and key <= KEY_F8: return "voting on the next rules (F%d)" % (key - KEY_F1 + 1)
	return ""

static func apply() -> void:
	for a in KEYS: bind_key(a, int(Config.setting("bind_" + a, KEYS[a])))
	for a in MOUSE:
		_reset(a)
		var e := InputEventMouseButton.new(); e.button_index = MOUSE[a]; InputMap.action_add_event(a, e)
	for i in 9: bind_key("slot_%d" % (i + 1), KEY_1 + i)
	bind_key("chat_enter", KEY_ENTER)
	var kp := InputEventKey.new(); kp.physical_keycode = KEY_KP_ENTER; InputMap.action_add_event("chat_enter", kp)
	ExtraInput.apply()

static func bind_key(action: String, key: int) -> void:
	_reset(action)
	var e := InputEventKey.new(); e.physical_keycode = key as Key; InputMap.action_add_event(action, e)

static func _reset(a: String) -> void:
	if InputMap.has_action(a): InputMap.action_erase_events(a)
	else: InputMap.add_action(a)

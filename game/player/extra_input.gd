class_name ExtraInput
## Input actions of the interface layer, created in code like InputSetup's. Keys can be rebound in the settings
## ("bind_<action>"). Everything is reachable through InputMap actions so a touch layer can press them later.
const KEYS := {"ping": KEY_Y, "flashlight": KEY_K, "horn": KEY_H, "inspect": KEY_ALT, "headlights": KEY_U, "emote": KEY_PERIOD, "snap": KEY_COMMA, "listen": KEY_B, "rv_rules": KEY_F4, "rv_pick_1": KEY_F10, "rv_pick_2": KEY_F11, "rv_pick_3": KEY_F12, "loop_skip": KEY_X, "loop_clear": KEY_SEMICOLON, "tele_done": KEY_J, "gate_back": KEY_APOSTROPHE}
const MOUSE := {"pick": MOUSE_BUTTON_MIDDLE}
## [action, text] rows the settings panel adds to its key list.
const BINDS := [["ping", "Ping (point at things)"], ["flashlight", "Flashlight"], ["horn", "Horn (driver)"], ["inspect", "Inspect (hold)"], ["headlights", "Headlights (driver)"],
	["emote", "Emote wheel"], ["snap", "Align and snap (hold)"],
	["listen", "Listen (Hide and Seek seekers)"], ["rv_rules", "Show the round variant rules"], ["rv_pick_1", "Pick cover layout 1 (last place)"], ["rv_pick_2", "Pick cover layout 2"], ["rv_pick_3", "Pick cover layout 3"], ["loop_skip", "Time Loop: end the loop now"], ["loop_clear", "Time Loop: restart the room"], ["tele_done", "Build Telephone: I am done / next"], ["gate_back", "Back through a server gate"]]
## Hold-or-toggle options: [setting key, text]. A toggle option lets one press switch the action on and the next off.
const TOGGLES := [["toggle_crouch", "Crouch: press to switch on and off"], ["toggle_sprint", "Sprint: press to switch on and off"],
	["toggle_grab", "Physgun grab: click to hold, click to let go"], ["toggle_spawn", "Spawn menu: key opens, key closes"]]

static func apply() -> void:
	for a: String in KEYS: InputSetup.bind_key(a, int(Config.setting("bind_" + a, KEYS[a])))
	for a: String in MOUSE:
		if InputMap.has_action(a): InputMap.action_erase_events(a)
		else: InputMap.add_action(a)
		var e := InputEventMouseButton.new(); e.button_index = MOUSE[a]; InputMap.action_add_event(a, e)

## Default key of any rebindable action, the base ones and these.
static func default_key(action: String) -> int:
	return int(KEYS[action]) if KEYS.has(action) else int(InputSetup.KEYS.get(action, KEY_NONE))

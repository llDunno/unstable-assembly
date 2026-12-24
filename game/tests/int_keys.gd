extends Node
## Integration (V0): no two always-on actions share a key. InputSetup and ExtraInput are always active; the surf, forge and lab keys
## belong to their own contexts and may repeat keys of those, but not of an always-on action in the same context list.
## ./gd run -- --no-ui --no-save --test=res://tests/int_keys.gd
var fails := 0

func _check(ok: bool, what: String) -> void:
	print("[int_keys] ", "ok   " if ok else "FAIL ", what)
	if not ok: fails += 1

func _ready() -> void:
	await get_tree().process_frame
	var seen := {}
	var all := {}
	all.merge(InputSetup.KEYS)
	for a: String in ExtraInput.KEYS:
		_check(not all.has(a), "action %s is defined once" % a)
		all[a] = ExtraInput.KEYS[a]
	for a: String in all:
		var k: int = int(all[a])
		_check(not seen.has(k), "key %s of %s is not also %s" % [OS.get_keycode_string(k), a, seen.get(k, "")])
		seen[k] = a
	for k: int in [KEY_1, KEY_5, KEY_9, KEY_ENTER, KEY_KP_ENTER, KEY_F5, KEY_F6, KEY_F7, KEY_F8]:   # the fixed keys (hotbar slots, chat line, rule ballot) are not in the lists above
		_check(InputSetup.fixed_use(k) != "", "%s is known as a fixed key (%s)" % [OS.get_keycode_string(k), InputSetup.fixed_use(k)])
		_check(not seen.has(k), "no rebindable action has the fixed key %s by default" % OS.get_keycode_string(k))
	_check(InputSetup.fixed_use(KEY_E) == "" and InputSetup.fixed_use(KEY_0) == "", "other keys are free to give")
	for a: String in ["loop_skip", "loop_clear", "tele_done", "gate_back", "listen", "rv_rules", "rv_pick_1", "rv_pick_2", "rv_pick_3"]:
		_check(all.has(a), "%s is a rebindable action" % a)
		var listed := false
		for row: Array in ExtraInput.BINDS: if row[0] == a: listed = true
		_check(listed, "%s is in the settings key list" % a)
	print("[int_keys] ", "PASS" if fails == 0 else "FAIL", " ", fails, " failed")
	get_tree().quit(0 if fails == 0 else 1)

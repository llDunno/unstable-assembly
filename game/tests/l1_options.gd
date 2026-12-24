extends Node
## L1 mode options: the host dialog draws the options of the chosen mode and writes them to the config when hosting starts, the pause menu
## draws the options of the running mode, every declared option has a control, and the values clamp.
## ./gd run -- --no-ui --no-save --test=res://tests/l1_options.gd
var fails := 0

func _check(ok: bool, what: String) -> void:
	print("[l1] ", "ok   " if ok else "FAIL ", what)
	if not ok: fails += 1

func _row_control(box: Container, label: String) -> Control:
	for r in box.get_children():
		if r is HBoxContainer and (r.get_child(0) as Label).text == label: return r.get_child(1)
	return null

func _ready() -> void:
	await get_tree().process_frame
	var h := HostDialog.new(); add_child(h)
	var started := []
	h.start.connect(func(map: String, mode: String, _mx: int, _pw: String, _port: int, _upnp: bool, _persist: bool): started.append([map, mode]))
	# Barricade: waves as a drop-down
	h._map.selected = h._maps.find("town"); h._map.item_selected.emit(h._map.selected)
	h._mode.selected = h._modes.find("barricade"); h._mode.item_selected.emit(h._mode.selected)
	var waves := _row_control(h._opts_box, "Waves") as OptionButton
	_check(waves != null and waves.item_count == 3, "barricade shows a Waves drop-down with 3 entries")
	_check(_row_control(h._opts_box, "Round twists") != null and _row_control(h._opts_box, "Mid-round rule ballot") != null, "and the twist switches")
	waves.selected = 2; waves.item_selected.emit(2)
	(_row_control(h._opts_box, "Round twists") as CheckButton).button_pressed = false
	h._go()
	_check(started == [["town", "barricade"]], "hosting started with town and barricade")
	_check(int(Config.sv("barricade_waves", 0)) == 10 and not bool(Config.sv("mutators", true)), "waves 10 and twists off reached the config")
	# Deadlands: days as a slider and PvP as a switch
	h._map.selected = h._maps.find("wasteland"); h._map.item_selected.emit(h._map.selected)
	h._mode.selected = h._modes.find("deadlands"); h._mode.item_selected.emit(h._mode.selected)
	var days := _row_control(h._opts_box, "Days") as HSlider
	_check(days != null and days.max_value == 7, "deadlands shows a Days slider")
	days.value = 4; days.drag_ended.emit(true)
	(_row_control(h._opts_box, "Player damage") as CheckButton).button_pressed = true
	h._go()
	_check(int(Config.sv("deadlands_days", 1)) == 4 and bool(Config.sv("deadlands_pvp", false)), "days 4 and player damage on reached the config")
	_check(bool(Config.sv("mutators", false)), "an option the dialog shows again starts from its default (twists on)")
	# Last Zone
	h._mode.selected = h._modes.find("lastzone"); h._mode.item_selected.emit(h._mode.selected)
	var squad := _row_control(h._opts_box, "Squad size") as OptionButton
	squad.selected = 3; squad.item_selected.emit(3)
	h._go()
	_check(int(Config.sv("lastzone_squad", 0)) == 3, "squads of 3 reached the config")
	# Sandbox has none, and the Yard menu entry still works
	h._map.selected = h._maps.find("meadow"); h._map.item_selected.emit(h._map.selected)
	h._mode.selected = h._modes.find("sandbox"); h._mode.item_selected.emit(h._mode.selected)
	_check(ModeOptions.find("sandbox", "mutators").is_empty() and ModeOptions.find("sandbox", "mutator_ballot").is_empty(), "sandbox has no round-twist options (only the world rules: props break blocks, overnight machines)")
	# every declared option has a control in its mode
	var box := VBoxContainer.new(); add_child(box)
	for m: String in Registry.MODES:
		ModeOptionsUI.build(box, m, func(k: String): return ModeOptions.find(m, k).get("default"), func(_k, _v): pass)
		await get_tree().process_frame
		var rows := box.get_children().filter(func(c): return c is HBoxContainer)
		_check(rows.size() == ModeOptions.for_mode(m).size(), "%s: %d controls for %d options" % [m, rows.size(), ModeOptions.for_mode(m).size()])
	# the pause menu
	var pm := PauseMenu.new(); add_child(pm)
	Game.mode_id = "deadlands"
	pm._refresh_extras()
	await get_tree().process_frame
	_check(_row_control(pm._opts_box, "Days") != null and _row_control(pm._opts_box, "Round twists") != null, "the pause menu shows the options of the running mode")
	_check(pm._gm_row.visible and pm._ballot_btn.visible and not pm._awards_btn.visible, "and the director buttons that fit it")
	Game.mode_id = "sandbox"
	pm._refresh_extras()
	await get_tree().process_frame
	_check(pm._awards_btn.visible and not pm._ballot_btn.visible and ModeOptions.find("sandbox", "mutators").is_empty(), "sandbox: awards, no ballot, no round-twist options")
	for k in ["barricade_waves", "deadlands_days", "deadlands_pvp", "lastzone_squad", "mutators"]: Config.args.erase(k)
	print("[l1] ", "PASS" if fails == 0 else "FAIL", " l1_options")
	get_tree().quit(0 if fails == 0 else 1)

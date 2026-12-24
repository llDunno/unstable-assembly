extends Node
## After beta 4, the minor findings of the interface, with the real UI (headless):
##   APPDATA=<fresh folder> ./gd run -- --no-first-run --play-port=<p> --beacon=false --test=res://tests/nx_ui.gd
##  1  the main menu (Quit) and Play with others (Back and the last line) stay on the screen at interface size 150 % (1280x720 and 1024x768), 100 % and 75 %,
##     with and without Continue
##  2  rebinding refuses the keys that are not in the list (1 to 9, Enter), the old key stays and the player is told
##  3  texts name the key the player has bound: signs, scoreboard line, inventory line, gadget text; key names come from one place
##  4  the version check hash moves with every number of weapons.json
##  5  no raw {token} in the Machines tab (tiles and tooltips), and no literal E / Q ... in any gadget, part, arcade, gate, Zoo or store text
##  6  a refused key tells the player where they look: the note is on the screen at 75, 100 and 150 % with the first rebind row in view
##  8  a screen's text is drawn no wider than 2.4 m (the Yard offer was 6 m on a 0.4 m screen) and the offer's button stands beside it, not in front
##  7  F5 to F8 (the rule ballot) are fixed keys; KeyNames keeps the names of numpad and Windows keys
var ui: Node
var fails := 0

func check(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print("[nx-ui] ", "ok   " if ok else "FAIL ", what)

func _key(code: int) -> InputEventKey:
	var e := InputEventKey.new(); e.physical_keycode = code as Key; e.keycode = code as Key; e.pressed = true
	return e

func _ready() -> void:
	get_tree().create_timer(90.0).timeout.connect(func() -> void: print("[nx-ui] FAIL timeout"); get_tree().quit(1))
	if not "scratch" in OS.get_user_data_dir(): print("[nx-ui] FAIL not an isolated data folder, refusing to go on"); get_tree().quit(1); return
	await get_tree().create_timer(1.0).timeout
	ui = get_tree().get_first_node_in_group("ui_root")
	await _menus_fit()
	await _fixed_keys()
	await _note_seen()
	_key_names()
	_bound_texts()
	_machine_texts()
	_screen_text()
	_hash()
	print("[nx-ui] ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	get_tree().quit(1 if fails else 0)

# --- 1: menus on a short screen --------------------------------------------------------------------------
func _inside(c: Control, bounds: Rect2) -> bool:
	var r := c.get_global_rect()
	return r.position.x >= bounds.position.x - 1.0 and r.position.y >= bounds.position.y - 1.0 and r.end.x <= bounds.end.x + 1.0 and r.end.y <= bounds.end.y + 1.0

func _menus_fit() -> void:
	var win := get_window()
	for spec in [[Vector2i(1280, 720), 1.5], [Vector2i(1024, 768), 1.5], [Vector2i(1280, 720), 1.0], [Vector2i(1280, 720), 0.75], [Vector2i(1920, 1080), 1.0]]:
		win.size = spec[0]; win.content_scale_factor = spec[1]
		for with_cont in [false, true]:
			if with_cont: Config.set_setting("last_world", {"slug": "q_x", "name": "Meadow, 22 Dec 14:05", "map": "meadow", "mode": "sandbox"})
			else: Config.set_setting("last_world", {})
			ui.main.refresh()
			ui._show_menu(ui.main)
			for n in 8: await get_tree().process_frame
			var bounds := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
			var tag := "%dx%d at %d %%%s" % [spec[0].x, spec[0].y, int(spec[1] * 100), ", with Continue" if with_cont else ""]
			var out: Array = []
			for c in ui.main._col.get_children():
				if c is Button and c.visible and not _inside(c, bounds): out.append("%s %s" % [(c as Button).text, str((c as Button).get_global_rect())])
			check(out.is_empty(), "main menu %s: every entry down to Quit is on the screen (look %d) %s" % [tag, ui.main.tier, str(out)])
		ui._show_menu(ui.others)
		for n in 8: await get_tree().process_frame
		var bounds2 := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
		var bad: Array = []
		for c in ui.others._v.get_children():
			if c is Control and c.visible and not _inside(c, bounds2): bad.append("%s %s" % [c.get_class(), str(c.get_global_rect())])
		var back: Button = null
		for b in ui.others._v.get_children(): if b is Button and (b as Button).text == "Back": back = b
		print("[nx-ui] others: screen %s, content %s, panel margin %.0f, look %d" % [str(ui.others.size), str(ui.others._v.get_combined_minimum_size()), ui.others._panel_margin(), ui.others.tier])
		check(bad.is_empty() and back != null and back.visible, "Play with others at %dx%d, %d %%: Back and everything above it are on the screen (look %d) %s" % [spec[0].x, spec[0].y, int(spec[1] * 100), ui.others.tier, str(bad)])
		check(ui.others._modes.all(func(b: Button) -> bool: return b.visible), "and the five modes to host are all there")
	win.size = Vector2i(1920, 1080); win.content_scale_factor = 1.0
	Config.set_setting("last_world", {})
	ui.main.refresh()
	ui._show_menu(ui.main)
	for n in 4: await get_tree().process_frame

# --- 2: the fixed keys -----------------------------------------------------------------------------------
func _fixed_keys() -> void:   # (a coroutine: it waits for the settings page to lay out)
	Config.settings.clear(); InputSetup.apply()
	var s: SettingsPanel = ui.settings
	var was := int(Config.setting("bind_use", InputSetup.KEYS.use))
	for code: int in [KEY_1, KEY_7, KEY_9, KEY_ENTER, KEY_KP_ENTER, KEY_F5, KEY_F8]:
		s._begin_capture("use")
		s._input(_key(code))
		check(not s.capturing and int(Config.setting("bind_use", InputSetup.KEYS.use)) == was and s._bind_note.text != "", "%s cannot be the Use key: the old key stays, the note says: %s" % [OS.get_keycode_string(code), s._bind_note.text])
	check(InputMap.action_get_events("slot_1").size() == 1 and InputMap.action_get_events("use").any(func(e: InputEvent) -> bool: return e is InputEventKey and (e as InputEventKey).physical_keycode == was), "slot 1 still has its key alone, Use still has its own")
	s._begin_capture("use")
	s._input(_key(KEY_J))
	check(int(Config.setting("bind_use", 0)) == KEY_J and s._bind_note.text == "", "a free key is taken, and the note is gone")
	Config.settings.clear(); InputSetup.apply()

# --- 3: texts name the bound key ---------------------------------------------------------------------------
func _bound_texts() -> void:
	Config.settings.clear(); InputSetup.apply()
	check(KeyNames.key(KEY_SEMICOLON) == ";" and KeyNames.key(KEY_E) == "E", "key names: the sign for a punctuation key, the letter for a letter")
	check(UsePrompt.key_text("use") == KeyNames.action("use"), "the use prompt and the settings page name the key the same way (%s)" % UsePrompt.key_text("use"))
	Config.set_setting("bind_use", KEY_J); InputSetup.bind_key("use", KEY_J)
	check(UsePrompt.key_text("use") == "J" and KeyNames.apply("press {use}") == "press J", "after a rebind to J the use prompt and the {use} token say J")
	var holder := Node3D.new(); add_child(holder)
	LessonSign.make(holder, "RAMP\nGet in, {use} to drive", Vector3.ZERO, 0.0, 2.0, 1.0, 0.0)
	var texts: Array = holder.find_children("*", "Label3D", true, false).map(func(l: Node) -> String: return (l as Label3D).text)
	check(not texts.is_empty() and texts.all(func(t: String) -> bool: return t.contains("Get in, J to drive")), "a lesson sign (Yard ramp, Zoo, robot arena) says J: %s" % str(texts.slice(0, 1)))
	holder.queue_free()
	var sb: Scoreboard = ui.scoreboard
	sb.refresh()
	check(sb._tap_note.text.contains("Tap Tab to keep") and sb._tap_note.text.contains("hold Tab to peek"), "the scoreboard line names the scoreboard key (Tab): %s" % sb._tap_note.text)
	Config.set_setting("bind_scoreboard", KEY_B); InputSetup.bind_key("scoreboard", KEY_B)
	sb.refresh()
	check(sb._tap_note.text.contains("Tap B to keep") and not sb._tap_note.text.contains("Tab"), "and B after a rebind: %s" % sb._tap_note.text)
	# no literal key left in the texts the review named
	var lits: Array = []
	var rx := RegEx.create_from_string("\\b(E|Q|Z|G|I|F|R|V|Tab)\\b")
	var scan := func(who: String, t: String) -> void:
		var plain := RegEx.create_from_string("\\{[a-z_]+\\}").sub(t, "", true)
		if rx.search(plain) != null: lits.append("%s: %s" % [who, t.left(60)])
	for id: String in ZooMachines.IDS: scan.call("zoo " + id, ZooMachines.note(id))
	for id: String in ZooBlocks.IDS: scan.call("zoo block " + id, ZooBlocks.note(id))
	for k: String in GateKinds.KINDS: scan.call("gate " + k, str(GateKinds.KINDS[k].desc))
	check(lits.is_empty(), "no literal key letter in the Zoo notes and the gate descriptions %s" % str(lits.slice(0, 3)))
	Config.settings.clear(); InputSetup.apply()

# --- 6: the refusal note is where the player looks ----------------------------------------------------------
func _note_seen() -> void:
	Config.settings.clear(); InputSetup.apply()
	var win := get_window(); var s: SettingsPanel = ui.settings
	var act: String = SettingsPanel.BINDS[0][0]
	for spec in [[Vector2i(1280, 720), 0.75], [Vector2i(1280, 720), 1.0], [Vector2i(1280, 720), 1.5]]:
		win.size = spec[0]; win.content_scale_factor = spec[1]
		ui._show_menu(s); s._page("controls")
		for n in 12: await get_tree().process_frame
		var sc: ScrollContainer = s._pages["controls"]
		sc.scroll_vertical = 0
		s._begin_capture(act)
		sc.ensure_control_visible(s._buttons[act])
		for n in 6: await get_tree().process_frame
		sc.ensure_control_visible(s._buttons[act])
		for n in 4: await get_tree().process_frame
		s._input(_key(KEY_1))   # the note comes up now: the row must not be pushed out of the view by it
		for n in 4: await get_tree().process_frame
		var view := sc.get_global_rect(); var note: Label = s._bind_note
		var row_in_view: bool = view.encloses(s._buttons[act].get_global_rect())
		var vp := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
		var tag := "%d %%" % int(spec[1] * 100)
		print("[nx-ui] view %s, row %s, screen %s, panel %s" % [str(view), str(s._buttons[act].get_global_rect()), str(vp), str((s.get_child(0) as Control).get_global_rect())])
		check(note.is_visible_in_tree() and note.text != "" and note.size.y > 10.0 and vp.encloses(note.get_global_rect()) and row_in_view, "at %s the refusal note (%s) is on the screen while the rebind row is in view" % [tag, str(note.get_global_rect())])
		check(vp.encloses(s.get_child(0).get_global_rect().grow(-1.0)) or _inside(s.get_child(0) as Control, vp), "at %s the settings panel with the note still fits the screen" % tag)
		s._page("player")
		check(note.text == "" and not note.is_visible_in_tree(), "the note goes when the page changes")
	win.size = Vector2i(1920, 1080); win.content_scale_factor = 1.0
	ui._show_menu(ui.main)
	for n in 4: await get_tree().process_frame
	Config.settings.clear(); InputSetup.apply()

# --- 7: key names ----------------------------------------------------------------------------------------------
func _key_names() -> void:
	# the layout is asked only for the keys it decides: Kp 8 must not turn into Up, the Windows key into nothing
	check(KeyNames.pick_printed(KEY_KP_8, KEY_UP) == KEY_KP_8 and KeyNames.key(KEY_KP_8) == OS.get_keycode_string(KEY_KP_8) and KeyNames.key(KEY_KP_8) != KeyNames.key(KEY_UP), "numpad 8 is named \"%s\", not like the arrow key" % KeyNames.key(KEY_KP_8))
	for k: int in [KEY_KP_0, KEY_KP_1, KEY_KP_PERIOD, KEY_KP_MULTIPLY, KEY_META, KEY_MENU, KEY_F5, KEY_LEFT, KEY_SHIFT]:
		check(KeyNames.pick_printed(k, KEY_END) == k and KeyNames.key(k) != "", "%s keeps its own name \"%s\"" % [OS.get_keycode_string(k), KeyNames.key(k)])
	check(KeyNames.pick_printed(KEY_W, KEY_Z) == KEY_Z and KeyNames.pick_printed(KEY_SEMICOLON, KEY_M) == KEY_M, "a letter or sign key takes the name its layout prints (physical W reads Z on AZERTY)")
	check(KeyNames.pick_printed(KEY_W, 0) == KEY_W and KeyNames.pick_printed(KEY_W, KEY_UP) == KEY_W, "a layout answer of nothing, or of a special key, is not taken")
	for k: int in [KEY_F5, KEY_F6, KEY_F7, KEY_F8]: check(InputSetup.fixed_use(k).contains("rules"), "F%d is a fixed key: %s" % [k - KEY_F1 + 1, InputSetup.fixed_use(k)])

# --- 5: no raw tokens in the Machines tab ----------------------------------------------------------------------
func _machine_texts() -> void:
	Config.settings.clear(); InputSetup.apply()
	var tok := RegEx.create_from_string("\\{[a-z_]+\\}")
	var raw: Array = []; var seen := 0
	for it: Dictionary in MachinesTab.items():
		var b := MachinesTab.tile(it, func() -> void: pass)
		add_child(b)
		for l in b.find_children("*", "Label", true, false):
			seen += 1
			if tok.search((l as Label).text) != null: raw.append("%s: %s" % [it.item, (l as Label).text.left(50)])
		if tok.search(b.tooltip_text) != null: raw.append("%s tooltip: %s" % [it.item, b.tooltip_text.left(50)])
		b.queue_free()
	check(seen > 20 and raw.is_empty(), "no raw {token} in the %d machine tiles and their tooltips %s" % [MachinesTab.items().size(), str(raw.slice(0, 3))])
	var lift := MachinesTab.tile({"item": "machine:exhibit_lift", "name": "x", "cat": ""}, func() -> void: pass)
	check(lift.tooltip_text.contains("Press E on the stand"), "the stand's tooltip names the use key (E): %s" % lift.tooltip_text.get_slice("\n", 1).left(40))
	Config.set_setting("bind_use", KEY_J); InputSetup.bind_key("use", KEY_J)
	var lift2 := MachinesTab.tile({"item": "machine:exhibit_lift", "name": "x", "cat": ""}, func() -> void: pass)
	check(lift2.tooltip_text.contains("Press J on the stand") and not lift2.tooltip_text.contains("E on"), "and J after a rebind")
	Config.settings.clear(); InputSetup.apply()
	# every gadget, part, arcade, gate and store text: no key named literally, and no token left after KeyNames.apply
	var texts := {}
	for k: String in GadgetDefs.KINDS: texts["gadget " + k] = str(GadgetDefs.KINDS[k].get("desc", ""))
	for k: String in PartKinds.KINDS: texts["part " + k] = str(PartKinds.KINDS[k].desc)
	for k: String in ArcadeKinds.KINDS: texts["arcade " + k] = str(ArcadeKinds.KINDS[k].desc)
	for k: String in LbKinds.KINDS: texts["block " + k] = str(LbKinds.KINDS[k].get("desc", ""))
	var store: Dictionary = (JSON.parse_string(FileAccess.get_file_as_string("res://data/barricade_store.json")) as Dictionary).get("items", {})
	for k: String in store: texts["store " + k] = str(store[k].get("desc", ""))
	var rm := RoundMode.new(); var rv := RvSpot.new(rm)
	for i in rv.rules().size(): texts["Hide and Seek variant rule %d" % i] = str(rv.rules()[i])
	var rx := RegEx.create_from_string("(?<!-)\\b(E|Q|Z|G|I|F|R|V|Tab)\\b")   # (not an axis, "-Z")
	var lits: Array = []; var left: Array = []
	for k: String in texts:
		if rx.search(RegEx.create_from_string("\\{[a-z_]+\\}").sub(texts[k], "", true)) != null: lits.append("%s: %s" % [k, texts[k].left(50)])
		if tok.search(KeyNames.apply(texts[k])) != null: left.append(k)
	check(texts.size() > 50 and lits.is_empty() and left.is_empty(), "%d gadget, part, arcade, block, store and variant texts name no literal key and keep no token after KeyNames.apply %s %s" % [texts.size(), str(lits.slice(0, 3)), str(left.slice(0, 3))])

# --- 8: screen text -------------------------------------------------------------------------------------------
func _screen_text() -> void:
	var gv := GadgetView.new()
	var f := ThemeDB.get_default_theme().get_default_font()
	var bad: Array = []
	for t: String in ["Sky Stack par run\n2:30, par 6.0 m\nPress the button", "Host this world for a friend\nPress the button to check\nwhether they can reach you", YardGuide.share_text(), "Score 12", "A solo run is for when\nyou are alone.\nTry /mode skystack"]:
		var px := gv._screen_pixel(t)
		var w := 0.0
		for line: String in t.split("\n"): w = maxf(w, f.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 48).x * px)
		if w > GadgetView.SCREEN_TEXT_W + 0.01 or px > GadgetView.SCREEN_PX + 0.0001: bad.append("%s: %.2f m" % [t.left(20), w])
	check(bad.is_empty(), "every offer text and the share text is at most %.1f m wide on its screen %s" % [GadgetView.SCREEN_TEXT_W, str(bad)])
	check(is_equal_approx(gv._screen_pixel("Score 12"), GadgetView.SCREEN_PX), "a short text keeps the normal size")
	gv.free()
	check(absf(YardGuide.BUTTON_OFFSET.z) < 0.1 and YardGuide.BUTTON_OFFSET.x > GadgetView.SCREEN_TEXT_W * 0.5 + 0.2, "the offer's button stands beside the text (%.1f m to the side), not in front of it" % YardGuide.BUTTON_OFFSET.x)

# --- 4: the version check ------------------------------------------------------------------------------------
func _hash() -> void:
	var h := Registry.catalog_hash()
	check(h == Registry.compute_hash(Registry.weapons) and h != 0, "the catalog hash is the one of the weapons of this build")
	var changed := 0; var total := 0
	for k: String in Registry.weapons:
		for field: String in Registry.weapons[k]:
			var v: Variant = Registry.weapons[k][field]
			if not (v is float or v is int): continue
			var w: Dictionary = Registry.weapons.duplicate(true)
			w[k][field] = v + 1
			total += 1
			if Registry.compute_hash(w) != h: changed += 1
	check(total > 20 and changed == total, "changing any number of any weapon changes the hash (%d of %d)" % [changed, total])
	var w2: Dictionary = Registry.weapons.duplicate(true)
	w2["blaster"]["dmg"] = 99
	var w3: Dictionary = Registry.weapons.duplicate(true)
	check(Registry.compute_hash(w3) == h and Registry.compute_hash(w2) != h, "the same numbers give the same hash, other ones do not")

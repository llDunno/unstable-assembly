extends Node
## 1. The line of help stays on ONE row at the common window sizes (it wrapped with a one-word second row at 1280x720 and 1920x1080), for
## every step, with Hold and with Click. 2. A fresh profile that did not come through the first-launch path has the physgun in hand and no block toasts. Needs the interface (the font and the screen's column width):
##   APPDATA=<fresh folder in scratch/> ./gd run -- --host --map=yard --port=34516 --no-save --test=res://tests/p2y_hint.gd
var fails := 0

func check(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print("[p2y-hint] ", "ok   " if ok else "FAIL ", what)

func _ready() -> void:
	get_tree().create_timer(40.0).timeout.connect(func() -> void: print("[p2y-hint] FAIL timeout"); get_tree().quit(1))
	var ui: Node = null
	while ui == null or ui.state != "game": ui = get_tree().get_first_node_in_group("ui_root"); await get_tree().process_frame
	if not "scratch" in OS.get_user_data_dir(): print("[p2y-hint] FAIL not an isolated data folder"); get_tree().quit(1); return
	var fh: FirstHint = ui.first_hint
	var lab: Label = fh._label
	var font := lab.get_theme_font("font")
	var fs := lab.get_theme_font_size("font_size")
	for t in 2:
		for i in 5:   # 0 to 2, then the last line twice: another item in hand (names the slot), the grenade in hand (names LMB)
			Game.select(Game.hotbar.find("weapon:grenade") if i == 4 else (0 if i == 3 else Game.hotbar.find("tool:physgun")))
			var txt := FirstHint.step_text(mini(i, 3))
			var w := ceilf(font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * 1.03) + 8.0   # what GameScreen.fit asks for
			for W in [1280, 1920]:
				var room: float = W * GameScreen.TEXT_SHARE - 24.0 - 28.0   # the column minus fit()'s pad
				check(w <= room, "%s step %d (grenade in hand: %s) fits one row at %d (%.0f of %.0f px): %s" % ["click" if t == 1 else "hold", mini(i, 3), i == 4, W, w, room, txt])
		Config.set_setting("toggle_grab", true)   # the second pass: "Click" instead of "Hold"
	Config.set_setting("toggle_grab", false)
	Game.select(Game.hotbar.find("tool:physgun"))
	# the help must be true for what the hands do (docs/finish/first_minutes.md fault 5): 46 s of standing still goes to the car, not to "Move to carry"
	fh.begin()
	for i in 470: fh._process(0.1)
	check(fh._step >= 2 and not fh._label.text.contains("carry"), "46 s of standing still with nothing held skips the carry line: step %d, '%s'" % [fh._step, fh._label.text])
	# the grenade or a block in hand: steps 0 and 1 name the physgun first, with the real slot and key, and never send a grenade throw
	var pg := Game.hotbar.find("tool:physgun")
	for it in ["weapon:grenade", "block:planks"]:
		Game.select(Game.hotbar.find(it) if Game.hotbar.find(it) >= 0 else 1)
		for i in 2:
			var tx := FirstHint.step_text(i)
			check(tx.begins_with("Press %s for the physgun" % KeyNames.action("slot_%d" % (pg + 1))), "%s in hand, step %d names the physgun slot: %s" % [it, i, tx])
			var w2 := ceilf(font.get_string_size(tx, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * 1.03) + 8.0
			check(w2 <= 1280 * GameScreen.TEXT_SHARE - 52.0, "that line fits one row at 1280 (%.0f px)" % w2)
	Game.select(pg)
	check(not FirstHint.step_text(0).contains("Press"), "with the physgun in hand the line is the plain one")
	fh.end()   # (the loop above had other items in hand to read the last line)
	# the three block toasts of a profile that did not come through the first-launch path ("LMB break / RMB place", "Z undo"): not with the physgun in hand
	await get_tree().create_timer(4.5).timeout   # (they come 0.8 to 3 s after the world is up, and this world is a fresh profile's)
	check(Game.item() == "tool:physgun", "a fresh profile has the physgun in hand (%s)" % Game.item())
	var shown := _toasts(ui)
	check(not shown.any(func(t: String) -> bool: return t.contains("break") or t.contains("undo") or t.contains("Undo")), "no block toast beside the physgun: %s" % str(shown))
	check(shown.any(func(t: String) -> bool: return t.contains("spawn menu")), "the spawn menu key is still named: %s" % str(shown))
	var slot := Game.hotbar.find("block:planks")
	if slot < 0: slot = 0
	Game.select(slot)
	for c in ui.hud.toasts.get_children(): c.queue_free()
	Config.set_setting("hints_done", false); ui._hints()
	await get_tree().create_timer(4.5).timeout
	shown = _toasts(ui)
	check(shown.any(func(t: String) -> bool: return t.contains("break")), "with a block in hand the break / place toast comes: %s" % str(shown))
	print("[p2y-hint] ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	get_tree().quit(1 if fails else 0)

func _toasts(ui: Node) -> Array:
	var out := []
	for p in ui.hud.toasts.get_children():
		for l in p.get_children(): if l is Label: out.append((l as Label).text)
	return out

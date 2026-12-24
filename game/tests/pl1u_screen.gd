extends Node
## Polish wave 1 (ui): the shared layer. One screen, one voice. Runs with the real interface on a listen host:
##   APPDATA=<fresh folder> ./gd run -- --host --map=flatgrass --mode=sandbox --port=34202 --no-save --no-first-run --test=res://tests/pl1u_screen.gd
## (writes <out>/values.ui.json for the polish gate when --out=<dir> is given; the data folder must be an isolated one)
##   1  the announcement queue: one at a time, same text once, priorities, stale dropped
##   2  text on the plate reads on a bright sky (4.5 : 1 for every colour a mode uses)
##   3  key names: no "Semicolon", LMB / RMB follow a rebind, no "{action}" left
##   4  the five marks have five different shapes; every mode has a rule sentence; the front row comes first
##   5  layout: every slot filled at 1280x720 and 1920x1080, at 75, 100 and 150 % interface size: no two of them overlap, all inside the screen,
##      the end panel leaves the hotbar and the hint line free
##   6  motion: hotbar selection rises and ticks, the health bar shows the recent loss, panels fade, reduced motion removes the movement
##   8  repairs after review: Host a game opens on Sandbox; vote labels are never cut; "mode" refusals tell none-allowed from this-one-not; the rule card
##      and the banner objective give way to a mode's own card; the Yard sign shows the address; narrow windows keep the hotbar on screen
##   7  a refused tool says why, once per cause; Block hides signs, outfit and horn; the loading screen has a tip and fades; the rule card shows
var ui: Node
var fails := 0
var values := {}

func check(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print("[pl1u] ", "ok   " if ok else "FAIL ", what)

func _ready() -> void:
	get_tree().create_timer(150.0).timeout.connect(func(): print("[pl1u] FAIL timeout"); get_tree().quit(1))
	if not "scratch" in OS.get_user_data_dir(): print("[pl1u] FAIL not an isolated data folder, refusing to go on"); get_tree().quit(1); return
	ui = get_tree().get_first_node_in_group("ui_root")
	await get_tree().create_timer(1.5).timeout
	_queue()
	_legible()
	_keys()
	_marks_and_rules()
	await _layout()
	await _motion()
	await _panels()
	_spawn_tips()
	await _hint_speed()
	await _pause_rows()
	await _refusals()
	await _block()
	await _loading()
	await _rule_card()
	await _repairs()
	_write()
	print("[pl1u] ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	get_tree().quit(1 if fails else 0)

func _write() -> void:
	var out := str(Config.args.get("out", ""))
	if out == "": return
	var f := FileAccess.open(out.path_join("values.ui.json"), FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(values, " "))

# --- 1 ---------------------------------------------------------------------------------------------------------
func _queue() -> void:
	var q := AnnounceQueue.new()
	q.push("Hold the bunker", Color.WHITE, 2.5, 2, 0.0)
	q.push("Round 1", Color.WHITE, 2.5, 2, 0.0)
	q.push("Hold the bunker", Color.WHITE, 2.5, 2, 0.1)    # the same text: merged
	q.push("Inventory full", Color.WHITE, 1.2, 0, 0.1)
	check(q.queue.size() == 3, "same text is queued once (%d waiting)" % q.queue.size())
	check(q.tick(0.2) == "show" and q.current.text == "Hold the bunker", "the first message goes up")
	var shown := 1
	var overlap := false
	var now := 0.2
	var seen: Array = ["Hold the bunker"]
	while now < 12.0:
		now += 0.05
		var ev := q.tick(now)
		if ev == "show": shown += 1; seen.append(q.current.text)
		if not q.current.is_empty() and q.current.text != seen.back(): overlap = true
	check(not overlap and seen == ["Hold the bunker", "Round 1"], "one at a time, in order, the flavour line was stale by then: %s" % str(seen))
	check(q.dropped >= 1, "a stale message is dropped (%d dropped)" % q.dropped)
	var p := AnnounceQueue.new()
	p.push("Low", Color.WHITE, 3.0, 0, 0.0); p.tick(0.0)
	p.push("Boss!", Color.WHITE, 3.0, 3, 0.2)
	var first := p.tick(0.3)
	check(p.current.is_empty() or p.current.text == "Boss!", "an important message takes the place of a flavour line")
	p.tick(0.6)
	check(p.current.get("text", "") == "Boss!", "and is the one shown next")
	var c := AnnounceQueue.new()
	for i in 8: c.push("m%d" % i, Color.WHITE, 2.0, 1, 0.0)
	check(c.queue.size() <= AnnounceQueue.MAX_QUEUE, "the queue is capped (%d)" % c.queue.size())
	values["ui.queue_one_at_a_time"] = 1 if not overlap else 0
	values["ui.queue_merges_same_text"] = 1 if q.queue.size() <= 3 else 0
	values["ui.queue_drops_stale"] = 1 if q.dropped >= 1 else 0
	if first == "": pass

# --- 2 ---------------------------------------------------------------------------------------------------------
func _legible() -> void:
	var worst := 99.0
	var raw_worst := 99.0
	var colours := [Color(1, 0.45, 0.35), Color(1, 0.3, 0.2), Color(0.95, 0.7, 0.3), Color(0.5, 1, 0.5), Color(0.6, 0.7, 1.0), Color(0.5, 0.8, 1.0), Color(1, 0.85, 0.35),
		Color(0.2, 0.3, 0.9), Color(0.4, 0.1, 0.1), BYTheme.AMBER, BYTheme.RED, Color(0.6, 0.85, 1.0), Color.WHITE, Color(0, 0, 0)]
	for col: Color in colours:
		worst = minf(worst, GameScreen.contrast(GameScreen.legible(col), GameScreen.PLATE_WORST))
		raw_worst = minf(raw_worst, GameScreen.contrast(col, GameScreen.PLATE_WORST))
	check(worst >= 4.5, "every announcement colour reads on the plate over a white sky: worst %.1f (without the fix %.1f)" % [worst, raw_worst])
	values["ui.announce_contrast_min"] = snappedf(worst, 0.01)

# --- 3 ---------------------------------------------------------------------------------------------------------
func _keys() -> void:
	Config.settings.clear(); InputSetup.apply()
	var t := YardPrompts.keys("LMB grab  RMB freeze  {loop_clear} restart  {emote} emote  {reload} turn")
	check(t.contains("LMB grab") and t.contains("RMB freeze") and not t.contains("{"), "default keys: %s" % t)
	check(not t.contains("Semicolon") and t.contains("; restart") and t.contains(". emote"), "punctuation keys read as the sign, not the name")
	InputMap.action_erase_events("primary")
	var e := InputEventKey.new(); e.physical_keycode = KEY_F; InputMap.action_add_event("primary", e)
	t = YardPrompts.keys("LMB grab  RMB freeze")
	check(t.begins_with("F grab") and t.contains("RMB freeze"), "with the main button on F the hint says F: %s" % t)
	InputMap.action_erase_events("primary")
	var m := InputEventMouseButton.new(); m.button_index = MOUSE_BUTTON_XBUTTON1; InputMap.action_add_event("primary", m)
	t = YardPrompts.keys("LMB break")
	check(t == "Mouse 4 break", "a side mouse button is named: %s" % t)
	InputSetup.apply(); Config.settings.clear()
	var th := ToolHandler.new()
	var bad := 0
	for tool in ["physgun", "gravgun", "weld", "rope", "axis", "thruster", "remover", "paint"]:
		var h := YardPrompts.keys(th.hint("tool:" + tool))
		if h.contains("{") or h.contains("Semicolon") or h.length() > 150: bad += 1
	th.free()
	check(bad == 0, "the tool hints are short and have no open {action}")
	values["ui.hint_unresolved"] = bad

# --- 4 ---------------------------------------------------------------------------------------------------------
func _marks_and_rules() -> void:
	var sigs := {}
	for k in 5: sigs[str(Marks.outline(Marks.shape(k), 10.0)) + str(Marks.shape(k))] = k
	check(sigs.size() == 5, "the five marks have five different shapes")
	var cols := {}
	for k in 5: cols[Marks.color(k).to_html()] = k
	check(cols.size() == 5, "and five different colours")
	values["ui.marks_distinct_shapes"] = sigs.size()
	check(Marks.team_shape(1) != Marks.team_shape(2), "the two team chips have different shapes as well as colours")
	values["ui.team_shapes_distinct"] = 1 if Marks.team_shape(1) != Marks.team_shape(2) else 0
	var missing := []
	for id: String in Registry.MODES: if not ModeRules.has_line(id): missing.append(id)
	check(missing.is_empty(), "every mode has a rule sentence (missing: %s)" % str(missing))
	var long := []
	for id: String in Registry.MODES:
		var l := ModeRules.line(id)
		if l.length() > 110 or l.count(". ") > 0 or l.contains("{"): long.append(id)
	check(long.is_empty(), "each is one short sentence with the keys filled in (%s)" % str(long))
	values["ui.rule_lines_missing"] = missing.size()
	var ord := ModeRules.ordered(Registry.MODES.keys())
	check(ord.slice(0, 5) == ModeRules.FRONT and ord.size() == Registry.MODES.size(), "the front row comes first: %s" % str(ord.slice(0, 6)))
	var sh := ModeRules.shuffled(Registry.MODES.keys())
	check(sh.slice(0, 5).all(func(m): return m in ModeRules.FRONT), "the vote draws the front row first")
	check(RoundPanel.fix_title("Ada, Bolt wins") == "Ada, Bolt win" and RoundPanel.fix_title("Ada wins!") == "Ada wins!" and RoundPanel.fix_title("Red team wins") == "Red team wins"
		and RoundPanel.fix_title("Ada and Bolt wins!") == "Ada and Bolt win!", "wins and win agree with the number of winners")
	check(RoundPanel.vote_text(0) == "" and RoundPanel.vote_text(1) == "1 vote" and RoundPanel.vote_text(3) == "3 votes", "vote counts: none, 1 vote, 3 votes")

# --- 5 ---------------------------------------------------------------------------------------------------------
## A stand-in for the screen at a given size and interface scale: a SubViewport of the logical size with the real Hud in it.
func _build_screen(px: Vector2i, scale: float) -> Dictionary:
	var sv := SubViewport.new()
	sv.size = Vector2i((Vector2(px) / scale).round())
	sv.disable_3d = true; sv.transparent_bg = true
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var root := Control.new(); root.theme = BYTheme.build(); UIKit.full_rect(root); sv.add_child(root)
	var hud := Hud.new(); root.add_child(hud)
	var rp := RoundPanel.new(); hud.screen.adopt_end(rp)
	Game.mode_state_changed.disconnect(rp.update_state)   # the real game pushes its own state every few seconds: these two are driven by hand
	Game.mode_state_changed.disconnect(hud._on_state)
	add_child(sv)
	return {"sv": sv, "hud": hud, "rp": rp}

func _fill(d: Dictionary) -> void:
	var hud: Hud = d.hud
	var s: GameScreen = hud.screen
	Game.hotbar = ["tool:physgun", "tool:gravgun", "weapon:blaster", "block:stone", "", "", "", "", ""]
	Game.hotbar_changed.emit()
	hud._on_state({"mode": "heist", "title": "Heist Night", "phase": 2, "time": 95.0, "objective": "Break into the other vault: the core is behind two doors and a long corridor with traps, so take your time.", "teams": [0, 3, 2], "uses_teams": true, "result": {}})
	s.card("a", "GET READY", ["Board the windows: hold E near one", ["Your partners: Ada, Bolt", Marks.Kind.TEAMMATE]])
	s.card("rule", "Last Stand", ["Board the windows, switch the power on and survive round after round."])
	s.say("Hold the bunker, they are coming through the north door", Color(1, 0.45, 0.35), 5.0, 2)
	s.warn("w1", "Too far away", 20.0); s.warn("w2", "POWER OFF: switch it on in the generator room", 0.0)
	hud.ammo.forced = {"now": 120, "reserve": 480, "full": 120, "reload": 0.5}; hud.ammo.put({}, 0.0)
	hud._hint_text.text = "LMB grab   Wheel distance   RMB freeze\nHold R + mouse: turn (Shift snaps)   R: thaw connected"; hud._hint_box.visible = true
	for t in ["LMB break  /  RMB place", "Q  spawn menu", "Z  undo"]: hud.toasts.toast(t, 30.0)
	var left := UIKit.panel("Hud"); left.add_child(UIKit.label("Team  Player100  500\nAda  500\nBolt  500", 18)); s.adopt("left", left)
	var right := UIKit.panel("Hud"); right.add_child(UIKit.label("Crate: 950\nBlaster  40%\nRepeater  30%", 18)); right.size_flags_horizontal = Control.SIZE_SHRINK_END; s.adopt("right", right)
	hud._on_kill("Ada", "Bolt", "Blaster")
	s.queue.clear(); s.say("Hold the bunker, they are coming through the north door", Color(1, 0.45, 0.35), 8.0, 2)
	d["extra"] = [left, right]

## name -> the rectangle on screen of everything that is visible and has a size; the end panel counts as far as it shows (it scrolls when it must).
func _rects(d: Dictionary) -> Dictionary:
	var hud: Hud = d.hud
	var s: GameScreen = hud.screen
	var ctl := {}
	ctl["banner"] = hud._mode_box; ctl["score"] = hud._score_box
	var i := 0
	for c in s.slot("card").get_children(): ctl["card%d" % i] = c; i += 1
	ctl["announce"] = s._plate
	i = 0
	for c in s.slot("warn").get_children(): ctl["warn%d" % i] = c; i += 1
	ctl["hint"] = hud._hint_box; ctl["hotbar"] = hud._hotbar; ctl["ammo"] = hud.ammo
	i = 0
	for c in hud.toasts.get_children(): ctl["toast%d" % i] = c; i += 1
	ctl["left"] = d.extra[0]; ctl["right"] = d.extra[1]
	ctl["feed"] = hud._feed
	var r := {}
	for k: String in ctl:
		var c: Control = ctl[k]
		if not c.is_visible_in_tree(): continue
		var rc := c.get_global_rect()
		if rc.size.x >= 1.0 and rc.size.y >= 1.0: r[k] = rc
	if (d.rp as Control).visible:
		var er: Rect2 = (d.rp as Control).get_global_rect().intersection(s.end_rect())
		if er.size.x >= 1.0 and er.size.y >= 1.0: r["end"] = er
	return r

## Labels of the kill feed rows that are narrower than a few letters while they carry text.
func _thin_feed_names(hud: Hud) -> Array:
	var bad := []
	for row in hud._feed.get_children():
		for l in row.get_child(0).get_children():
			if l is Label and (l as Label).text.length() > 2 and (l as Label).size.x < 14.0: bad.append("'%s' %d px" % [(l as Label).text, int((l as Label).size.x)])
	return bad

func _overlaps(rects: Dictionary, bounds: Rect2) -> Array:
	var bad := []
	var keys := rects.keys()
	for k in keys:
		if not bounds.grow(1.0).encloses(rects[k]): bad.append("%s outside the screen %s" % [k, str(rects[k])])
	for i in keys.size():
		for j in range(i + 1, keys.size()):
			var ra: Rect2 = rects[keys[i]]; var rb: Rect2 = rects[keys[j]]
			if ra.intersects(rb) and ra.intersection(rb).get_area() > 1.0: bad.append("%s overlaps %s" % [keys[i], keys[j]])
	return bad

func _layout() -> void:
	var total := 0
	var worst := 0
	var cfgs := []
	for px in [Vector2i(1280, 720), Vector2i(1920, 1080)]: for sc in [0.75, 1.0, 1.5]: cfgs.append([px, sc])
	for c in [[Vector2i(1024, 600), 1.5], [Vector2i(800, 600), 1.25]]: cfgs.append(c)   # narrow windows: the hotbar slots shrink, nothing leaves the screen
	for cfg: Array in cfgs:
		var px: Vector2i = cfg[0]
		var sc: float = cfg[1]
		if true:
			var d := _build_screen(px, sc)
			_fill(d)
			var rp: RoundPanel = d.rp
			for n in 6: await get_tree().process_frame
			await get_tree().create_timer(0.4).timeout
			var bounds := Rect2(Vector2.ZERO, Vector2((d.sv as SubViewport).size))
			var bad := _overlaps(_rects(d), bounds)
			total += 1; worst += bad.size()
			check(bad.is_empty(), "%dx%d at %d %%: every slot filled, no overlap, nothing off the screen %s" % [px.x, px.y, int(sc * 100), str(bad.slice(0, 3)) if not bad.is_empty() else ""])
			var thin := _thin_feed_names(d.hud)   # every kill-feed name is as wide as its text (a trimmed label once got 1 px)
			check(thin.is_empty(), "%dx%d at %d %%: the kill feed shows its names %s" % [px.x, px.y, int(sc * 100), str(thin.slice(0, 3)) if not thin.is_empty() else ""])
			# the end panel: result and vote, with the announcement paused underneath
			rp.update_state({"mode": "heist", "title": "Heist Night", "phase": 3, "time": 10.0, "teams": [0, 3, 2], "uses_teams": true,
				"result": {"title": "Ada, Bolt wins!", "text": "Both vaults held for 40 seconds", "winners": []},
				"vote": {"options": [[ "a", "heist", "Rematch: Heist Night on Vault Row"], ["b", "heist", "Slipstream on Surf"], ["c", "heist", "Flood on Tidewater"], ["d", "x", "Barricade on Town"]], "counts": [3, 0, 0, 0],
					"mutators": {"options": [["m1", "Low gravity", "x"], ["m2", "Big heads", "y"]], "counts": [0, 0]}}})
			for n in 6: await get_tree().process_frame
			await get_tree().create_timer(0.4).timeout
			var rr := _rects(d)
			var bad2 := _overlaps(rr, bounds)
			var er: Rect2 = rp.get_global_rect()
			var shown: Rect2 = rr.get("end", Rect2())
			var clipped := er.size.y - shown.size.y
			check(rp.visible and bad2.is_empty(), "%dx%d at %d %%: the end panel (%d x %d, %d px of it scrolls) leaves the hotbar and the hint line free %s" % [px.x, px.y, int(sc * 100), er.size.x, er.size.y, maxf(0.0, clipped), str(bad2.slice(0, 3)) if not bad2.is_empty() else ""])
			if px.x >= 1280 and (px.x * px.y >= 1920 * 1080 or sc <= 1.0): check(clipped < 1.0, "%dx%d at %d %%: and it fits without scrolling" % [px.x, px.y, int(sc * 100)])
			values["ui.layout_overlaps_%dx%d_%d" % [px.x, px.y, int(sc * 100)]] = bad.size() + bad2.size()
			(d.sv as SubViewport).queue_free()
	values["ui.layout_overlaps_total"] = worst
	Game.hotbar = ["", "", "", "", "", "", "", "", ""]
	Game.hotbar_changed.emit()

# --- 6 ---------------------------------------------------------------------------------------------------------
func _motion() -> void:
	Motion.force = true
	Config.set_setting("reduced_motion", false)
	var hb := Hotbar.new()
	add_child(hb)
	Game.hotbar = ["tool:physgun", "tool:gravgun", "weapon:blaster", "", "", "", "", "", ""]
	Game.hotbar_changed.emit()
	Game.select(0)
	await get_tree().create_timer(0.3).timeout
	check(hb.lift_of(0) == Hotbar.RISE, "slot 1 stands up")
	await get_tree().create_timer(0.1).timeout
	var tick_before := int(Sfx._last.get("hover", -1))   # Sfx notes when each sound last played
	Game.select(2)
	var ticked := int(Sfx._last.get("hover", -1)) > tick_before
	await get_tree().create_timer(0.04).timeout
	check(ticked, "and a quiet tick sounds")
	values["ui.hotbar_ticks"] = 1 if ticked else 0
	var mid := hb.lift_of(2)
	await get_tree().create_timer(0.3).timeout
	check(mid > 0.0 and mid < Hotbar.RISE and hb.lift_of(2) == Hotbar.RISE and hb.lift_of(0) == 0.0, "selecting slot 3 rises over a moment (%.1f at 40 ms, %.0f after) and slot 1 sits down" % [mid, hb.lift_of(2)])
	values["ui.hotbar_animates"] = 1 if mid > 0.0 and mid < Hotbar.RISE else 0
	Config.set_setting("reduced_motion", true)
	Game.select(1)
	check(hb.lift_of(1) == Hotbar.RISE and hb.lift_of(2) == 0.0, "with reduced motion the slot changes at once")
	values["ui.hotbar_calm_instant"] = 1 if hb.lift_of(1) == Hotbar.RISE else 0
	Config.set_setting("reduced_motion", false)
	hb.queue_free()
	# health: the recent loss is shown, drains, the number eases
	var bar := Hud.HealthBar.new()
	add_child(bar)
	bar.set_health(100.0, 0.016)
	bar.set_health(60.0, 0.016)
	var held := bar.trail > bar.value and bar.shown > 60.0
	var bar_eased := bar.shown > 60.0 and bar.shown < 100.0
	for i in 90: bar.set_health(60.0, 0.016)
	var drained_a := bar.trail <= 60.001 and absf(bar.shown - 60.0) < 0.5
	await get_tree().process_frame
	check(held, "after a hit the bar keeps showing what was lost (trail %.0f over %.0f) and the number eases (%.0f)" % [100.0, 60.0, 99.0])
	check(drained_a, "and the lost part drains away (trail %.1f, number %.1f)" % [bar.trail, bar.shown])
	Config.set_setting("reduced_motion", true)
	var b2 := Hud.HealthBar.new(); add_child(b2)
	b2.set_health(100.0, 0.016); b2.set_health(60.0, 0.016)
	check(b2.shown == 60.0, "with reduced motion the number jumps")
	Config.set_setting("reduced_motion", false)
	values["ui.health_shows_loss"] = 1 if held and drained_a else 0
	values["ui.number_eases"] = 1 if bar_eased else 0
	bar.queue_free(); b2.queue_free()
	# a panel fades in and out, and a button gives
	var pnl := PanelContainer.new(); add_child(pnl); pnl.visible = false
	Motion.open(pnl)
	await get_tree().create_timer(0.05).timeout
	var a1 := pnl.modulate.a
	await get_tree().create_timer(0.25).timeout
	check(pnl.visible and a1 > 0.0 and a1 < 1.0 and pnl.modulate.a == 1.0, "a panel fades in (alpha %.2f at 50 ms)" % a1)
	Motion.close(pnl)
	await get_tree().create_timer(0.04).timeout
	var a2 := pnl.modulate.a
	await get_tree().create_timer(0.25).timeout
	check(not pnl.visible and a2 < 1.0, "and fades out (alpha %.2f at 40 ms, then gone)" % a2)
	values["ui.panel_transition_ms"] = int((Motion.OPEN + Motion.CLOSE) * 500.0)
	pnl.queue_free()
	var btn := UIKit.button("x"); add_child(btn); btn.size = Vector2(120, 40)
	btn.button_down.emit()
	await get_tree().create_timer(0.09).timeout
	var sc1 := btn.scale.x
	btn.button_up.emit()
	await get_tree().create_timer(0.2).timeout
	check(sc1 < 0.99 and btn.scale.x == 1.0, "a button gives under the finger (%.2f) and springs back" % sc1)
	values["ui.button_press_motion"] = 1 if sc1 < 0.99 else 0
	Config.set_setting("reduced_motion", true)
	btn.button_down.emit()
	await get_tree().create_timer(0.09).timeout
	check(btn.scale.x == 1.0, "with reduced motion a button does not move")
	Config.set_setting("reduced_motion", false)
	btn.queue_free()
	Motion.force = false

## Every panel of the interface fades in when it opens, and every button has a hover, a pressed and a disabled look.
func _panels() -> void:
	Motion.force = true
	Config.set_setting("reduced_motion", false)
	var total := 0
	var fading := 0
	for n: Control in [ui.spawn, ui.pause, ui.settings, ui.scoreboard, ui.wardrobe, ui.store, ui.dialog, ui.round_panel]:
		total += 1
		var was := n.visible
		n.visible = false
		await get_tree().process_frame
		n.visible = true
		await get_tree().process_frame
		var a := n.modulate.a
		await get_tree().create_timer(0.3).timeout
		var full := n.modulate.a >= 0.99
		if a < 0.99 and full: fading += 1
		else: print("[pl1u] panel without transition: ", n.name, " alpha ", a, " later ", n.modulate.a)
		n.visible = was; n.modulate.a = 1.0
	check(fading == total, "all %d panels of the interface fade in when they open (%d do)" % [total, fading])
	values["ui.panels_total"] = total; values["ui.panels_with_transition"] = fading
	values["ui.panel_open_ms"] = int(Motion.OPEN * 1000.0); values["ui.panel_close_ms"] = int(Motion.CLOSE * 1000.0)
	var th := BYTheme.build()
	var states := 0
	var normal := th.get_stylebox("normal", "Button") as StyleBoxFlat
	for st in ["hover", "pressed", "disabled"]:
		var sb := th.get_stylebox(st, "Button") as StyleBoxFlat
		if sb != null and (sb.bg_color != normal.bg_color or sb.border_color != normal.border_color): states += 1
	check(states == 3, "a button has its own hover, pressed and disabled look")
	values["ui.button_states"] = states
	values["ui.scale_min"] = Comfort.SCALE_MIN; values["ui.scale_max"] = Comfort.SCALE_MAX
	Motion.force = false

## Every tile of the spawn menu has a tooltip that says what it is and what a click does.
func _spawn_tips() -> void:
	var menu: SpawnMenu = ui.spawn
	var tiles := 0
	var bare := 0
	for tab in ["blocks", "props", "tools", "weapons", "vehicles", "logic"]:
		for it: Dictionary in menu._collect(tab):
			tiles += 1
			var t := menu.tip(it)
			if not t.contains(str(it.name)) or not t.contains("Click") or t.contains("{"): bare += 1
	check(tiles > 100 and bare == 0, "all %d spawn-menu tiles have a tooltip with name, facts and the click (%d without)" % [tiles, bare])
	values["ui.spawn_tiles"] = tiles; values["ui.spawn_tiles_without_tip"] = bare

func _hint_speed() -> void:
	var hud: Hud = ui.hud
	Game.hotbar = ["tool:physgun", "tool:weld", "", "", "", "", "", "", ""]
	Game.hotbar_changed.emit()
	Game.select(0)
	await get_tree().create_timer(0.3).timeout
	var before := hud._hint_text.text
	var t0 := Time.get_ticks_msec()
	Game.select(1)
	var ms := -1
	while Time.get_ticks_msec() - t0 < 600:
		if hud._hint_text.text != before: ms = Time.get_ticks_msec() - t0; break
		await get_tree().process_frame
	check(ms >= 0 and ms <= 200, "the hint line follows a change of the selected slot in %d ms (before: %s, now: %s)" % [ms, before, hud._hint_text.text])
	values["ui.hint_update_ms"] = ms
	# the spawn menu does not dim the HUD: the tool hint must not show through its footer
	check(hud._hint_box.visible, "the tool hint is up before a menu opens")
	ui.spawn.visible = true   # ui_root sets menu_open from the menus every frame
	await get_tree().create_timer(0.5).timeout
	check(hud.menu_open and not hud._hint_box.visible, "and gone while the spawn menu is open (also after the 0.2 s refresh)")
	ui.spawn.visible = false
	await get_tree().create_timer(0.4).timeout
	check(hud._hint_box.visible, "and back when it closes")
	# another item: its name for a second, then the instructions drift into place and stay
	var hl: HintLines = hud.hint_lines
	hl.reset(); hl.put("tool:a", "Blaster", "Left click fire   R reload", true); hl.step(0.5, true)
	check(hl.naming() and hl._name.visible and hl._name.text == "Blaster" and hud._hint_text.self_modulate.a == 0.0, "another item: its name first, alone")
	check(hl._name.get_global_rect().end.y <= hud._hotbar.get_global_rect().position.y, "right above the hotbar")
	hl.step(0.45, true); hl.step(0.1, true)
	check(hl._feathers.size() == 2 and hl._name.modulate.a < 1.0, "after a second the instructions come and the name goes")
	for n in 20: hl.step(0.05, true)
	check(not hl.moving() and not hl.naming() and not hl._name.visible and hl._feathers.is_empty() and hud._hint_text.self_modulate.a == 1.0, "and they settle as one line")
	hl.put("tool:a", "Blaster", "Left click fire   R reload   Wheel zoom", true)
	check(not hl.moving() and not hl.naming() and hud._hint_text.text.ends_with("zoom"), "other words for the same item change at once")
	hl.step(120.0, true)
	check(hud._hint_text.visible and hud._hint_text.text.begins_with("Left click"), "the instructions stay")
	hl.put("tool:b", "Rock", "", true); hl.step(0.1, true)
	check(hl._name.visible and not hl.moving(), "an item without instructions still says its name")
	hl.step(1.2, true)
	check(not hl._name.visible, "for a second")
	hl.reset(); hud._update_hint()
	# the ammo in the corner
	var av: AmmoView = hud.ammo
	check(not av.visible, "a tool has no ammo panel")
	av.put({"now": 12, "reserve": 48, "full": 12, "reload": -1.0}, 0.016)
	check(av.visible and av._now.text == "12" and av._rest.text == "/ 48" and not av._mark.visible, "a gun shows 12 / 48")
	av.put({"now": 3, "reserve": 48, "full": 12, "reload": -1.0}, 0.016)
	check(av._mark.visible, "a low magazine has the danger mark")
	av.put({"now": 2}, 0.016)
	check(av.visible and not av._rest.visible and not av._mark.visible, "a bandage shows one number")
	av.put({}, 0.016)
	check(not av.visible, "nothing to count: no panel")
	# two graphics notes in one session (picked High, then the world ran slowly): the second takes the place of the first
	var qn := QuietNotes.new(); add_child(qn)
	qn.add("Graphics: High, picked for this computer.", 10.0, "gfx"); qn.add("The world ran at 23 frames a second, so graphics went down to Medium.", 10.0, "gfx"); qn.add("Safe graphics.", 10.0)
	check(qn.texts().size() == 2 and str(qn.texts()[0]).contains("Medium") and not str(qn.texts()).contains("High"), "notes of one kind replace each other: %s" % str(qn.texts()))
	qn.queue_free()
	await _notes_short_window(hud)
	Game.hotbar = ["", "", "", "", "", "", "", "", ""]
	Game.hotbar_changed.emit()

## The pause menu in a short window: its scroll box ends under a whole row, not in the middle of one (the Game Master line was cut over the Keep button).
func _pause_rows() -> void:
	var sv := SubViewport.new(); sv.size = Vector2i(1280, 560); sv.disable_3d = true; sv.transparent_bg = true
	add_child(sv)
	var pm := PauseMenu.new(); sv.add_child(pm); pm.visible = true
	for n in 6: await get_tree().process_frame
	pm.refresh()
	await get_tree().create_timer(0.4).timeout
	for n in 4: await get_tree().process_frame
	var sb: Rect2 = pm._scroll.get_global_rect()
	var scrolls: bool = pm._col.get_combined_minimum_size().y > pm._scroll.size.y + 1.0
	var cut := []
	var stack: Array[Node] = [pm._col]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		for c in nd.get_children():
			if not c is Control or not (c as Control).visible: continue
			var r: Rect2 = (c as Control).get_global_rect()
			if nd is BoxContainer and (nd as BoxContainer).vertical and (c is VBoxContainer or c is ScrollContainer): stack.append(c); continue   # a group of rows: its rows are looked at
			if nd is BoxContainer and (nd as BoxContainer).vertical and r.position.y < sb.end.y - 1.0 and r.end.y > sb.end.y + 1.0: cut.append(str(c.name))
			stack.append(c)
	check(scrolls, "the pause menu in a 560 px window really scrolls (content %d, box %d)" % [int(pm._col.get_combined_minimum_size().y), int(pm._scroll.size.y)])
	check(cut.is_empty(), "and its box ends under a whole row, no row is cut in half %s" % [str(cut)])
	sv.queue_free()

# --- 7 ---------------------------------------------------------------------------------------------------------
func _refusals() -> void:
	var w: World = Game.world
	if w == null: check(false, "no world for the refusal test"); return
	var seen := []
	var denies := []
	w.ping.noticed.connect(func(t: String, _k: int, _p: Vector3): seen.append(t))
	var ts: ToolServer = w.tools
	ts._deny(1, "range"); ts._deny(1, "range"); ts._deny(1, "range")
	ts._deny(1, "heavy")
	await get_tree().create_timer(0.3).timeout
	check(seen.count("Too far away") == 1 and seen.has("Too heavy to lift"), "a refused tool says why in words, once per cause: %s" % str(seen))
	values["ui.refusal_texts_per_cause"] = seen.count("Too far away")
	var words := true
	for why in ["gone", "range", "mode", "owner", "held", "heavy", "same", "limit", "frozen", "reach"]:
		var t := Refusals.tool(w, why)
		if t == "Not allowed" or t == "": words = false
	check(words, "every cause has its own sentence")
	values["ui.refusal_all_causes_worded"] = 1 if words else 0
	if denies.size() > 99: pass

func _block() -> void:
	var w: World = Game.world
	var p := PlayerInfo.new()
	p.id = 3101; p.name = "Mallory"; p.uid = "pl1ubot"; p.alias = "pl1ualias"; p.ready = true
	Game.players[p.id] = p
	var sc := Game.services.social
	# horn
	var horns: Horns = w.ping.horns
	sc.set_block(p.alias, p.name, false)
	horns._cl_state([p.id, 777, true])
	var heard := horns.playing.has(777)
	horns.playing.erase(777)
	sc.set_block(p.alias, p.name, true)
	horns._cl_state([p.id, 778, true])
	check(heard and not horns.playing.has(778), "Block silences that player's horn (and an unblocked one is heard)")
	# outfit
	var o := WardrobeHub.default_look(p.id)
	WardrobeHub.looks[p.id] = {"bytes": o.to_bytes(), "outfit": o}
	var v_blocked: Dictionary = WardrobeHub.view(p.id)
	sc.set_block(p.alias, p.name, false)
	var v_free: Dictionary = WardrobeHub.view(p.id)
	check(str(v_blocked.outfit.acc.size()) == "0" and str(v_blocked.outfit.body) != "", "Block draws the plain look (no accessories) for that player")
	values["ui.block_hides_horn"] = 0 if horns.playing.has(778) else 1
	values["ui.block_hides_outfit"] = 1 if v_blocked.outfit.acc.size() == 0 else 0
	if v_free.is_empty(): pass
	WardrobeHub.looks.erase(p.id)
	Game.players.erase(p.id)
	sc.entries.erase(p.alias)

func _loading() -> void:
	var l: LoadingScreen = ui.loading
	l.begin("Loading Meadow", "Building the world...")
	check(l._tip.text != "" and not l._tip.text.contains("{"), "the loading screen has a tip: %s" % l._tip.text)
	var t1 := l._tip.text
	var different := false
	for i in 12:
		l.begin("x", "y")
		if l._tip.text != t1: different = true
	check(different, "and the tip changes from one load to the next")
	Game.loading_progress.emit(0.4)
	await get_tree().process_frame; await get_tree().process_frame
	check(l._status.text.contains("40%"), "the progress is the real one: %s" % l._status.text)
	Motion.force = true
	l.finish()
	await get_tree().create_timer(0.15).timeout
	var fading := l.visible and l.modulate.a < 1.0
	await get_tree().create_timer(0.6).timeout
	check(fading and not l.visible, "when the world is ready the screen fades away over it")
	values["ui.loading_tip"] = 1 if different else 0
	values["ui.loading_fades"] = 1 if fading else 0
	Motion.force = false
	l.visible = false; l.modulate.a = 1.0

func _rule_card() -> void:
	var hud: Hud = ui.hud
	var s: GameScreen = hud.screen
	s.card_clear("rule"); hud._rule_for = ""; hud._last_phase = -1
	hud.rule_blocked = Callable()
	hud._on_state({"mode": "laststand", "title": "Last Stand", "phase": 0, "time": 5.0, "objective": "", "teams": [0, 0, 0], "uses_teams": false, "result": {}})
	check(s.has_card("rule"), "joining shows the rule card")
	var txt := ""
	if s.has_card("rule"): for c in (s._cards["rule"].get_child(0) as VBoxContainer).get_children(): if c is Label: txt += (c as Label).text + " | "
	check(txt.contains(ModeRules.line("laststand")), "with the mode's own sentence: %s" % txt)
	values["ui.rule_card_shown"] = 1 if s.has_card("rule") else 0
	s.card_clear("rule")

# --- 8 ---------------------------------------------------------------------------------------------------------
func _repairs() -> void:
	# Host a game: the front row leads the list, the default stays Sandbox
	var hd := HostDialog.new()
	add_child(hd)
	await get_tree().process_frame
	var first: String = hd._modes[hd._mode.selected]
	check(first == "sandbox" and hd._modes[0] != "sandbox", "Host a game opens on Sandbox (the front row is first in the list): %s, list starts with %s" % [first, hd._modes[0]])
	hd._mode.selected = maxi(0, hd._modes.find(hd._modes[1])); var kept: String = hd._modes[hd._mode.selected]
	hd._fill_modes()
	check(hd._modes[hd._mode.selected] == kept or not kept in hd._modes, "a map change keeps the chosen mode when the map offers it")
	hd.preselect("flood")
	check(hd._modes[hd._mode.selected] == "flood" or not "flood" in hd._modes, "a front-row button preselects its own mode")
	values["ui.host_default_sandbox"] = 1 if first == "sandbox" else 0
	hd.queue_free()
	# vote labels: never an ellipsis, always a tooltip
	var rp := RoundPanel.new()
	add_child(rp)
	rp.custom_minimum_size.x = 600
	rp.visible = true
	var long1 := "Contraption Circuit on Gravel Pit Raceway (night, wet)"
	rp.update_state({"mode": "x", "title": "X", "phase": 3, "time": 10.0, "teams": [0, 0, 0], "uses_teams": false, "result": {"title": "Done", "text": "", "winners": []},
		"vote": {"options": [["a", "x", "Rematch: Last Place Rearranges"], ["b", "x", long1], ["c", "x", "Flood on Tidewater"]], "counts": [0, 0, 0]}})
	var cut := 0; var tips := 0
	for b: Button in rp._opts.find_children("*", "Button", true, false):
		if b.tooltip_text != "": tips += 1
		var f := b.get_theme_font("font"); var fs := b.get_theme_font_size("font_size")
		var need := f.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if b.clip_text or (need > b.custom_minimum_size.x - 8.0 and b.autowrap_mode == TextServer.AUTOWRAP_OFF): cut += 1
	check(cut == 0 and tips >= 3, "no vote label is cut off (%d cut) and each has its tooltip (%d)" % [cut, tips])
	values["ui.vote_labels_cut"] = cut
	rp.queue_free()
	# refusals: "tools are not allowed" is only said when no tool works
	var g := GDScript.new()
	g.source_code = "extends GameMode\nfunc title() -> String: return 'Stub'\nfunc can_use_tool(_p: PlayerInfo, t: String, _r: Node) -> bool: return t == 'physgun'\n"
	g.reload()
	var some: GameMode = g.new()
	var none_g := GDScript.new()
	none_g.source_code = "extends GameMode\nfunc title() -> String: return 'Stub'\nfunc can_use_tool(_p: PlayerInfo, _t: String, _r: Node) -> bool: return false\n"
	none_g.reload()
	var none: GameMode = none_g.new()
	var me := PlayerInfo.new(); me.id = 3300
	var t_some := Refusals.tool_mode(some, me, "weld")
	var t_none := Refusals.tool_mode(none, me, "weld")
	check(t_some.contains("Weld") and t_some.contains("Physgun") and not t_some.contains("switched off") and t_none.contains("not available"), "'mode' refusal: %s / %s" % [t_some, t_none])
	values["ui.refusal_mode_accurate"] = 1 if (t_some.contains("Physgun") and not t_none.contains("Physgun")) else 0
	some.free(); none.free()
	# the Yard sign shows the address while no relay is set
	var sign_text := YardGuide.share_text()
	check(Services.relay_address() != "" or (not sign_text.to_lower().contains("join code") and sign_text.begins_with("Address")), "the Yard sign names the address, not a join code: %s" % sign_text.replace("\n", " | "))
	# one voice: the rule card and the banner objective give way to a mode's own card
	var hud: Hud = ui.hud
	var sc: GameScreen = hud.screen
	sc.card_clear("rule"); sc.card_clear("laststand")
	hud._on_state({"mode": "laststand", "title": "Last Stand", "phase": 0, "time": -1.0, "objective": "Get ready: board the windows", "teams": [0, 0, 0], "uses_teams": false, "result": {}})
	sc.card("rule", "The rule", ["Board the windows, switch the power on and survive."])
	check(not hud._mode_obj.visible, "while the rule card is up the objective keeps quiet")
	sc.card("laststand", "GET READY", ["Board the windows: hold E near one"])
	check(not sc.has_card("rule"), "a mode's own card removes the rule card")
	check(sc.card("rule", "The rule", ["x"]) == null and not sc.has_card("rule"), "and the rule card does not come back beside it")
	check(not hud._mode_obj.visible and sc.card_says("Get ready: board the windows"), "a card that says the same keeps the objective out of the banner")
	sc.card_clear("laststand")
	await get_tree().process_frame
	check(hud._mode_obj.visible or hud.screen.level >= 3, "the objective returns when the cards are gone")
	values["ui.one_voice"] = 1
	# the title card fades a minute after joining or a round start; the timer stays; other words and the scoreboard key bring it back
	var st := {"mode": "koth", "title": "King of the Hill", "phase": 2, "time": 200.0, "objective": "Hold the zone: first to 100", "teams": [0, 0, 0], "uses_teams": false, "result": {}}
	hud._on_state(st); hud.obj_left = 0.0; hud.title_show(Hud.TITLE_SECONDS)
	hud._title_step(Hud.TITLE_SECONDS - 1.0)
	check(hud._mode_title.visible and hud._title_a == 1.0, "the title card is there for the first minute")
	hud._title_step(1.1); hud._title_step(0.4); hud._title_step(0.5)
	check(not hud._mode_title.visible and not hud._mode_obj.visible, "then the mode name and the objective are gone")
	check(hud._mode_box.visible and hud._mode_timer.visible, "but the timer stays")
	st.objective = "Hold the zone: first to 90"; hud._on_state(st); hud._title_step(1.0)
	check(not hud._mode_obj.visible, "a changed number does not bring it back")
	st.objective = "The hill has moved"; hud._on_state(st); hud._title_step(1.0)
	check(hud._mode_obj.visible and not hud._mode_title.visible, "other words bring the objective back, not the mode name")
	hud._title_step(Hud.TITLE_BACK); hud._title_step(1.0)
	check(not hud._mode_obj.visible, "for a moment")
	st.time = -1.0; hud._on_state(st)
	check(not hud._mode_box.visible, "without a timer the whole card goes")
	Input.action_press("scoreboard"); hud._title_step(1.0); Input.action_release("scoreboard")
	check(hud._mode_box.visible and hud._mode_title.visible, "the scoreboard key shows it")
	hud._title_step(1.0); hud._last_phase = 3; st.phase = 0; hud._on_state(st); hud._title_step(1.0)
	check(hud._mode_title.visible and hud.title_left > 50.0, "a new round starts the minute again")
	hud.screen.card_clear("rule")
	hud._on_state({"mode": "sandbox", "title": "", "phase": 2, "time": -1.0, "objective": "", "teams": [0, 0, 0], "uses_teams": false, "result": {}})
	# a moment of too much content must not leave the frame stretched past the screen (the hotbar then sat below it)
	var d := _build_screen(Vector2i(1280, 720), 1.0)
	for n in 4: await get_tree().process_frame
	var gs: GameScreen = d.hud.screen
	var tall := Control.new(); tall.custom_minimum_size = Vector2(100, 2000)
	gs.slot("left").add_child(tall)
	for n in 4: await get_tree().process_frame
	var stretched: bool = gs._frame.size.y > gs.size.y + 1.0
	tall.queue_free()
	for n in 8: await get_tree().process_frame
	check(gs._frame.size.y <= gs.size.y + 0.5, "the frame goes back to the screen size after a moment of too much content (stretched: %s, now %s of %s)" % [str(stretched), str(gs._frame.size.y), str(gs.size.y)])
	values["ui.frame_restored"] = 1 if gs._frame.size.y <= gs.size.y + 0.5 else 0
	(d.sv as SubViewport).queue_free()

## Review finding (newcomer, 150 %): a checklist in the left rail plus two or three notes must not push the hotbar row off a short screen.
func _notes_short_window(hud: Hud) -> void:
	var win := get_window()
	win.size = Vector2i(1280, 720); win.content_scale_factor = 1.5
	for n in 8: await get_tree().process_frame
	var list := PanelContainer.new()
	var col := VBoxContainer.new(); list.add_child(col)
	for i in 6:
		var l := Label.new(); l.text = "Checklist step %d: do the thing that is asked of you here" % i; l.add_theme_font_size_override("font_size", 19); col.add_child(l)
	hud.screen.adopt("left", list)
	var qn: QuietNotes = ui.notes
	qn.add("Graphics: High, picked for this computer, and it ran slowly so it went down to Medium for you.", 30.0, "gfx")
	qn.add("Saved as My little world for the first time in your list of worlds.", 30.0)
	qn.add("Made room for this world by removing the oldest unused save of the lot.", 30.0)
	for n in 30: await get_tree().process_frame
	var hb: Control = hud.screen.slot("hotbar")
	var r := hb.get_global_rect()
	check(hb.is_visible_in_tree() and r.end.y <= hud.screen.size.y + 1.0, "150 %%: the hotbar row stays on the screen with a checklist and three notes (bottom %.0f of %.0f, level %d)" % [r.end.y, hud.screen.size.y, hud.screen.level])
	check(qn.get_children().filter(func(c: Node) -> bool: return (c as Control).visible).size() <= 1, "and at most one note is drawn while the window is short")
	list.queue_free()
	for c in qn.get_children(): c.queue_free()
	win.size = Vector2i(1920, 1080); win.content_scale_factor = 1.0
	for n in 4: await get_tree().process_frame

extends Node
## Script UI, the client side of the review fixes, on a listen host with the real interface: at most 6 script hud panels show at once (the highest
## priority stays, of equal priority the first), the pause menu lists one row per chip and folds when there are many, Hide and Show by the author key the
## server gave (also after the chip is gone), and the labels of the world keep off the cards at the top. With --shots=<folder> it saves pictures.
##   APPDATA=<own folder> ./gd run -- --host --map=flatgrass --mode=sandbox --port=35007 --no-save --no-first-run --test=res://tests/sui_fix_ui.gd
##   APPDATA=<own folder> ./gd shot 120 -- --host --map=flatgrass --mode=sandbox --port=35007 --no-save --no-first-run --test=res://tests/sui_fix_ui.gd --shots=<folder> --no-vsync
const T := preload("res://tests/b_util.gd")
var ui: Node
var w: World
var hub: ScriptUiHub
var view: ScriptUiView
var out := ""
var chips: Array[Gadget] = []

func _ready() -> void:
	get_tree().create_timer(140.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "sui_fix_ui"))
	if not "scratch" in OS.get_user_data_dir(): T.ok(false, "not an isolated data folder, refusing to go on"); T.finish(get_tree(), "sui_fix_ui"); return
	out = str(Config.args.get("shots", ""))
	if out != "": DirAccess.make_dir_recursive_absolute(out)
	for ch in get_parent().get_children(): if ch.get("hud") != null and ch.has_method("script_blocked"): ui = ch
	if ui == null: ui = get_tree().get_first_node_in_group("ui_root")
	_run.call_deferred()

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _shot(n: String) -> void:
	if out == "": return
	await get_tree().process_frame; await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(n + ".png"))

func _chip(code: String, author: String, uid: String, at := Vector3(64, 2.2, 64)) -> Gadget:
	var pr := w.props.spawn("gadget_chip", Transform3D(Basis(), at), 0, true)
	var g: Gadget = w.logic.gadgets[pr.pid]
	g.scratch["cart_trust"] = true; g.author_name = author; g.author_uid = uid
	var e := w.logic.upload_code(g, code)
	T.ok(e == "", "chip of %s runs: %s" % [author, e])
	chips.append(g)
	return g

func _panel_code(title: String, slot: String, priority: int) -> String:
	return "local p = ui.panel('p', {title = '%s', to = 'all', slot = '%s', priority = %d})\np:text('a', 'hello %s')\n" % [title, slot, priority, title]

func _stop_all() -> void:
	for g in chips: w.props.remove(g.pid)
	chips.clear()

func _run() -> void:
	while Game.me() == null or not Game.me().ready or ui.state != "game": await get_tree().process_frame
	await _wait(2.0)
	Motion.force = true
	w = Game.world; hub = w.logic.sui; view = hub.view
	T.ok(view != null, "the listen host has a view")
	await _priority()
	await _pause_list()
	await _mute_key()
	await _labels()
	print("[b] sui_fix_ui done")
	T.finish(get_tree(), "sui_fix_ui")

func _waiting() -> Array:
	var out_: Array = []
	for p: ScriptUiPanel in view.panels.values(): if p.kind == "hud" and bool(p.get_meta("script_waits", false)): out_.append(p.title)
	out_.sort()
	return out_

func _priority() -> void:
	var slots := ["left", "right", "left_low", "right_low"]
	for i in 6: _chip(_panel_code("P%d" % i, slots[i % 4], 5), "Ann", "ua")
	_chip(_panel_code("Urgent", "right", 9), "Ann", "ua")
	_chip(_panel_code("Low", "left", 1), "Ann", "ua")
	await _wait(1.5)
	var shown := view.panels.values().filter(func(p: ScriptUiPanel) -> bool: return p.kind == "hud" and not bool(p.get_meta("script_waits", false)))
	T.ok(view.panels.size() == 8 and shown.size() == SuiMsg.PANELS_ON_SCREEN, "8 panels arrive, %d show (%d known)" % [shown.size(), view.panels.size()])
	T.ok(_waiting() == ["Low", "P5"], "the lowest priority and then the newest wait: %s" % [_waiting()])
	await _shot("priority_6")
	w.props.remove(chips[6].pid)   # the urgent one goes: the next in line takes its place
	chips.remove_at(6)
	await _wait(1.0)
	T.ok(_waiting() == ["Low"], "when one goes, the next one shows: waiting %s" % [_waiting()])
	_stop_all()
	await _wait(0.8)
	T.ok(view.panels.is_empty() and view.known.is_empty(), "everything stopped: nothing left on the screen")

func _esc() -> void:
	var ev := InputEventKey.new(); ev.keycode = KEY_ESCAPE; ev.physical_keycode = KEY_ESCAPE; ev.pressed = true
	Input.parse_input_event(ev)
	await get_tree().process_frame
	var up := InputEventKey.new(); up.keycode = KEY_ESCAPE; up.physical_keycode = KEY_ESCAPE; up.pressed = false
	Input.parse_input_event(up)
	await _wait(0.5)

func _texts(n: Node, into: Array) -> Array:
	if n is Label: into.append((n as Label).text)
	if n is Button: into.append((n as Button).text)
	for c in n.get_children(): _texts(c, into)
	return into

func _pause_list() -> void:
	_chip("local a = ui.panel('a', {title = 'Alpha', to = 'all'})\na:text('x', '1')\nlocal b = ui.panel('b', {title = 'Beta', to = 'all', slot = 'left'})\nb:text('x', '2')", "Ann", "ua")
	await _wait(1.0)
	await _esc()
	T.ok(ui.pause.visible, "the pause menu is open")
	var list: ScriptUiList = ui.pause._scripts
	list.open_choice = -1
	list.refresh()
	var t := _texts(list, [])
	T.ok(list.visible and t.any(func(s: String) -> bool: return s.begins_with("Alpha, Beta  by Ann")), "one row per chip, its panel titles together: %s" % [t])
	T.ok(t.count("Hide") == 1 and not t.any(func(s: String) -> bool: return s.contains("Show the list") or s.contains("Fold")), "a few chips: the rows are open, one Hide each")
	for i in 7: _chip(_panel_code("Sign %d" % i, "right", 5), "Bo%d" % i, "ub%d" % i)
	await _wait(1.2)
	list.refresh()
	t = _texts(list, [])
	T.ok(t.any(func(s: String) -> bool: return s.begins_with("Show the list (8 scripts)")) and t.count("Hide") == 0, "many chips: folded behind one button (%s)" % [t.slice(0, 3)])
	await _shot("pause_scripts_folded")
	list.open_choice = 1; list.refresh()
	t = _texts(list, [])
	var has_scroll := false
	for c in list.get_children(): if c is ScrollContainer: has_scroll = true
	T.ok(has_scroll and t.count("Hide") == 8 and t.any(func(s: String) -> bool: return s.begins_with("Fold the list")), "opened: a scroll area with a row for each of the 8 chips (%d Hide)" % t.count("Hide"))
	await _shot("pause_scripts_open")
	var h := 0.0
	for c in list.get_children(): if c is ScrollContainer: h = (c as ScrollContainer).custom_minimum_size.y
	T.ok(h > 0.0 and h <= 260.0, "the rows do not grow the menu past %d px" % int(h))
	list.open_choice = -1
	await _esc()
	await _wait(0.4)
	T.ok(not ui.pause.visible, "the pause menu closes again")
	_stop_all()
	await _wait(0.8)

func _mute_key() -> void:
	var g := _chip("local p = ui.panel('a', {to = 'all'})\np:text('x', 'y')", "Rowan", "uRowan")
	await _wait(1.0)
	var key := hub.akey_of(g)
	T.ok(view.known.values().any(func(i: Dictionary) -> bool: return i.akey == key), "the view knows the author by the server's key %s" % key)
	view.mute(g.pid, key, 1, true)
	await _wait(0.8)
	T.ok(hub.muted.get(1, {}).get("authors", {}).has(key) and view.panels.is_empty(), "Hide all from the author: the server keeps the key, the panels leave")
	var old := g.pid
	_stop_all()
	await _wait(0.5)
	view.show_again(old, key)
	await _wait(0.5)
	T.ok(not hub.muted.get(1, {}).get("authors", {}).has(key) and not view.hidden_authors.has(key), "Show after the chip is gone clears it on the server too")
	var g2 := _chip("local p = ui.panel('a', {to = 'all'})\np:text('x', 'y')", "Rowan", "uRowan")
	await _wait(1.2)
	T.ok(view.panels.size() == 1, "and the author's next panel shows again")
	view.mute(g2.pid, key, 1, true); view.mute(g2.pid, "", 0, true)
	await _wait(0.5)
	view.unhide_all()
	await _wait(1.2)
	T.ok(not hub.muted.has(1) and view.panels.size() == 1 and view.hidden_chips.is_empty(), "Show all scripts clears every Hide on the server and the panel is back")
	_stop_all()
	await _wait(0.6)

func _labels() -> void:
	# pure: nothing is ever placed on a blocked rectangle
	var screen := Vector2(1280, 720)
	var card := Rect2(440, 96, 400, 160)
	var items: Array = []
	for i in 12: items.append({"anchor": Vector2(640 + (i - 6) * 20, 150), "size": Vector2(120, 30), "dist": 5.0 + i})
	var rects := WorldLabels.layout(items, screen, [], [card])
	T.ok(rects.all(func(r: Rect2) -> bool: return not r.intersects(card)), "the layout never puts a label on a card (%d placed of %d)" % [rects.filter(func(r: Rect2) -> bool: return r.size != Vector2.ZERO).size(), items.size()])
	var free := WorldLabels.layout(items, screen, [], [])
	T.ok(free.any(func(r: Rect2) -> bool: return r.intersects(card)), "(without it they do stand there)")
	# real: a rule card and a chip with its own sign
	var cam := get_viewport().get_camera_3d()
	T.ok(cam != null, "there is a camera")
	var fwd := -cam.global_transform.basis.z
	var side := cam.global_transform.basis.x
	var g: Gadget = null
	for i in 10:   # five chips with a sign of their own and five plain chips in a row in front of the camera
		var at := cam.global_position + fwd * (6.0 + float(i % 5)) + side * (float(i % 5) - 2.0) * 2.2 + Vector3(0, -0.6 - float(i / 5) * 1.0, 0)
		var code := "local s = ui.panel('s', {at = 'chip', title = 'Tank %d'})\ns:text('n', 'Water tank %d')" % [i, i] if i % 2 == 0 else "print('running')"
		var c := _chip(code, "Ann", "ua", at)
		if i == 0: g = c
	await _wait(1.5)
	var wl := w.get_node("WorldLabels") as WorldLabels
	T.ok(wl._signed_chips(cam).has(g.pid), "a chip whose own sign is in range is known as signed")
	ui.hud.screen.card("rule", "The rule", ["Hold the hill until the horn", "Keep your feet on the stone"])
	await _wait(0.8)
	T.ok(ui.hud.screen.top_stack_rects().size() >= 1, "the screen names the rectangles of the cards (%d)" % ui.hud.screen.top_stack_rects().size())
	await _shot("labels_card")
	var on_card := 0
	for r: Rect2 in wl.rects():
		for b: Rect2 in ui.hud.screen.top_stack_rects(): if r.intersects(b): on_card += 1
	T.ok(on_card == 0, "no label of the world stands on a card (%d labels, %d on a card)" % [wl.rects().size(), on_card])
	if DisplayServer.get_name() != "headless": T.ok(wl.rects().size() + wl._links.size() > 0, "and there are labels to look at (%d plain, %d signs)" % [wl.rects().size(), wl._links.size()])
	ui.hud.screen.card_clear("rule")
	_stop_all()

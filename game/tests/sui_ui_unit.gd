extends Node
## Script UI, client controls (docs/plans/SCRIPT_UI.md section 9): script panels in every allowed slot overlap nothing at 1280x720 and 1920x1080 and 75, 100,
## 150 % interface size; a short window drops them first and never pushes the game to a higher level; a mode's card pushes a script card out; focus, Esc and
## Close; the window closes (and leaves ui_modal alone when it is not its own) while a real dialog or another panel has the screen.
##   APPDATA=<own folder> ./gd run -- --host --map=void --port=35004 --no-save --no-first-run --no-ui --test=res://tests/sui_ui_unit.gd
const T := preload("res://tests/b_util.gd")

## Stands in for UIRoot: the window asks it whether a real dialog has the screen.
class FakeRoot extends Node:
	var blocked := false
	func script_blocked() -> bool:
		var m: Variant = Engine.get_meta("ui_modal", false)   # as UIRoot does: another panel that holds ui_modal counts too
		return blocked or (bool(m) and not (typeof(m) == TYPE_INT and int(m) == ScriptUiWindow.FLAG))

func _ready() -> void:
	get_tree().create_timer(120.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "sui_ui_unit"))
	if not "scratch" in OS.get_user_data_dir(): T.ok(false, "not an isolated data folder"); T.finish(get_tree(), "sui_ui_unit"); return
	await get_tree().create_timer(1.0).timeout
	Motion.force = true
	await _layout()
	await _short()
	await _cards()
	await _window()
	T.finish(get_tree(), "sui_ui_unit")

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _build(px: Vector2i, scale: float) -> Dictionary:
	var sv := SubViewport.new()
	sv.size = Vector2i((Vector2(px) / scale).round())
	sv.disable_3d = true; sv.transparent_bg = true
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var root := Control.new(); root.theme = BYTheme.build(); UIKit.full_rect(root); sv.add_child(root)
	var hud := Hud.new(); root.add_child(hud)
	Game.mode_state_changed.disconnect(hud._on_state)
	add_child(sv)
	return {"sv": sv, "hud": hud, "root": root}

## The game's own things, a lot of them.
func _fill(d: Dictionary) -> void:
	var hud: Hud = d.hud
	var s: GameScreen = hud.screen
	Game.hotbar = ["tool:physgun", "tool:gravgun", "weapon:blaster", "block:stone", "", "", "", "", ""]
	Game.hotbar_changed.emit()
	hud._on_state({"mode": "heist", "title": "Heist Night", "phase": 2, "time": 95.0, "objective": "Break into the other vault: the core is behind two doors.", "teams": [0, 3, 2], "uses_teams": true, "result": {}})
	s.card("a", "GET READY", ["Board the windows: hold E near one"])
	s.say("Hold the bunker, they are coming through the north door", Color(1, 0.45, 0.35), 30.0, 2)
	s.warn("w1", "Too far away", 60.0)
	hud.ammo.forced = {"now": 120, "reserve": 480, "full": 120, "reload": 0.5}; hud.ammo.put({}, 0.0)
	hud._hint_text.text = "LMB grab   Wheel distance   RMB freeze"; hud._hint_box.visible = true
	for t in ["LMB break  /  RMB place", "Q  spawn menu"]: hud.toasts.toast(t, 60.0)
	hud._on_kill("Ada", "Bolt", "Blaster")

func _script_panel(s: GameScreen, slot: String, title: String) -> ScriptUiPanel:
	var p := ScriptUiPanel.new()
	p.pid = 7; p.id = "p_" + slot + "_" + title
	var elems := [["t", "timer", 95.0, {"label": "Time"}], ["b", "bar", 0.4, {"label": "Basket", "text": "16 / 40", "color": "green"}],
		["m", "text", "You: 7 and a longer line of text that has to wrap", {"right": "x2"}]]
	if slot in ["card", "score"]: elems = [["m", "text", "Hold the hill: 3 of 5", {}]]   # the centre column is short: a script card there is a line
	p.apply_full(1, {"title": title, "kind": "hud", "slot": slot, "author": "Rowan the builder"}, elems)
	s.script_room(slot).add_child(p)
	if slot in ["score", "card"]: p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return p

func _rects(d: Dictionary) -> Dictionary:
	var hud: Hud = d.hud
	var s: GameScreen = hud.screen
	var ctl := {"banner": hud._mode_box, "score": hud._score_box, "plate": s._plate, "hint": hud._hint_box, "hotbar": hud._hotbar, "ammo": hud.ammo, "hp": hud._hp_panel, "feed": hud._feed}
	var i := 0
	for c in s.slot("warn").get_children(): ctl["warn%d" % i] = c; i += 1
	i = 0
	for c in hud.toasts.get_children(): ctl["toast%d" % i] = c; i += 1
	i = 0
	for c in s.slot("card").get_children():
		if c is PanelContainer: ctl["card%d" % i] = c; i += 1
	for n: String in s._rooms:
		for c in (s._rooms[n] as Control).get_children(): ctl["script_%s_%s" % [n, c.name]] = c
	var r := {}
	for k: String in ctl:
		var c: Control = ctl[k]
		if not is_instance_valid(c) or not c.is_visible_in_tree(): continue
		var rc := c.get_global_rect()
		if rc.size.x >= 1.0 and rc.size.y >= 1.0: r[k] = rc
	return r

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
	for px in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		for sc in [0.75, 1.0, 1.5]:
			var base := _build(px, sc)
			_fill(base)
			for n in 6: await get_tree().process_frame
			await _wait(0.4)
			var lvl: int = (base.hud as Hud).screen.level
			(base.sv as SubViewport).queue_free()
			var d := _build(px, sc)
			_fill(d)
			var s: GameScreen = (d.hud as Hud).screen
			for slot in ["left", "right", "left_low", "right_low", "card", "score"]: _script_panel(s, slot, "Hunt")
			_script_panel(s, "right", "Second"); _script_panel(s, "right", "Third")
			for n in 6: await get_tree().process_frame
			await _wait(0.5)
			var bounds := Rect2(Vector2.ZERO, Vector2((d.sv as SubViewport).size))
			var rects := _rects(d)
			var bad := _overlaps(rects, bounds)
			var shown := rects.keys().filter(func(k: String) -> bool: return k.begins_with("script_")).size()
			T.ok(bad.is_empty(), "%dx%d at %d %%: script panels in every slot, nothing overlaps or leaves the screen (%d script panels show, hidden: %s, level %d, need %d of %d) %s" % [px.x, px.y, int(sc * 100), shown, str(s.scripts_hidden()), s.level, int(s._rows.get_combined_minimum_size().y), int(s.size.y), str(bad.slice(0, 3))])
			if (px.x == 1920 and sc <= 1.0) or (px.x == 1280 and sc <= 0.75): T.ok(shown >= 3, "%dx%d at %d %%: with this much room the script panels do show (%d)" % [px.x, px.y, int(sc * 100), shown])
			T.ok(s.level == lvl, "%dx%d at %d %%: the scripts do not push the game to another level (%d, without them %d)" % [px.x, px.y, int(sc * 100), s.level, lvl])
			var right_n := 0
			for c in s.script_room("right").get_children(): if (c as Control).visible: right_n += 1
			T.ok(right_n <= 2, "%dx%d at %d %%: a rail shows at most two script panels (%d)" % [px.x, px.y, int(sc * 100), right_n])
			(d.sv as SubViewport).queue_free()

func _short() -> void:
	var d := _build(Vector2i(1280, 720), 1.0)
	_fill(d)
	var s: GameScreen = (d.hud as Hud).screen
	for slot in ["left", "right"]: _script_panel(s, slot, "Hunt")
	for n in 6: await get_tree().process_frame
	await _wait(0.5)
	T.ok(not s.scripts_hidden() and s.level == 0, "a roomy window shows the scripts (level %d)" % s.level)
	(d.sv as SubViewport).size = Vector2i(1280, 470)
	await _wait(0.8)
	var with_scripts: int = s.level
	T.ok(s.scripts_hidden(), "a window that is too short hides the script panels first")
	var base := _build(Vector2i(1280, 470), 1.0)
	_fill(base)
	await _wait(0.8)
	T.ok(with_scripts == (base.hud as Hud).screen.level, "and the game stays at the level it has without any script (%d, %d)" % [with_scripts, (base.hud as Hud).screen.level])
	(base.sv as SubViewport).queue_free()
	(d.sv as SubViewport).size = Vector2i(1280, 720)
	await _wait(0.8)
	T.ok(not s.scripts_hidden(), "they come back when the room is there again")
	(d.sv as SubViewport).queue_free()

func _cards() -> void:
	var d := _build(Vector2i(1920, 1080), 1.0)
	var s: GameScreen = (d.hud as Hud).screen
	var p := _script_panel(s, "card", "Tip")
	await _wait(0.4)
	T.ok(p.visible, "a script card shows when the game has no card up")
	s.card("one", "ROUND 1", ["Go"]); s.card("two", "GET READY", ["Now"])
	await _wait(0.5)
	T.ok(not p.visible, "two cards of a mode push the script card out")
	s.card_clear("two")
	await _wait(0.5)
	T.ok(p.visible, "and it comes back when one of them goes")
	(d.sv as SubViewport).queue_free()

func _head(title: String, kind := "window") -> Dictionary: return {"title": title, "kind": kind, "slot": "right", "author": "Rowan"}

func _window() -> void:
	var d := _build(Vector2i(1280, 720), 1.0)
	var root: Control = d.root
	var win := ScriptUiWindow.new(); root.add_child(win)
	var fake := FakeRoot.new(); root.add_child(fake)
	var view := ScriptUiView.new(); root.add_child(view)
	view.screen = (d.hud as Hud).screen; view.ui_root = fake; view.attach_window(win)
	var closed: Array = []
	win.closed.connect(func(p: ScriptUiPanel, why: String) -> void: closed.append(why))
	var elems := [["t", "text", "Pick", {}], ["a", "button", "Buy", {"click": true}], ["b", "button", "Done", {"click": true}], ["l", "list", ["one", "two", "three"], {"click": true}]]
	var open := func() -> void:
		view.on_panel([9, "w", 1, _head("Shop"), elems])
		await get_tree().process_frame; await get_tree().process_frame
	await open.call()
	T.ok(win.is_open() and Engine.get_meta("ui_modal", false) == 2, "a window opens and sets ui_modal to 2")
	var fo := win.get_viewport().gui_get_focus_owner()
	T.ok(fo != null and win.panel.is_ancestor_of(fo) and fo != win.panel.close_button(), "a button has the focus (arrows and Enter work from there)")
	# the focused button goes away: the focus moves on, and ends at Close
	view.on_panel([9, "w", 2, _head("Shop"), [["t", "text", "Pick", {}], ["a", "button", "Buy", {"click": true}]]])
	await get_tree().process_frame; await get_tree().process_frame; await get_tree().process_frame
	fo = win.get_viewport().gui_get_focus_owner()
	T.ok(fo != null and win.panel.is_ancestor_of(fo), "when the focused button is removed the focus stays inside the window")
	view.on_panel([9, "w", 3, _head("Shop"), [["t", "text", "Nothing left", {}]]])
	await get_tree().process_frame; await get_tree().process_frame; await get_tree().process_frame
	T.ok(win.get_viewport().gui_get_focus_owner() == win.panel.close_button(), "and with no button left it goes to Close")
	# every way of closing leaves ui_modal false
	# Esc
	var ev := InputEventKey.new(); ev.keycode = KEY_ESCAPE; ev.pressed = true
	win._unhandled_input(ev)
	T.ok(not win.is_open() and closed.back() == "player" and Engine.get_meta("ui_modal", false) == false, "Esc closes it at once: 'player', flag clear")
	await open.call()
	win.panel.close_button().pressed.emit()
	T.ok(not win.is_open() and closed.back() == "player" and Engine.get_meta("ui_modal", false) == false, "the Close button: 'player', flag clear")
	await open.call()
	fake.blocked = true
	await get_tree().process_frame; await get_tree().process_frame
	T.ok(not win.is_open() and closed.back() == "busy" and Engine.get_meta("ui_modal", false) == false, "a real dialog (the pause menu, settings, a prompt) closes it: 'busy', flag clear")
	fake.blocked = false
	view.sent_closed = 0
	await open.call()
	view.on_drop([9, ""])
	T.ok(not win.is_open() and Engine.get_meta("ui_modal", false) == false and closed.size() == 3, "the server taking it away closes it without an answer")
	await open.call()
	Engine.set_meta("ui_modal", true)       # another panel
	await get_tree().process_frame; await get_tree().process_frame
	T.ok(not win.is_open() and closed.back() == "busy" and Engine.get_meta("ui_modal", false) == true, "another panel taking the screen closes it, and the flag stays true (it is not ours)")
	Engine.set_meta("ui_modal", false)
	# it does not open over something else
	Engine.set_meta("ui_modal", true)
	await open.call()
	T.ok(not win.is_open() and view.panels.is_empty(), "a window does not open while another panel has the screen")
	Engine.set_meta("ui_modal", false)
	fake.blocked = true
	await open.call()
	T.ok(not win.is_open(), "nor over a real dialog")
	fake.blocked = false
	# stray clicks right after opening
	await open.call()
	var presses := []
	win.panel.pressed.connect(func(_p: ScriptUiPanel, k: String, _i: int) -> void: presses.append(k))
	(win.panel.element_node("a") as Button).pressed.emit()
	T.ok(presses.is_empty(), "a press in the first 0.3 s does nothing")
	await _wait(0.4)
	(win.panel.element_node("a") as Button).pressed.emit()
	T.ok(presses == ["a"], "and one after it does")
	win.close("player")
	await _wait(0.1)
	T.ok(Engine.get_meta("ui_modal", false) == false, "the flag is clear at the end")
	(d.sv as SubViewport).queue_free()

extends Node
## Script UI steps 5 and 6 with the real interface on a listen host: world panels placed by WorldLabels (ten signs side by side overlap nothing and keep clear
## of the banner and the hotbar; they shrink to nothing past their range; the author shows only near), and game.hud_part / game.hud_label on the real Hud
## (parts hidden and back in the same second, banner words, "Show standard HUD" in the pause menu), plus the toast lines of ui.notify and the one-time notice.
##   APPDATA=<own folder> ./gd run -- --host --map=flatgrass --mode=sandbox --port=35006 --no-save --no-first-run --test=res://tests/sui_world.gd
##   APPDATA=<own folder> ./gd shot 120 -- --host --map=flatgrass --mode=sandbox --port=35006 --no-save --no-first-run --test=res://tests/sui_world.gd --shots=<folder> --no-vsync
const T := preload("res://tests/b_util.gd")
const PARTS := """
function on_hide()
	game.hud_part("banner", false); game.hud_part("score", false); game.hud_part("feed", false); game.hud_part("hint", false)
	game.hud_part("hotbar", false); game.hud_part("ammo", false); game.hud_part("crosshair", false)
	game.hud_label("title", "Mushroom hunt"); game.hud_label("objective", "Bring 40 caps to the basket")
end
function on_note(player) ui.notify(player, "Basket is full", "good") end
"""
var ui: Node
var w: World
var hub: ScriptUiHub
var view: ScriptUiView
var out := ""
var signs: Array[Gadget] = []

func _ready() -> void:
	get_tree().create_timer(140.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "sui_world"))
	if not "scratch" in OS.get_user_data_dir(): T.ok(false, "not an isolated data folder, refusing to go on"); T.finish(get_tree(), "sui_world"); return
	out = str(Config.args.get("shots", ""))
	if out != "": DirAccess.make_dir_recursive_absolute(out)
	ui = get_tree().get_first_node_in_group("ui_root")
	_run.call_deferred()

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _shot(n: String) -> void:
	if out == "": return
	await get_tree().process_frame; await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(n + ".png"))

func _chip(code: String, at: Vector3) -> Gadget:
	var pr := w.props.spawn("gadget_chip", Transform3D(Basis(), at), 0, true)
	var g: Gadget = w.logic.gadgets[pr.pid]
	g.scratch["cart_trust"] = true; g.author_name = "Rowan"
	var e := w.logic.upload_code(g, code)
	T.ok(e == "" and g.trusted, "a chip runs, trusted: " + e)
	return g

func _look(from: Vector3, at: Vector3) -> void:
	var lc: LocalController = w.players.local
	w.players.camera().current = true
	w.players.teleport(Game.me(), Transform3D(Basis(), from))
	var d := at - (from + Vector3(0, 1.4, 0))
	lc.bot = {"yaw": atan2(-d.x, -d.z), "pitch": atan2(d.y, Vector2(d.x, d.z).length())}

func _run() -> void:
	while Game.me() == null or not Game.me().ready or ui == null or ui.state != "game": await get_tree().process_frame
	await _wait(2.0)
	Motion.force = true
	w = Game.world; hub = w.logic.sui; view = hub.view
	T.ok(view != null, "the listen host has the view")
	await _signs()
	await _parts()
	await _notes()
	print("[b] sui_world done")
	T.finish(get_tree(), "sui_world")

func _panels() -> Array[ScriptUiPanel]:
	var out_l: Array[ScriptUiPanel] = []
	for p: ScriptUiPanel in view.panels.values(): if p.kind == "world": out_l.append(p)
	return out_l

func _signs() -> void:
	for i in 10:
		signs.append(_chip("local s = ui.panel('sign', {at = 'chip', title = 'Tank %d'})\ns:text('n', 'Water tank %d')\ns:bar('lvl', %.2f, {color = 'blue'})\n" % [i + 1, i + 1, 0.2 + i * 0.07], Vector3(59.5 + i, 17.2, 64)))
	await _wait(1.5)
	var all := _panels()
	T.ok(all.size() == 10, "ten world panels arrived on the client (%d)" % all.size())
	var wl := w.get_node("WorldLabels") as WorldLabels
	T.ok(all.all(func(p: ScriptUiPanel) -> bool: return p.get_parent() == wl._canvas), "and hang in the layer of the world labels")
	ui.hud._on_state({"mode": "sandbox", "title": "Sandbox", "phase": 2, "time": -1.0, "objective": "Build something and show it off.", "teams": [0, 0, 0], "uses_teams": false, "result": {}})
	_look(Vector3(64, 16.2, 70), Vector3(64, 17.6, 64))
	await _wait(1.0)
	var vp := get_viewport().get_visible_rect().size
	var safe := Rect2(Vector2(WorldLabels.SAFE_SIDE, WorldLabels.SAFE_TOP), vp - Vector2(WorldLabels.SAFE_SIDE * 2.0, WorldLabels.SAFE_TOP + WorldLabels.SAFE_BOTTOM))
	var shown := _panels().filter(func(p: ScriptUiPanel) -> bool: return p.visible)
	T.ok(shown.size() >= 4, "6 m away several of the ten signs show (%d, %d found no free place)" % [shown.size(), wl.hidden_count])
	var clash := 0; var outside := 0; var on_ui := 0
	var ui_rects: Array[Rect2] = []
	for c: Control in [ui.hud._mode_box, ui.hud._hotbar, ui.hud._hp_panel]: if c.is_visible_in_tree(): ui_rects.append(c.get_global_rect())
	for i in shown.size():
		var r := Rect2(shown[i].position, shown[i].size)
		if not safe.encloses(r): outside += 1
		for r2: Rect2 in ui_rects: if r.intersects(r2): on_ui += 1
		for j in range(i + 1, shown.size()): if r.intersects(Rect2(shown[j].position, shown[j].size)): clash += 1
	T.ok(clash == 0 and outside == 0 and on_ui == 0, "no two signs overlap (%d), none leaves the safe area (%d) and none covers the banner, hotbar or health (%d)" % [clash, outside, on_ui])
	T.ok(shown.all(func(p: ScriptUiPanel) -> bool: return not p.close_button().visible and p.mouse_filter == Control.MOUSE_FILTER_IGNORE), "a sign has no Close button and takes no clicks")
	T.ok(shown.all(func(p: ScriptUiPanel) -> bool: return p.element_text("n").begins_with("Water tank")) and shown[0].title.begins_with("Tank"), "each carries its text and title")
	await _shot("signs_6m")
	for sc: float in [0.75, 1.5]:
		get_window().content_scale_factor = sc
		await _wait(1.0)
		var vp2 := get_viewport().get_visible_rect().size
		var safe2 := Rect2(Vector2(WorldLabels.SAFE_SIDE, WorldLabels.SAFE_TOP), vp2 - Vector2(WorldLabels.SAFE_SIDE * 2.0, WorldLabels.SAFE_TOP + WorldLabels.SAFE_BOTTOM))
		var sh2 := _panels().filter(func(p: ScriptUiPanel) -> bool: return p.visible)
		var bad2 := 0
		for i in sh2.size():
			var r2 := Rect2(sh2[i].position, sh2[i].size)
			if not safe2.encloses(r2): bad2 += 1
			for j in range(i + 1, sh2.size()): if r2.intersects(Rect2(sh2[j].position, sh2[j].size)): bad2 += 1
		T.ok(sh2.size() >= 3 and bad2 == 0, "at %d %% interface size %d signs show and none overlaps or leaves the safe area (%d problems)" % [int(sc * 100), sh2.size(), bad2])
		await _shot("signs_%d" % int(sc * 100))
	get_window().content_scale_factor = 1.0
	await _wait(0.8)
	# the author shows only when you stand near
	_look(Vector3(64, 16.2, 66.5), Vector3(64, 17.6, 64))
	await _wait(0.8)
	var near := _panels().filter(func(p: ScriptUiPanel) -> bool: return p.visible)
	T.ok(not near.is_empty() and near.all(func(p: ScriptUiPanel) -> bool: return p._head_author.visible and p._head_author.text == "by Rowan"), "close up (under 9 m) a sign names its author (%d signs)" % near.size())
	await _shot("signs_3m")
	_look(Vector3(64, 16.2, 76), Vector3(64, 17.6, 64))
	await _wait(0.8)
	var mid := _panels().filter(func(p: ScriptUiPanel) -> bool: return p.visible)
	T.ok(not mid.is_empty() and mid.all(func(p: ScriptUiPanel) -> bool: return not p._head_author.visible), "12 m away the author's name is not shown")
	_look(Vector3(64, 16.2, 88), Vector3(64, 17.6, 64))
	await _wait(0.8)
	T.ok(_panels().all(func(p: ScriptUiPanel) -> bool: return not p.visible), "24 m away (range 20) none shows")
	# the wall of a block between the eye and a sign hides it (checked three times a second)
	_look(Vector3(64, 16.2, 70), Vector3(64, 17.6, 64))
	await _wait(0.8)
	var n_before := _panels().filter(func(p: ScriptUiPanel) -> bool: return p.visible).size()
	T.ok(n_before >= 4, "back at 6 m they show again (%d)" % n_before)
	# a modal dialog hides them with everything else of the world
	Engine.set_meta("ui_modal", true)
	await _wait(0.4)
	T.ok(_panels().all(func(p: ScriptUiPanel) -> bool: return not p.visible), "while a dialog has the screen the signs are hidden")
	Engine.set_meta("ui_modal", false)
	await _wait(0.4)
	# the chips stop: every sign goes
	for g in signs: w.logic.stop_chip(g)
	await _wait(0.8)
	T.ok(_panels().is_empty() and wl._ctl.all(func(s: Dictionary) -> bool: return not is_instance_valid(s.node) or (s.node as Node).is_queued_for_deletion()), "stopping the chips takes the signs away")
	signs.clear()

func _parts() -> void:
	var h: Hud = ui.hud
	await _wait(0.5)
	T.ok(h._mode_box.is_visible_in_tree() and h._hotbar.is_visible_in_tree() and Hud.parts_off.is_empty(), "before: the banner and the hotbar show and nothing is hidden")
	var title0 := h._mode_title.text
	h.ammo.forced = {"now": 12, "reserve": 48, "full": 12, "reload": 0.5}
	h._hint_text.text = "LMB grab   RMB freeze"; h._hint_box.visible = true
	h._on_kill("Ada", "Bolt", "Blaster")
	await _wait(0.3)
	await _shot("parts_before")
	var g := _chip(PARTS, Vector3(70, 17.2, 64))
	w.logic.run_event(g, "on_hide", [], 0)
	await _wait(0.5)
	T.ok(Hud.parts_off.size() == 7, "the seven parts are hidden (%s)" % str(Hud.parts_off.keys()))
	T.ok(not h._mode_box.visible and not h._hotbar.visible and not h._crosshair.visible and not h.ammo.visible and not h._feed.visible and not h._score_box.visible and not h._hint_box.visible, "and every one of them is off the screen")
	T.ok(h._hp_panel.is_visible_in_tree(), "the health bar stays")
	await _shot("parts_hidden")
	h._on_state({"mode": "sandbox", "title": "Sandbox", "phase": 2, "time": -1.0, "objective": "Build something and show it off.", "teams": [0, 0, 0], "uses_teams": false, "result": {}})
	h._update_hint(); Game.hotbar_changed.emit()
	await _wait(0.2)
	T.ok(not h._mode_box.visible and not h._hotbar.visible, "a new mode state or a hotbar change does not bring them back while the chip hides them")
	# the words
	h.title_show(30.0)
	h._mode_box.visible = true   # (what the real thing shows)
	h._obj_a = 1.0; h._title_a = 1.0
	h._on_state({"mode": "sandbox", "title": "Sandbox", "phase": 2, "time": -1.0, "objective": "Build something and show it off.", "teams": [0, 0, 0], "uses_teams": false, "result": {}})
	T.ok(h._mode_title.text == "Mushroom hunt" and h._mode_obj.text == "Bring 40 caps to the basket", "the banner says the chip's words: '%s' / '%s'" % [h._mode_title.text, h._mode_obj.text])
	# stopping the chip: back within a second
	w.logic.stop_chip(g)
	await _wait(0.5)
	T.ok(Hud.parts_off.is_empty() and h._mode_box.visible and h._hotbar.visible and h._crosshair.visible and h._feed.visible, "stopping the chip brings every part back in under a second")
	T.ok(h._mode_title.text == title0 and h._mode_obj.text != "Bring 40 caps to the basket", "and the banner's own words (%s)" % h._mode_title.text)
	await _shot("parts_back")
	# "Show standard HUD" in the pause menu
	var g2 := _chip(PARTS, Vector3(72, 17.2, 64))
	w.logic.run_event(g2, "on_hide", [], 0)
	await _wait(0.5)
	T.ok(view.parts_active() and not Hud.parts_off.is_empty(), "the chip hides them again")
	ui.pause.visible = true; ui.pause.refresh()
	await _wait(0.3)
	var btn := _button(ui.pause._scripts, "Show standard HUD")
	T.ok(ui.pause._scripts.visible and btn != null, "the pause menu offers Show standard HUD")
	await _shot("pause_parts")
	btn.pressed.emit()
	await _wait(0.3)
	T.ok(Hud.parts_off.is_empty() and view.standard_hud and h._mode_title.text == title0, "pressing it brings the standard HUD back, the player's choice wins over the script")
	T.ok(_button(ui.pause._scripts, "Let scripts change the HUD again") != null, "and the page offers to let scripts change it again")
	w.logic.run_event(g2, "on_hide", [], 0)
	await _wait(0.4)
	T.ok(Hud.parts_off.is_empty(), "the chip hides things again: still nothing is hidden")
	_button(ui.pause._scripts, "Let scripts change the HUD again").pressed.emit()
	await _wait(0.2)
	T.ok(Hud.parts_off.size() == 7, "after the player allows it, the parts are hidden again")
	ui.pause.visible = false
	w.logic.stop_chip(g2)
	await _wait(0.5)
	T.ok(Hud.parts_off.is_empty(), "stopped: all back")
	view.set_standard_hud(false)

func _button(root: Node, text: String) -> Button:
	for b in root.find_children("*", "Button", true, false): if (b as Button).text == text: return b
	return null

func _toasts() -> Array[String]:
	var l: Array[String] = []
	for lab in ui.hud.toasts.find_children("*", "Label", true, false): l.append((lab as Label).text)
	return l

func _notes() -> void:
	var g := _chip(PARTS, Vector3(74, 17.2, 64))
	hub.now += 10.0
	w.logic.run_event(g, "on_note", [LogicApi.player_table(g.vm, Game.me())], 0)
	await _wait(0.5)
	var lines := _toasts().filter(func(t: String) -> bool: return t.contains("Basket is full"))
	T.ok(lines.size() == 1 and lines[0].begins_with("SCRIPT "), "ui.notify puts a line in the toast slot that starts with SCRIPT (%s)" % str(lines))
	await _shot("toast")
	# the one-time notice
	hub._send(1, SuiMsg.UI_NOTE, [g.pid, 0, "Shop sign", ""])
	await _wait(0.3)
	T.ok(_toasts().filter(func(t: String) -> bool: return t.contains(SuiMsg.NOTICE_WORDS)).size() == 1, "the notice says where Script panels are")
	hub._send(1, SuiMsg.UI_NOTE, [g.pid, 0, "Shop sign", ""])
	await _wait(0.3)
	T.ok(_toasts().filter(func(t: String) -> bool: return t.contains(SuiMsg.NOTICE_WORDS)).size() == 1, "and only once per chip")
	w.logic.stop_chip(g)
	await _wait(0.3)

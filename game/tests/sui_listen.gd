extends Node
## Script UI with the real interface on a listen host: the server half and the client half in one process, so the whole way from a chip's `ui` calls to the
## controls on the screen can be looked at. With --shots=<folder> it also saves pictures (run it with ./gd shot).
##   APPDATA=<own folder> ./gd run -- --host --map=flatgrass --mode=sandbox --port=35005 --no-save --no-first-run --test=res://tests/sui_listen.gd
##   APPDATA=<own folder> ./gd shot 120 -- --host --map=flatgrass --mode=sandbox --port=35005 --no-save --no-first-run --test=res://tests/sui_listen.gd --shots=<folder> --no-vsync
const T := preload("res://tests/b_util.gd")
const CODE := """
local hud = ui.panel("round", {title = "Mushroom hunt", slot = "right", to = "all"})
hud:timer("left", 180, {label = "Time"})
hud:bar("team", 0.4, {label = "Basket", color = "green", text = "16 / 40"})
hud:text("mine", "You: 7")
hud:icon("flag", "goal", {text = "Capture the flag"})
hud:list("rank", {"Ada  12", "Bolt  9", "Cy  4"})
local note = ui.panel("note", {title = "Tip", slot = "card", to = "all"})
note:text("t", "Bring mushrooms to the basket")
note:text("t2", "Red caps are worth the least")
local shop = ui.panel("shop", {title = "Mushroom stand", kind = "window"})
shop:text("gold", "Pick something")
shop:list("goods", {"Red cap  3", "Glow cap  8", "Giant cap  20"}, function(player, i) state.chosen = i; shop:set("gold", "You chose item " .. i) end)
shop:button("bye", "Done", function(player) shop:hide(player) end)
shop:button("buy", "Buy", function(player) state.bought = (state.bought or 0) + 1 end, {style = "primary"})
function on_open(player) state.r = shop:show(player) end
function on_bar(v) hud:set("team", v) end
game.hud("lead", "Hold the hill")
game.hud("alive", "Alive: 5")
game.timer(95, "Fuse")
"""
var ui: Node
var w: World
var hub: ScriptUiHub
var view: ScriptUiView
var g: Gadget
var out := ""

func _ready() -> void:
	get_tree().create_timer(140.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "sui_listen"))
	if not "scratch" in OS.get_user_data_dir(): T.ok(false, "not an isolated data folder, refusing to go on"); T.finish(get_tree(), "sui_listen"); return
	out = str(Config.args.get("shots", ""))
	preload("res://tests/b_util.gd").shot_window(get_window())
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

func _esc() -> void:
	var ev := InputEventKey.new(); ev.keycode = KEY_ESCAPE; ev.physical_keycode = KEY_ESCAPE; ev.pressed = true
	Input.parse_input_event(ev)
	await get_tree().process_frame
	var up := InputEventKey.new(); up.keycode = KEY_ESCAPE; up.physical_keycode = KEY_ESCAPE; up.pressed = false
	Input.parse_input_event(up)
	await get_tree().process_frame

func _run() -> void:
	while Game.me() == null or not Game.me().ready or ui.state != "game": await get_tree().process_frame
	await _wait(2.0)
	Motion.force = true
	w = Game.world; hub = w.logic.sui; view = hub.view
	T.ok(view != null and ui.script_window != null, "the listen host has a view and the interface owns a script window")
	var pr := w.props.spawn("gadget_chip", Transform3D(Basis(), Vector3(64, 2.2, 64)), 0, true)
	g = w.logic.gadgets[pr.pid]
	g.scratch["cart_trust"] = true; g.author_name = "Rowan"
	var e := w.logic.upload_code(g, CODE)
	T.ok(e == "" and g.trusted, "the chip with the examples runs, trusted: " + e)
	await _wait(1.0)
	await _hud()
	await _window()
	await _rules()
	await _kept_hides()
	print("[b] sui_listen done")
	T.finish(get_tree(), "sui_listen")

func _rects() -> Dictionary:
	var h: Hud = ui.hud
	var s: GameScreen = h.screen
	var ctl := {"banner": h._mode_box, "score": h._score_box, "plate": s._plate, "hint": h._hint_box, "hotbar": h._hotbar, "ammo": h.ammo, "hp": h._hp_panel, "feed": h._feed}
	var i := 0
	for c in s.slot("card").get_children():
		if c.name != &"ScriptRoom": ctl["card%d" % i] = c   # the room itself is the script panels in it (_script_rects)
		i += 1
	i = 0
	for c in s.slot("warn").get_children(): ctl["warn%d" % i] = c; i += 1
	i = 0
	for c in h.toasts.get_children(): ctl["toast%d" % i] = c; i += 1
	var r := {}
	var vs := get_viewport().get_visible_rect().size
	r["crosshair"] = Rect2(vs / 2.0 - Vector2(Crosshair.RING_R, Crosshair.RING_R), Vector2(Crosshair.RING_R, Crosshair.RING_R) * 2.0)   # the ring is the widest thing it draws at rest
	for k: String in ctl:
		var c: Control = ctl[k]
		if not is_instance_valid(c) or not c.is_visible_in_tree(): continue
		var rc := c.get_global_rect()
		if rc.size.x >= 1.0 and rc.size.y >= 1.0: r[k] = rc
	return r

func _script_rects() -> Dictionary:
	var r := {}
	for key: String in view.panels:
		var p: ScriptUiPanel = view.panels[key]
		if p.kind == "hud" and p.is_visible_in_tree():
			var rc := p.get_global_rect()
			if rc.size.x >= 1.0: r["script:" + p.id] = rc
	return r

## Script panels (not the window) that are drawn on the screen now.
func _visible_script_panels() -> Array:
	var out := []
	for key: String in view.panels:
		var p: ScriptUiPanel = view.panels[key]
		if p.kind == "hud" and p.is_visible_in_tree() and p.get_global_rect().size.x >= 1.0: out.append(p.id)
	return out

func _bad(vp: Rect2) -> Array:
	var rects := _rects()
	rects.merge(_script_rects())
	var bad := []
	var keys := rects.keys()
	for k in keys:
		if not vp.grow(1.0).encloses(rects[k]): bad.append("%s outside %s" % [k, str(rects[k])])
	for i in keys.size():
		for j in range(i + 1, keys.size()):
			var a: Rect2 = rects[keys[i]]; var b: Rect2 = rects[keys[j]]
			# the crosshair is checked against the script panels only: the game's own rule card reaches it by a few pixels at 1280 x 720 and 150 % (open, docs/TODO.md)
			if (keys[i] == "crosshair" and not str(keys[j]).begins_with("script:")) or (keys[j] == "crosshair" and not str(keys[i]).begins_with("script:")): continue
			if a.intersection(b).get_area() > 1.0: bad.append("%s overlaps %s" % [keys[i], keys[j]])
	return bad

func _hud() -> void:
	var s: GameScreen = ui.hud.screen
	var room_r := s.script_room("right")
	var room_l := s.script_room("left")
	var room_s := s.script_room("score")
	T.ok(room_r.get_child_count() == 1 and (room_r.get_child(0) as ScriptUiPanel).id == "round", "the round hud is in the room of the right rail")
	T.ok(room_l.get_child_count() == 1 and (room_l.get_child(0) as ScriptUiPanel).id == "_hud", "game.hud is a panel in the room of the left rail")
	T.ok(room_s.get_child_count() == 1 and (room_s.get_child(0) as ScriptUiPanel).id == "_timer", "game.timer is a timer panel under the banner")
	var p: ScriptUiPanel = room_r.get_child(0)
	T.ok(p.author == "Rowan" and p.title == "Mushroom hunt", "the frame says who uploaded it: by %s" % p.author)
	T.ok(p.element_text("mine") == "You: 7" and p.keys() == ["left", "team", "mine", "flag", "rank"], "the elements are in the order they were declared")
	# "nothing overlaps" is also true when nothing is drawn: the panels must really be on the screen at 100 %
	var seen := _visible_script_panels()
	T.ok("round" in seen and "_hud" in seen and "_timer" in seen and not s.scripts_hidden(), "at 100 %% the expected script panels are drawn: %s (hidden: %s)" % [str(seen), str(s.scripts_hidden())])
	# the card room may stay hidden (a game card above it, the crosshair), but its height must be the real one: two short texts, not a column of one word a line
	var card_h := s.script_room("card").get_combined_minimum_size().y
	T.ok(card_h > 0.0 and card_h < 260.0, "the card room of two short texts is %d px high, not a stale tall measure" % int(card_h))
	var bad := _bad(Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size))
	T.ok(bad.is_empty(), "no script panel overlaps anything of the game or leaves the screen %s" % str(bad.slice(0, 3)))
	await _shot("hud_100")
	# the bar eases (and jumps with reduced motion)
	Config.set_setting("reduced_motion", false)
	w.logic.run_event(g, "on_bar", [0.9], 0)
	await _wait(0.3)
	var bar: ScriptUiPanel.Bar = p.element_node("team").get_child(1)
	T.ok(absf(bar.target - 0.9) < 0.01 and bar.shown < 0.89 and bar.shown > 0.4, "the bar eases toward its value (%.2f of %.2f)" % [bar.shown, bar.target])
	await _wait(1.5)
	T.ok(absf(bar.shown - 0.9) < 0.03, "and arrives")
	Config.set_setting("reduced_motion", true)
	w.logic.run_event(g, "on_bar", [0.1], 0)
	await _wait(0.3)
	T.ok(absf(bar.shown - 0.1) < 0.01, "with reduced motion it jumps")
	Config.set_setting("reduced_motion", false)
	w.logic.run_event(g, "on_bar", [0.6], 0)
	# the interface sizes
	for sc in [0.75, 1.5]:
		get_window().content_scale_factor = sc
		await _wait(0.8)
		var b2 := _bad(Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size))
		T.ok(b2.is_empty(), "at %d %% interface size: nothing overlaps %s" % [int(sc * 100), str(b2.slice(0, 3))])
		await _shot("hud_%d" % int(sc * 100))
	# small windows at 150 %: a script card gives way to the crosshair (it is in the overlap check too)
	get_window().content_scale_factor = 1.5
	var big := get_window().size
	for sz: Vector2i in [Vector2i(1280, 720), Vector2i(1024, 576), Vector2i(960, 540), Vector2i(800, 450)]:
		get_window().size = sz
		await _wait(0.8)
		var b3 := _bad(Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size))
		T.ok(b3.is_empty(), "window %dx%d at 150 %%: nothing overlaps the crosshair or each other %s" % [sz.x, sz.y, str(b3.slice(0, 3))])
		await _shot("small_%dx%d" % [sz.x, sz.y])
	get_window().size = big
	get_window().content_scale_factor = 1.0
	await _wait(0.5)

func _window() -> void:
	var me := Game.me()
	hub.now += 10.0
	w.logic.run_event(g, "on_open", [LogicApi.player_table(g.vm, me)], 0)
	await _wait(1.0)
	var win: ScriptUiWindow = ui.script_window
	T.ok(g.state_t.hash.get("r") == "ok" and win.is_open(), "the window opens: %s" % str(g.state_t.hash.get("r")))
	T.ok(Engine.get_meta("ui_modal", false) == 2, "and holds ui_modal as 2 (the mouse is free)")
	T.ok(win.panel.get_viewport().gui_get_focus_owner() != null and win.panel.is_ancestor_of(win.panel.get_viewport().gui_get_focus_owner()), "a button has the keyboard focus")
	T.ok(_visible_script_panels().is_empty(), "while the window is open the script rooms are hidden, no strip of a panel shows beside it: %s" % str(_visible_script_panels()))
	await _shot("window")
	# a stray click right after opening does nothing
	hub.now += 2.0
	# Esc closes it, and the pause menu does not open
	await _esc()
	T.ok(not win.is_open() and not ui.pause.visible, "one Esc closes the window and does not open the pause menu")
	T.ok(Engine.get_meta("ui_modal", false) == false, "ui_modal is false after it")
	await _wait(0.6)
	T.ok(not hub.window_of.has(1), "the server knows it is closed")
	await _esc()
	T.ok(ui.pause.visible, "the next Esc opens the pause menu")
	T.ok(ui.pause._scripts.visible and ui.pause._scripts.get_child_count() > 2, "which has the Script panels page")
	await _wait(0.5)
	await _shot("pause_scripts")
	await _esc()
	await _wait(0.4)
	T.ok(not ui.pause.visible, "and closes it")
	# a real dialog wins
	hub.now += 30.0
	w.logic.run_event(g, "on_open", [LogicApi.player_table(g.vm, Game.me())], 0)
	await _wait(0.8)
	T.ok(win.is_open(), "the window is open again")
	ui.dialog.ask_password("Join server", "Enter the password")
	await _wait(0.5)
	T.ok(not win.is_open() and Engine.get_meta("ui_modal", false) == false, "a real dialog closes it (busy) and the flag is clear")
	await _shot("real_dialog")
	ui.dialog.visible = false
	await _wait(0.3)
	# another panel writes `true` over the flag
	hub.now += 60.0
	w.logic.run_event(g, "on_open", [LogicApi.player_table(g.vm, Game.me())], 0)
	await _wait(0.8)
	T.ok(win.is_open(), "open once more")
	Engine.set_meta("ui_modal", true)
	await _wait(0.4)
	T.ok(not win.is_open() and Engine.get_meta("ui_modal", false) == true, "another panel took the screen: the window closed and left the flag alone")
	Engine.set_meta("ui_modal", false)
	await _wait(0.6)
	T.ok(not hub.window_of.has(1), "and the server was told (busy)")

func _rules() -> void:
	# Hide from the pause menu
	var n := view.panels.size()
	var round_p: ScriptUiPanel = view.panels.values().filter(func(p: ScriptUiPanel) -> bool: return p.id == "round")[0]
	view.mute(g.pid, "Rowan", 0, true)
	await _wait(0.8)
	T.ok(view.panels.size() < n and (not is_instance_valid(round_p) or round_p.get_parent() == null), "Hide takes the panels of that chip off the screen")
	T.ok(hub.muted.get(1, {}).get("chips", {}).has(g.pid), "the server remembers it")
	await _shot("hidden")
	view.show_again(g.pid, "Rowan")
	await _wait(1.0)
	T.ok(view.panels.size() == n, "Show brings them back (%d of %d)" % [view.panels.size(), n])
	# a short window: scripts go first
	var s: GameScreen = ui.hud.screen
	var lvl := s.level
	get_window().size = Vector2i(1280, 330)
	await _wait(1.0)
	T.ok(s.scripts_hidden() or s.level == lvl, "a short window hides the script panels (level %d, hidden: %s)" % [s.level, str(s.scripts_hidden())])
	await _shot("short")
	get_window().size = Vector2i(1280, 720)
	await _wait(1.0)
	T.ok(not s.scripts_hidden(), "and brings them back when there is room")
	# the chip stops: everything goes at once
	w.logic.stop_chip(g)
	await _wait(0.8)
	T.ok(view.panels.is_empty() and ui.script_window.panel == null, "stopping the chip takes every panel off the screen")

## "Hide all scripts" belongs to the connection, not to the world: after a map change it is still on, in the new view, and the server was told again.
func _kept_hides() -> void:
	view.mute(0, "", 2, true)
	T.ok(view.hidden_all and ScriptUiView.kept_all, "hide all scripts is on")
	Game.change_session("meadow", "sandbox")
	await _wait(3.0)
	var v2 := ScriptUiView.current
	T.ok(v2 != null and v2 != view and v2.hidden_all, "after a map change the new view still has hide all scripts on")
	T.ok(Game.world != null and Game.world.logic.sui.muted.get(1, {}).get("all", false), "and the new world's server was told")
	v2.unhide_all()
	T.ok(not ScriptUiView.kept_all and not v2.hidden_all, "Show all scripts ends it")

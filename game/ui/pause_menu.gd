class_name PauseMenu
extends Control
## Esc menu. Admins and the host also get map and mode selectors (sent as /map commands).
signal resume
signal settings
signal wardrobe
signal store
signal disconnect
signal join_friend
signal keep
var _code: Label
var _by_address := true   ## no relay: the pause menu shows the address, not a join code
var _copy: Button
var _admin_box: VBoxContainer
var _map: OptionButton
var _mode: OptionButton
var _maps: Array = []
var _modes: Array = []
var _extras: ScrollContainer
var _opts_box := UIKit.vbox(6)       ## options of the running mode (modes/mode_options.gd)
var _gm: OptionButton                ## Game Master seat (modes/mx_gm.gd)
var _gm_peers: Array = [0]
var _gm_row: HBoxContainer
var _ballot_btn: Button
var _night_btn: Button
var _awards_btn: Button
var _keep_btn: Button
var _keep_note: Label
var _leave: Button
var _join_btn: Button                ## "Join a friend": alone in your own world, the way into somebody else's
var _join_note: Label
var _join_armed := false              ## the world is not saved and the player has pressed Join a friend once: the next press leaves
var _scroll: ScrollContainer
var _col: VBoxContainer
var _scripts: ScriptUiList            ## "Script panels": what scripts show now, with Hide (scriptui/)

func _init() -> void:
	UIKit.full_rect(self)
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0, 0.02, 0.06, 0.55)
	UIKit.full_rect(dim)
	add_child(dim)
	var p := UIKit.panel()
	p.custom_minimum_size = Vector2(520, 0)
	UIKit.centered(self, p)
	var v := UIKit.vbox(12)
	p.add_child(v)
	var t := UIKit.label("Paused", 46, BYTheme.TEXT)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var res := UIKit.button("Resume", "Success", func(): resume.emit())
	res.custom_minimum_size.y = 64; res.add_theme_font_size_override("font_size", 30)
	v.add_child(res)
	_scroll = ScrollContainer.new()   # the middle scrolls in a small window; Resume above it and Keep / Leave below it stay in view (_fit)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_col = UIKit.vbox(12)
	_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_col)
	v.add_child(_scroll)
	var top := v
	v = _col
	_join_btn = UIKit.button("Join a friend", "", _on_join_friend)   # the normal dark style: Resume is the one orange way on
	v.add_child(_join_btn)
	_join_note = UIKit.muted("You leave this world. It is saved first.", 16)
	v.add_child(_join_note)
	v.add_child(UIKit.button("Wardrobe", "", func(): wardrobe.emit()))
	v.add_child(UIKit.button("Store", "", func(): store.emit()))
	v.add_child(UIKit.button("Settings", "", func(): settings.emit()))
	v.add_child(UIKit.button("Clips", "", func(): if ReplayHub.instance: ReplayHub.instance.open_clips()))   # H
	v.add_child(AiUi.pause_button())   # L4: shown only while AI access is on
	_scripts = ScriptUiList.new()
	v.add_child(_scripts)
	var cp := UIKit.hbox(10)
	_code = UIKit.label("", 26, BYTheme.AMBER)
	_code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_copy = UIKit.button("Copy join code", "Primary", _on_copy)
	cp.add_child(_code); cp.add_child(_copy)
	v.add_child(cp)
	_admin_box = UIKit.vbox(8)
	_admin_box.add_child(UIKit.caps("Server (admin)"))
	_maps = Registry.MAPS.keys()
	var row := UIKit.hbox(8)
	_map = UIKit.option(_maps.map(func(m): return UIKit.map_title(m)))
	_modes = ModeRules.ordered(Registry.MODES.keys())   # the showcase modes first
	_mode = UIKit.option(_modes.map(func(m): return UIKit.mode_title(m)))
	for o in [_map, _mode]: o.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(o)
	_admin_box.add_child(row)
	_admin_box.add_child(UIKit.button("Change map and mode", "Warn", func():
		Game.services.say("/map %s %s" % [_maps[_map.selected], _modes[_mode.selected]]); resume.emit()))
	_extras = ScrollContainer.new()   # the director's controls scroll when the window is small
	_extras.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_extras.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var inner := UIKit.vbox(8)
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_extras.add_child(inner)
	_admin_box.add_child(_extras)
	inner.add_child(_opts_box)
	_gm_row = UIKit.hbox(8)
	_gm_row.add_child(UIKit.label("Game Master", 20))
	_gm = UIKit.option(["Nobody"])
	_gm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gm.item_selected.connect(func(i: int): Game.services.say("/gm off" if i == 0 or i >= _gm_peers.size() else "/gm %d" % _gm_peers[i]))
	_gm_row.add_child(_gm)
	inner.add_child(_gm_row)
	var xr := UIKit.hbox(8)
	_ballot_btn = UIKit.button("Rule ballot", "", func(): Game.services.say("/ballot"); resume.emit())
	_night_btn = UIKit.button("Challenge night", "", func(): Game.services.say("/night stop" if _night_on() else "/night"); resume.emit())
	_awards_btn = UIKit.button("Awards", "", func(): Game.services.say("/awards"); resume.emit())
	for b: Button in [_ballot_btn, _night_btn, _awards_btn]: b.size_flags_horizontal = Control.SIZE_EXPAND_FILL; xr.add_child(b)
	inner.add_child(xr)
	v.add_child(_admin_box)
	_keep_btn = UIKit.button("Keep this world", "Primary", func(): keep.emit(); refresh())
	top.add_child(_keep_btn)
	_keep_note = UIKit.muted("The %d newest quick worlds stay. This one stays for good if you keep it." % WorldKeep.KEEP, 16)   # the limit, said once where the choice is (the first save only says the name)
	top.add_child(_keep_note)
	_leave = UIKit.button("Disconnect", "Danger", func(): disconnect.emit())
	top.add_child(_leave)
	visibility_changed.connect(func(): _join_armed = false; if visible: refresh())
	resized.connect(_fit)

## Alone in a world of your own the way back is "Leave to menu", and it says when the world is being saved.
func _leave_text() -> String:
	var sv := Game.services
	var host := Net.is_server() and not Net.is_dedicated()
	if not host or Game.players.size() > 1: return "Disconnect"
	return "Leave to menu (this world is saved)" if not sv.quick.is_empty() or sv.want_persist else "Leave to menu"

## Joining somebody else's game means leaving this one: offered only while nobody else is in it (a host with guests has "Disconnect"; a guest likewise).
func _alone() -> bool: return Net.is_server() and not Net.is_dedicated() and Game.players.size() <= 1

## Leaving to join somebody saves a world that is being saved; a world that is not (hosted with no saving) is lost, so that case asks once: the first press
## says so and the second leaves.
func _saved() -> bool: return not Game.services.quick.is_empty() or Game.services.want_persist

func _on_join_friend() -> void:
	if not _saved() and not _join_armed:
		_join_armed = true; refresh(); return
	_join_armed = false
	join_friend.emit()

func refresh() -> void:
	_leave.text = _leave_text()
	_join_btn.visible = _alone()
	if not _join_btn.visible: _join_armed = false
	_join_btn.text = "Leave without saving and join" if _join_armed else "Join a friend"
	_join_note.visible = _join_btn.visible
	_join_note.text = "You leave this world. It is saved first." if _saved() else "You leave this world. It is not saved."
	_join_note.add_theme_color_override("font_color", BYTheme.AMBER if _join_armed else BYTheme.MUTED)
	_scripts.refresh()
	var kq := Game.services.quick
	_keep_btn.visible = not kq.is_empty() and Net.is_server() and Game.mode_id in Services.QUICK_MODES
	_keep_btn.disabled = bool(kq.get("kept", false))
	_keep_btn.text = "This world is kept" if _keep_btn.disabled else "Keep this world"
	_keep_note.visible = _keep_btn.visible and not _keep_btn.disabled
	var code := JoinShare.text()
	_by_address = JoinShare.by_address()
	_code.text = code if code != "" else ("no address" if _by_address else "no join code")
	_copy.text = ("Copy address" if _by_address else "Copy join code")
	_copy.disabled = code == ""
	var me := Game.me()
	_admin_box.visible = me != null and me.admin
	if _admin_box.visible:
		_map.selected = maxi(0, _maps.find(Game.map_id)); _mode.selected = maxi(0, _modes.find(Game.mode_id))
		_refresh_extras()
	_fit.call_deferred()

## The column is as tall as its content, but never taller than the window.
func _fit() -> void:
	if _scroll == null or not is_inside_tree(): return
	var fixed := 46.0 + 64.0 + 12.0 * 3 + (_keep_btn.get_combined_minimum_size().y + 12.0 if _keep_btn.visible else 0.0) + (_keep_note.get_combined_minimum_size().y + 12.0 if _keep_note.visible else 0.0) + _leave.get_combined_minimum_size().y + 60.0   # title, Resume, gaps, the two buttons below, the panel's own margin
	var want := _col.get_combined_minimum_size().y
	var room := maxf(120.0, get_viewport_rect().size.y - fixed - 40.0)
	_scroll.custom_minimum_size.y = clampf(want, 120.0, room) if want <= room else _row_end_below(room)

## When the column has to scroll, its box ends under a whole row (the largest row bottom inside `room`), never in the middle of one: a row that is cut in half
## (the Game Master line over the Keep button) looks like a broken menu.
func _row_end_below(room: float) -> float:
	var top := _col.get_global_rect().position.y
	var best := 120.0
	var stack: Array[Node] = [_col]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			if not c is Control or not (c as Control).visible: continue
			if n is BoxContainer and (n as BoxContainer).vertical:
				var e := (c as Control).get_global_rect().end.y - top
				if e <= room and e > best: best = e
			stack.append(c)
	return best

func _mx() -> Dictionary: return Game.mode_state.get("mx", {})
func _night_on() -> bool: return bool(_mx().get("night", {}).get("on", false))

## Options of the running mode, the Game Master seat and the director buttons.
func _refresh_extras() -> void:
	# rebuilt on every opening so that the controls show what the server holds
	ModeOptionsUI.build(_opts_box, Game.mode_id, func(k: String): return Game.mode_state.get("mx", {}).get("opts", {}).get(k, ModeOptions.find(Game.mode_id, k).get("default")),
		func(k: String, v: Variant): Game.services.say("/option %s %s" % [k, str(v)]))
	_gm_peers = [0]
	_gm.clear(); _gm.add_item("Nobody", 0)
	var cur := int(_mx().get("gm", {}).get("peer", 0))
	var sel := 0
	for p: PlayerInfo in Game.players.values():
		if not p.ready: continue
		_gm_peers.append(p.id); _gm.add_item(p.name, _gm_peers.size() - 1)
		if p.id == cur: sel = _gm_peers.size() - 1
	_gm.selected = sel
	_gm_row.visible = Game.mode_id not in ["slipstream", "millrace"]
	var rounds := Game.mode_id not in ["sandbox", "slipstream", "millrace"]
	_ballot_btn.visible = rounds
	_night_btn.visible = rounds or _night_on() or Game.mode_id == "sandbox"
	_night_btn.text = "End the night" if _night_on() else "Challenge night"
	_awards_btn.visible = Game.mode_id == "sandbox"
	await get_tree().process_frame
	_extras.custom_minimum_size.y = _extras.get_child(0).get_combined_minimum_size().y   # whole: the menu scrolls as a whole when the window is small
	_fit()

func _on_copy() -> void:
	DisplayServer.clipboard_set(JoinShare.text())
	_copy.text = "Copied!"
	get_tree().create_timer(1.5).timeout.connect(func(): _copy.text = "Copy address" if _by_address else "Copy join code")

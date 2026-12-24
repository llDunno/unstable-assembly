class_name ScriptUiView
extends Node
## Script UI, client side: receives the panels (640 to 642), builds them with ScriptUiPanel, puts them in the slots of the screen (hud panels) or
## the one window, and sends back only clicks and "closed" (within the rates that keep an honest player from being kicked, net.gd). It also keeps the
## player's own Hide (UI_MUTE), which the pause menu's "Script panels" page uses. One per world (a child of ScriptUiHub); gone with the session.
static var current: ScriptUiView
signal changed

var hub: ScriptUiHub
var screen: GameScreen
var window: ScriptUiWindow
var ui_root: Node
var panels := {}                 ## "pid/id" -> ScriptUiPanel
var known := {}                  ## "pid/id" -> {pid, id, title, author, kind}: what the pause menu lists
var hidden := {}                 ## "pid/id" -> {pid, id, title, author}: what this player hid (until they show it again)
var hidden_chips := {}           ## pid -> true
var hidden_authors := {}         ## author key (head "akey") -> true
var hidden_all := false
## What the player hid for good: "hide all scripts" and the hidden authors last for the whole connection, not only for the world they were chosen in
## (a world is rebuilt at every round and every map change). Hides of single chips end with the world. Game.leave forgets them.
static var kept_all := false
static var kept_authors := {}
var standard_hud := false        ## the player chose "Show standard HUD": scripts may not hide parts or change the banner words
var parts_hidden: Array = []     ## what the server last said (HUD parts hidden by scripts, banner words replaced), kept so the choice above can be undone
var parts_labels := {}
var noticed := {}                ## pid -> true: the one-time "this chip can now show a panel" was shown
var _arrivals := 0
var _rank_wanted := false
var sent_clicks := 0             ## tests
var sent_closed := 0
var _click_tokens := SuiMsg.CLIENT_CLICKS_PER_S
var _closed_q: Array = []
var _closed_t := 0.0
var _waiting: Array[ScriptUiPanel] = []   ## panels that arrived before the screen existed

func setup(h: ScriptUiHub) -> void:
	hub = h
	current = self
	Net.on_client(SuiMsg.UI_PANEL, on_panel)
	Net.on_client(SuiMsg.UI_SET, on_set)
	Net.on_client(SuiMsg.UI_DROP, on_drop)
	Net.on_client(SuiMsg.UI_PARTS, on_parts)
	Net.on_client(SuiMsg.UI_NOTE, on_note)
	hidden_all = kept_all; hidden_authors = kept_authors.duplicate()
	if Game.me() != null and Game.me().ready: _sync()
	else: Game.session_ready.connect(_sync, CONNECT_ONE_SHOT)

func _sync() -> void:
	Net.to_server(SuiMsg.UI_SYNC)
	_resend_hides()

static func forget_hides() -> void:
	kept_all = false; kept_authors = {}

## The new world's server does not know these hides: told again, one message at a time (the server takes about two a second).
func _resend_hides() -> void:
	var list: Array = []
	if hidden_all: list.append([0, 2, true, ""])
	for ak: String in hidden_authors: list.append([0, 1, true, ak])
	for i in list.size():
		if i > 0:
			await get_tree().create_timer(0.55).timeout
			if not is_inside_tree(): return
		Net.to_server(SuiMsg.UI_MUTE, list[i])

func _exit_tree() -> void:
	if current == self: current = null
	var hud := _hud()
	if hud != null: hud.set_parts([], {})   # the standard HUD comes back with the world
	for p: ScriptUiPanel in panels.values(): if is_instance_valid(p): _free_panel(p)
	panels.clear()
	if window != null and is_instance_valid(window): window.blocked_fn = Callable()

# --- the server's messages -------------------------------------------------------------------------------------------------
func on_panel(d: Array) -> void:
	var pid: int = d[0]; var id: String = d[1]; var head: Dictionary = d[3]
	var key := "%d/%s" % [pid, id]
	var author := str(head.get("author", "unknown"))
	var akey := str(head.get("akey", author))
	if is_hidden(pid, akey):
		hidden[key] = {"pid": pid, "id": id, "title": str(head.get("title", "")), "author": author, "akey": akey}
		return
	known[key] = {"pid": pid, "id": id, "title": str(head.get("title", "")), "author": author, "akey": akey, "kind": str(head.get("kind", "hud"))}
	var p: ScriptUiPanel = panels.get(key)
	var fresh := p == null
	if fresh:
		p = ScriptUiPanel.new()
		p.pid = pid; p.id = id
		_arrivals += 1; p.arrived = _arrivals
		p.name = "SuiPanel_%d_%s" % [pid, id]
		p.pressed.connect(_on_pressed)
		panels[key] = p
	p.apply_full(d[2], head, d[4])
	_place(p)
	_rank()
	changed.emit()

func on_set(d: Array) -> void:
	var p: ScriptUiPanel = panels.get("%d/%s" % [d[0], d[1]])
	if p != null: p.apply_set(d[2], d[3])

## The HUD parts hidden by scripts and the banner words they replaced (game.hud_part, game.hud_label), merged by the server for this player.
func on_parts(d: Array) -> void:
	parts_hidden = (d[0] as Array).duplicate()
	parts_labels = (d[1] as Dictionary).duplicate()
	_apply_parts()
	changed.emit()

func _apply_parts() -> void:
	var hud := _hud()
	if hud == null: return
	if standard_hud: hud.set_parts([], {})
	else: hud.set_parts(parts_hidden, parts_labels)

## True while a script has hidden a part or replaced a word of the standard HUD (the pause menu then offers "Show standard HUD").
func parts_active() -> bool: return not parts_hidden.is_empty() or not parts_labels.is_empty()

func set_standard_hud(on: bool) -> void:
	standard_hud = on
	_apply_parts()
	changed.emit()

func _hud() -> Hud:
	if ui_root == null or not is_instance_valid(ui_root): ui_root = get_tree().get_first_node_in_group("ui_root") if is_inside_tree() else null
	return ui_root.get("hud") as Hud if ui_root != null else null

## ui.notify and the one-time notice: a line in the toast slot that always starts with SCRIPT and the chip's title, so it cannot pass for a system message.
func on_note(d: Array) -> void:
	var pid: int = d[0]; var kind: int = d[1]; var title := str(d[2]); var text := str(d[3])
	var hud := _hud()
	if hud == null: return
	if kind == 0:
		if noticed.has(pid) or hidden_all or hidden_chips.has(pid): return
		noticed[pid] = true
		hud.toasts.toast("SCRIPT %s: %s" % [title, SuiMsg.NOTICE_WORDS], 6.0, BYTheme.AMBER)
		return
	if hidden_all or hidden_chips.has(pid): return
	hud.toasts.toast("SCRIPT %s: %s" % [title, text], 5.0, [BYTheme.TEXT, BYTheme.GREEN, BYTheme.RED][clampi(kind, 1, 3) - 1])

func on_drop(d: Array) -> void:
	var pid: int = d[0]; var id: String = d[1]
	for key: String in panels.keys():
		var p: ScriptUiPanel = panels[key]
		if p.pid == pid and (id == "" or p.id == id): _remove(key)
	for key: String in known.keys():
		if int(known[key].pid) == pid and (id == "" or str(known[key].id) == id): known.erase(key)
	changed.emit()

## At most SuiMsg.PANELS_ON_SCREEN script hud panels show at once: the others wait (hidden, not dropped) until one goes. The highest priority stays,
## and of equal priority the one that came first.
func _rank() -> void:
	_rank_wanted = false
	var list: Array[ScriptUiPanel] = []
	for p: ScriptUiPanel in panels.values(): if p.kind == "hud": list.append(p)
	list.sort_custom(func(a: ScriptUiPanel, b: ScriptUiPanel) -> bool: return a.priority > b.priority or (a.priority == b.priority and a.arrived < b.arrived))
	for i in list.size(): list[i].set_meta("script_waits", i >= SuiMsg.PANELS_ON_SCREEN)

func _remove(key: String) -> void:
	var p: ScriptUiPanel = panels.get(key)
	panels.erase(key)
	_rank_later()
	if p == null: return
	if window != null and is_instance_valid(window): window.release(p)
	_free_panel(p)

func _rank_later() -> void:
	if _rank_wanted: return
	_rank_wanted = true
	_rank.call_deferred()   # (the panel being removed is out of `panels` by then)

func _free_panel(p: ScriptUiPanel) -> void:
	if window != null and is_instance_valid(window): window.release(p)   # the window (UIRoot owns it) must not keep a freed panel, or the flag
	_waiting.erase(p)
	if p.get_parent() != null: p.get_parent().remove_child(p)
	p.queue_free()

## Puts a panel where it belongs: a window into the window node, a hud panel into the script room of its slot.
func _place(p: ScriptUiPanel) -> void:
	if p.kind == "window":
		_open_window(p); return
	if p.kind == "world":
		WorldLabels.adopt_panel(p); return
	if screen == null or not is_instance_valid(screen): screen = GameScreen.current
	if screen == null:
		if not _waiting.has(p): _waiting.append(p)
		return
	var room := screen.script_room(p.slot)
	if p.get_parent() != room:
		if p.get_parent() != null: p.get_parent().remove_child(p)
		room.add_child(p)
	if p.slot in ["score", "card"]:
		p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		p.custom_minimum_size.x = 250.0   # a panel in the centre column does not shrink to the width of its shortest word
	p.set_meta("script_slot", p.slot)

func _open_window(p: ScriptUiPanel) -> void:
	_find_window()
	if window != null and p.get_parent() == window and window.panel == p: return   # an update of the open window
	if window == null or _blocked() or (window.is_open() and window.panel != p and window.panel.pid != p.pid):
		_remove("%d/%s" % [p.pid, p.id])
		_queue_closed(p.pid, p.id, "busy")
		return
	window.open(p)

func _find_window() -> void:
	if window != null and is_instance_valid(window): return
	if ui_root == null or not is_instance_valid(ui_root): ui_root = get_tree().get_first_node_in_group("ui_root") if is_inside_tree() else null
	if ui_root != null and ui_root.get("script_window") != null:
		window = ui_root.get("script_window")
		window.blocked_fn = _blocked
		if not window.closed.is_connected(_on_window_closed): window.closed.connect(_on_window_closed)

func attach_window(w: ScriptUiWindow) -> void:
	window = w
	w.blocked_fn = _blocked
	if not w.closed.is_connected(_on_window_closed): w.closed.connect(_on_window_closed)

## True while a real dialog, a menu or another panel has the screen (UIRoot answers).
func _blocked() -> bool:
	if ui_root != null and is_instance_valid(ui_root) and ui_root.has_method("script_blocked"): return ui_root.script_blocked()
	var m: Variant = Engine.get_meta("ui_modal", false)
	return bool(m) and not (typeof(m) == TYPE_INT and int(m) == ScriptUiWindow.FLAG)

func _on_window_closed(p: ScriptUiPanel, reason: String) -> void:
	_remove("%d/%s" % [p.pid, p.id])
	known.erase("%d/%s" % [p.pid, p.id])
	_queue_closed(p.pid, p.id, reason)
	changed.emit()

# --- what goes back ------------------------------------------------------------------------------------------------------
func _on_pressed(p: ScriptUiPanel, key: String, index: int) -> void:
	if _click_tokens < 1.0: return    # over our own rate: dropped, the button is released after half a second
	_click_tokens -= 1.0
	sent_clicks += 1
	Net.to_server(SuiMsg.UI_CLICK, [p.pid, p.id, p.version, key, index])

## "closed" answers wait their turn (2 a second), so a chip that opens windows again and again cannot get an honest client kicked.
func _queue_closed(pid: int, id: String, reason: String) -> void:
	_closed_q.append([pid, id, reason])
	if _closed_q.size() > 16: _closed_q.pop_front()

func _process(dt: float) -> void:
	_click_tokens = minf(SuiMsg.CLIENT_CLICKS_PER_S, _click_tokens + dt * SuiMsg.CLIENT_CLICKS_PER_S)
	_closed_t -= dt
	if _closed_t <= 0.0 and not _closed_q.is_empty():
		var e: Array = _closed_q.pop_front()
		_closed_t = 1.0 / SuiMsg.CLIENT_CLOSES_PER_S
		sent_closed += 1
		Net.to_server(SuiMsg.UI_CLOSED, [e[0], e[1], e[2]])
	if screen == null or not is_instance_valid(screen):
		screen = GameScreen.current
		if screen != null:
			for p: ScriptUiPanel in panels.values(): if p.kind == "hud": _place(p)
	for p: ScriptUiPanel in panels.values(): if p.kind == "world" and p.get_parent() == null: WorldLabels.adopt_panel(p)   # it came before the world did
	if not _waiting.is_empty() and screen != null:
		for p: ScriptUiPanel in _waiting.duplicate(): _waiting.erase(p); _place(p)
	if window == null or not is_instance_valid(window): _find_window()

# --- the player's own Hide (pause menu, "Script panels") -------------------------------------------------------------------------
func is_hidden(pid: int, akey: String) -> bool:
	return hidden_all or hidden_chips.has(pid) or hidden_authors.has(akey)

## Hide (on) or show again (not on): scope 0 this chip, 1 every chip by its author (`akey`: the key the server gave in the panel's head, so both
## sides mean the same author), 2 every script. The server stops sending; we stop drawing at once.
func mute(pid: int, akey: String, scope: int, on: bool) -> void:
	match scope:
		0:
			if on: hidden_chips[pid] = true
			else: hidden_chips.erase(pid)
		1:
			if on: hidden_authors[akey] = true
			else: hidden_authors.erase(akey)
		2: hidden_all = on
	kept_all = hidden_all; kept_authors = hidden_authors.duplicate()
	Net.to_server(SuiMsg.UI_MUTE, [pid, scope, on, akey if scope == 1 else ""])
	_refresh_hidden(on)

func _refresh_hidden(on: bool) -> void:
	if on:
		for key: String in panels.keys():
			var p: ScriptUiPanel = panels[key]
			if is_hidden(p.pid, p.akey):
				hidden[key] = {"pid": p.pid, "id": p.id, "title": p.title, "author": p.author, "akey": p.akey}
				_remove(key); known.erase(key)
	else:
		for key: String in hidden.keys():
			var h: Dictionary = hidden[key]
			if not is_hidden(int(h.pid), str(h.akey)): hidden.erase(key)
	changed.emit()

func has_any() -> bool: return not known.is_empty() or not hidden.is_empty()

## "Show" in the list: undoes every Hide that covers this panel.
func show_again(pid: int, akey: String) -> void:
	if hidden_chips.has(pid): mute(pid, akey, 0, false)
	if hidden_authors.has(akey): mute(pid, akey, 1, false)
	if hidden_all: mute(pid, akey, 2, false)

## "Show all scripts": every Hide of this player goes on the server too (scope 3), also the ones whose chip has been removed since.
func unhide_all() -> void:
	hidden_chips.clear(); hidden_authors.clear(); hidden_all = false
	forget_hides()
	Net.to_server(SuiMsg.UI_MUTE, [0, 3, false, ""])
	_refresh_hidden(false)

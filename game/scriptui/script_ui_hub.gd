class_name ScriptUiHub
extends Node
## Script UI, server side (docs/plans/SCRIPT_UI.md sections 3 to 6). A child of the LogicManager, like the arcade, exhibit, gate and holo hubs.
## Holds every panel a chip declares, keyed by (chip pid, panel id), and sends only what changed: a whole panel when its layout changed or a
## viewer is new, otherwise the latest value of each changed field, ten times a second, inside a byte budget per owner. Nothing is sent from
## inside a script call. The client side (script_ui_view.gd) is made here too when this process has a screen.
## Clicks and "closed" come back through UI_CLICK and UI_CLOSED and are checked here before any callback runs.
const FLUSH := 0.1               ## seconds between sends
const LINK_RANGE := 40.0         ## metres: a player who pressed E on a chip stays linked this far
const WINDOW_RANGE := 12.0       ## metres: a window of an ordinary chip closes when its player walks off
const USERS_MAX := 8              ## viewers of one hud panel of an ordinary chip: the players linked to it, at most this many
const WAIT_NOTE_S := 2.0          ## seconds something waits for the byte budget before the owner gets one console line
const WAIT_NOTE_AGAIN_S := 60.0
const HUD_LINES := 8              ## lines of game.hud per chip
const INTERNAL := "_"            ## panel ids that start with this belong to the game (game.hud, game.timer, ui.confirm); scripts cannot name them

## One panel of one chip.
class SuiPanel extends RefCounted:
	var pid := 0
	var id := ""
	var title := "Chip"
	var kind := "hud"
	var slot := "right"
	var to: Variant = "users"      ## "all", "users" or an Array of peer ids
	var priority := 5
	var at: Variant = null         ## a world panel: the pid of the prop it hangs on (int) or a free point (Vector3)
	var range_m := 20.0            ## a world panel: how far away it shows
	var near := {}                 ## a world panel: peer -> true for the players close enough to be sent it
	var near_t := -10.0
	var elems: Array = []          ## Dictionaries {key, type, value, opts, fn}, in the order first declared
	var version := 1               ## goes up when the layout changes (the client then gets the whole panel)
	var tbl: BLTable               ## the table the script holds (it carries on_close)
	var extra: Array = []          ## functions the hub itself keeps alive for this panel (ui.confirm)
	var overlay := {}              ## peer -> {key -> {field -> value}}: what only that player sees
	var shown_to := {}             ## peer -> true: windows, and hud panels shown with show(player)
	var hidden_for := {}           ## peer -> true
	var hidden_all := false
	var sent := {}                 ## peer -> the version that viewer has
	var pend := {}                 ## peer -> {key -> {field -> value}} changes waiting for the next send
	var closed := false
	var warned := false

	func find(key: String) -> int:
		for i in elems.size():
			if elems[i].key == key: return i
		return -1

	func clickable() -> bool:
		for e: Dictionary in elems: if e.fn != null: return true
		return false

var lm: LogicManager
var world: World
var panels := {}                 ## chip pid -> {panel id -> SuiPanel}
var stage := {}                  ## chip pid -> {panels: {id -> SuiPanel}, old_roots: Array} while a new upload runs its main
var linked := {}                 ## chip pid -> {peer -> true}: players who pressed E on the chip
var window_of := {}              ## peer -> {pid, id}: the one script window that player has open
var muted := {}                  ## peer -> {all: bool, chips: {pid: true}, authors: {key: true}}: the pause menu's Hide
var cool := {}                   ## peer -> {pid -> {until, step, last}}: after a player closed a window
var attempts := {}               ## peer -> {chip pid -> Array of times of window attempts}: the "shows per minute" limit counts per player and chip
var _try_at := {}                ## peer -> time of the last window attempt on any chip (one a second across all chips)
var _cursor := {}                ## owner peer -> {0 whole panels, 1 changed values -> key of the (panel, viewer) served last}: sending goes on after it
var _wait_since := {}            ## owner peer -> time since when something has been waiting for the byte budget
var _wait_told := {}             ## owner peer -> time of the console line about it
var view: ScriptUiView           ## the client half, when this process draws
var sink := Callable()           ## tests: called instead of Net.send as sink(peer, msg, data)
var now := 0.0                   ## seconds the hub has run (tick); tests move it by hand
var sent_bytes := 0              ## total of everything sent, for tests and /chips
var _acc := 0.0
var _link_t := 0.0
var _buckets := {}               ## owner peer -> byte tokens
var _clicks := {}                ## chip pid -> click tokens
var _use := {}                   ## {peer, pid}: E was pressed on that chip in this tick (it may open its window past a cooldown)
var _sv := false
var _tier := {}                  ## owner peer -> true when one of their chips is trusted (their byte budget is the trusted one)
var _out_bytes := {}             ## owner peer -> bytes sent in this second, and in the last full second (the numbers of /chips)
var _out_bps := {}
var _sec := 0.0
var part_hides := {}             ## chip pid -> {part name -> {peer (0 = everybody) -> true when hidden}}: game.hud_part
var part_labels := {}            ## chip pid -> {label name -> {peer (0 = everybody) -> [sequence, text]}}: game.hud_label
var parts_sent := {}             ## peer -> the signature of what that player was told last
var _parts_dirty := false
var _label_seq := 0
var _noted := {}                 ## peer -> {pid -> true}: the one-time "this chip can now show a panel" has been sent
var _note_at := {}               ## pid -> {peer -> time of the last ui.notify}

func setup(manager: LogicManager) -> void:
	lm = manager; world = manager.world
	_sv = Net.is_server()
	Net.on_server(SuiMsg.UI_CLICK, _sv_click, [Proto.I, Proto.S, Proto.I, Proto.S, Proto.I], 6.0)
	Net.on_server(SuiMsg.UI_CLOSED, _sv_closed, [Proto.I, Proto.S, Proto.S], 4.0)
	Net.on_server(SuiMsg.UI_MUTE, _sv_mute, [Proto.I, Proto.I, Proto.B, Proto.S], 2.0)
	Net.on_server(SuiMsg.UI_SYNC, _sv_sync, [], 1.0)
	if Net.is_client():
		view = ScriptUiView.new(); view.name = "View"; add_child(view); view.setup(self)

func _process(dt: float) -> void: tick(dt)

## One step of the hub. Called every frame; tests call it with the time they want to pass.
func tick(dt: float) -> void:
	if not _sv: return
	now += dt
	_use = {}
	for peer: int in _buckets.keys(): _buckets[peer] = minf(_burst_of(peer), float(_buckets[peer]) + _rate_of(peer) * dt)
	for pid: int in _clicks.keys(): _clicks[pid] = minf(_click_rate(pid), float(_clicks[pid]) + _click_rate(pid) * dt)
	_sec += dt
	if _sec >= 1.0: _sec = 0.0; _out_bps = _out_bytes; _out_bytes = {}
	_link_t += dt
	if _link_t >= 0.5: _link_t = 0.0; _watch()
	_acc += dt
	if _acc >= FLUSH: _acc = 0.0; flush()

# --- the chips' side: panels ---------------------------------------------------------------------------------------
## The panels of a chip: the staging set while its new code runs its main, else the live set.
func panels_of(g: Gadget) -> Dictionary:
	if stage.has(g.pid): return stage[g.pid].panels
	return panels.get_or_add(g.pid, {})

func panel_of(g: Gadget, id: String) -> SuiPanel:
	return panels_of(g).get(id)

## A panel of any chip by ids, in the staging set while that chip's new code runs its main, else the live one. Null when there is none.
func _panel_at(pid: int, id: String) -> SuiPanel:
	if stage.has(pid): return (stage[pid].panels as Dictionary).get(id)
	return (panels.get(pid, {}) as Dictionary).get(id)

func count_of(g: Gadget) -> int:
	var n := 0
	for id: String in panels_of(g): if not id.begins_with(INTERNAL): n += 1
	return n

## Makes a panel, or finds the one with that id. Returns it; the caller fills in the head.
func make_panel(g: Gadget, id: String) -> SuiPanel:
	var set_of := panels_of(g)
	if set_of.has(id): return set_of[id]
	var p := SuiPanel.new()
	p.pid = g.pid; p.id = id
	set_of[id] = p
	return p

## The head of a panel changed in place: a changed title, slot or audience goes out as a whole panel.
func set_head(p: SuiPanel, title: String, kind: String, slot: String, to: Variant, priority: int, at: Variant = null, range_m := SuiMsg.RANGE_DEFAULT) -> void:
	var changed := p.title != title or p.kind != kind or p.slot != slot or str(p.to) != str(to) or p.priority != priority or str(p.at) != str(at) or p.range_m != range_m
	p.title = title; p.kind = kind; p.slot = slot; p.to = to; p.priority = priority; p.at = at; p.range_m = range_m
	if changed: _layout(p)

## Adds or updates an element. Returns "" or what is wrong. The same key and type again is an update in place (no flicker).
func declare(g: Gadget, p: SuiPanel, key: String, type: String, value: Variant, opts: Dictionary, fn: Variant) -> String:
	var lim := lm.perm.ui_limits(g.trusted)
	var i := p.find(key)
	if i < 0 and p.elems.size() >= int(lim.ui_elements): return "too many elements in panel '%s' (%d)" % [p.id, int(lim.ui_elements)]
	var now_b := _elem_bytes(value, opts)   # checked before anything is stored, so a refused call (even inside pcall) changes nothing
	if now_b > 0 and _text_bytes(p) - (_elem_bytes(p.elems[i].value, p.elems[i].opts) if i >= 0 else 0) + now_b > int(lim.ui_panel_bytes):
		return "panel '%s' holds too much text (%d bytes)" % [p.id, int(lim.ui_panel_bytes)]
	if i < 0:
		p.elems.append({"key": key, "type": type, "value": value, "opts": opts, "fn": fn})
		_layout(p)
	else:
		var e: Dictionary = p.elems[i]
		var relayout: bool = e.type != type or (e.fn == null) != (fn == null) or (fn != null and type == "list" and e.value != value)
		if not relayout:
			for f: String in opts: if not SuiMsg.FIELDS.has(f) and e.opts.get(f) != opts[f]: relayout = true
			for f: String in e.opts: if not SuiMsg.FIELDS.has(f) and not opts.has(f): relayout = true
		if relayout:
			e.type = type; e.value = value; e.opts = opts; e.fn = fn
			_layout(p)
		else:
			e.fn = fn
			if e.value != value: e.value = value; _change(p, key, "value", value)
			for f: String in opts: if e.opts.get(f) != opts[f]: _change(p, key, f, opts[f])
			for f: String in e.opts: if not opts.has(f): _change(p, key, f, null)
			e.opts = opts
	return ""

func remove_element(p: SuiPanel, key: String) -> void:
	var i := p.find(key)
	if i < 0: return
	p.elems.remove_at(i)
	for peer: int in p.overlay: (p.overlay[peer] as Dictionary).erase(key)
	_layout(p)

## Changes an element for everybody (peer 0) or one player. `value` null leaves the value alone; `opts` holds fields (SuiMsg.FIELDS).
func set_value(g: Gadget, p: SuiPanel, key: String, value: Variant, opts: Dictionary, peer := 0) -> String:
	var i := p.find(key)
	if i < 0: return "panel '%s' has no element '%s' (declare it first, for example p:text(\"%s\", \"\"))" % [p.id, key, key]
	var e: Dictionary = p.elems[i]
	var lim := lm.perm.ui_limits(g.trusted)
	var big := _grows_over(p, e, peer, value, opts, int(lim.ui_panel_bytes))   # the size is worked out before anything changes
	if big: return "panel '%s' holds too much text (%d bytes)" % [p.id, int(lim.ui_panel_bytes)]
	if peer == 0:
		if value != null and e.value != value:
			if e.type == "list" and e.fn != null: e.value = value; _layout(p); return ""
			e.value = value; _change(p, key, "value", value)
		for f: String in opts:
			if e.opts.get(f) != opts[f]: e.opts[f] = opts[f]; _change(p, key, f, opts[f])
		return ""
	if not p.overlay.has(peer) and p.overlay.size() >= int(lim.ui_overlays): _make_room(p, peer)   # never an error: the oldest player who does not see the panel now gives theirs up
	var ov: Dictionary = (p.overlay.get_or_add(peer, {}) as Dictionary).get_or_add(key, {})
	if value != null:
		ov["value"] = value
		if e.type == "list" and e.fn != null: _layout(p)
		else: _change_peer(p, peer, key, "value", value)
	for f: String in opts: ov[f] = opts[f]; _change_peer(p, peer, key, f, opts[f])
	return ""

## Gives one player's view of an element back to the shared one.
func clear_overlay(p: SuiPanel, peer: int, key: String) -> void:
	var ov: Dictionary = p.overlay.get(peer, {})
	if not ov.has(key): return
	var fields: Dictionary = ov[key]
	ov.erase(key)
	if ov.is_empty(): p.overlay.erase(peer)   # (an empty entry would still count against the players with their own values)
	var i := p.find(key)
	if i < 0: return
	var e: Dictionary = p.elems[i]
	if e.type == "list" and e.fn != null and fields.has("value"): _layout(p); return
	for f: String in fields: _change_peer(p, peer, key, f, e.value if f == "value" else e.opts.get(f))

## What a player sees now for an element: the shared value or their own.
func value_for(p: SuiPanel, key: String, peer: int) -> Variant:
	var i := p.find(key)
	if i < 0: return null
	var ov: Variant = (p.overlay.get(peer, {}) as Dictionary).get(key)
	if ov != null and (ov as Dictionary).has("value"): return ov["value"]
	return p.elems[i].value

func opts_for(p: SuiPanel, key: String, peer: int) -> Dictionary:
	var i := p.find(key)
	if i < 0: return {}
	var o: Dictionary = (p.elems[i].opts as Dictionary).duplicate()
	var ov: Variant = (p.overlay.get(peer, {}) as Dictionary).get(key)
	if ov != null: for f: String in ov: if f != "value": o[f] = ov[f]
	return o

func _layout(p: SuiPanel) -> void:
	p.version += 1
	p.pend.clear()

func _change(p: SuiPanel, key: String, field: String, value: Variant) -> void:
	for peer: int in p.sent:
		if ((p.overlay.get(peer, {}) as Dictionary).get(key, {}) as Dictionary).has(field): continue   # that player has their own
		_peer_change(p, peer, key, field, value)

func _change_peer(p: SuiPanel, peer: int, key: String, field: String, value: Variant) -> void:
	if p.sent.has(peer): _peer_change(p, peer, key, field, value)

func _peer_change(p: SuiPanel, peer: int, key: String, field: String, value: Variant) -> void:
	((p.pend.get_or_add(peer, {}) as Dictionary).get_or_add(key, {}) as Dictionary)[field] = value

## The text of one element: its value and its text options.
func _elem_bytes(value: Variant, opts: Dictionary) -> int:
	var n := 0
	if value is String: n += (value as String).length()
	elif value is Array and not (value as Array).is_empty() and (value as Array)[0] is String: for r: Variant in value: n += str(r).length()
	for f: String in opts: if opts[f] is String: n += (opts[f] as String).length()
	return n

## All text of a panel, as `peer` sees it (0: the shared values; a player's own values count in their view).
func _text_bytes(p: SuiPanel, peer := 0) -> int:
	var n := 0
	for e: Dictionary in p.elems:
		if peer > 0: n += _elem_bytes(value_for(p, e.key, peer), opts_for(p, e.key, peer))
		else: n += _elem_bytes(e.value, e.opts)
	return n

## True when set_value(p, key, value, opts, peer) would take the text of the panel (as that player sees it) over `limit` bytes and make it bigger.
func _grows_over(p: SuiPanel, e: Dictionary, peer: int, value: Variant, opts: Dictionary, limit: int) -> bool:
	var cur_v: Variant = value_for(p, e.key, peer) if peer > 0 else e.value
	var cur_o: Dictionary = opts_for(p, e.key, peer) if peer > 0 else e.opts
	var new_o := cur_o.duplicate()
	for f: String in opts: new_o[f] = opts[f]
	var before := _elem_bytes(cur_v, cur_o)
	var after := _elem_bytes(value if value != null else cur_v, new_o)
	return after > before and _text_bytes(p, peer) - before + after > limit

## The cap of players with their own values is reached: the one who has had theirs longest and does not see the panel now gives it up (else the oldest).
func _make_room(p: SuiPanel, keep: int) -> void:
	var see: Array = viewers(p)
	var pick := -1
	for q: int in p.overlay:
		if q == keep: continue
		if pick < 0: pick = q
		if q not in see: pick = q; break
	if pick < 0: return
	for key: String in (p.overlay[pick] as Dictionary).keys(): clear_overlay(p, pick, key)
	p.overlay.erase(pick)

# --- show, hide, close ---------------------------------------------------------------------------------------------
## Shows a panel. Returns "ok" (sent, not yet seen), "cooldown", "busy" (that player has another chip's window open), "refused",
## "hidden" (the player hid it) or "off". It never waits for the client.
func show_panel(g: Gadget, p: SuiPanel, peer: int) -> String:
	if p.closed: return "refused"
	if p.kind == "window" and not lm.perm.script_ui_windows: return "off"
	if p.kind == "hud" and not lm.perm.script_ui_hud: return "off"
	if p.kind == "world":   # a world panel shows by distance; show() only takes back a hide()
		if peer > 0: p.hidden_for.erase(peer)
		else: p.hidden_all = false
		return "ok"
	if peer <= 0:
		if p.kind == "window": return "refused"
		p.hidden_all = false
		return "ok"
	if not _is_ready(peer): return "refused"
	if is_muted(peer, g, p): return "hidden"
	if not lm.chip_trusted(g):   # an ordinary chip shows things only to players who pressed E on it (a window: within the last 30 s and within reach)
		if not _link_ok(g, peer, p.kind == "window"): return "refused"
		var pl: PlayerInfo = Game.players.get(peer)
		if p.kind == "window" and pl != null and pl.position.distance_to(lm.gadget_pos(g)) > WINDOW_RANGE: return "refused"
	if p.kind == "window":
		if not _used(peer, g.pid):   # the player's own E on this chip always opens its window: no limit, no cooldown
			var lim := lm.perm.ui_limits(g.trusted)
			var per: Dictionary = attempts.get_or_add(peer, {})
			var list: Array = per.get_or_add(g.pid, [])   # attempts count per player and chip; one a second holds across all chips
			while not list.is_empty() and now - float(list[0]) > 60.0: list.pop_front()
			var recent := now - float(_try_at.get(peer, -100.0)) < 1.0
			list.append(now); _try_at[peer] = now
			if list.size() > int(lim.ui_shows) or recent: return "cooldown"
			if _cool_on(peer, g.pid): return "cooldown"
		var w: Dictionary = window_of.get(peer, {})
		if not w.is_empty() and _panel_at(int(w.pid), str(w.id)) == null: window_of.erase(peer); w = {}   # its panel is gone: nothing is open there
		if not w.is_empty() and int(w.pid) != g.pid: return "busy"
		if not w.is_empty() and w.id != p.id:
			var old: SuiPanel = _panel_at(g.pid, str(w.id))
			if old != null:
				old.shown_to.erase(peer)
				if str(old.id).begins_with(INTERNAL): _call_close(g, old, peer, "busy")   # a question (ui.confirm, ui.choose) pushed aside still gets its answer: no
		p.shown_to[peer] = true
		window_of[peer] = {"pid": g.pid, "id": p.id}
		return "ok"
	p.shown_to[peer] = true
	p.hidden_for.erase(peer)
	return "ok"

func hide_panel(p: SuiPanel, peer: int) -> void:
	if peer <= 0:
		p.hidden_all = true
		for q: int in p.shown_to.keys(): _unwindow(q, p)
		p.shown_to.clear()
		return
	p.shown_to.erase(peer)
	_unwindow(peer, p)
	if p.kind != "window": p.hidden_for[peer] = true

func close_panel(g: Gadget, p: SuiPanel) -> void:
	_drop_panel(p)
	p.closed = true
	var set_of: Dictionary = panels_of(g)
	if set_of.get(p.id) == p: set_of.erase(p.id)
	roots(g)

func _unwindow(peer: int, p: SuiPanel) -> void:
	var w: Dictionary = window_of.get(peer, {})
	if not w.is_empty() and int(w.pid) == p.pid and w.id == p.id: window_of.erase(peer)

func _used(peer: int, pid: int) -> bool: return int(_use.get("peer", -1)) == peer and int(_use.get("pid", -1)) == pid

func _cool_on(peer: int, pid: int) -> bool:
	var c: Variant = (cool.get(peer, {}) as Dictionary).get(pid)
	return c != null and now < float(c.until)

## A player closed a window of a chip: it cannot open another for 10 s; each further close within a minute doubles that, up to 5 minutes.
func _note_close(peer: int, pid: int) -> void:
	var m: Dictionary = cool.get_or_add(peer, {})
	var c: Dictionary = m.get(pid, {"step": 0.0, "last": -1000.0})
	c.step = minf(float(c.step) * 2.0, 300.0) if now - float(c.last) < 60.0 and float(c.step) > 0.0 else 10.0
	c.last = now; c.until = now + float(c.step)
	m[pid] = c

## E was pressed on a chip: the player is linked to it (a panel for "users" shows for them), and it may open its window past a cooldown.
## True when the chip has panels, so E counts as handled even without an on_use.
func note_use(g: Gadget, peer: int) -> bool:
	if not _sv or g.vm == null or lm.perm.script_ui == "off" or (lm.perm.script_ui == "trusted" and not lm.chip_trusted(g)): return false
	_use = {"peer": peer, "pid": g.pid}
	_link(g, peer)
	return not (panels.get(g.pid, {}) as Dictionary).is_empty()

## E on a chip links the player to it (time kept: an ordinary chip opens a window only within 30 s of it). The first time a player is linked to a chip
## they are told, in fixed words, that it can now show a panel and where to hide it.
func _link(g: Gadget, peer: int) -> void:
	var l: Dictionary = linked.get_or_add(g.pid, {})
	var fresh := not l.has(peer)
	l[peer] = now
	if fresh and not ((_noted.get(peer, {}) as Dictionary).has(g.pid)) and not (panels.get(g.pid, {}) as Dictionary).is_empty():
		(_noted.get_or_add(peer, {}) as Dictionary)[g.pid] = true
		_send(peer, SuiMsg.UI_NOTE, [g.pid, 0, chip_title(g), ""])

## True when this player may be shown a panel of an ordinary chip: E was pressed on it just now, or earlier (a window: not longer than 30 s ago).
func _link_ok(g: Gadget, peer: int, window: bool) -> bool:
	if _used(peer, g.pid):
		_link(g, peer); return true
	var t: Variant = (linked.get(g.pid, {}) as Dictionary).get(peer)
	if t == null: return false
	return not window or now - float(t) <= SuiMsg.WINDOW_LINK_S

## The name a chip goes by in a one-line message: the title of its first panel of its own.
func chip_title(g: Gadget) -> String:
	for id: String in panels.get(g.pid, {}):
		if not id.begins_with(INTERNAL): return (panels[g.pid][id] as SuiPanel).title
	return "Chip"

func users_of(g: Gadget) -> Array:
	var out: Array = (linked.get(g.pid, {}) as Dictionary).keys()
	if out.size() > USERS_MAX and not lm.chip_trusted(g): out = out.slice(0, USERS_MAX)
	return out

# --- the number of things left -------------------------------------------------------------------------------------
func budget_of(g: Gadget) -> Dictionary:
	var lim := lm.perm.ui_limits(g.trusted)
	var n := count_of(g)
	var el := 0
	for id: String in panels_of(g): if not id.begins_with(INTERNAL): el += int(lim.ui_elements) - (panels_of(g)[id] as SuiPanel).elems.size()
	var tokens: float = float(_buckets.get(g.owner, _burst_of(g.owner)))
	return {"bytes": maxf(0.0, tokens), "panels": maxi(0, int(lim.ui_panels) - n), "elements": el + maxi(0, int(lim.ui_panels) - n) * int(lim.ui_elements)}

# --- roots: what the collector must not empty ------------------------------------------------------------------------
## One flat Array of the chip's panel tables and callbacks, changed only in place: it is part of the VM's roots (the collector follows an
## Array of objects, not a Dictionary inside an Array, which is why the timers had to be fixed too).
func roots(g: Gadget) -> void:
	g.ui_roots.clear()
	for p: SuiPanel in panels_of(g).values():
		if p.tbl != null: g.ui_roots.append(p.tbl)
		for e: Dictionary in p.elems: if e.fn != null: g.ui_roots.append(e.fn)
		g.ui_roots.append_array(p.extra)

# --- hot swap: a new upload runs its main into a staging set --------------------------------------------------------------
func stage_begin(g: Gadget) -> void:
	var windows := {}   # the windows players have open on this chip now, to put back when the upload fails
	for peer: int in window_of: if int(window_of[peer].pid) == g.pid: windows[peer] = (window_of[peer] as Dictionary).duplicate()
	stage[g.pid] = {"panels": {}, "old_roots": g.ui_roots, "windows": windows, "hides": {}, "labels": {}}
	g.ui_roots = []

## The new code failed: the old panels, callbacks, windows, HUD parts and banner words stay as they were.
func stage_discard(g: Gadget) -> void:
	var st: Variant = stage.get(g.pid)
	if st == null: return
	g.ui_roots = st.old_roots
	stage.erase(g.pid)
	for peer: int in window_of.keys(): if int(window_of[peer].pid) == g.pid: window_of.erase(peer)
	for peer: int in st.windows:
		var live: SuiPanel = _panel_at(g.pid, str(st.windows[peer].id))
		if live == null: continue
		window_of[peer] = st.windows[peer]
		live.shown_to[peer] = true

## The new code is running: panels it declares update the live ones in place, the others go.
func stage_commit(g: Gadget) -> void:
	var st: Variant = stage.get(g.pid)
	if st == null: return
	stage.erase(g.pid)
	var news: Dictionary = st.panels
	var live: Dictionary = panels.get_or_add(g.pid, {})
	for id: String in live.keys():
		if not news.has(id):
			_drop_panel(live[id]); live.erase(id)
	for id: String in news:
		if live.has(id): _merge(live[id], news[id])
		else: live[id] = news[id]
	if live.is_empty(): panels.erase(g.pid)
	# what the new code hid in the standard HUD replaces what the old code hid (so a deleted line brings the banner back)
	var had := part_hides.erase(g.pid)
	if part_labels.erase(g.pid) or had or not (st.hides as Dictionary).is_empty() or not (st.labels as Dictionary).is_empty(): _parts_dirty = true
	if not (st.hides as Dictionary).is_empty(): part_hides[g.pid] = st.hides
	if not (st.labels as Dictionary).is_empty(): part_labels[g.pid] = st.labels
	roots(g)

func _merge(o: SuiPanel, n: SuiPanel) -> void:
	var head := o.title != n.title or o.kind != n.kind or o.slot != n.slot or str(o.to) != str(n.to) or o.priority != n.priority or str(o.at) != str(n.at) or o.range_m != n.range_m
	o.title = n.title; o.kind = n.kind; o.slot = n.slot; o.to = n.to; o.priority = n.priority; o.at = n.at; o.range_m = n.range_m
	o.tbl = n.tbl; o.extra = n.extra
	var same := not head and o.elems.size() == n.elems.size()
	if same:
		for i in n.elems.size():
			var a: Dictionary = o.elems[i]; var b: Dictionary = n.elems[i]
			if a.key != b.key or a.type != b.type or (a.fn == null) != (b.fn == null) or (b.fn != null and b.type == "list" and a.value != b.value): same = false; break
			for f: String in b.opts: if not SuiMsg.FIELDS.has(f) and a.opts.get(f) != b.opts[f]: same = false
			for f: String in a.opts: if not SuiMsg.FIELDS.has(f) and not b.opts.has(f): same = false
	if same:
		for i in n.elems.size():
			var a: Dictionary = o.elems[i]; var b: Dictionary = n.elems[i]
			a.fn = b.fn
			if a.value != b.value: a.value = b.value; _change(o, a.key, "value", b.value)
			for f: String in b.opts: if a.opts.get(f) != b.opts[f]: _change(o, a.key, f, b.opts[f])
			for f: String in a.opts: if not b.opts.has(f): _change(o, a.key, f, null)
			a.opts = b.opts
	else:
		o.elems = n.elems
		_layout(o)
	for peer: int in o.overlay.keys():
		for key: String in (o.overlay[peer] as Dictionary).keys(): if o.find(key) < 0: (o.overlay[peer] as Dictionary).erase(key)
	for peer: int in n.overlay:
		for key: String in n.overlay[peer]:
			(o.overlay.get_or_add(peer, {}) as Dictionary)[key] = n.overlay[peer][key]
			for f: String in n.overlay[peer][key]: _change_peer(o, peer, key, f, n.overlay[peer][key][f])
	for peer: int in n.shown_to: o.shown_to[peer] = true
	if n.hidden_all: o.hidden_all = true

# --- clean-up: every way a chip's panels can end -------------------------------------------------------------------------
## Removes the chip's panels, callbacks and links and tells every viewer. Cooldowns and Hide stay until the prop is gone (forget_chip).
func drop_chip(pid: int) -> void:
	var who := {}
	for p: SuiPanel in (panels.get(pid, {}) as Dictionary).values():
		for peer: int in p.sent: who[peer] = true
		for peer: int in p.shown_to: who[peer] = true
		p.closed = true
	panels.erase(pid)
	stage.erase(pid)
	linked.erase(pid)
	_clicks.erase(pid)
	for peer: int in window_of.keys(): if int(window_of[peer].pid) == pid: window_of.erase(peer); who[peer] = true
	var g: Gadget = lm.gadgets.get(pid)
	if g != null: g.ui_roots.clear()
	for peer: int in who: _send(peer, SuiMsg.UI_DROP, [pid, ""])
	var had := part_hides.erase(pid)
	if part_labels.erase(pid) or had: _parts_dirty = true
	_note_at.erase(pid)

## The chip prop is gone: what the hub kept against restarts goes too.
func forget_chip(pid: int) -> void:
	drop_chip(pid)
	for peer: int in cool: (cool[peer] as Dictionary).erase(pid)
	for peer: int in attempts: (attempts[peer] as Dictionary).erase(pid)
	for peer: int in muted: (muted[peer].chips as Dictionary).erase(pid)
	for peer: int in _noted: (_noted[peer] as Dictionary).erase(pid)

func _drop_panel(p: SuiPanel) -> void:
	for peer: int in p.sent.keys(): _send(peer, SuiMsg.UI_DROP, [p.pid, p.id])
	for peer: int in p.shown_to.keys(): _unwindow(peer, p)
	p.sent.clear(); p.pend.clear(); p.shown_to.clear()

## A player left the game or the world: their links, overlays, cooldowns and the window they had open.
func player_left(peer: int) -> void:
	for pid: int in panels.keys():
		var g: Gadget = lm.gadgets.get(pid)
		for p: SuiPanel in (panels[pid] as Dictionary).values():
			var was_open := p.shown_to.has(peer) and p.kind == "window"
			p.shown_to.erase(peer); p.hidden_for.erase(peer); p.overlay.erase(peer); p.sent.erase(peer); p.pend.erase(peer)
			if was_open and g != null: _call_close(g, p, peer, "away")
	for pid: int in linked.keys(): (linked[pid] as Dictionary).erase(peer)
	window_of.erase(peer); muted.erase(peer); cool.erase(peer); attempts.erase(peer); _try_at.erase(peer); _buckets.erase(peer)
	_cursor.erase(peer); _wait_since.erase(peer); _wait_told.erase(peer)
	parts_sent.erase(peer); _noted.erase(peer)
	for pid: int in _note_at.keys(): (_note_at[pid] as Dictionary).erase(peer)
	for pid: int in part_hides.keys(): for name: String in part_hides[pid]: (part_hides[pid][name] as Dictionary).erase(peer)
	for pid: int in part_labels.keys(): for name: String in part_labels[pid]: (part_labels[pid][name] as Dictionary).erase(peer)
	_parts_dirty = true

## The chip's owner lost trust: what an ordinary chip may have stays (panels within the ordinary limits, for linked players, on a prop of its owner);
## game.hud, game.timer, panels for everybody, a free point in the world, the centre card, HUD parts and labels go.
func untrusted(g: Gadget) -> void:
	var had := part_hides.erase(g.pid)
	if part_labels.erase(g.pid) or had: _parts_dirty = true
	var lim := lm.perm.ui_limits(false)
	var set_of: Dictionary = panels.get(g.pid, {})
	var kept := 0
	for id: String in set_of.keys():
		var p: SuiPanel = set_of[id]
		var drop := id in [INTERNAL + "hud", INTERNAL + "timer"] or p.elems.size() > int(lim.ui_elements) or _text_bytes(p) > int(lim.ui_panel_bytes) or p.at is Vector3
		if not drop and not id.begins_with(INTERNAL):
			kept += 1
			if kept > int(lim.ui_panels): drop = true
		if drop:
			_drop_panel(p); p.closed = true; set_of.erase(id)
			continue
		var slot := "right" if p.slot == "card" else p.slot
		set_head(p, p.title, p.kind, slot, "users" if p.kind != "world" else p.to, 5, p.at, p.range_m)
		for peer: int in p.shown_to.keys():
			if not (linked.get(g.pid, {}) as Dictionary).has(peer):
				p.shown_to.erase(peer); _unwindow(peer, p)
				if p.kind == "window": _call_close(g, p, peer, "away")
	if set_of.is_empty(): panels.erase(g.pid)
	roots(g)

# --- sending -----------------------------------------------------------------------------------------------------------
func _send(peer: int, msg: int, data: Array) -> void:
	sent_bytes += 16
	if sink.is_valid(): sink.call(peer, msg, data)
	else: Net.send(peer, msg, data)

func _ready_player(peer: int) -> bool:
	var p: PlayerInfo = Game.players.get(peer)
	return p != null and p.ready

func _is_ready(peer: int) -> bool: return _ready_player(peer)

## An owner's budget is the trusted one when any chip of theirs is trusted (the tiers are worked out again at every send).
func _rate_of(peer: int) -> float: return float(lm.perm.ui_limits(bool(_tier.get(peer, false))).ui_bps)

func _burst_of(peer: int) -> float: return float(lm.perm.ui_limits(bool(_tier.get(peer, false))).ui_burst)

func _click_rate(pid: int) -> float:
	var g: Gadget = lm.gadgets.get(pid)
	return float(lm.perm.ui_limits(g.trusted if g != null else false).ui_clicks)

## The author a chip's panel names, as the client shows it.
func author_of(g: Gadget) -> String:
	if g.scratch.get("league", false) or g.author_name == "": return "unknown"
	return g.author_name

func _head(g: Gadget, p: SuiPanel) -> Dictionary:
	var h := {"title": p.title, "kind": p.kind, "slot": p.slot, "author": author_of(g), "akey": akey_of(g), "priority": p.priority}
	if p.kind == "world":
		h["at"] = [p.at] if p.at is int else [(p.at as Vector3).x, (p.at as Vector3).y, (p.at as Vector3).z]
		h["range"] = p.range_m
	return h

## Value and options of an element as one player sees them, ready for the wire.
func _wire_elem(p: SuiPanel, e: Dictionary, peer: int) -> Array:
	var key: String = e.key
	var o: Dictionary = opts_for(p, key, peer)
	if e.fn != null: o["click"] = true
	var v: Variant = value_for(p, key, peer)
	if e.type == "timer" and v is Array: v = _wire_timer(e, v)   # a timer travels as the seconds it has left, so no clock has to agree
	return [key, e.type, v, o]

func _wire_timer(e: Dictionary, v: Array) -> float:
	var past := now - float(v[1])
	return float(v[0]) + past if bool(e.opts.get("up", false)) else maxf(0.0, float(v[0]) - past)

func _wire_value(p: SuiPanel, key: String, field: String, v: Variant) -> Variant:
	if field != "value": return v
	var i := p.find(key)
	if i >= 0 and p.elems[i].type == "timer" and v is Array: return _wire_timer(p.elems[i], v)
	return v

func _full_payload(g: Gadget, p: SuiPanel, peer: int) -> Array:
	var list: Array = []
	for e: Dictionary in p.elems: list.append(_wire_elem(p, e, peer))
	return [p.pid, p.id, p.version, _head(g, p), list]

func viewers(p: SuiPanel) -> Array:
	var out: Array = []
	if p.closed: return out
	if (p.kind == "hud" and not lm.perm.script_ui_hud) or (p.kind == "window" and not lm.perm.script_ui_windows) or (p.kind == "world" and not lm.perm.script_ui_world): return out
	var cand := {}
	if p.kind == "window": cand = p.shown_to.duplicate()
	elif p.kind == "world":
		if not p.hidden_all: cand = p.near.duplicate()
	else:
		if not p.hidden_all:
			if p.to is String and p.to == "all":
				for peer: int in Game.players: cand[peer] = true
			elif p.to is String and p.to == "users":
				var gu: Gadget = lm.gadgets.get(p.pid)
				if gu != null: for peer: int in users_of(gu): cand[peer] = true
			elif p.to is Array: for peer: Variant in p.to: cand[int(peer)] = true
		var gs: Gadget = lm.gadgets.get(p.pid)
		var capped := gs != null and not lm.chip_trusted(gs)   # an ordinary chip's hud panel has at most USERS_MAX viewers, show(player) included
		for peer: int in p.shown_to:
			if capped and cand.size() >= USERS_MAX and not cand.has(peer): continue
			cand[peer] = true
	var g: Gadget = lm.gadgets.get(p.pid)
	for peer: int in cand:
		if p.hidden_for.has(peer) or not _is_ready(peer): continue
		if g != null and is_muted(peer, g, p): continue
		out.append(peer)
	return out

func _author_key(g: Gadget) -> String:
	return g.author_uid if g.author_uid != "" else "name:" + g.author_name

## The key the client sees for a chip's author (in the head of every panel) and sends back to hide or show them: both sides use the same one, so authors
## with the same name, and the ones that show as "unknown", are not mixed up differently on the two sides, and Show works after the chip is gone.
func akey_of(g: Gadget) -> String:
	if author_of(g) == "unknown": return "unknown"
	return "%08x" % _author_key(g).hash()

func is_muted(peer: int, g: Gadget, _p: SuiPanel = null) -> bool:
	var m: Dictionary = muted.get(peer, {})
	if m.is_empty(): return false
	return bool(m.all) or (m.chips as Dictionary).has(g.pid) or (m.authors as Dictionary).has(akey_of(g))

## Sends what changed. Whole panels first (a new viewer, or a new layout), then the changed fields. Over the owner's byte budget a
## message waits for the next send: changes are merged, nothing is dropped.
func flush() -> void:
	_tier.clear()
	for pid: int in panels.keys():
		var g: Gadget = lm.gadgets.get(pid)
		if g != null and g.trusted: _tier[g.owner] = true
	var work := {}   # owner peer -> [what a viewer still needs whole, what a viewer needs as changed values]: [[g, p, peer], ...]
	for pid: int in panels.keys():
		var g: Gadget = lm.gadgets.get(pid)
		if g == null: continue
		for p: SuiPanel in (panels[pid] as Dictionary).values(): _collect(g, p, work.get_or_add(g.owner, [[], []]))
	for owner: int in work: _serve(owner, work[owner])
	for owner: int in _wait_since.keys(): if not work.has(owner): _wait_since.erase(owner)
	_flush_parts()

## The point a world panel hangs on, or null when it cannot be used now: the prop is gone, or (an ordinary chip) it is not the chip's owner's, or it is
## out of reach of the chip (the ordinary block range, 12 m), or a free point (trusted only).
func anchor_of(g: Gadget, p: SuiPanel) -> Variant:
	if p.at == null or anchor_error(g, p.at) != "": return null
	return p.at if p.at is Vector3 else lm._prop(int(p.at)).global_position

## "" when a chip may hang a panel there (a prop id or a Vector3), else what is wrong, in words for the script's author.
func anchor_error(g: Gadget, at: Variant) -> String:
	var trusted := lm.chip_trusted(g)
	if at is Vector3: return "" if trusted else "a free point in the world is for trusted chips (use at = \"chip\" or the id of a prop of yours)"
	var pr := lm._prop(int(at))
	if pr == null: return "there is no prop with id %d" % int(at)
	if int(at) != g.pid and not trusted:
		var chip := lm._prop(g.pid)
		if chip == null or pr.owner_peer != g.owner: return "an ordinary chip can hang a panel only on itself or on a prop of the same owner"
		if pr.global_position.distance_to(chip.global_position) > float(lm.perm.limits(false).block_range): return "that prop is more than %d m from the chip" % int(lm.perm.limits(false).block_range)
	return ""

## Twice a second: the players within range + 10 m of a world panel (6 m more for those who already have it, so one standing on the edge does not flicker).
func _update_near(g: Gadget, p: SuiPanel) -> void:
	if now - p.near_t < 0.5: return
	p.near_t = now
	p.near.clear()
	var a: Variant = anchor_of(g, p)
	if a == null: return
	for peer: int in Game.players:
		var pl: PlayerInfo = Game.players[peer]
		if pl.ready and pl.position.distance_to(a) <= p.range_m + (16.0 if p.sent.has(peer) else 10.0): p.near[peer] = true

## What this panel owes its viewers: drops go out at once (they cost nothing), the rest is listed in `lists` for _serve.
func _collect(g: Gadget, p: SuiPanel, lists: Array) -> void:
	if p.kind == "world": _update_near(g, p)
	var want := viewers(p)
	for peer: int in p.sent.keys():
		if peer not in want:
			_send(peer, SuiMsg.UI_DROP, [p.pid, p.id]); p.sent.erase(peer); p.pend.erase(peer)
	for peer: int in want:
		if int(p.sent.get(peer, -1)) != p.version: (lists[0] as Array).append([g, p, peer])
		elif p.pend.has(peer): (lists[1] as Array).append([g, p, peer])

## Sends what one owner's panels owe, inside the owner's byte budget: whole panels and windows first, then changed values. When the budget runs out
## the next send goes on after the last (panel, viewer) served, so over a long time every viewer and every panel gets its turn, however much changes.
func _serve(owner: int, lists: Array) -> void:
	var left := false
	for kind in 2:
		var list: Array = lists[kind]
		if list.is_empty(): continue
		var cur: Dictionary = _cursor.get_or_add(owner, {})
		var start := 0
		var last: Variant = cur.get(kind)
		if last != null: for i in list.size(): if _item_key(list[i]) == last: start = (i + 1) % list.size(); break
		for k in list.size():
			var it: Array = list[(start + k) % list.size()]
			if _bucket(owner) < 0.0: left = true; break
			cur[kind] = _item_key(it)
			_send_item(it[0], it[1], int(it[2]), kind)
		if left: break
	if not left: _wait_since.erase(owner); return
	var since: float = _wait_since.get_or_add(owner, now)
	if now - since >= WAIT_NOTE_S and now - float(_wait_told.get(owner, -1000.0)) >= WAIT_NOTE_AGAIN_S:
		_wait_told[owner] = now
		for gid: Variant in lm.gadgets:
			var go: Gadget = lm.gadgets[gid]
			if go.owner == owner and panels.has(go.pid):
				lm._console(go, "ui: your panels are waiting for the send budget (%d bytes a second); they are slow, not lost. Change fewer values, or fewer players watch" % int(_rate_of(owner)))
				break

func _item_key(it: Array) -> String: return "%d/%s/%d" % [(it[1] as SuiPanel).pid, (it[1] as SuiPanel).id, int(it[2])]

func _send_item(g: Gadget, p: SuiPanel, peer: int, kind: int) -> void:
	if kind == 0:
		var d := _full_payload(g, p, peer)
		_pay(g.owner, d)
		_send(peer, SuiMsg.UI_PANEL, d)
		p.sent[peer] = p.version; p.pend.erase(peer)
		return
	var batch: Array = []
	var ch: Dictionary = p.pend.get(peer, {})
	for key: String in ch: for f: String in ch[key]: batch.append([key, f, _wire_value(p, key, f, ch[key][f])])
	p.pend.erase(peer)
	if batch.is_empty(): return
	var d: Array = [p.pid, p.id, p.version, batch]
	_pay(g.owner, d)
	_send(peer, SuiMsg.UI_SET, d)

func _bucket(owner: int) -> float:
	if not _buckets.has(owner): _buckets[owner] = _burst_of(owner)
	return _buckets[owner]

## The budget is a bucket that may go below zero by one message: a big panel is slow, never stuck.
func _pay(owner: int, d: Array) -> void:
	var n := var_to_bytes(d).size()
	_buckets[owner] = _bucket(owner) - float(n)
	_out_bytes[owner] = int(_out_bytes.get(owner, 0)) + n

## What /chips says about the panels of a player's chips: how many there are and how many bytes a second they sent in the last full second.
func stats_of(owner: int) -> Dictionary:
	var n := 0
	for pid: int in panels:
		var g: Gadget = lm.gadgets.get(pid)
		if g != null and g.owner == owner: n += (panels[pid] as Dictionary).size()
	return {"panels": n, "bps": int(maxi(int(_out_bps.get(owner, 0)), int(_out_bytes.get(owner, 0))))}

## UI_SYNC: after loading, and for a listen host. The viewer gets every panel again.
func _sv_sync(peer: int, _d: Array) -> void:
	sync_to(peer)

func sync_to(peer: int) -> void:
	for pid: int in panels:
		for p: SuiPanel in (panels[pid] as Dictionary).values(): p.sent.erase(peer); p.pend.erase(peer)
	parts_sent.erase(peer); _parts_dirty = true
	_acc = FLUSH

# --- clicks and closes from a client ---------------------------------------------------------------------------------------
## Every check must hold or the click is dropped without a word (plan section 5). Then the callback runs with the player the server knows.
func _sv_click(peer: int, d: Array) -> void:
	var pid: int = d[0]; var id: String = d[1]; var version: int = d[2]; var key: String = d[3]; var index: int = d[4]
	var g: Gadget = lm.gadgets.get(pid)
	if g == null or g.kind != "chip" or g.state != Gadget.S_RUN or g.vm == null: return
	var p: SuiPanel = (panels.get(pid, {}) as Dictionary).get(id)
	if p == null or p.closed or version != p.version: return
	if int(p.sent.get(peer, -1)) != p.version or peer not in viewers(p): return   # not shown to that player now
	var i := p.find(key)
	if i < 0: return
	var e: Dictionary = p.elems[i]
	if e.fn == null: return
	var o := opts_for(p, key, peer)
	if not bool(o.get("enabled", true)) or not bool(o.get("visible", true)): return
	var text := ""
	if e.type == "button":
		if index != 0: return
		text = str(value_for(p, key, peer))
	elif e.type == "list":
		var rows: Variant = value_for(p, key, peer)
		if not (rows is Array) or index < 1 or index > (rows as Array).size(): return
		text = str((rows as Array)[index - 1])
	else: return
	var pl: PlayerInfo = Game.players.get(peer)
	if pl == null: return
	if not lm.chip_trusted(g) and p.kind == "window" and pl.position.distance_to(lm.gadget_pos(g)) > WINDOW_RANGE: return
	if not _click_ok(g): return
	if not _ops_ok(g): return
	lm.run_fn(g, e.fn, [LogicApi.player_table(g.vm, pl), float(index), text], 0)

func _click_ok(g: Gadget) -> bool:
	var t: float = float(_clicks.get(g.pid, _click_rate(g.pid)))
	if t < 1.0: return false
	_clicks[g.pid] = t - 1.0
	return true

## run_fn halts a chip that is over its owner's instruction budget: clicks must not be the reason, so they are dropped at half of it.
func _ops_ok(g: Gadget) -> bool:
	var lim := lm.perm.limits(g.trusted)
	if int(lim.ops_second) <= 0: return true
	var key: int = int(g.scratch.get("budget_key", g.owner))
	return int(lm._owner_ops.get(key, 0)) * 2 < int(lim.ops_second)

func _sv_closed(peer: int, d: Array) -> void:
	var g: Gadget = lm.gadgets.get(int(d[0]))
	if g == null: return
	var p: SuiPanel = (panels.get(g.pid, {}) as Dictionary).get(str(d[1]))
	if p == null or not p.shown_to.has(peer): return
	var reason: String = str(d[2])
	if reason not in ["player", "busy"]: return
	p.shown_to.erase(peer)
	_unwindow(peer, p)
	if p.kind == "window":   # the client has taken it away: the next show must send the whole panel again, even inside this same flush
		p.sent.erase(peer); p.pend.erase(peer)
		if reason == "player": _note_close(peer, g.pid)
	if p.kind == "hud": p.hidden_for[peer] = true
	_call_close(g, p, peer, reason)

func _call_close(g: Gadget, p: SuiPanel, peer: int, reason: String) -> void:
	if g.state != Gadget.S_RUN or g.vm == null or p.tbl == null: return
	var fn: Variant = p.tbl.hash.get("on_close")
	if not (fn is BLFunc): return
	lm.run_fn(g, fn, [_player_table(g, peer), reason], 0)

func _player_table(g: Gadget, peer: int) -> BLTable:
	var pl: PlayerInfo = Game.players.get(peer)
	if pl != null: return LogicApi.player_table(g.vm, pl)
	var t := g.vm.new_table()
	t.hash["id"] = float(peer); t.hash["name"] = ""
	return t

## The pause menu's Hide: scope 0 one chip, 1 every chip of its author, 2 every script.
func _sv_mute(peer: int, d: Array) -> void:
	var pid: int = d[0]; var scope: int = d[1]; var on: bool = d[2]
	var akey := str(d[3]) if d.size() > 3 else ""
	var g: Gadget = lm.gadgets.get(pid)
	if scope == 3:   # "Show all scripts": every Hide of this player goes, whether or not its chip still exists
		muted.erase(peer); _parts_dirty = true; _acc = FLUSH
		return
	var m: Dictionary = muted.get_or_add(peer, {"all": false, "chips": {}, "authors": {}})
	match scope:
		0:
			if on and g == null: return
			if on: m.chips[pid] = true
			else: (m.chips as Dictionary).erase(pid)
		1:
			if akey == "" and g != null: akey = akey_of(g)
			if akey == "" or akey.length() > 16: return
			if on: m.authors[akey] = true
			else: (m.authors as Dictionary).erase(akey)
		2: m.all = on
		_: return
	if on:
		for q: int in panels.keys():
			var gq: Gadget = lm.gadgets.get(q)
			if gq == null or not is_muted(peer, gq): continue
			if linked.has(q): (linked[q] as Dictionary).erase(peer)   # hiding a chip's panels also ends the link (the next E makes a new one)
			for p: SuiPanel in (panels[q] as Dictionary).values():
				if p.shown_to.has(peer):
					p.shown_to.erase(peer); _unwindow(peer, p)
					_call_close(gq, p, peer, "hidden")
	_parts_dirty = true
	_acc = FLUSH

## An ordinary chip's link to a player ended: what the chip kept for them goes too (their own values, a hud panel shown with show(player)), so a shop
## that serves many players one after another never fills up. A window closes by its own rule (WINDOW_RANGE).
func _forget_link(g: Gadget, peer: int) -> void:
	for p: SuiPanel in (panels.get(g.pid, {}) as Dictionary).values():
		p.overlay.erase(peer)
		if p.kind != "window": p.shown_to.erase(peer); p.hidden_for.erase(peer)

## Twice a second: links end when the player walks off, a window of an ordinary chip closes when its player is out of reach.
func _watch() -> void:
	for pid: int in linked.keys():
		var g: Gadget = lm.gadgets.get(pid)
		if g == null: linked.erase(pid); continue
		var at := lm.gadget_pos(g)
		for peer: int in (linked[pid] as Dictionary).keys():
			var pl: PlayerInfo = Game.players.get(peer)
			if pl == null or pl.position.distance_to(at) > LINK_RANGE:
				(linked[pid] as Dictionary).erase(peer)
				if not lm.chip_trusted(g): _forget_link(g, peer)
	for peer: int in window_of.keys():
		var w: Dictionary = window_of[peer]
		var g: Gadget = lm.gadgets.get(int(w.pid))
		var pl: PlayerInfo = Game.players.get(peer)
		if g == null or pl == null or lm.chip_trusted(g): continue
		if pl.position.distance_to(lm.gadget_pos(g)) > WINDOW_RANGE:
			var p: SuiPanel = (panels.get(g.pid, {}) as Dictionary).get(w.id)
			window_of.erase(peer)
			if p != null: p.shown_to.erase(peer); _call_close(g, p, peer, "away")

# --- game.hud and game.timer, now panels of the chip ------------------------------------------------------------------------
func _internal(g: Gadget, id: String, slot: String, title: String) -> SuiPanel:
	var fresh := not panels_of(g).has(id)
	var p := make_panel(g, id)
	if fresh: set_head(p, title, "hud", slot, "all", 5)
	return p

## game.hud(key, text, id?): a line of text on the left rail for everybody (peer 0) or one player. Empty text removes it.
func hud_line(g: Gadget, key: String, text: String, peer := 0) -> void:
	key = key.substr(0, 16)
	if key == "": return
	var p := _internal(g, INTERNAL + "hud", "left", "Chip HUD")
	text = IMsg.clean(text, 80)
	var i := p.find(key)
	if i < 0:
		if text == "": return
		if p.elems.size() >= HUD_LINES: _purge_lines(p)   # lines nobody sees any more make room
		if p.elems.size() >= HUD_LINES: return
		declare(g, p, key, "text", "", {}, null)
	if peer == 0: set_value(g, p, key, text, {})
	elif text == "": clear_overlay(p, peer, key)
	else: set_value(g, p, key, text, {}, peer)
	roots(g)

## A line with no shared text and nobody's own text: it shows nothing, and it is the first to go when a new key finds all 8 places taken.
func _dead_line(p: SuiPanel, key: String) -> bool:
	var i := p.find(key)
	if i < 0 or str(p.elems[i].value) != "": return false
	for peer: int in p.overlay: if (p.overlay[peer] as Dictionary).has(key): return false
	return true

func _purge_lines(p: SuiPanel) -> void:
	for e: Dictionary in p.elems.duplicate(): if _dead_line(p, e.key): remove_element(p, e.key)

## game.timer(seconds, label?, id?): a countdown under the banner. Negative seconds clear it.
func hud_timer(g: Gadget, seconds: float, label: String, peer := 0) -> void:
	var p := _internal(g, INTERNAL + "timer", "score", "Chip timer")
	label = IMsg.clean(label, 24)
	var on := seconds >= 0.0
	var val: Array = [clampf(seconds, 0.0, 86400.0), now]
	if p.find("t") < 0:
		if not on: return
		if peer == 0: declare(g, p, "t", "timer", val, {"label": label}, null)
		else: declare(g, p, "t", "timer", [0.0, now], {"label": "", "visible": false}, null)   # for one player: nobody else gets to see it
	if peer == 0: set_value(g, p, "t", val, {"label": label, "visible": on})
	else: set_value(g, p, "t", val, {"label": label, "visible": on}, peer)
	roots(g)

# --- ui.notify: one line in the toast slot --------------------------------------------------------------------------------------
## A short line to one player or (trusted chips) to everybody. The client puts SCRIPT and the chip's title in front, so it cannot pass for a system
## message. An ordinary chip reaches only players linked to it, one line per 3 s each. Nothing is queued: a line over the rate is dropped.
func notify(g: Gadget, peer: int, text: String, kind: int) -> void:
	if not _sv: return
	text = IMsg.clean(text, 120 if lm.chip_trusted(g) else 80)
	if text == "": return
	var trusted := lm.chip_trusted(g)
	var who: Array = []
	if peer <= 0:
		if not trusted: return
		for q: int in Game.players: who.append(q)
	else: who.append(peer)
	var gap := 0.5 if trusted else SuiMsg.NOTE_GAP
	var last: Dictionary = _note_at.get_or_add(g.pid, {})
	for q: int in who:
		if not _is_ready(q) or is_muted(q, g): continue
		if not trusted and not (linked.get(g.pid, {}) as Dictionary).has(q): continue
		if now - float(last.get(q, -100.0)) < gap: continue
		if _bucket(g.owner) < 0.0: return
		last[q] = now
		var d := [g.pid, clampi(kind, 1, 3), chip_title(g), text]
		_pay(g.owner, d)
		_send(q, SuiMsg.UI_NOTE, d)

# --- game.hud_part and game.hud_label: parts of the standard HUD -------------------------------------------------------------------
## What a chip hid in the HUD and the words it set: while its new code runs its main these go to the staging set (kept only if the upload works).
func _chip_hides(g: Gadget) -> Dictionary:
	if stage.has(g.pid): return stage[g.pid].hides
	return part_hides.get_or_add(g.pid, {})

func _chip_labels(g: Gadget) -> Dictionary:
	if stage.has(g.pid): return stage[g.pid].labels
	return part_labels.get_or_add(g.pid, {})

## Shows (on) or hides a part of the standard HUD for everybody (peer 0) or one player. Undone when the chip stops. Returns "" or what is wrong.
func hud_part(g: Gadget, part: String, on: bool, peer := 0) -> String:
	if part not in SuiMsg.PARTS: return "unknown HUD part '%s' (allowed: %s)" % [part.substr(0, 20), ", ".join(SuiMsg.PARTS)]
	if not lm.perm.script_ui_hud_parts: return ""
	var mine: Dictionary = _chip_hides(g)
	var m: Dictionary = mine.get_or_add(part, {})
	if peer <= 0:
		m.clear()
		if not on: m[0] = true
	else: m[peer] = not on
	if m.is_empty(): mine.erase(part)
	_parts_dirty = true
	return ""

## Other words for the banner's "title" or "objective", for everybody or one player (empty text takes the words back). Of two chips the later call wins.
func hud_label(g: Gadget, label: String, text: String, peer := 0) -> String:
	if label not in SuiMsg.LABELS: return "unknown HUD label '%s' (allowed: %s)" % [label.substr(0, 20), ", ".join(SuiMsg.LABELS)]
	if not lm.perm.script_ui_hud_parts: return ""
	text = IMsg.clean(text, SuiMsg.LABEL_LEN)
	var mine: Dictionary = _chip_labels(g)
	var m: Dictionary = mine.get_or_add(label, {})
	if text == "": m.erase(maxi(peer, 0))
	else:
		_label_seq += 1
		m[maxi(peer, 0)] = [_label_seq, text]
	if m.is_empty(): mine.erase(label)
	_parts_dirty = true
	return ""

## What one player's HUD is told: the parts hidden by any chip, and the newest words for each label. A chip the player hid (pause menu) counts for nothing.
func parts_for(peer: int) -> Array:
	var hidden := {}
	var labels := {}
	var best := {}
	for pid: int in part_hides:
		var g: Gadget = lm.gadgets.get(pid)
		if g == null or is_muted(peer, g): continue
		for part: String in part_hides[pid]:
			var m: Dictionary = part_hides[pid][part]
			if bool(m.get(peer, m.get(0, false))): hidden[part] = true
	for pid: int in part_labels:
		var g: Gadget = lm.gadgets.get(pid)
		if g == null or is_muted(peer, g): continue
		for label: String in part_labels[pid]:
			var m: Dictionary = part_labels[pid][label]
			var e: Variant = m.get(peer, m.get(0))
			if e != null and int(e[0]) > int(best.get(label, 0)): best[label] = int(e[0]); labels[label] = e[1]
	var names: Array = hidden.keys()
	names.sort()
	return [names, labels]

func _flush_parts() -> void:
	if not _parts_dirty: return
	_parts_dirty = false
	for peer: int in Game.players:
		if not _is_ready(peer): continue
		var d := parts_for(peer)
		var sig := "" if (d[0] as Array).is_empty() and (d[1] as Dictionary).is_empty() else JSON.stringify(d)
		if sig == str(parts_sent.get(peer, "")): continue
		parts_sent[peer] = sig
		_send(peer, SuiMsg.UI_PARTS, d)

class_name ServerBrowser
extends Control
## Join screen: direct box (join code or ip:port), LAN list from the UDP beacon, favourites, recents and the
## master-server list. Emits join_requested for the root to connect.
signal join_requested(host: String, port: int, name: String, needs_password: bool)
signal join_code_requested(code: String, relay: String)
signal back

var _listener := LanListener.new()
var _master := MasterClient.new()
var _tab := "lan"
var _tabs := {}
var _list: VBoxContainer
var _status: Label
var _direct: LineEdit
var _direct_msg: Label
var _url_row: HBoxContainer
var _signature := ""
var _internet: Array = []
var _internet_msg := ""
var _refresh := 0.0

func _init() -> void:
	UIKit.full_rect(self)
	visible = false
	add_child(_listener); add_child(_master)
	_listener.changed.connect(_rebuild)
	_master.list_received.connect(func(l: Array): _internet = l; _internet_msg = ""; _rebuild())
	_master.list_failed.connect(func(r: String): _internet = []; _internet_msg = r; _rebuild())
	visibility_changed.connect(func(): _listener.set_active(visible); if visible: _select("lan"))
	var p := UIKit.panel()
	p.custom_minimum_size = Vector2(1000, 640)
	UIKit.centered(self, p)
	var v := UIKit.vbox(12)
	p.add_child(v)
	var head := UIKit.hbox(12)
	head.add_child(UIKit.heading("Join a game"))
	head.add_child(UIKit.spacer())
	head.add_child(UIKit.button("Back", "", func(): back.emit()))
	v.add_child(head)
	var direct := UIKit.hbox(10)
	_direct = UIKit.line_edit("Join code (K7Q-M4D or XXXXX-XXXXX) or ip:port")
	_direct.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_direct.text_submitted.connect(func(_t): _join_direct())
	direct.add_child(_direct)
	direct.add_child(UIKit.button("Join", "Success", _join_direct))
	v.add_child(direct)
	_direct_msg = UIKit.label("", 17, BYTheme.RED)
	v.add_child(_direct_msg)
	var tabs := UIKit.hbox(8)
	for t in [["lan", "LAN"], ["fav", "Favourites"], ["recent", "Recent"], ["net", "Internet"]]:
		var b := UIKit.button(t[1], "Chip", _select.bind(t[0]))
		b.toggle_mode = true
		_tabs[t[0]] = b
		tabs.add_child(b)
	tabs.add_child(UIKit.spacer())
	tabs.add_child(UIKit.button("Refresh", "Ghost", _refresh_now))
	v.add_child(tabs)
	_url_row = UIKit.hbox(10)
	_url_row.add_child(UIKit.label("Master server", 18, BYTheme.MUTED))
	var url := UIKit.line_edit("http://host:24570", str(Config.setting("master_url", "")))
	url.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	url.text_changed.connect(func(x: String): Config.set_setting("master_url", x.strip_edges()))
	url.text_submitted.connect(func(_x): _refresh_now())
	_url_row.add_child(url)
	v.add_child(_url_row)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list = UIKit.vbox(8)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_list)
	v.add_child(sc)
	_status = UIKit.muted("")
	v.add_child(_status)

func _process(dt: float) -> void:
	if not visible: return
	_refresh -= dt
	if _refresh <= 0.0:
		_refresh = 15.0
		if _tab == "net": _refresh_now()

func _select(tab: String) -> void:
	_tab = tab
	for k in _tabs: _tabs[k].set_pressed_no_signal(k == tab)
	_url_row.visible = tab == "net"
	_signature = ""
	if tab == "net": _refresh_now()
	_rebuild()

func _refresh_now() -> void:
	_refresh = 15.0
	if _tab == "net":
		_master.url = str(Config.setting("master_url", ""))
		if _master.url == "": _internet_msg = "No master server set. Enter its address above."
		else: _internet_msg = "Asking the master server..."; _master.fetch_list()
	_signature = ""
	_rebuild()

## "Join a friend" from the pause menu: the box is ready for the address. What the clipboard holds is offered when it is an address or a join code (put in the box,
## never sent by itself: the player presses Join).
## What the clipboard may put in the Join box: only text that is clearly an address or a join code, as it is written (the box is shown in clear, so a copied
## password or an ordinary word must never land there). An IPv4 address, with or without a port; a bracketed IPv6 address with a port; a host name with a port;
## a join code with its dash (K7Q-M4D, XXXXX-XXXXX), alone or as code@relay. Anything else gives "". Pure text, so tests/rf_clip_offer.gd needs no clipboard.
static func clipboard_offer(text: String) -> String:
	var t := text.strip_edges()
	if t == "" or t.length() > 120: return ""
	for ch in t: if ch in " \t\r\n": return ""
	var at := t.find("@")
	var head := t if at < 0 else t.substr(0, at)
	var dash := head.find("-")
	if dash == 3 or dash == 5:
		var plain := head.replace("-", "")
		var shaped := plain.length() == dash * 2 and head.rfind("-") == dash
		for ch in plain: if not (ch.to_upper() in JoinCode.ALPHABET or ch.to_upper() in "OIL"): shaped = false
		if shaped:
			if not RelayProto.parse_join(t).is_empty(): return t
			if at < 0 and not JoinCode.decode(head).is_empty(): return t
			return ""
	if t.begins_with("["):
		var close := t.find("]")
		if close < 2 or t.substr(close, 2) != "]:" or RelayProto.split_address(t, 0).is_empty(): return ""
		for ch in t.substr(1, close - 1): if not (ch in "0123456789abcdefABCDEF:."): return ""
		return t if _port_ok(t.substr(close + 2)) else ""
	var colon := t.rfind(":")
	var host := t if colon < 0 else t.substr(0, colon)
	if colon >= 0 and not _port_ok(t.substr(colon + 1)): return ""
	var parts := host.split(".")
	if parts.size() == 4:
		var four := true
		for part in parts: if part == "" or part.length() > 3 or not part.is_valid_int() or int(part) > 255: four = false
		if four: return t
	if colon < 0 or host == "" or host.begins_with(".") or host.ends_with(".") or host.begins_with("-") or host.ends_with("-"): return ""
	var letters := false
	for ch in host:
		if not (ch in ".-0123456789" or ch.to_upper() != ch.to_lower()): return ""
		if ch.to_upper() != ch.to_lower(): letters = true
	return t if letters else ""

static func _port_ok(p: String) -> bool:
	return p.length() <= 5 and p.is_valid_int() and int(p) >= 1 and int(p) <= 65535

func open_for_friend() -> void:
	_direct.grab_focus.call_deferred()
	var clip := clipboard_offer(DisplayServer.clipboard_get())
	if clip == "" or clip == _direct.text: return
	_direct.text = clip
	_say("Taken from your clipboard. Press Join to use it.", false)
	_direct.select_all.call_deferred()

func _say(text: String, bad: bool) -> void:
	_direct_msg.text = text
	_direct_msg.add_theme_color_override("font_color", BYTheme.RED if bad else BYTheme.MUTED)

func _join_direct() -> void:
	var rj := RelayProto.parse_join(_direct.text)
	if not rj.is_empty():
		_say("", true)
		join_code_requested.emit(rj.code, rj.relay); return
	var bad := JoinCode.explain_bad(_direct.text)
	if bad != "":
		_say(bad, true); return
	var t := JoinCode.parse_target(_direct.text)
	if t.is_empty():
		_say("That is not a valid join code or address.", true); return
	_say("", true)
	join_requested.emit(t.host, t.port, "", false)

## Normalised rows for the current tab.
func _entries() -> Array:
	var out := []
	match _tab:
		"lan":
			for s in _listener.servers:
				if s.version != 0 and s.version != Proto.VERSION: continue
				out.append({"name": s.name, "host": s.ip, "port": s.port, "map": s.map, "mode": s.mode, "players": s.players, "max": s.max, "password": s.password})
		"net":
			for s in _internet:
				out.append({"name": str(s.get("name", "?")), "host": str(s.get("ip", "")), "port": int(s.get("port", 0)), "map": str(s.get("map", "")),
					"mode": str(s.get("mode", "")), "players": int(s.get("players", 0)), "max": int(s.get("max", 0)), "password": bool(s.get("password", false))})
		"fav": for s in ServerBook.favourites(): out.append(s.duplicate())
		"recent": for s in ServerBook.recents(): out.append(s.duplicate())
	return out

func _rebuild() -> void:
	if not visible: return
	var entries := _entries()
	var sig := _tab + str(entries) + _internet_msg
	if sig == _signature: return
	_signature = sig
	for c in _list.get_children(): c.queue_free()
	for e in entries: _list.add_child(_row(e))
	match _tab:
		"lan": _status.text = "Looking for games on your network..." if entries.is_empty() else "%d game(s) on your network." % entries.size()
		"fav": _status.text = "" if not entries.is_empty() else "Star a server to keep it here."
		"recent": _status.text = "" if not entries.is_empty() else "Servers you join show up here."
		"net": _status.text = _internet_msg if _internet_msg != "" else ("%d server(s) listed." % entries.size() if not entries.is_empty() else "The master server lists no games right now.")

func _row(e: Dictionary) -> Control:
	var r := UIKit.panel("Row")
	var h := UIKit.hbox(14)
	r.add_child(h)
	var name := UIKit.label(str(e.name), 24)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name.clip_text = true
	h.add_child(name)
	if e.has("map"):
		var info := UIKit.label("%s  -  %s" % [UIKit.map_title(e.map), UIKit.mode_title(e.mode)], 19, BYTheme.MUTED)
		info.custom_minimum_size.x = 280
		h.add_child(info)
		var pc := UIKit.label("%d/%d" % [e.players, e.max], 22, BYTheme.GREEN if e.players < e.max else BYTheme.ORANGE)
		pc.custom_minimum_size.x = 64
		h.add_child(pc)
		var lock := UIKit.label("locked" if e.password else "", 17, BYTheme.AMBER)
		lock.custom_minimum_size.x = 56
		h.add_child(lock)
	else:
		var addr := UIKit.label("%s:%d" % [e.host, e.port], 19, BYTheme.MUTED)
		h.add_child(addr)
	var star := UIKit.button("Fav" if not ServerBook.is_favourite(e.host, e.port) else "Unfav", "Ghost")
	star.pressed.connect(func(): ServerBook.toggle_favourite(str(e.name), e.host, e.port); _signature = ""; _rebuild())
	h.add_child(star)
	var j := UIKit.button("Join", "Primary", func(): join_requested.emit(e.host, e.port, str(e.name), bool(e.get("password", false))))
	j.custom_minimum_size.x = 90
	h.add_child(j)
	return r

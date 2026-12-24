class_name StoreScreen
extends Control
## The Store: free items only. Built-in, Mine, This server (the shelf and what players wear now), Added (paste a code or
## open a file), Reports (hosts) and Settings (maker key, who may show or offer you things). The same card is used in every
## list; one panel on the right shows the picture and every action. Nothing needs hover, right-click or a keyboard.
signal closed
const TABS := [["builtin", "Built-in"], ["mine", "Mine"], ["server", "This server"], ["added", "Added"], ["reports", "Reports"], ["settings", "Settings"]]
const REASON_TEXT := ["", "Rude or inappropriate shape", "Offensive", "Copied without credit", "Too big or in the way", "Pretends to be someone", "Other"]
const COLUMNS := 5

var tab := "builtin"
var selected := ""
var slot_filter := ""
var server_filter := 0
var page := 0
var thumbs: ThumbCache
var _tab_buttons := {}
var _list_box: VBoxContainer
var _detail_box: VBoxContainer
var _preview: ItemPreview
var _status: Label
var _on_body := true
var _reporting := false
var _staged: Dictionary = {}
var _dirty := true
var _search := ""
var _code_edit: TextEdit
var _path_edit: LineEdit
var _maker_name_edit: LineEdit
var _share: ShareHub
var _cards := {}
var _park: Control
var _code_text := ""
var _path_text := ""

func _init() -> void:
	UIKit.full_rect(self)
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0, 0.02, 0.06, 0.62)
	UIKit.full_rect(dim)
	add_child(dim)
	var margin := MarginContainer.new()
	UIKit.full_rect(margin)
	for s in ["left", "right"]: margin.add_theme_constant_override("margin_" + s, 56)
	for s in ["top", "bottom"]: margin.add_theme_constant_override("margin_" + s, 34)
	add_child(margin)
	var panel := UIKit.panel()
	margin.add_child(panel)
	var root := UIKit.vbox(10)
	panel.add_child(root)
	var head := UIKit.hbox(14)
	head.add_child(UIKit.label("Store", 40, BYTheme.TEXT))
	var sub := UIKit.muted("Everything here is free. Nothing is sold and nothing is hosted: items come from this game, from the server you are on, from files and from codes.", 16)
	sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(sub)
	var close := UIKit.button("Close", "", close_screen)
	close.custom_minimum_size = Vector2(120, 48)
	head.add_child(close)
	root.add_child(head)
	var tabs := UIKit.hbox(2)
	for t in TABS:
		var b := UIKit.button(t[1], "Chip", _set_tab.bind(t[0]))
		b.toggle_mode = true
		b.custom_minimum_size.y = 48
		_tab_buttons[t[0]] = b
		tabs.add_child(b)
	root.add_child(tabs)
	var body := UIKit.hbox(14)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list_box = UIKit.vbox(10)
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list_box)
	body.add_child(scroll)
	var side := UIKit.panel("Dark")
	side.custom_minimum_size.x = 410
	_detail_box = UIKit.vbox(8)
	var dscroll := ScrollContainer.new()
	dscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	dscroll.add_child(_detail_box)
	_detail_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_child(dscroll)
	body.add_child(side)
	_status = UIKit.label("", 18, BYTheme.MUTED)
	_status.custom_minimum_size.y = 28
	root.add_child(_status)
	_park = Control.new()
	_park.visible = false
	add_child(_park)
	_preview = ItemPreview.new(Vector2(370, 236))
	_park.add_child(_preview)

func _ready() -> void:
	_share = Game.share
	thumbs = ThumbCache.new(); add_child(thumbs)
	thumbs.ready_id.connect(_on_thumb)
	_share.store.changed.connect(_mark)
	_share.store.item_ready.connect(func(_id): _mark())
	if _share.client != null:
		_share.client.shelf_changed.connect(func(_f): _mark())
		_share.client.queue_changed.connect(_mark)
		_share.client.policy_changed.connect(_mark)
		_share.client.offer_received.connect(_on_offer)
		_share.client.answered.connect(_on_answer)
		_share.client.notice.connect(func(t): _say(t, true))
	_share.maker_key_ready.connect(func(): _say("Maker key created. Items you make can now carry your name."); _mark())
	Game.session_ended.connect(func(_r): selected = ""; _mark())
	get_window().files_dropped.connect(_on_files_dropped)

func _on_thumb(id: String) -> void:
	if _cards.has(id) and is_instance_valid(_cards[id]): _cards[id].set_texture(thumbs.cached(id))

func _mark() -> void: _dirty = true

func _process(_dt: float) -> void:
	if _dirty and visible:
		_dirty = false
		_rebuild()

# --- opening and closing ----------------------------------------------------------------------------------------
func open(which := "") -> void:
	visible = true
	if which != "" and which != tab: tab = which; selected = ""; _say("")
	_ensure_server_view()
	_mark()

func close_screen() -> void:
	visible = false
	closed.emit()

func toggle() -> void:
	if visible: close_screen()
	else: open()

func _set_tab(t: String) -> void:
	tab = t; selected = ""; page = 0; _reporting = false
	_say("")
	_ensure_server_view()
	_mark()

func _ensure_server_view() -> void:
	if _share.client == null or not Net.active: return
	if tab == "server": _share.client.request_shelf(page, server_filter)
	if tab == "reports": _share.client.request_shelf(0, 3)

func _say(text: String, error := false) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", BYTheme.RED.lightened(0.3) if error else BYTheme.MUTED)

func _on_offer(o: Dictionary) -> void:
	Game.announced.emit("%s offered you %s. Open the Store to look." % [o.from, o.name], BYTheme.AMBER, 4.0)
	_mark()

func _on_answer(id: String, accepted: bool) -> void:
	if id == selected: _say("The server took your item." if accepted else "The server hid or refused that item. The chat says why.", not accepted)
	_mark()

func _on_files_dropped(files: PackedStringArray) -> void:
	if not visible or files.is_empty(): return
	tab = "added"
	_open_file(files[0])
	_mark()

# --- entries ----------------------------------------------------------------------------------------------------------
func _entry(id: String, head := {}) -> Dictionary:
	var info := _share.store.info(id)
	if not info.is_empty():
		return {"id": id, "name": info.item.name, "point": info.item.point, "tris": info.tris, "maker_name": info.maker_name, "tag": info.tag, "tag_color": info.tag_color,
			"signed": info.signed, "source": info.source, "have": true, "pinned": head.get("pinned", false), "item": info.item}
	if head.is_empty(): return {}
	var e := head.duplicate()
	e["have"] = false
	e["source"] = "server"
	e["item"] = {}
	return e

func _entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	match tab:
		"builtin": for id in _share.store.builtin_ids(): out.append(_entry(id))
		"mine": for id: String in _share.store.mine_ids(): out.append(_entry(id))
		"server":
			if _share.client != null:
				for h: Dictionary in _share.client.shelf[server_filter].heads: out.append(_entry(h.id, h))
		"added": if _staged.has("entry"): out.append(_staged.entry)
	var filtered: Array[Dictionary] = []
	for e in out:
		if e.is_empty(): continue
		if slot_filter != "" and e.point != slot_filter: continue
		if _search != "" and _search.to_lower() not in str(e.name).to_lower() and _search.to_lower() not in str(e.maker_name).to_lower(): continue
		filtered.append(e)
	return filtered

func _current() -> Dictionary:
	if selected == "": return {}
	for e in _entries(): if e.id == selected: return e
	return {}

# --- building the screen ------------------------------------------------------------------------------------------------
func _clear(box: Control) -> void:
	for c in box.get_children():
		box.remove_child(c); c.queue_free()

func _rebuild() -> void:
	var admin := Game.me() != null and Game.me().admin and Net.active
	_tab_buttons["reports"].visible = admin
	if tab == "reports" and not admin: tab = "builtin"
	var offers := _share.client.offers.size() if _share.client != null else 0
	var open_reports := _share.client.queue.size() if _share.client != null else 0
	for t in TABS:
		var b: Button = _tab_buttons[t[0]]
		b.set_pressed_no_signal(t[0] == tab)
		var extra := ""
		if t[0] == "server" and offers > 0: extra = " (%d)" % offers
		if t[0] == "reports" and open_reports > 0: extra = " (%d)" % open_reports
		b.text = t[1] + extra
	_cards.clear()
	if _preview.get_parent() != _park: _preview.reparent(_park, false)
	_clear(_list_box)
	match tab:
		"settings": _build_settings()
		"reports": _build_reports()
		_:
			if tab != "added": _build_filters()
			if tab == "server": _build_server_header()
			if tab == "added": _build_added()
			_build_grid()
	_build_detail()

func _build_filters() -> void:
	var row := UIKit.hbox(8)
	var places: Array = ["All places"]
	for p in ItemCheck.POINTS: places.append(ShareCard.place_text(p).capitalize())
	var opt := UIKit.option(places, 0 if slot_filter == "" else 1 + ItemCheck.POINTS.find(slot_filter))
	opt.custom_minimum_size = Vector2(220, 48)
	opt.item_selected.connect(func(i: int): slot_filter = "" if i == 0 else ItemCheck.POINTS[i - 1]; _mark())
	row.add_child(opt)
	var search := UIKit.line_edit("Search by name or maker", _search, 24)
	search.custom_minimum_size.y = 48
	search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search.text_changed.connect(func(t: String): _search = t)
	search.text_submitted.connect(func(_t): _mark())
	row.add_child(search)
	row.add_child(UIKit.button("Search", "", _mark))
	_list_box.add_child(row)

func _build_server_header() -> void:
	if not Net.active:
		_list_box.add_child(UIKit.muted("You are not on a server. When you join one, its shelf and the items players wear appear here, and you can get any of them for free."))
		return
	var pol := Looks.policy()
	_list_box.add_child(UIKit.muted(Looks.describe(pol.level) + " Up to %d triangles per item." % pol.item_tris))
	if _share.client != null:
		for o: Dictionary in _share.client.offers:
			var row := UIKit.hbox(8)
			row.add_child(UIKit.label("%s offers %s" % [o.from, o.name], 19, BYTheme.AMBER))
			row.add_child(UIKit.spacer())
			row.add_child(_btn("Look", "Primary", func(): server_filter = 0; selected = o.id; _mark()))
			row.add_child(_btn("Dismiss", "", func(): _share.client.offers.erase(o); _mark()))
			_list_box.add_child(row)
	var row2 := UIKit.hbox(6)
	for f in [[0, "Shelf"], [1, "Worn now"]]:
		var b := UIKit.button(f[1], "Chip", func(): server_filter = f[0]; page = 0; selected = ""; _ensure_server_view(); _mark())
		b.toggle_mode = true; b.set_pressed_no_signal(server_filter == f[0]); b.custom_minimum_size.y = 48
		row2.add_child(b)
	row2.add_child(UIKit.spacer())
	var total: int = _share.client.shelf[server_filter].total if _share.client != null else 0
	var pages := maxi(1, ceili(float(total) / ShareServer.PAGE))
	var prev := _btn("<", "", func(): page = maxi(0, page - 1); _ensure_server_view(); _mark())
	prev.size_flags_horizontal = Control.SIZE_SHRINK_END; prev.custom_minimum_size.x = 64
	row2.add_child(prev)
	row2.add_child(UIKit.label("Page %d of %d" % [page + 1, pages], 18, BYTheme.MUTED))
	var nxt := _btn(">", "", func(): page = mini(pages - 1, page + 1); _ensure_server_view(); _mark())
	nxt.size_flags_horizontal = Control.SIZE_SHRINK_END; nxt.custom_minimum_size.x = 64
	row2.add_child(nxt)
	_list_box.add_child(row2)

func _build_grid() -> void:
	var es := _entries()
	if es.is_empty():
		var msgs := {"builtin": "Nothing here matches.", "mine": "You have not kept any items yet. Get one from the Built-in, This server or Added lists, or make one in the Forge.",
			"server": "Nothing on this list yet." if Net.active else "", "added": "Paste an item code above or open an item file. You see what is in it before anything is saved."}
		var msg: String = msgs.get(tab, "")
		if msg != "": _list_box.add_child(UIKit.muted(msg))
		return
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", 10); grid.add_theme_constant_override("v_separation", 10)
	for e in es:
		var tex: Texture2D = thumbs.get_texture(e.id, e.item) if e.have else null
		var card := ShareCard.new(e, tex, e.id == selected)
		card.pressed.connect(func(id: String): selected = id; _reporting = false; _mark())
		_cards[e.id] = card
		grid.add_child(card)
		if not e.have and _share.client != null: _share.client.need([e.id])
	_list_box.add_child(grid)

func _build_added() -> void:
	_list_box.add_child(UIKit.caps("Paste an item code"))
	_code_edit = TextEdit.new()
	_code_edit.placeholder_text = "W1:..."
	_code_edit.text = _code_text
	_code_edit.text_changed.connect(func(): _code_text = _code_edit.text)
	_code_edit.custom_minimum_size.y = 84
	_code_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_list_box.add_child(_code_edit)
	var row := UIKit.hbox(8)
	row.add_child(_btn("Check this code", "Primary", func(): _check_code(_code_edit.text)))
	row.add_child(_btn("Paste from clipboard", "", func():
		_code_edit.text = DisplayServer.clipboard_get().substr(0, ItemCodec.MAX_CODE_CHARS + 1)
		_check_code(_code_edit.text)))
	_list_box.add_child(row)
	_list_box.add_child(UIKit.caps("Open an item file"))
	var row2 := UIKit.hbox(8)
	_path_edit = UIKit.line_edit("Path to a .wear file, or drop a file here", "", 260)
	_path_edit.text = _path_text
	_path_edit.text_changed.connect(func(t: String): _path_text = t)
	_path_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_path_edit.custom_minimum_size.y = 48
	row2.add_child(_path_edit)
	row2.add_child(_btn("Open", "Primary", func(): _open_file(_path_edit.text)))
	_list_box.add_child(row2)
	var dir := _import_dir()
	var any := false
	for fn in DirAccess.get_files_at(dir):
		if fn.ends_with(".wear"):
			any = true
			_list_box.add_child(_btn("Open %s" % fn, "Ghost", func(): _open_file(dir.path_join(fn))))
	if not any: _list_box.add_child(UIKit.muted("Files placed in %s also show up here." % ProjectSettings.globalize_path(dir), 15))

func _import_dir() -> String:
	var d := _share.store.root().path_join("import")
	DirAccess.make_dir_recursive_absolute(d)
	return d

func _open_file(path: String) -> void:
	var p := path.strip_edges()
	if p.begins_with("file://"): p = p.trim_prefix("file://")
	if not FileAccess.file_exists(p): _say("No file at that path.", true); return
	var f := FileAccess.open(p, FileAccess.READ)
	if f == null: _say("That file cannot be read.", true); return
	if f.get_length() > ItemCodec.MAX_PACKED + 16: _say("That file is larger than %d KB, too big for an item." % (ItemCodec.MAX_PACKED / 1024), true); return
	_say("Checking the item...")
	ItemBaker.decode_async(f.get_buffer(f.get_length()), func(r: Dictionary): _stage(r, "added"))

func _check_code(text: String) -> void:
	_say("Checking the item...")
	ItemBaker.from_code_async(text, func(r: Dictionary): _stage(r, "added"))

## Shows what is in a decoded item without saving it.
func _stage(r: Dictionary, source: String) -> void:
	if not r.ok:
		_staged = {"result": r}
		selected = ""
		_say("That is not a usable item: %s." % r.reason, true)
		_mark(); return
	var e := {"id": r.id, "name": r.item.name, "point": r.item.point, "tris": r.tris, "maker_name": r.item.get("maker_name", ""), "tag": "", "tag_color": Color.WHITE,
		"signed": r.signed, "source": source, "have": true, "pinned": false, "item": r.item}
	if r.signed:
		var t := MakerKey.tag_of(r.item.maker_key)
		e.tag = t.text; e.tag_color = t.color
	_staged = {"result": r, "entry": e}
	selected = r.id   # held in memory only: nothing touches the disk before "Get this item" or "Wear"
	_say("Checked: %d triangles, fits the %s box. Nothing is saved until you press Get this item." % [r.tris, ShareCard.place_text(r.item.point)])
	_mark()

# --- the detail panel ------------------------------------------------------------------------------------------------------
func _btn(text: String, variation := "", cb := Callable()) -> Button:
	var b := UIKit.button(text, variation, cb)
	b.custom_minimum_size.y = 48
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b

func _build_detail() -> void:
	_clear(_detail_box)
	var e := _current()
	if tab == "added" and e.is_empty() and _staged.has("result") and not _staged.result.ok:
		var reason: String = _staged.result.reason
		_detail_box.add_child(UIKit.caps("Cannot use this item", BYTheme.RED.lightened(0.3)))
		var why := UIKit.label(reason.substr(0, 1).to_upper() + reason.substr(1) + ".", 20, BYTheme.RED.lightened(0.3))
		why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_detail_box.add_child(why)
		_detail_box.add_child(UIKit.muted("Nothing was saved. Items are checked for size, shape, colours and the maker's signature before you can get them."))
		return
	if e.is_empty():
		_detail_box.add_child(UIKit.caps("Pick an item" if tab not in ["settings", "reports"] else "How this works"))
		_detail_box.add_child(UIKit.muted(_intro()))
		return
	_preview.reparent(_detail_box, false)
	if e.have: _preview.show_item(e.item, _on_body, "Hidden by you. Unhide to see it." if _share.store.is_hidden(e.id) else "")
	else: _preview.show_item({}, _on_body, "Loading from the server...")
	var toggle := UIKit.hbox(6)
	for m in [[true, "On a body"], [false, "Alone"]]:
		var b := UIKit.button(m[1], "Chip", func(): _on_body = m[0]; _mark())
		b.toggle_mode = true; b.set_pressed_no_signal(_on_body == m[0]); b.custom_minimum_size.y = 44
		toggle.add_child(b)
	_detail_box.add_child(toggle)
	var title := UIKit.label(e.name, 30, BYTheme.TEXT)
	title.clip_text = true
	_detail_box.add_child(title)
	_detail_box.add_child(_maker_row(e))
	if e.have and e.item.based_on != "":
		var base := _share.store.info(e.item.based_on)
		_detail_box.add_child(UIKit.muted("Based on %s" % (base.item.name if not base.is_empty() else "another item you do not have")))
	_detail_box.add_child(UIKit.muted("%s  ·  %s triangles  ·  %s" % [ShareCard.place_text(e.point).capitalize(), str(e.tris) if e.tris > 0 else "?", _source_text(e)]))
	if tab == "added" and _staged.has("result") and _staged.result.ok:
		_detail_box.add_child(UIKit.label("Checked: this item is valid and fits.", 18, BYTheme.GREEN))
	if _reporting:
		_build_report_choices(e)
		return
	_build_actions(e)

func _intro() -> String:
	match tab:
		"builtin": return "Free items that come with the game. Tap one to see it on a body, then wear it."
		"mine": return "Items you made or got. Tap one to wear it, share it as a file or a code, or sign it with your maker name."
		"server": return "Items the host put on the shelf and items players wear right now. Anything here is free to get."
		"added": return "Check a code or a file first. You see the item and the result of the checks before you decide to keep it."
		"reports": return "Reports go only to you, the host. Players pick one of six fixed reasons; there is no free text. Blocking an item also blocks close copies of its shape. Three blocked items from one maker block that maker. Without an admin online, three players reporting an item hide it for everyone until you look (shelf items are never hidden this way)."
		"settings": return "Nothing here is needed to play. A maker key only puts your name on items you make. Hiding things changes only what you see; it never changes what other players see."
	return ""

func _source_text(e: Dictionary) -> String:
	match e.source:
		"builtin": return "built in"
		"made": return "made by you"
		"kept": return "kept"
		"added": return "from a file or code"
	return "from this server"

func _maker_row(e: Dictionary) -> Control:
	var row := UIKit.hbox(8)
	if e.signed:
		row.add_child(UIKit.label("by %s" % e.maker_name, 19, BYTheme.TEXT))
		row.add_child(ShareCard.tag_chip(e.tag, e.tag_color))
		row.add_child(UIKit.label("signed", 16, BYTheme.MUTED))
	elif e.source == "builtin": row.add_child(UIKit.label("Made for this game", 17, BYTheme.MUTED))
	else: row.add_child(UIKit.label("Unsigned: nobody vouches for who made this", 16, BYTheme.MUTED))
	return row

func _build_actions(e: Dictionary) -> void:
	var id: String = e.id
	var mine := _share.store.mine.has(id)
	var worn := id in _share.worn_ids()
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8); grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if e.have:
		grid.add_child(_btn("Try on", "", func(): _act_try(e)))
		grid.add_child(_btn("Take off" if worn else "Wear", "Primary", func(): _act_wear(e, not worn)))
		if not mine and e.source != "builtin": grid.add_child(_btn("Get this item", "Success", func(): _act_keep(e)))
		if mine: grid.add_child(_btn("Remove", "Danger", func(): _share.store.remove(id); selected = ""; _say("Removed from your items. Built-in items and items on servers are not affected.")))
		grid.add_child(_btn("Unhide" if _share.store.hidden_items.has(id) else "Hide", "", func(): _share.store.hide_item(id, not _share.store.hidden_items.has(id))))
		if e.source == "server": grid.add_child(_btn("Report", "Warn", func(): _reporting = true; _mark()))
		grid.add_child(_btn("Copy code", "", func(): _act_code(e)))
		grid.add_child(_btn("Save file", "", func(): _act_file(e)))
		if ShareHooks.open_in_forge.is_valid() and ForgeWear.is_forge(e.item.recipe):
			var own := ForgeEdit.is_mine(e.item, str(e.source))
			var fb := _btn("Edit again" if own else "Remix with credit", "", func(): _act_forge(e))
			if not ForgeEdit.may_remix(e.item, str(e.source)): fb.text = "Remix not allowed"; fb.disabled = true
			grid.add_child(fb)
		if mine and not e.signed and e.source == "made" and MakerKey.has_key() and ItemCheck.clean_name(str(Config.setting("maker_name", ""))):
			grid.add_child(_btn("Sign as maker", "", func(): _act_sign(e)))
		if e.signed and e.source != "made":
			grid.add_child(_btn("Hide this maker", "", func(): _share.store.hide_maker(e.item, true); _say("Everything by this maker is hidden for you. Undo it in Settings.")))
	_detail_box.add_child(grid)
	if worn and Net.active: _detail_box.add_child(UIKit.muted("You are wearing this. Others on this server can look at it and get a copy.", 15))
	if e.have and Net.active and _share.client != null and Game.players.size() > 1: _build_offer_row(id)
	var admin := Game.me() != null and Game.me().admin and Net.active
	if admin and e.source == "server": _build_admin_row(e)

func _build_offer_row(id: String) -> void:
	var peers: Array[int] = []
	var names: Array = []
	for p: PlayerInfo in Game.players.values():
		if p.id != Net.my_id(): peers.append(p.id); names.append(p.name)
	if peers.is_empty(): return
	var row := UIKit.hbox(6)
	var opt := UIKit.option(names)
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt.custom_minimum_size.y = 48
	row.add_child(opt)
	row.add_child(_btn("Offer", "", func(): _share.client.offer(id, peers[opt.selected]); _say("Offered to %s. They can accept or ignore it." % names[opt.selected])))
	_detail_box.add_child(row)

func _build_admin_row(e: Dictionary) -> void:
	_detail_box.add_child(UIKit.caps("Host"))
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 8); g.add_theme_constant_override("v_separation", 8)
	g.add_child(_btn("Unpin from shelf" if e.pinned else "Pin to shelf", "", func(): _share.client.pin(e.id, not e.pinned); _later_refresh()))
	g.add_child(_btn("Block item", "Danger", func(): _share.client.mod(ShareServer.A_BLOCK_ITEM, e.id); selected = ""; _later_refresh()))
	if e.signed:
		g.add_child(_btn("Trust maker", "", func(): _share.client.mod(ShareServer.A_TRUST_MAKER, e.id); _say("This maker's items are allowed on the shelf level.")))
		g.add_child(_btn("Block maker", "Danger", func(): _share.client.mod(ShareServer.A_BLOCK_MAKER, e.id); _later_refresh()))
	_detail_box.add_child(g)

func _later_refresh() -> void:
	await get_tree().create_timer(0.6).timeout
	_ensure_server_view()
	_mark()

func _build_report_choices(e: Dictionary) -> void:
	_detail_box.add_child(UIKit.caps("Report to the host"))
	_detail_box.add_child(UIKit.muted("Only the host of this server sees your report. The item is hidden for you at once.", 16))
	for i in range(1, 7):
		_detail_box.add_child(_btn(REASON_TEXT[i], "", func(): _share.client.report(e.id, 0, i); _reporting = false; _say("Report sent to the host."); _mark()))
	_detail_box.add_child(_btn("Cancel", "Ghost", func(): _reporting = false; _mark()))

# --- actions ---------------------------------------------------------------------------------------------------------------------
func _act_try(e: Dictionary) -> void:
	_on_body = true
	if ShareHooks.try_on.is_valid():
		ShareHooks.try_on.call(e.item)
		_say("On your character in the wardrobe mirror.")
	else: _say("Shown on the mannequin. The wardrobe mirror shows it on your own character.")
	_mark()

func _act_wear(e: Dictionary, on: bool) -> void:
	if on and not _share.store.has_item(e.id):
		var k := _share.store.keep(ItemCodec.from_variant(e.item), "added")
		if not k.ok: _say("Could not wear it: %s." % k.reason, true); return
	_share.set_worn(e.id, on)
	_say("Wearing %s." % e.name if on else "Took off %s." % e.name)

func _act_forge(e: Dictionary) -> void:
	var why: String = await ShareHooks.open_in_forge.call(e.item, str(e.source))
	_say(why if why != "" else "On the bench in the Forge.", why != "")
	if why == "" and visible: close_screen()

func _act_keep(e: Dictionary) -> void:
	var r := ItemCodec.from_variant(e.item)
	var k := _share.store.keep(r, "added" if e.source == "added" else "kept")
	_say("Got %s. It is in Mine." % e.name if k.ok else "Could not keep it: %s." % k.reason, not k.ok)

func _act_code(e: Dictionary) -> void:
	var code := ItemCodec.to_code(e.item)
	if code == "":
		_say("This item is too large for a code. Save it as a file.", true)
		return
	DisplayServer.clipboard_set(code)
	var advice := "That is long for a chat message; a file is easier to send." if code.length() > ItemCodec.CODE_ADVISE else "Paste it in the Added tab on any copy of the game."
	_say("Code copied (%d characters). %s" % [code.length(), advice])

func _act_file(e: Dictionary) -> void:
	var path := _share.store.export_file(e.item)
	if path == "": _say("Could not write the file.", true); return
	_say("Saved to %s" % ProjectSettings.globalize_path(path))

func _act_sign(e: Dictionary) -> void:
	var signed := MakerKey.sign_item(e.item, str(Config.setting("maker_name", "")))
	var r := ItemCodec.from_variant(signed)
	if not r.ok:
		_say("Could not sign: %s." % r.reason, true)
		return
	_share.store.replace(r)
	_say("Signed. Copies of this item now carry your maker name.")

# --- reports and settings ---------------------------------------------------------------------------------------------------
func _build_reports() -> void:
	_list_box.add_child(UIKit.caps("Reports from players (only you can see these)"))
	var pol := Looks.policy()
	_list_box.add_child(UIKit.muted("Custom looks on this server: %s. %s" % [pol.level, Looks.describe(pol.level)]))
	var row := UIKit.hbox(8)
	row.add_child(_btn("Export lists", "", func(): _share.client.mod(ShareServer.A_EXPORT)))
	row.add_child(_btn("Import lists", "", func(): _share.client.mod(ShareServer.A_IMPORT)))
	_list_box.add_child(row)
	if _share.client == null or _share.client.queue.is_empty():
		_list_box.add_child(UIKit.muted("No open reports."))
		return
	for q: Dictionary in _share.client.queue:
		var r := UIKit.panel("Row")
		var v := UIKit.vbox(6)
		r.add_child(v)
		var reasons: PackedStringArray = []
		for i in range(1, 7): if q.mask & (1 << i): reasons.append(REASON_TEXT[i])
		var t := UIKit.hbox(8)
		t.add_child(UIKit.label(q.name, 22, BYTheme.TEXT))
		if q.tag != "": t.add_child(UIKit.label(q.tag, 16, BYTheme.MUTED, "Caps"))
		t.add_child(UIKit.spacer())
		t.add_child(UIKit.label("%d report%s" % [q.count, "" if q.count == 1 else "s"], 18, BYTheme.AMBER))
		v.add_child(t)
		var wearer := "  ·  worn by %s" % q.wearer if q.wearer != "" else ""
		v.add_child(UIKit.muted("%s%s" % [", ".join(reasons), wearer], 16))
		var b := UIKit.hbox(8)
		b.add_child(_btn("Block item", "Danger", func(): _share.client.mod(ShareServer.A_BLOCK_ITEM, q.id)))
		b.add_child(_btn("Block maker", "Danger", func(): _share.client.mod(ShareServer.A_BLOCK_MAKER, q.id)))
		b.add_child(_btn("Dismiss", "", func(): _share.client.mod(ShareServer.A_DISMISS, q.id)))
		b.add_child(_btn("Trust maker", "", func(): _share.client.mod(ShareServer.A_TRUST_MAKER, q.id)))
		v.add_child(b)
		_list_box.add_child(r)
	_build_players_box()

## Players on this server, each with a button that gives back custom looks the server switched off (after three blocked items or for a day).
func _build_players_box() -> void:
	var others: Array[PlayerInfo] = []
	for p: PlayerInfo in Game.players.values(): if p.id != Net.my_id(): others.append(p)
	if others.is_empty(): return
	_list_box.add_child(UIKit.caps("Players: allow custom looks again"))
	_list_box.add_child(UIKit.muted("A player who offers three blocked items is put on built-in looks for a day. Tap to allow theirs again at once.", 15))
	for p in others:
		_list_box.add_child(_btn("Allow %s" % p.name, "Ghost", func(): _share.client.mod(ShareServer.A_UNRESTRICT, "", p.id); _say("Asked the server to allow %s's looks." % p.name)))

func _build_settings() -> void:
	_list_box.add_child(UIKit.caps("Maker key"))
	_list_box.add_child(UIKit.muted("An optional key that signs the items you make with your maker name, so copies carry it. It is separate from your player identity and is never needed to play. Anyone can copy a signed item; the signature only says who made it."))
	if MakerKey.has_key():
		var t := MakerKey.tag_of(MakerKey.public_b64())
		var row := UIKit.hbox(8)
		row.add_child(UIKit.label("Your maker tag", 20, BYTheme.TEXT))
		row.add_child(ShareCard.tag_chip(t.text, t.color))
		_list_box.add_child(row)
		_maker_name_edit = UIKit.line_edit("Maker name (letters, digits, spaces)", str(Config.setting("maker_name", "")), 24)
		_maker_name_edit.text_changed.connect(func(x: String): if ItemCheck.clean_name(x): Config.set_setting("maker_name", x))
		_list_box.add_child(_maker_name_edit)
		_list_box.add_child(_btn("Forget my maker key", "Danger", func(): MakerKey.delete_key(); _say("Maker key deleted. Items you signed keep their signature."); _mark()))
	elif _share.creating_key(): _list_box.add_child(UIKit.muted("Making your key..."))
	else: _list_box.add_child(_btn("Create a maker key", "Primary", func(): _share.create_maker_key(); _say("Making a key, this takes a moment."); _mark()))
	_list_box.add_child(UIKit.caps("Other players' items"))
	var show := UIKit.option(["Show everyone's custom looks", "Show nobody's: built-in looks only"], 0 if ItemStore.show_custom() == "everyone" else 1)
	show.custom_minimum_size.y = 48
	show.item_selected.connect(func(i: int): Config.set_setting("looks_show", "everyone" if i == 0 else "nobody"))
	_list_box.add_child(show)
	var offers := UIKit.option(["Anyone can offer me items", "Nobody can offer me items"], 0 if ItemStore.accept_offers() == "everyone" else 1)
	offers.custom_minimum_size.y = 48
	offers.item_selected.connect(func(i: int): Config.set_setting("looks_offers", "everyone" if i == 0 else "nobody"))
	_list_box.add_child(offers)
	var hidden_n := _share.store.hidden_items.size()
	var hm := _share.store.hidden_makers.size()
	_list_box.add_child(UIKit.muted("Hidden by you: %d item%s and %d maker%s." % [hidden_n, "" if hidden_n == 1 else "s", hm, "" if hm == 1 else "s"]))
	if hidden_n + hm > 0:
		_list_box.add_child(_btn("Unhide everything", "", func(): _share.store.unhide_all()))
	_list_box.add_child(UIKit.caps("Files"))
	_list_box.add_child(_btn("Show my saved items folder", "", func(): OS.shell_show_in_file_manager(ProjectSettings.globalize_path(_share.store.root()))))

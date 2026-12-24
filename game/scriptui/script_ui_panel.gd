class_name ScriptUiPanel
extends PanelContainer
## Script UI, client side: one panel of one chip, built from the game's own parts (UIKit, BYTheme) so interface size, the palette and reduced
## motion apply by themselves. It always has a header the script cannot change: a chip mark, SCRIPT, the title and "by <who uploaded the code>".
## Elements stack top to bottom in the order the server sends them; there is no position, size, layer or font to choose.
## The server sends a whole panel when its layout changed (then the panel is rebuilt, keeping the focus) and otherwise only changed fields.
signal pressed(panel: ScriptUiPanel, key: String, index: int)   ## a button (index 0) or a list row (1 to n) was pressed
signal close_pressed(panel: ScriptUiPanel)

const TEXT_SIZES := {"small": 15, "normal": 19, "large": 26}
const BLUE := Color("7fa6c9")
const PRESS_LOCK := 0.5      ## a pressed button goes again after this many seconds (a click the server dropped must not look dead)
const LIST_ROOM := 220.0     ## a clickable list scrolls above this height

## The small mark in front of SCRIPT: a chip with pins. Drawn, so it needs no picture and looks the same on every platform.
class ChipMark extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(16, 16)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
	func _draw() -> void:
		var c := BYTheme.AMBER
		draw_rect(Rect2(3, 3, 10, 10), c, false, 1.5)
		for i in 3:
			var o := 5.0 + i * 3.0
			draw_line(Vector2(o, 0), Vector2(o, 3), c, 1.0); draw_line(Vector2(o, 13), Vector2(o, 16), c, 1.0)
			draw_line(Vector2(0, o), Vector2(3, o), c, 1.0); draw_line(Vector2(13, o), Vector2(16, o), c, 1.0)

## A bar: a dark track, a fill, optional text on it. The fill eases toward its target (not with reduced motion).
class Bar extends Control:
	var target := 0.0
	var shown := 0.0
	var over := 0.25
	var color := BYTheme.AMBER
	var text := ""
	func _init() -> void:
		custom_minimum_size = Vector2(60, 16)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func step(dt: float) -> void:
		var s := Motion.ease_to(shown, target, dt, maxf(over, 0.05))
		if not is_equal_approx(s, shown): shown = s; queue_redraw()
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(BYTheme.INK, 0.9))
		var w := (size.x - 2.0) * clampf(shown, 0.0, 1.0)
		if w > 0.0: draw_rect(Rect2(1, 1, w, size.y - 2.0), color)
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.14), false, 1.0)
		if text != "":
			var f := get_theme_default_font()
			var fs := 13
			var tw := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_string(f, Vector2(maxf(2.0, (size.x - tw) / 2.0), size.y / 2.0 + fs * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, size.x, fs, Color.WHITE)

var pid := 0
var id := ""
var version := 0
var kind := "hud"
var slot := "right"
var title := ""
var author := ""
var priority := 5          ## head "priority" (0 to 9): who stays when more than SuiMsg.PANELS_ON_SCREEN hud panels want to show
var arrived := 0           ## the order panels came in (the view counts): of equal priority the older stays
var akey := ""             ## the key the server gave for this author (head "akey"): what the pause menu hides by
var _head_author: Label
var _script_l: Label
var _sep: HSeparator
var at: Array = []            ## a world panel: [prop id] or [x, y, z] (the server says where it hangs)
var range_m := 20.0           ## a world panel: how far away it shows
var _head_title: Label
var _close: Button
var _body: VBoxContainer
var _els := {}                ## key -> {type, value, opts, node, aux}
var _order: Array[String] = []
var _sig := ""
var _guard_until := 0
var _locked := {}             ## key -> msec when a pressed button goes again
var _rows_of := {}            ## list key -> Array of row Buttons

func _init() -> void:
	theme_type_variation = "Hud"
	mouse_filter = Control.MOUSE_FILTER_PASS
	var v := UIKit.vbox(4)
	add_child(v)
	var top := UIKit.hbox(6)
	top.add_child(ChipMark.new())
	_script_l = UIKit.caps("SCRIPT", BYTheme.AMBER)
	_script_l.add_theme_font_size_override("font_size", 13)
	top.add_child(_script_l)
	_head_author = UIKit.label("", 13, BYTheme.MUTED)
	_head_author.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_head_author.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_head_author.clip_text = true
	_head_author.custom_minimum_size.x = 48
	_head_author.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	top.add_child(_head_author)
	_close = UIKit.button("Close", "Ghost", func() -> void: close_pressed.emit(self))
	_close.focus_mode = Control.FOCUS_ALL
	_close.visible = false
	top.add_child(_close)
	v.add_child(top)
	_head_title = UIKit.label("", 18, BYTheme.TEXT, "Label")
	_head_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_head_title.custom_minimum_size.x = 40
	v.add_child(_head_title)
	_sep = HSeparator.new()
	v.add_child(_sep)
	_body = UIKit.vbox(4)
	v.add_child(_body)

# --- what the server says -------------------------------------------------------------------------------------------------
## A whole panel: [key, type, value, opts] per element.
func apply_full(ver: int, head: Dictionary, elems: Array) -> void:
	version = ver
	kind = str(head.get("kind", "hud")); slot = str(head.get("slot", "right"))
	title = str(head.get("title", "")); author = str(head.get("author", "unknown")); akey = str(head.get("akey", author)); priority = int(head.get("priority", 5))
	_head_title.text = title
	_head_author.text = "by " + author
	_close.visible = kind == "window"
	if kind == "world":   # a sign in the world: the chip mark and the title, the author's name when you stand near (set_near); it takes no clicks
		at = head.get("at", []); range_m = float(head.get("range", 20.0))
		_script_l.visible = false
		custom_minimum_size.x = 170.0
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_head_author.visible = false
	else:
		_script_l.visible = true; _head_author.visible = true; custom_minimum_size.x = 0.0
	if kind == "window":   # a window is opaque and has an amber edge: nothing shows through it, and it looks like nothing else on the screen
		add_theme_stylebox_override("panel", BYTheme.box(Color(BYTheme.BG, 1.0), 3, 1, Color(BYTheme.AMBER, 0.55), Vector4(14, 8, 14, 10)))
	else: remove_theme_stylebox_override("panel")
	var sig := kind + "|"
	for e: Array in elems: sig += "%s:%s:%s;" % [e[0], e[1], "c" if (e[3] as Dictionary).get("click", false) else ""]
	if sig != _sig:
		_rebuild(elems)
		_sig = sig
	else:
		for e: Array in elems: _set_all(str(e[0]), e[2], e[3])

## [key, field, value] changes. A change that belongs to another version is stale (the layout moved on) and is ignored.
func apply_set(ver: int, changes: Array) -> void:
	if ver != version: return
	var touched := {}
	for ch: Array in changes:
		var key := str(ch[0])
		if not _els.has(key): continue
		var e: Dictionary = _els[key]
		if ch[1] == "value": e.value = ch[2]
		elif ch[2] == null: (e.opts as Dictionary).erase(ch[1])
		else: e.opts[ch[1]] = ch[2]
		touched[key] = true
	for key: String in touched: _refresh(key)

func _set_all(key: String, value: Variant, opts: Dictionary) -> void:
	if not _els.has(key): return
	_els[key].value = value
	_els[key].opts = opts
	_refresh(key)

# --- building ------------------------------------------------------------------------------------------------------------
func _rebuild(elems: Array) -> void:
	var focus_key := ""
	var fo := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if fo != null and is_ancestor_of(fo): focus_key = str(fo.get_meta("key", ""))
	for c in _body.get_children(): _body.remove_child(c); c.queue_free()
	_els.clear(); _order.clear(); _rows_of.clear()
	var group: HBoxContainer = null
	for e: Array in elems:
		var key := str(e[0]); var type := str(e[1]); var opts: Dictionary = e[3]
		var node := _make(key, type, opts)
		_els[key] = {"type": type, "value": e[2], "opts": opts, "node": node, "aux": {}}
		_order.append(key)
		if type == "button":
			if group == null or group.get_child_count() >= SuiMsg.BUTTON_ROW:
				group = UIKit.hbox(6); _body.add_child(group)
			node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			group.add_child(node)
		else:
			group = null
			_body.add_child(node)
	for key: String in _order: _refresh(key)
	if focus_key != "" and _els.has(focus_key) and _els[focus_key].node is Control:
		(_els[focus_key].node as Control).grab_focus.call_deferred()

func _make(key: String, type: String, opts: Dictionary) -> Control:
	match type:
		"text":
			var box := UIKit.hbox(6); box.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var l := _label(18, BYTheme.TEXT); l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var r := _label(18, BYTheme.TEXT); r.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; r.autowrap_mode = TextServer.AUTOWRAP_OFF
			box.add_child(l); box.add_child(r)
			return box
		"bar":
			var v := UIKit.vbox(2); v.mouse_filter = Control.MOUSE_FILTER_IGNORE
			v.add_child(_label(14, BYTheme.MUTED)); v.add_child(Bar.new())
			return v
		"timer":
			var h := UIKit.hbox(10); h.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var n := _label(17, BYTheme.MUTED); n.size_flags_horizontal = Control.SIZE_EXPAND_FILL; n.autowrap_mode = TextServer.AUTOWRAP_OFF; n.clip_text = true
			var t := UIKit.label("", 34, BYTheme.AMBER, "Display"); t.mouse_filter = Control.MOUSE_FILTER_IGNORE; t.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			h.add_child(n); h.add_child(t)
			return h
		"icon":
			var h := UIKit.hbox(8); h.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var slot_c := Control.new(); slot_c.custom_minimum_size = Vector2(24, 24); slot_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var it := _label(18, BYTheme.TEXT); it.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(slot_c); h.add_child(it)
			return h
		"button":
			var style := str(opts.get("style", "normal"))
			var b := UIKit.button("", {"primary": "Primary", "danger": "Danger"}.get(style, ""), func() -> void: _press(key, 0))
			b.focus_mode = Control.FOCUS_ALL
			b.set_meta("key", key)
			b.clip_text = true
			return b
		"list":
			var v := UIKit.vbox(2); v.mouse_filter = Control.MOUSE_FILTER_IGNORE
			return v
	return Control.new()

func _label(size: int, color: Color) -> Label:
	var l := UIKit.label("", size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 30
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func color_of(name: String, def := BYTheme.TEXT) -> Color:
	match name:
		"white": return BYTheme.TEXT
		"muted": return BYTheme.MUTED
		"amber": return BYTheme.AMBER
		"green": return BYTheme.GREEN
		"red": return BYTheme.RED
		"blue": return BLUE
		"team1": return Palette.team(1)
		"team2": return Palette.team(2)
	return def

# --- updating one element -----------------------------------------------------------------------------------------------------
func _refresh(key: String) -> void:
	var e: Dictionary = _els[key]
	var node: Control = e.node
	var o: Dictionary = e.opts
	node.visible = bool(o.get("visible", true))
	match e.type:
		"text":
			var l: Label = node.get_child(0); var r: Label = node.get_child(1)
			var txt := str(e.value)
			node.visible = node.visible and (txt != "" or str(o.get("right", "")) != "")
			l.text = txt; r.text = str(o.get("right", ""))
			r.visible = r.text != ""
			var fs: int = TEXT_SIZES.get(str(o.get("size", "normal")), 19)
			var col := color_of(str(o.get("color", "white")))
			for x: Label in [l, r]: x.add_theme_font_size_override("font_size", fs); x.add_theme_color_override("font_color", col)
		"bar":
			var cap: Label = node.get_child(0); var bar: Bar = node.get_child(1)
			cap.text = str(o.get("label", "")); cap.visible = cap.text != ""
			bar.target = clampf(float(e.value), 0.0, 1.0)
			bar.over = float(o.get("over", 0.25))
			bar.color = color_of(str(o.get("color", "amber")), BYTheme.AMBER)
			bar.text = str(o.get("text", ""))
			if not e.aux.get("seen", false) or not is_inside_tree() or Motion.calm(): bar.shown = bar.target   # a bar that appears starts at its value, it only eases afterwards
			e.aux["seen"] = true
			bar.queue_redraw()
		"timer":
			e.aux["base"] = Time.get_ticks_msec(); e.aux["secs"] = float(e.value)
			(node.get_child(0) as Label).text = str(o.get("label", ""))
			_tick_timer(key)
		"icon":
			var holder: Control = node.get_child(0)
			var name := str(e.value)
			if e.aux.get("name") != name:
				e.aux["name"] = name
				for c in holder.get_children(): holder.remove_child(c); c.queue_free()
				var ic := _icon(name, color_of(str(o.get("color", "white"))))
				if ic != null: holder.add_child(ic)
			(node.get_child(1) as Label).text = str(o.get("text", ""))
		"button":
			var b: Button = node
			b.text = str(e.value)
			var on := bool(o.get("enabled", true)) and float(_locked.get(key, 0)) <= Time.get_ticks_msec()
			b.disabled = not on
		"list":
			_refresh_list(key)

func _tick_timer(key: String) -> void:
	var e: Dictionary = _els[key]
	var past := (Time.get_ticks_msec() - int(e.aux.get("base", 0))) / 1000.0
	var up := bool(e.opts.get("up", false))
	var left := float(e.aux.get("secs", 0.0)) + past if up else maxf(0.0, float(e.aux.get("secs", 0.0)) - past)
	var t: Label = (e.node as Control).get_child(1)
	t.text = UIKit.time_text(left) if up or left >= 10.0 else "%.1f" % left
	t.add_theme_color_override("font_color", BYTheme.RED if (not up and left < 10.0) else color_of(str(e.opts.get("color", "amber")), BYTheme.AMBER))

func _icon(name: String, col: Color) -> Control:
	var marks := ["usable", "danger", "goal", "unbreakable", "teammate"]
	if name in marks: return Marks.icon(marks.find(name), 24)
	var tex: Texture2D = Palette.texture(name)
	var tint := col
	if tex == null:
		tex = UIKit.item_texture(name)
		tint = Color.WHITE
	if tex == null: return Marks.icon(Marks.Kind.USABLE, 24, false)
	var t := TextureRect.new()
	t.texture = tex; t.custom_minimum_size = Vector2(24, 24); t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; t.modulate = tint; t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t

func _refresh_list(key: String) -> void:
	var e: Dictionary = _els[key]
	var host: VBoxContainer = e.node
	var rows: Array = e.value if e.value is Array else []
	var click: bool = bool(e.opts.get("click", false))
	var enabled := bool(e.opts.get("enabled", true))
	var sel := int(e.opts.get("selected", 0))
	var sig := "%d|%s" % [rows.size(), "\n".join(PackedStringArray(rows.map(func(x: Variant) -> String: return str(x))))]
	if e.aux.get("sig") != sig or e.aux.get("host") == null:
		e.aux["sig"] = sig
		for c in host.get_children(): host.remove_child(c); c.queue_free()
		_rows_of[key] = []
		var list_box: VBoxContainer = host
		var scroll: ScrollContainer = null
		if click and rows.size() > 6:
			scroll = ScrollContainer.new(); scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			scroll.custom_minimum_size.y = LIST_ROOM; scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			list_box = UIKit.vbox(2); list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			scroll.add_child(list_box); host.add_child(scroll)
		for i in rows.size():
			var idx := i + 1
			if click:
				var b := UIKit.button(str(rows[i]), "", func() -> void: _press(key, idx))
				b.focus_mode = Control.FOCUS_ALL; b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.clip_text = true; b.add_theme_font_size_override("font_size", 18)
				b.set_meta("key", key)
				list_box.add_child(b); (_rows_of[key] as Array).append(b)
			else:
				var l := _label(17, BYTheme.TEXT); l.text = str(rows[i]); list_box.add_child(l)
		e.aux["host"] = true
	if click:
		for i in (_rows_of.get(key, []) as Array).size():
			var b: Button = _rows_of[key][i]
			b.disabled = not enabled
			b.modulate = Color(1, 0.85, 0.5) if i + 1 == sel else Color.WHITE

# --- input ---------------------------------------------------------------------------------------------------------------
## Buttons ignore presses for a moment after a window opens: a chip can open one while somebody shoots.
func guard(seconds: float) -> void: _guard_until = Time.get_ticks_msec() + int(seconds * 1000.0)

func _press(key: String, index: int) -> void:
	if Time.get_ticks_msec() < _guard_until: return
	if float(_locked.get(key, 0)) > Time.get_ticks_msec(): return
	_locked[key] = Time.get_ticks_msec() + int(PRESS_LOCK * 1000.0)   # the press shows at once, and the button goes again after half a second
	if _els.has(key) and _els[key].type == "button": (_els[key].node as Button).disabled = true
	pressed.emit(self, key, index)

## A world panel names its author only to somebody standing near it.
func set_near(on: bool) -> void:
	if kind == "world": _head_author.visible = on

func has_content() -> bool:
	if kind == "window": return true
	for key: String in _order:
		if (_els[key].node as Control).visible: return true
	return false

func _process(dt: float) -> void:
	var now := Time.get_ticks_msec()
	for key: String in _order:
		var e: Dictionary = _els[key]
		match e.type:
			"timer": if (e.node as Control).visible: _tick_timer(key)
			"bar": (e.node.get_child(1) as Bar).step(dt)
			"button":
				if _locked.has(key) and float(_locked[key]) <= now:
					_locked.erase(key); _refresh(key)
	if kind == "hud": visible = has_content() and not bool(get_meta("script_over", false)) and not bool(get_meta("script_waits", false))

## The first thing a keyboard player should be on: the first button or row, else Close.
func focus_first() -> void:
	if kind == "window" and id.begins_with("_"):   # a question the chip asked (ui.confirm, ui.choose): the player did not open it, so a jump or an Enter in passing must not answer it. Close is "no"; Tab or an arrow key goes on to the answers
		_close.grab_focus(); return
	for key: String in _order:
		var e: Dictionary = _els[key]
		if e.type == "button" and not (e.node as Button).disabled: (e.node as Button).grab_focus(); return
		if e.type == "list" and not (_rows_of.get(key, []) as Array).is_empty():
			var b: Button = _rows_of[key][0]
			if not b.disabled: b.grab_focus(); return
	_close.grab_focus()

## When the focused thing went away or is disabled, focus moves on to the next one, else to Close.
func keep_focus() -> void:
	var fo := get_viewport().gui_get_focus_owner()
	if fo != null and is_ancestor_of(fo) and fo.is_visible_in_tree() and not (fo is BaseButton and (fo as BaseButton).disabled): return
	focus_first()

func close_button() -> Button: return _close

func element_text(key: String) -> String:
	return str(_els[key].value) if _els.has(key) else ""

func element_node(key: String) -> Control:
	return _els[key].node if _els.has(key) else null

func keys() -> Array: return _order.duplicate()

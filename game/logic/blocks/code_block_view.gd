class_name CodeBlockView
extends Control
## The program as blocks (steps 2 to 4 of docs/plans/BLOCK_CODING.md). It draws its rows itself, so a long program stays cheap
## and the layout follows the interface size. It never changes the text: every change is asked of the editor through `act`
## (op, a, b) -> "" or a sentence saying why not, and the editor puts the new text back and reads it again. Rows come from BlockRows.
## Keys: Up / Down / PageUp / PageDown / Home / End move the selection, Esc closes the editor, Ctrl+Enter uploads, Ctrl+B switches the view.
## With editing on: Enter or F2 or a click on a field edits it, Delete removes, Ctrl+D duplicates, Alt+Up / Alt+Down move the block,
## Ctrl+Z / Ctrl+Y undo and redo, Ctrl+C / X / V copy, cut and paste a block, Insert or any letter opens the block list.
signal selected(line_from: int, line_to: int)
signal close_requested
signal upload_requested
signal switch_requested
signal read_anyway
signal palette_requested(prefill: String)
const PAD := 12.0
const INDENT := 22.0
const ROW_MIN := 32.0
const ROW_GAP := 4.0
const FOOT_H := 12.0
const ICON := 16.0
const NOTE_H := 30.0
const GUTTER := 28.0   ## room at the right of every row for the hint mark
const GROUP_COL := {
	"event": Color("7f9fc8"), "control": Color("a493c9"), "data": Color("6bb0a6"), "action": Color("93b878"), "func": Color("c49a74"),
	"flow": Color("c47f78"), "note": Color("8d9096"), "text": Color("c47f78"), "ports": Color("7f9fc8")}
const LABEL_SIZE := 15
const FIELD_SIZE := 14
const HINT_SIZE := 12
const NOTE_SIZE := 15
static var _mono: Font
static var _boxes := {}

var model: BlockRows
var note := ""                 ## a line at the bottom (what to do to change the program)
var big_length := 0            ## > 0: the program is long and is only read on request
var trim_notes := false        ## view Both: a comment behind a line that does not fit on the line is left out (the text pane beside it has it)
var editable := false          ## the owner may change the program
var act := Callable()          ## (op: String, a: Variant, b: Variant) -> String; "" when it worked, else why not
var selected_row := -1
var scroll := 0.0
var _bar: VScrollBar
var _read_btn: Button
var _lay: Array = []
var _lay_cache := {}           ## row layout by what the layout depends on (type, depth, items, width): an edit changes few rows, the rest is not measured again
var _ys := PackedFloat32Array()
var _hs := PackedFloat32Array()
var _total := 0.0
var _lay_w := -1.0
var _f_label: Font
var _f_body: Font
var _ed: TextEdit
var _ed_row := -1
var _ed_item := -1
var _note_err := ""
var _row_hints := {}
var _press := Vector2.ZERO
var _press_row := -1
var _drag_on := false
var _drop_row := -1
var _drop_half := 0

static func mono_font() -> Font:
	if _mono == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Cascadia Mono", "Consolas", "Courier New", "monospace"])
		_mono = f
	return _mono

static func _box(key: String, bg: Color, border := Color.TRANSPARENT, bw := 0, radius := 3) -> StyleBoxFlat:
	var k := "%s%s%s%d%d" % [key, bg.to_html(), border.to_html(), bw, radius]   # the fill belongs in the key, or the first colour drawn is used for every block
	if _boxes.has(k): return _boxes[k]
	var s := StyleBoxFlat.new()
	s.bg_color = bg; s.border_color = border
	s.set_border_width_all(bw); s.set_corner_radius_all(radius); s.anti_aliasing = true
	_boxes[k] = s
	return s

func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	clip_contents = true
	custom_minimum_size = Vector2(240, 120)
	_f_label = BYTheme.font(BYTheme.FONT_COND_BOLD, 1)
	_f_body = BYTheme.font(BYTheme.FONT_BODY)
	_bar = VScrollBar.new()
	_bar.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	_bar.value_changed.connect(func(v: float): scroll = v; queue_redraw())
	add_child(_bar)
	_read_btn = Button.new(); _read_btn.text = "Read it into blocks"; _read_btn.visible = false; _read_btn.focus_mode = Control.FOCUS_NONE
	_read_btn.pressed.connect(func(): read_anyway.emit())
	add_child(_read_btn)
	resized.connect(_on_resized)
	_ed = TextEdit.new()
	_ed.visible = false
	_ed.scroll_fit_content_height = true
	_ed.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_ed.add_theme_font_override("font", mono_font())
	_ed.add_theme_font_size_override("font_size", FIELD_SIZE)
	var edbox := _box("ed", BYTheme.INK, BYTheme.AMBER, 2)
	edbox.content_margin_left = 6; edbox.content_margin_right = 6; edbox.content_margin_top = 2; edbox.content_margin_bottom = 2
	_ed.add_theme_stylebox_override("normal", edbox)
	_ed.add_theme_stylebox_override("focus", edbox)
	_ed.add_theme_color_override("font_color", BYTheme.TEXT)
	_ed.add_theme_color_override("caret_color", BYTheme.AMBER)
	_ed.add_theme_color_override("selection_color", Color(BYTheme.AMBER, 0.30))
	_ed.gui_input.connect(_on_ed_input)
	_ed.focus_exited.connect(_on_ed_blur)
	add_child(_ed)

# --- content ---
func set_model(m: BlockRows, select_line := -1) -> void:
	# an open field is only given up when the program under it changed: reading the same text again must not lose what is being typed
	var same_text := _ed_row >= 0 and model != null and m != null and model.source_text() == m.source_text()
	if not same_text: _cancel_edit()
	_row_hints.clear()
	var keep := -1
	if selected_row >= 0 and model != null and selected_row < model.rows.size(): keep = int(model.rows[selected_row].line)
	model = m
	big_length = 0
	selected_row = -1
	if select_line > 0: keep = select_line
	if keep >= 0 and m != null:
		for i in m.rows.size():
			if m.rows[i].line == keep and m.rows[i].type in ["block", "comment", "lua", "ports"]: selected_row = i; break
		if selected_row < 0:
			for i in m.rows.size():
				if m.rows[i].line >= keep and m.rows[i].type != "foot": selected_row = i; break
	_relayout()
	if selected_row >= 0: ensure_visible(selected_row)

## The row (index) of the first block that starts on this line, or -1.
func row_of_line(line: int) -> int:
	if model == null: return -1
	for i in model.rows.size():
		if model.rows[i].line == line and model.rows[i].type in ["block", "comment", "lua", "ports"]: return i
	return -1

## Hints: [{id, line, text}]. Rows with a hint get a mark and the text as tooltip. The rows are indexed by line once, and at most
## BlockHints.MAX hints are placed, so a program with thousands of them costs no more than one with fifty.
func set_hints(list: Array) -> void:
	_row_hints.clear()
	if model != null and not list.is_empty():
		var first := {}
		for i in model.rows.size():
			var r: Dictionary = model.rows[i]
			if r.type in ["foot", "empty", "sub"]: continue
			if not first.has(r.line): first[r.line] = i
		for k in mini(list.size(), BlockHints.MAX):
			var h: Dictionary = list[k]
			var best := int(first.get(h.line, -1))
			if best < 0:
				var span := 1 << 30
				for i in model.rows.size():
					var r: Dictionary = model.rows[i]
					if r.type in ["foot", "empty", "sub"]: continue
					if r.line <= h.line and h.line <= r.end_line and r.end_line - r.line < span: best = i; span = r.end_line - r.line
			if best >= 0: _row_hints[best] = (_row_hints[best] + "\n" if _row_hints.has(best) else "") + str(h.text)
	queue_redraw()

func _get_tooltip(at_position: Vector2) -> String:
	if model == null: return ""
	var i := _row_at(at_position.y + scroll)
	if i < model.rows.size() and _ys[i] <= at_position.y + scroll and _row_hints.has(i): return _row_hints[i]
	return ""

func set_big(length: int) -> void:
	big_length = length
	model = null
	selected_row = -1
	_relayout()

func set_note(t: String) -> void:
	note = t
	_relayout()

func _on_resized() -> void:
	if absf(size.x - _lay_w) > 0.5: _relayout()
	else: _update_bar()
	queue_redraw()

func _note_text() -> String:
	return _note_err if _note_err != "" else note

func _set_note_err(t: String) -> void:
	var had := _note_err != ""
	_note_err = t
	if had != (t != ""): _update_bar()
	queue_redraw()

func _view_h() -> float:
	return size.y - (NOTE_H if _note_text() != "" else 0.0)

func _update_bar() -> void:
	_bar.max_value = maxf(_total + PAD, 1.0)
	_bar.page = maxf(_view_h(), 1.0)
	scroll = clampf(scroll, 0.0, maxf(0.0, _total + PAD - _view_h()))
	_bar.set_value_no_signal(scroll)
	_bar.visible = _total + PAD > _view_h()
	_bar.offset_bottom = -(NOTE_H if _note_text() != "" else 0.0)

func set_trim_notes(on: bool) -> void:
	if trim_notes == on: return
	trim_notes = on
	_relayout()

# --- layout ---
func _relayout() -> void:
	_lay.clear(); _ys.clear(); _hs.clear()
	_lay_w = size.x
	_total = PAD
	_read_btn.visible = big_length > 0
	if model != null and size.x > 40.0:
		var w := size.x - 16.0
		var y := PAD
		if _lay_cache.size() > 8000: _lay_cache.clear()
		for i in model.rows.size():
			var r: Dictionary = model.rows[i]
			var key := _row_key(r, w)
			var l: Dictionary
			if _lay_cache.has(key): l = _lay_cache[key]
			else:
				l = _layout_row(r, w)
				_lay_cache[key] = l
			_lay.append(l)
			_ys.append(y); _hs.append(l.h)
			y += l.h + (ROW_GAP if model.rows[i].type != "comment" else 2.0)
		_total = y
	if big_length > 0:
		_read_btn.size = _read_btn.get_combined_minimum_size()
		_read_btn.position = Vector2((size.x - _read_btn.size.x) * 0.5, size.y * 0.5 + 14.0)
	_update_bar()
	queue_redraw()

## Everything the layout of a row depends on, as one string.
func _row_key(r: Dictionary, w: float) -> String:
	var k := "%s|%d|%s|%s|%s|%s" % [r.type, r.depth, r.hint, "e" if editable else "", str(w), "t" if trim_notes else ""]
	for it in r.items: k += "\u0001" + it.t + it.s
	if r.type == "lua": k += "\u0002" + r.text + "\u0003" + str(r.get("err", ""))
	return k

## Size of one item when at most maxw wide; fields and text wrap, words and tags do not.
func _measure(it: Dictionary, maxw: float) -> Dictionary:
	var s: String = it.s
	match it.t:
		"w":
			return {"w": _f_label.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_SIZE).x, "h": _f_label.get_height(LABEL_SIZE), "wrap": -1.0}
		"tag":
			return {"w": _f_label.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 14.0, "h": 20.0, "wrap": -1.0}
	var font: Font = _f_body if it.t == "note" else mono_font()
	var fs := NOTE_SIZE if it.t == "note" else FIELD_SIZE
	var padx := 14.0 if it.t == "f" else 0.0
	var pady := 8.0 if it.t == "f" else 2.0
	var nat := font.get_multiline_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	if it.t == "f" and s == "": nat = Vector2(28.0, font.get_height(fs))   # an empty field is still a place to click
	if nat.x + padx <= maxw: return {"w": nat.x + padx, "h": nat.y + pady, "wrap": -1.0}
	var sz := font.get_multiline_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, maxw - padx, fs)
	return {"w": maxw, "h": sz.y + pady, "wrap": maxw - padx}

func _flow(items: Array, left: float, avail: float, min_lh := 24.0) -> Dictionary:
	var rects: Array = []
	var lines: Array = [[]]
	var x := left
	var gap := 8.0
	for it in items:
		var m := _measure(it, avail if x <= left + 0.5 else avail - (x - left))
		if x + m.w > left + avail and x > left + 0.5 and lines.back().size() > 0:
			lines.append([]); x = left + 14.0
			m = _measure(it, avail - 14.0)
		rects.append({"x": x, "w": m.w, "h": m.h, "wrap": m.wrap, "y": 0.0})
		lines.back().append(rects.size() - 1)
		x += m.w + gap
	var end_x := x - gap   ## where the last line ends
	var y := 0.0
	var max_right := left
	for ln in lines:
		var lh := min_lh
		for k in ln: lh = maxf(lh, rects[k].h)
		for k in ln:
			rects[k].y = y + (lh - rects[k].h) * 0.5
			max_right = maxf(max_right, rects[k].x + rects[k].w)
		y += lh + 4.0
	return {"rects": rects, "h": maxf(y - 4.0, 0.0), "right": max_right, "lines": lines.size(), "end_x": end_x}

## Beside the text pane (view Both) the block list is narrow: a comment behind a line stays only when it fits on the line of the block in one piece, else it is left out
## (it is in the text next to it). Its rectangle stays in the list so the indexes of the items hold, with "drop" set.
func _flow_trim(items: Array, left: float, avail: float) -> Dictionary:
	if items.is_empty() or items.back().t != "note": return _flow(items, left, avail)
	var f := _flow(items.slice(0, items.size() - 1), left, avail)
	var note: Dictionary = items.back()
	var nat := _measure(note, 100000.0)
	if float(f.end_x) + 8.0 + float(nat.w) <= left + avail:
		return _flow(items, left, avail)
	f.rects.append({"x": left, "y": 0.0, "w": 0.0, "h": 0.0, "wrap": -1.0, "drop": true})
	return f

func _layout_row(r: Dictionary, W: float) -> Dictionary:
	var x0 := PAD + float(r.depth) * INDENT
	var right := W - PAD - GUTTER
	var l := {"x0": x0, "right": right, "h": ROW_MIN, "hint_x": -1.0}
	var cl := x0 + 38.0
	var avail := maxf(right - cl - 10.0, 60.0)
	match r.type:
		"foot":
			if r.items.is_empty():
				l.h = FOOT_H; return l
			var f := _flow(r.items, cl, avail)
			l.flow = f; l.h = maxf(ROW_MIN, f.h + 8.0)
		"block", "sub", "ports":
			if r.type == "ports" and editable: avail = maxf(avail - 64.0, 60.0)
			var f := _flow_trim(r.items, cl, avail) if (trim_notes and r.type != "ports") else _flow(r.items, cl, avail)
			l.flow = f; l.h = maxf(ROW_MIN, f.h + 8.0)
			if r.type == "ports": l.pbtn = [Rect2(right - 34.0, 5.0, 24.0, 22.0), Rect2(right - 64.0, 5.0, 24.0, 22.0)]
			if r.hint != "" and f.lines == 1 and r.type != "ports":
				var hw := mono_font().get_string_size(r.hint, HORIZONTAL_ALIGNMENT_LEFT, -1, HINT_SIZE).x
				if f.right + 20.0 + hw <= right - 10.0: l.hint_x = right - 10.0 - hw
		"comment":
			var f := _flow(r.items, cl, avail, 16.0)
			l.flow = f; l.h = maxf(22.0, f.h + 6.0)
		"empty":
			l.h = 22.0
			l.flow = _flow(r.items, x0 + 12.0, avail, 16.0)
		"lua":
			var fm := mono_font()
			var tw := avail
			var txt: String = r.text
			var nat := fm.get_multiline_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, tw - 14.0, FIELD_SIZE)
			l.tx = cl; l.tw = tw; l.th = nat.y + 10.0
			var eh := 0.0
			if r.has("err"):
				eh = _f_body.get_multiline_string_size(r.err, HORIZONTAL_ALIGNMENT_LEFT, tw, 14).y + 6.0
			l.eh = eh
			l.h = 30.0 + l.th + (eh + 4.0 if eh > 0.0 else 0.0) + 6.0
	return l

# --- drawing ---
func _row_at(y: float) -> int:
	var lo := 0
	var hi := _ys.size()
	while lo < hi:
		var mid := (lo + hi) >> 1
		if _ys[mid] + _hs[mid] < y: lo = mid + 1
		else: hi = mid
	return lo

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BYTheme.INK)
	_place_editor()
	var vh := _view_h()
	if big_length > 0:
		_centered("This program is long (%s characters)." % _thousands(big_length), size.y * 0.5 - 20.0, BYTheme.TEXT, 18)
		_centered("Reading it into blocks takes a moment, so it opens as text.", size.y * 0.5 + 2.0 - 2.0, BYTheme.MUTED, 14, false)
		return
	if model == null:
		return
	if model.rows.is_empty():
		_centered("This program is empty.", vh * 0.5 - 10.0, BYTheme.MUTED, 18)
	else:
		_draw_rows(vh)
	var nt := _note_text()
	if nt != "":
		draw_rect(Rect2(0, vh, size.x, NOTE_H + 4.0), BYTheme.PANEL_LIGHT)   # a little past the edge: at 150 percent the bar's last pixel row falls short, and a sliver of the row behind it showed
		draw_rect(Rect2(0, vh, size.x, 1), BYTheme.EDGE)
		draw_string(_f_body, Vector2(PAD, vh + NOTE_H * 0.5 + 5.0), nt, HORIZONTAL_ALIGNMENT_LEFT, size.x - PAD * 2.0, 14, Color("e8a39d") if _note_err != "" else BYTheme.MUTED)

func _thousands(n: int) -> String:
	var s := str(n)
	var out := ""
	for i in s.length():
		if i > 0 and (s.length() - i) % 3 == 0: out += ","
		out += s[i]
	return out

func _centered(t: String, y: float, col: Color, fs: int, label := true) -> void:
	var f: Font = _f_body
	var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(f, Vector2((size.x - w) * 0.5, y + f.get_ascent(fs)), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)

func _draw_rows(vh: float) -> void:
	var top := scroll
	var bottom := scroll + vh
	var first := _row_at(top)
	# rails of containers first, so rows sit on top of them
	for i in model.rows.size():
		var r: Dictionary = model.rows[i]
		if r.type != "block" or not r.get("container", false): continue
		var y0: float = _ys[i] + _hs[i]
		var y1: float = _ys[r.foot as int]
		if y1 < top or y0 > bottom: continue
		var col: Color = GROUP_COL[r.group]
		draw_rect(Rect2(_lay[i].x0, y0 - top - 3.0, 12.0, y1 - y0 + 6.0), Color(col, 0.30))
	for i in range(first, model.rows.size()):
		if _ys[i] > bottom: break
		_draw_row(i, _ys[i] - top)
	if _drag_on and _drop_row >= 0 and _drop_row < _ys.size():
		var dl: Dictionary = _lay[_drop_row]
		var dy: float = _ys[_drop_row] - top + (_hs[_drop_row] + 2.0 if _drop_half == 1 else -3.0)
		var dx: float = dl.x0 + (INDENT if (_drop_half == 1 and model.rows[_drop_row].get("container", false)) or model.rows[_drop_row].type in ["sub", "empty"] else 0.0)
		draw_rect(Rect2(dx, dy, dl.right - dx, 3.0), BYTheme.AMBER)

func _draw_row(i: int, y: float) -> void:
	_draw_row_body(i, y)
	_hint_mark(i, y)
	if _drag_on and i == _press_row:
		draw_rect(Rect2(_lay[i].x0, y, _lay[i].right - _lay[i].x0, _lay[i].h), Color(0, 0, 0, 0.45))

func _draw_row_body(i: int, y: float) -> void:
	var r: Dictionary = model.rows[i]
	var l: Dictionary = _lay[i]
	var x0: float = l.x0
	var right: float = l.right
	var h: float = l.h
	var col: Color = GROUP_COL.get(r.group, BYTheme.MUTED)
	var sel := i == selected_row
	var rect := Rect2(x0, y, right - x0, h)
	match r.type:
		"foot":
			if r.items.is_empty():
				draw_style_box(_box("foot", Color(col, 0.30), Color.TRANSPARENT, 0, 2), rect)
				if sel: draw_style_box(_box("fsel", Color(BYTheme.AMBER, 0.18), BYTheme.AMBER, 1, 2), rect)
				return
			_box_row(rect, col, sel, 0.0)
			_draw_flow(r, l, y, col)
		"block", "sub", "ports":
			_box_row(rect, col, sel, 0.0)
			_icon(r.group, Vector2(x0 + 12.0, y + (ROW_MIN - ICON) * 0.5 + 0.0), col)
			_draw_flow(r, l, y, col)
			if l.hint_x >= 0.0:
				draw_string(mono_font(), Vector2(l.hint_x, y + (ROW_MIN + HINT_SIZE) * 0.5 - 1.0), r.hint, HORIZONTAL_ALIGNMENT_LEFT, -1, HINT_SIZE, Color(BYTheme.MUTED, 0.85))
			if r.type == "ports" and editable and l.has("pbtn"):
				for k in 2:
					var br: Rect2 = l.pbtn[k]
					br.position.y += y
					draw_style_box(_box("pbtn", BYTheme.INK, BYTheme.EDGE, 1), br)
					var cx := br.position.x + br.size.x * 0.5
					var cy := br.position.y + br.size.y * 0.5
					draw_rect(Rect2(cx - 6.0, cy - 1.0, 12.0, 2.0), BYTheme.TEXT)
					if k == 0: draw_rect(Rect2(cx - 1.0, cy - 6.0, 2.0, 12.0), BYTheme.TEXT)
		"comment":
			if sel: draw_style_box(_box("sel", Color(BYTheme.AMBER, 0.08), BYTheme.AMBER, 1), rect)
			_icon("note", Vector2(x0 + 12.0, y + 4.0), col)
			_draw_flow(r, l, y, col)
		"empty":
			if sel: draw_style_box(_box("sel", Color(BYTheme.AMBER, 0.08), BYTheme.AMBER, 1), Rect2(x0 + 8.0, y, right - x0 - 8.0, h))
			_draw_flow(r, l, y + 2.0, BYTheme.MUTED)
		"lua":
			draw_style_box(_box("lua", Color("1c1517"), Color(BYTheme.RED, 0.55) if not sel else BYTheme.AMBER, 1 if not sel else 2), rect)
			draw_rect(Rect2(x0, y + 2.0, 3.0, h - 4.0), col)
			_icon("text", Vector2(x0 + 12.0, y + 8.0), col)
			draw_string(_f_label, Vector2(x0 + 38.0, y + 8.0 + _f_label.get_ascent(LABEL_SIZE)), "LUA TEXT", HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_SIZE, BYTheme.TEXT)
			var fm := mono_font()
			var bx := Rect2(l.tx, y + 30.0, l.tw, l.th)
			draw_style_box(_box("field", BYTheme.INK, BYTheme.EDGE, 1), bx)
			draw_multiline_string(fm, Vector2(bx.position.x + 7.0, bx.position.y + 5.0 + fm.get_ascent(FIELD_SIZE)), r.text, HORIZONTAL_ALIGNMENT_LEFT, bx.size.x - 14.0, FIELD_SIZE, -1, BYTheme.TEXT)
			if l.eh > 0.0:
				draw_multiline_string(_f_body, Vector2(l.tx, bx.end.y + 4.0 + _f_body.get_ascent(14)), r.err, HORIZONTAL_ALIGNMENT_LEFT, l.tw, 14, -1, Color("e8a39d"))

func _hint_mark(i: int, y: float) -> void:
	if not _row_hints.has(i): return
	var l: Dictionary = _lay[i]
	var c := Vector2(l.right + 15.0, y + 16.0)
	draw_circle(c, 9.0, BYTheme.AMBER)
	draw_string(_f_label, c + Vector2(-3.0, 5.5), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, BYTheme.INK)

func _box_row(rect: Rect2, col: Color, sel: bool, _unused: float) -> void:
	if sel: draw_style_box(_box("blk", Color("262a31"), BYTheme.AMBER, 2), rect)
	else: draw_style_box(_box("blk", BYTheme.PANEL_LIGHT, Color("2a2e35"), 1), rect)
	draw_rect(Rect2(rect.position.x + 1.0, rect.position.y + 3.0, 3.0, rect.size.y - 6.0), col)

func _draw_flow(r: Dictionary, l: Dictionary, y: float, col: Color) -> void:
	var fm := mono_font()
	var flow: Dictionary = l.flow
	var rects: Array = flow.rects
	var is_muted_row: bool = r.type == "empty" or r.type == "comment"
	for k in r.items.size():
		var it: Dictionary = r.items[k]
		var rc: Dictionary = rects[k]
		if rc.get("drop", false): continue
		var pos := Vector2(rc.x, y + 4.0 + rc.y) if (r.type != "comment" and r.type != "empty") else Vector2(rc.x, y + 3.0 + rc.y)
		match it.t:
			"w":
				var c := BYTheme.MUTED if is_muted_row else BYTheme.TEXT
				draw_string(_f_label, pos + Vector2(0, _f_label.get_ascent(LABEL_SIZE)), it.s, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_SIZE, c)
			"tag":
				draw_style_box(_box("tag", Color(0, 0, 0, 0), Color(BYTheme.MUTED, 0.8), 1, 9), Rect2(pos, Vector2(rc.w, rc.h)))
				draw_string(_f_label, pos + Vector2(7.0, 4.0 + _f_label.get_ascent(12)), it.s, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, BYTheme.MUTED)
			"f":
				var bx := Rect2(pos, Vector2(rc.w, rc.h))
				draw_style_box(_box("field", BYTheme.INK, BYTheme.EDGE if not (editable and it.has("rng")) else Color("4a4f58"), 1), bx)
				draw_multiline_string(fm, pos + Vector2(7.0, 4.0 + fm.get_ascent(FIELD_SIZE)), it.s, HORIZONTAL_ALIGNMENT_LEFT, rc.wrap if rc.wrap > 0.0 else -1.0, FIELD_SIZE, -1, BYTheme.TEXT)
			"m":
				draw_multiline_string(fm, pos + Vector2(0, 1.0 + fm.get_ascent(FIELD_SIZE)), it.s, HORIZONTAL_ALIGNMENT_LEFT, rc.wrap if rc.wrap > 0.0 else -1.0, FIELD_SIZE, -1, Color(BYTheme.TEXT, 0.78))
			"note":
				draw_multiline_string(_f_body, pos + Vector2(0, 1.0 + _f_body.get_ascent(NOTE_SIZE)), it.s, HORIZONTAL_ALIGNMENT_LEFT, rc.wrap if rc.wrap > 0.0 else -1.0, NOTE_SIZE, -1, Color(BYTheme.MUTED, 0.95))

## A small drawn symbol for each group, so the group is never told by colour alone.
func _icon(group: String, p: Vector2, col: Color) -> void:
	var s := ICON
	match group:
		"event":   # a bolt
			draw_colored_polygon(PackedVector2Array([p + Vector2(9, 0), p + Vector2(2, 9), p + Vector2(7, 9), p + Vector2(5, 16), p + Vector2(14, 6), p + Vector2(9, 6)]), col)
		"control":   # a diamond: a decision
			draw_polyline(PackedVector2Array([p + Vector2(8, 0.5), p + Vector2(15.5, 8), p + Vector2(8, 15.5), p + Vector2(0.5, 8), p + Vector2(8, 0.5)]), col, 2.0)
		"data":   # a box with a dot
			draw_rect(Rect2(p + Vector2(1, 2), Vector2(s - 2, s - 4)), col, false, 2.0)
			draw_rect(Rect2(p + Vector2(6, 6), Vector2(4, 4)), col)
		"action":   # play
			draw_colored_polygon(PackedVector2Array([p + Vector2(3, 1), p + Vector2(14, 8), p + Vector2(3, 15)]), col)
		"func":   # f
			draw_string(_f_label, p + Vector2(3, 13), "f", HORIZONTAL_ALIGNMENT_LEFT, -1, 19, col)
		"flow":   # return arrow
			draw_polyline(PackedVector2Array([p + Vector2(14, 2), p + Vector2(14, 10), p + Vector2(3, 10)]), col, 2.0)
			draw_polyline(PackedVector2Array([p + Vector2(7, 5), p + Vector2(2.5, 10), p + Vector2(7, 15)]), col, 2.0)
		"note":   # two dashes
			draw_rect(Rect2(p + Vector2(1, 5), Vector2(6, 2)), col)
			draw_rect(Rect2(p + Vector2(9, 5), Vector2(6, 2)), col)
		"text":   # braces
			draw_string(_f_label, p + Vector2(0, 14), "{ }", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, col)
		"ports":   # a plug
			draw_rect(Rect2(p + Vector2(0, 3), Vector2(6, 10)), col)
			draw_rect(Rect2(p + Vector2(6, 7), Vector2(4, 2)), col)
			draw_rect(Rect2(p + Vector2(10, 3), Vector2(6, 10)), col, false, 2.0)

# --- input ---
## The item (field) of row i under a point, -2 for the text of an unreadable block, or -1.
func _hit_item(i: int, pos: Vector2) -> int:
	var r: Dictionary = model.rows[i]
	var l: Dictionary = _lay[i]
	var y: float = _ys[i] - scroll
	if r.type == "lua":
		if Rect2(l.tx, y + 30.0, l.tw, l.th).has_point(pos): return -2
		return -1
	if not l.has("flow"): return -1
	var rects: Array = l.flow.rects
	var dy := 3.0 if (r.type == "comment" or r.type == "empty") else 4.0
	for k in r.items.size():
		var it: Dictionary = r.items[k]
		if not it.has("rng"): continue
		var rc: Dictionary = rects[k]
		if Rect2(rc.x - 2.0, y + dy + rc.y - 2.0, maxf(rc.w, 24.0) + 4.0, rc.h + 4.0).has_point(pos): return k
	return -1

func _hit_button(i: int, pos: Vector2) -> int:
	var r: Dictionary = model.rows[i]
	if r.type != "ports" or not _lay[i].has("pbtn"): return -1
	for k in 2:
		var br: Rect2 = _lay[i].pbtn[k]
		br.position.y += _ys[i] - scroll
		if br.has_point(pos): return k
	return -1

func _do(op: String, a: Variant = null, b: Variant = null) -> void:
	if not act.is_valid(): return
	_set_note_err(str(act.call(op, a, b)))

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.pressed:
			match event.button_index:
				MOUSE_BUTTON_WHEEL_UP: _scroll_by(-72.0); accept_event()
				MOUSE_BUTTON_WHEEL_DOWN: _scroll_by(72.0); accept_event()
				MOUSE_BUTTON_LEFT:
					if _ed_row >= 0 and not _finish_edit(true):   # refused: the field stays open with what was typed, and the reason stays on screen
						accept_event(); return
					grab_focus()
					_set_note_err("")
					if model != null and event.position.y < _view_h():
						var i := _row_at(event.position.y + scroll)
						if i < model.rows.size() and _ys[i] <= event.position.y + scroll:
							_select(i)
							_press = event.position; _press_row = i; _drag_on = false
							if editable:
								var bt := _hit_button(i, event.position)
								if bt >= 0:
									_press_row = -1
									_do("ports_add" if bt == 0 else "ports_remove", i)
								else:
									var k := _hit_item(i, event.position)
									if k != -1: _press_row = -1; begin_edit(i, k)
					accept_event()
		else:
			if event.button_index == MOUSE_BUTTON_LEFT:
				if _drag_on:
					var from := _press_row
					var to := _drop_row
					var half := _drop_half
					_drag_on = false; _drop_row = -1; _press_row = -1
					if to >= 0 and to != from: _do("drop", from, [to, half])
					queue_redraw()
				_press_row = -1
	elif event is InputEventMouseMotion:
		if model != null and _press_row >= 0 and editable and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			if not _drag_on and event.position.distance_to(_press) > 8.0 and _draggable(_press_row): _drag_on = true
			if _drag_on:
				var yy: float = event.position.y
				if yy < 24.0: _scroll_by(-18.0)
				elif yy > _view_h() - 24.0: _scroll_by(18.0)
				_drop_row = _row_at(yy + scroll)
				if _drop_row >= model.rows.size(): _drop_row = model.rows.size() - 1
				_drop_half = 1 if yy + scroll > _ys[_drop_row] + _hs[_drop_row] * 0.5 else 0
				queue_redraw()
		elif model != null and editable and event.position.y < _view_h():
			var i2 := _row_at(event.position.y + scroll)
			var over := false
			if i2 < model.rows.size() and _ys[i2] <= event.position.y + scroll: over = _hit_item(i2, event.position) != -1 or _hit_button(i2, event.position) >= 0
			mouse_default_cursor_shape = Control.CURSOR_IBEAM if over else Control.CURSOR_ARROW
	elif event is InputEventKey and event.pressed:
		_key(event)

func _draggable(i: int) -> bool:
	return model.rows[i].type in ["block", "comment", "lua", "ports"]

func _key(event: InputEventKey) -> void:
	var ctrl: bool = event.ctrl_pressed or event.meta_pressed
	if _drag_on and event.keycode == KEY_ESCAPE:
		_drag_on = false; _drop_row = -1; _press_row = -1; queue_redraw(); accept_event(); return
	match event.keycode:
		KEY_ESCAPE: close_requested.emit(); accept_event(); return
		KEY_ENTER, KEY_KP_ENTER:
			if ctrl: upload_requested.emit(); accept_event(); return
			if editable and selected_row >= 0: _edit_first(selected_row); accept_event(); return
		KEY_F2:
			if editable and selected_row >= 0: _edit_first(selected_row); accept_event(); return
		KEY_B:
			if ctrl: switch_requested.emit(); accept_event(); return
		KEY_DOWN:
			if event.alt_pressed and editable: _do("move", selected_row, 1)
			else: _move(1)
			accept_event(); return
		KEY_UP:
			if event.alt_pressed and editable: _do("move", selected_row, -1)
			else: _move(-1)
			accept_event(); return
		KEY_PAGEDOWN: _move(8); accept_event(); return
		KEY_PAGEUP: _move(-8); accept_event(); return
		KEY_HOME: _move(-1000000); accept_event(); return
		KEY_END: _move(1000000); accept_event(); return
	if not editable: return
	match event.keycode:
		KEY_DELETE, KEY_BACKSPACE:
			_do("delete", selected_row); accept_event(); return
		KEY_INSERT:
			palette_requested.emit(""); accept_event(); return
		KEY_D:
			if ctrl: _do("duplicate", selected_row); accept_event(); return
		KEY_Z:
			if ctrl: _do("redo" if event.shift_pressed else "undo"); accept_event(); return
		KEY_Y:
			if ctrl: _do("redo"); accept_event(); return
		KEY_C:
			if ctrl: _do("copy", selected_row); accept_event(); return
		KEY_X:
			if ctrl: _do("cut", selected_row); accept_event(); return
		KEY_V:
			if ctrl: _do("paste", selected_row); accept_event(); return
	if not ctrl and not event.alt_pressed and event.unicode > 32 and event.unicode < 0x2000:
		palette_requested.emit(char(event.unicode)); accept_event()

# --- editing a field in place ---
func _edit_first(i: int) -> void:
	var r: Dictionary = model.rows[i]
	if r.type == "lua": begin_edit(i, -2); return
	for k in r.items.size():
		if r.items[k].has("rng"): begin_edit(i, k); return
	_set_note_err("This block has nothing to type into. Delete it, or move it.")

func is_editing() -> bool:
	return _ed_row >= 0

## What is typed in the open field, as {kind, rng, text, extra}, or {} when no field is open or its text is unchanged.
func pending_edit() -> Dictionary:
	if _ed_row < 0 or model == null or _ed_row >= model.rows.size(): return {}
	var r: Dictionary = model.rows[_ed_row]
	if _ed_item == -2:
		if not r.has("rng") or _ed.text == model.outline.text_of(r.rng): return {}
		return {"kind": "luatext", "rng": r.rng, "text": _ed.text, "extra": []}
	if _ed_item < 0 or _ed_item >= r.items.size(): return {}
	var it: Dictionary = r.items[_ed_item]
	if not it.has("rng") or _ed.text == model.outline.text_of(it.rng): return {}
	return {"kind": it.kind, "rng": it.rng, "text": _ed.text, "extra": it.get("rng2", [])}

## The sentence shown at the bottom after a refused edit ("" when there is none).
func note_error() -> String:
	return _note_err

## Puts the open field into the program now. true when nothing was open or it was accepted; false when it was refused (the reason is shown).
func commit_edit() -> bool:
	if _ed_row < 0: return true
	return _finish_edit(true)

func _on_ed_blur() -> void:
	if _ed_row >= 0: _blur_commit.call_deferred()

func _blur_commit() -> void:
	if _ed_row >= 0 and not _ed.has_focus() and is_visible_in_tree(): _finish_edit(true)

func begin_edit(row_i: int, item_k: int) -> void:
	if not editable or model == null or row_i < 0 or row_i >= model.rows.size(): return
	var r: Dictionary = model.rows[row_i]
	var raw := ""
	if item_k == -2:
		if not r.has("rng"): return
		raw = model.outline.text_of(r.rng)
	else:
		var it: Dictionary = r.items[item_k]
		if not it.has("rng"): return
		raw = model.outline.text_of(it.rng)
	_cancel_edit()
	if selected_row != row_i: _select(row_i)
	_ed_row = row_i; _ed_item = item_k
	_ed.text = raw
	_ed.visible = true
	_place_editor()
	_ed.grab_focus()
	_ed.select_all()
	queue_redraw()

func _place_editor() -> void:
	if _ed_row < 0 or model == null or _ed_row >= _lay.size(): return
	var r: Dictionary = model.rows[_ed_row]
	var l: Dictionary = _lay[_ed_row]
	var y: float = _ys[_ed_row] - scroll
	var rect: Rect2
	if _ed_item == -2:
		rect = Rect2(l.tx, y + 30.0, l.tw, l.th)
	else:
		var rc: Dictionary = l.flow.rects[_ed_item]
		var dy := 3.0 if (r.type == "comment" or r.type == "empty") else 4.0
		rect = Rect2(rc.x, y + dy + rc.y, rc.w, rc.h)
	var w := clampf(maxf(rect.size.x, 340.0), 60.0, maxf(size.x - rect.position.x - 24.0, 60.0))
	_ed.position = rect.position - Vector2(1, 1)
	_ed.size = Vector2(w, 10.0)

## true when it worked (or nothing was being edited); false when the editor gave a reason, which is shown at the bottom.
func _finish_edit(commit: bool) -> bool:
	if _ed_row < 0: return true
	var row_i := _ed_row
	var k := _ed_item
	if commit and act.is_valid():
		var err := str(act.call("luatext" if k == -2 else "field", [row_i, k], _ed.text))
		if err != "":
			_set_note_err(err)
			return false
	_cancel_edit()
	_set_note_err("")
	grab_focus()
	return true

func _cancel_edit() -> void:
	if _ed == null: return
	_ed.visible = false
	_ed_row = -1; _ed_item = -1

func _on_ed_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed: return
	match event.keycode:
		KEY_ESCAPE:
			_cancel_edit(); _set_note_err(""); grab_focus(); _ed.accept_event()
		KEY_ENTER, KEY_KP_ENTER:
			if event.ctrl_pressed:   # Ctrl+Enter uploads from a field too: the value goes in first
				_ed.accept_event()
				if _finish_edit(true): upload_requested.emit()
				return
			var lua := _ed_item == -2
			if (not lua and not event.shift_pressed) or (lua and event.shift_pressed):
				_ed.accept_event()
				_finish_edit(true)
		KEY_TAB:
			_ed.accept_event()
			var row_i := _ed_row
			var k := _ed_item
			if _ed_item >= 0 and _finish_edit(true):
				var nk := _next_field(row_i, k)
				if nk >= 0: begin_edit(row_i, nk)

func _next_field(row_i: int, k: int) -> int:
	if model == null or row_i >= model.rows.size(): return -1
	var items: Array = model.rows[row_i].items
	for n in range(k + 1, items.size()):
		if items[n].has("rng"): return n
	return -1

func select_row(i: int) -> void:
	if model != null and i >= 0 and i < model.rows.size(): _select(i)

func _scroll_by(d: float) -> void:
	scroll = clampf(scroll + d, 0.0, maxf(0.0, _total + PAD - _view_h()))
	_bar.set_value_no_signal(scroll)
	queue_redraw()

func _selectable(_i: int) -> bool:
	return true

func _move(d: int) -> void:
	if model == null or model.rows.is_empty(): return
	var i := selected_row
	if i < 0:
		i = _row_at(scroll)
		while i < model.rows.size() and not _selectable(i): i += 1
		if i >= model.rows.size(): return
		_select(i); return
	var step := 1 if d > 0 else -1
	var left := absi(d)
	var last := i
	while left > 0:
		var k := last + step
		while k >= 0 and k < model.rows.size() and not _selectable(k): k += step
		if k < 0 or k >= model.rows.size(): break
		last = k; left -= 1
	if absi(d) >= 1000000 and last == i: return
	_select(last)

func _select(i: int) -> void:
	if i < 0 or i >= model.rows.size(): return
	selected_row = i
	ensure_visible(i)
	queue_redraw()
	var r: Dictionary = model.rows[i]
	selected.emit(int(r.line), int(r.end_line))

func ensure_visible(i: int) -> void:
	if i < 0 or i >= _ys.size(): return
	var vh := _view_h()
	if _ys[i] < scroll: scroll = maxf(0.0, _ys[i] - 8.0)
	elif _ys[i] + _hs[i] > scroll + vh: scroll = minf(_ys[i] + _hs[i] - vh + 8.0, maxf(0.0, _total + PAD - vh))
	_bar.set_value_no_signal(scroll)

## For tests: the layout of row i as {y, h, x0, right, items rects}.
func row_layout(i: int) -> Dictionary:
	var l: Dictionary = _lay[i].duplicate()
	l.y = _ys[i]
	return l

func row_count() -> int:
	return _lay.size()

func content_height() -> float:
	return _total

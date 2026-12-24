class_name CodeEditor
extends CanvasLayer
## In-game BlockLua editor: syntax highlighting, line numbers, auto indent, upload with errors, console and status.
## Only the owner (or an admin) can upload; everyone else sees the code read-only. Releases the mouse while open.
const KEYWORDS := ["and", "break", "do", "else", "elseif", "end", "for", "function", "if", "in", "local", "not", "or", "repeat", "return", "then", "until", "while"]
const CONSTANTS := ["nil", "true", "false"]
const BUILTINS := ["print", "type", "tostring", "tonumber", "pairs", "ipairs", "next", "select", "unpack", "error", "assert", "pcall", "rawget", "rawset",
	"setmetatable", "getmetatable", "math", "string", "table", "vec", "bit"]
const API := ["inputs", "outputs", "state", "chip", "timer", "timer_stop", "time", "blocks", "factory", "game"]
const OPENERS := ["then", "do", "else", "repeat"]
const DEDENT := ["end", "else", "until"]
const VIEW_BLOCKS := 0
const VIEW_TEXT := 1
const VIEW_BOTH := 2
const DEFAULT_VIEW := 2      ## Both, until the player picks one
const BIG_PROGRAM := 65536   ## a longer program opens as text and is read into blocks only on request
const NARROW := 1100.0       ## logical pixels; below this the side panel goes under the program and Both stacks
var lm: LogicManager
var pid := 0
var can_edit := false
var code: CodeEdit
var _root: Control
var _title: Label
var _status: Label
var _ports: Label
var _result: Label
var _console: RichTextLabel
var _examples: OptionButton
var _upload_btn: Button
var _stop_btn: Button
var _close_btn: Button
var _admin_box: HBoxContainer
var _admin_name: LineEdit
var _prev_mouse := Input.MOUSE_MODE_CAPTURED
var _error_line := -1
var _loaded_text := ""
var _fixing := false
var view: CodeBlockView
var view_mode := VIEW_TEXT
var model: BlockRows
var _mode_btns: Array = []
var _mid: BoxContainer
var _edit_row: BoxContainer
var _side: VBoxContainer
var _reread_timer: Timer
var _sel_lines: Array = []
var _big_ok := false
var _first_code := true
var palette: BlockPalette
var _blockbar: HFlowContainer
var _bar_btns := {}
var _start: ScrollContainer
var _ask: PanelContainer
var _draft_btn: Button
var _hints_label: Label
var _accepted_text := ""       ## the last text the server accepted (or sent us): "unsent" is a comparison with this
var _sent_text := ""
var _sent_q: Array[String] = []   ## the texts sent and not answered yet, oldest first: each answer belongs to the oldest of them
var _close_after_upload := false
var _clip := {}                ## the block copied with Ctrl+C / Ctrl+X
var _pending_sel_line := -1
var _prev_lines := PackedStringArray()
var _hints: Array = []
var _draft_saved := ""
var _draft_timer: Timer
var _restored_draft := false
var _upload_count := 0
var _pre := {}                 ## outline and parse that the last block edit made while it checked its result, for the re-read right after it
var _offer_btn: Button
var _offered_draft := ""       ## an unsent draft that may belong to another game: not opened by itself, offered
var _offered_key := ""         ## the draft file it came from
var _src_key := ""             ## the file of an offered draft that was opened: dropped with the upload or the discard, and not overwritten meanwhile
var _key_suffix := ""          ## new work is saved under another key while a draft is only offered, so the offer is not overwritten
var _open_meta := {}           ## map, mode and world as they were when this editor opened: the world may already be gone when the draft is written

func _init() -> void:
	layer = 70
	visible = false

func setup(manager: LogicManager) -> void:
	lm = manager
	_build()

func _hl() -> CodeHighlighter:
	var h := CodeHighlighter.new()
	h.number_color = Color(0.95, 0.65, 0.4)
	h.symbol_color = Color(0.75, 0.8, 0.9)
	h.function_color = Color(0.5, 0.78, 1.0)
	h.member_variable_color = Color(0.85, 0.88, 0.95)
	for k in KEYWORDS: h.add_keyword_color(k, Color(0.9, 0.5, 0.85))
	for k in CONSTANTS: h.add_keyword_color(k, Color(0.95, 0.65, 0.4))
	for k in BUILTINS: h.add_keyword_color(k, Color(0.45, 0.85, 0.8))
	for k in API: h.add_keyword_color(k, Color(1.0, 0.85, 0.4))
	h.add_color_region("--[[", "]]", Color(0.45, 0.55, 0.45), false)
	h.add_color_region("--@", "", Color(0.6, 0.9, 0.5), true)
	h.add_color_region("--", "", Color(0.42, 0.52, 0.45), true)
	h.add_color_region("\"", "\"", Color(0.65, 0.9, 0.55), true)
	h.add_color_region("'", "'", Color(0.65, 0.9, 0.55), true)
	h.add_color_region("[[", "]]", Color(0.65, 0.9, 0.55), false)
	return h

func _btn(text: String, cb: Callable) -> Button:
	var b := Button.new(); b.text = text; b.pressed.connect(cb); b.focus_mode = Control.FOCUS_NONE
	return b

func _build() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.theme = BYTheme.build()
	add_child(_root)
	var dim := ColorRect.new(); dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); _root.add_child(dim)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 50; panel.offset_right = -50; panel.offset_top = 36; panel.offset_bottom = -36
	var sb := StyleBoxFlat.new(); sb.bg_color = BYTheme.PANEL; sb.set_corner_radius_all(BYTheme.R); sb.set_content_margin_all(12)
	sb.border_color = BYTheme.EDGE; sb.set_border_width_all(1)
	panel.add_theme_stylebox_override("panel", sb)
	_root.add_child(panel)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 8)
	panel.add_child(vb)
	var top := HBoxContainer.new(); top.add_theme_constant_override("separation", 8); vb.add_child(top)
	_title = Label.new(); _title.add_theme_font_size_override("font_size", 20); _title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.clip_text = true; _title.custom_minimum_size = Vector2(60, 0)
	top.add_child(_title)
	var grp := ButtonGroup.new()
	var names := ["Blocks", "Text", "Both"]
	for i in 3:
		var b := Button.new(); b.text = names[i]; b.toggle_mode = true; b.button_group = grp; b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = "Show the program as blocks, as text, or both. The program itself is the text. (Ctrl+B)"
		b.pressed.connect(_on_mode_button.bind(i))
		top.add_child(b); _mode_btns.append(b)
	_examples = OptionButton.new(); _examples.add_item("Examples..."); _examples.focus_mode = Control.FOCUS_NONE
	_examples.fit_to_longest_item = false
	for n in LogicExamples.NAMES: _examples.add_item(n)
	_examples.item_selected.connect(_on_example)
	top.add_child(_examples)
	top.add_child(_btn("Template", func(): _set_text(LogicExamples.TEMPLATE)))
	_stop_btn = _btn("Stop", _on_stop); top.add_child(_stop_btn)
	_upload_btn = _btn("Upload (Ctrl+Enter)", upload); top.add_child(_upload_btn)
	_close_btn = _btn("Close (Esc)", close); top.add_child(_close_btn)
	_upload_btn.tooltip_text = "Send the program to the server (Ctrl+Enter)"; _close_btn.tooltip_text = "Close the editor (Esc)"
	var mid := BoxContainer.new(); mid.size_flags_vertical = Control.SIZE_EXPAND_FILL; mid.add_theme_constant_override("separation", 10); vb.add_child(mid)
	_mid = mid
	var left := VBoxContainer.new(); left.size_flags_horizontal = Control.SIZE_EXPAND_FILL; left.size_flags_vertical = Control.SIZE_EXPAND_FILL; mid.add_child(left)
	_blockbar = HFlowContainer.new(); _blockbar.add_theme_constant_override("h_separation", 6); _blockbar.add_theme_constant_override("v_separation", 4)
	left.add_child(_blockbar)
	for spec in [["add", "+ Add block", "Open the list of blocks (Insert, or just start typing a name)"], ["dup", "Duplicate", "Copy the selected block under itself (Ctrl+D)"],
			["del", "Delete", "Take the selected block away (Delete)"], ["up", "Move up", "Move the block up one place (Alt+Up)"],
			["down", "Move down", "Move the block down one place (Alt+Down)"], ["undo", "Undo", "Undo the last change (Ctrl+Z)"], ["redo", "Redo", "Redo (Ctrl+Y)"]]:
		var bb := _btn(spec[1], _bar_press.bind(spec[0])); bb.tooltip_text = spec[2]
		_blockbar.add_child(bb); _bar_btns[spec[0]] = bb
	_edit_row = BoxContainer.new(); _edit_row.size_flags_vertical = Control.SIZE_EXPAND_FILL; _edit_row.add_theme_constant_override("separation", 8)
	left.add_child(_edit_row)
	view = CodeBlockView.new(); view.size_flags_horizontal = Control.SIZE_EXPAND_FILL; view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view.visible = false
	view.selected.connect(_on_block_selected)
	view.close_requested.connect(close)
	view.upload_requested.connect(upload)
	view.switch_requested.connect(_cycle_view)
	view.read_anyway.connect(func(): _big_ok = true; _reread())
	view.act = _act
	view.palette_requested.connect(open_palette)
	_edit_row.add_child(view)
	_start = _build_start()
	_edit_row.add_child(_start)
	_reread_timer = Timer.new(); _reread_timer.one_shot = true; _reread_timer.wait_time = 0.15
	_reread_timer.timeout.connect(_reread)
	add_child(_reread_timer)
	code = CodeEdit.new()
	code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code.size_flags_vertical = Control.SIZE_EXPAND_FILL
	code.syntax_highlighter = _hl()
	code.gutters_draw_line_numbers = true
	code.gutters_zero_pad_line_numbers = false
	code.indent_size = 2; code.indent_use_spaces = true; code.indent_automatic = true
	code.auto_brace_completion_enabled = true; code.auto_brace_completion_highlight_matching = true
	code.delimiter_strings = ["' '", "\" \""]
	code.delimiter_comments = ["--", "--[[ ]]"]
	code.line_length_guidelines = [100]
	code.draw_tabs = false; code.minimap_draw = true
	code.highlight_current_line = true; code.highlight_all_occurrences = true
	code.caret_blink = true
	code.scroll_smooth = true
	var font := SystemFont.new(); font.font_names = PackedStringArray(["Cascadia Mono", "Consolas", "Courier New", "monospace"])
	code.add_theme_font_override("font", font); code.add_theme_font_size_override("font_size", 16)
	code.add_theme_color_override("background_color", BYTheme.INK)
	code.add_theme_color_override("font_color", BYTheme.TEXT)
	code.add_theme_color_override("line_number_color", BYTheme.MUTED)
	code.add_theme_color_override("current_line_color", Color(1, 1, 1, 0.05))
	code.add_theme_color_override("caret_color", Color(1, 1, 1))
	code.text_changed.connect(_on_text_changed)
	code.gui_input.connect(_on_code_input)
	_edit_row.add_child(code)
	_result = Label.new(); _result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; _result.custom_minimum_size = Vector2(0, 40)
	_result.add_theme_font_size_override("font_size", 15)
	left.add_child(_result)
	_draft_btn = _btn("Throw the draft away and load the server's version", _discard_draft); _draft_btn.visible = false
	left.add_child(_draft_btn)
	_offer_btn = _btn("Open the unsent draft kept for a chip with this number", _open_offered_draft); _offer_btn.visible = false
	_offer_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; _offer_btn.custom_minimum_size = Vector2(120, 0); _offer_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_offer_btn.tooltip_text = "It was kept on this computer, and may be from another game: check it before you upload it."
	left.add_child(_offer_btn)
	var right := VBoxContainer.new(); right.custom_minimum_size = Vector2(300, 0); mid.add_child(right)
	_side = right
	_status = Label.new(); _status.add_theme_font_size_override("font_size", 15); _status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_status)
	_ports = Label.new(); _ports.add_theme_font_size_override("font_size", 14); _ports.modulate = BYTheme.MUTED
	_ports.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_ports)
	_hints_label = Label.new(); _hints_label.add_theme_font_size_override("font_size", 14); _hints_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hints_label.modulate = Color(BYTheme.AMBER.lerp(Color.WHITE, 0.35), 1.0); _hints_label.visible = false
	right.add_child(_hints_label)
	var cl := Label.new(); cl.text = "Console"; cl.modulate = Color(1, 1, 1, 0.6); right.add_child(cl)
	_console = RichTextLabel.new(); _console.size_flags_vertical = Control.SIZE_EXPAND_FILL; _console.scroll_following = true
	_console.bbcode_enabled = false; _console.add_theme_font_size_override("normal_font_size", 14)
	_console.add_theme_font_override("normal_font", font)
	right.add_child(_console)
	_admin_box = HBoxContainer.new(); right.add_child(_admin_box)
	_admin_name = LineEdit.new(); _admin_name.placeholder_text = "player name"; _admin_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_admin_box.add_child(_admin_name)
	_admin_box.add_child(_btn("Trust", func(): _admin("trust")))
	_admin_box.add_child(_btn("Untrust", func(): _admin("untrust")))
	_admin_box.add_child(_btn("List", func(): _admin("list")))
	palette = BlockPalette.new()
	palette.chosen.connect(_on_palette_chosen)
	palette.closed.connect(func(): if view.visible: view.grab_focus() elif code.visible: code.grab_focus())
	_root.add_child(palette)
	_center_anchored(palette)
	_ask = _build_ask()
	_root.add_child(_ask)
	_center_anchored(_ask)
	_draft_timer = Timer.new(); _draft_timer.wait_time = 5.0; _draft_timer.timeout.connect(_autosave_draft)
	add_child(_draft_timer)
	_root.resized.connect(_relayout)
	_set_view(clampi(int(Config.setting("code_view", DEFAULT_VIEW)), 0, 2), false)

# --- the three views: Blocks, Text, Both ---
func _on_mode_button(m: int) -> void:
	# on the start page the three buttons leave it with the plain template, in the view that was pressed
	if _start != null and _start.visible and can_edit: _leave_start(LogicExamples.TEMPLATE, false, m)
	else: _set_view(m)

## `save`: remember the view for the next time (what the player pressed), not when it only follows from picking a recipe.
func _set_view(m: int, grab := true, save := true) -> void:
	if not _commit_open_field():   # a value that was refused stays where it is, and the view does not change
		for i in _mode_btns.size(): _mode_btns[i].set_pressed_no_signal(i == view_mode)
		return
	view_mode = clampi(m, 0, 2)
	if save and int(Config.setting("code_view", DEFAULT_VIEW)) != view_mode: Config.set_setting("code_view", view_mode)
	var on_start := _start != null and _start.visible
	view.visible = view_mode != VIEW_TEXT and not on_start
	code.visible = view_mode != VIEW_BLOCKS and not on_start
	view.set_trim_notes(view_mode == VIEW_BOTH)
	_blockbar.visible = view.visible and can_edit
	for i in _mode_btns.size(): _mode_btns[i].set_pressed_no_signal(i == view_mode)
	_upload_btn.disabled = not can_edit or on_start
	_relayout()
	if view_mode != VIEW_TEXT and not on_start: _reread()
	else: _show_hints([])
	if grab and visible and not on_start:
		if view_mode == VIEW_BLOCKS: view.grab_focus()
		else: code.grab_focus()

func _cycle_view() -> void:
	_set_view((view_mode + 1) % 3)

func _is_narrow() -> bool:
	return _root != null and _root.size.x > 0.0 and _root.size.x < NARROW

## Narrow window or large interface: a slimmer side panel, shorter button texts, and Blocks over Text in Both.
func _relayout() -> void:
	if _root == null or _mid == null: return
	var narrow := _is_narrow()
	_title.add_theme_font_size_override("font_size", 16 if narrow else 20)
	_upload_btn.text = "Upload" if narrow else "Upload (Ctrl+Enter)"
	_close_btn.text = "Close" if narrow else "Close (Esc)"
	_side.custom_minimum_size = Vector2(230 if narrow else 300, 0)
	_edit_row.vertical = narrow and view_mode == VIEW_BOTH
	var long_texts := {"add": "+ Add block", "dup": "Duplicate", "del": "Delete", "up": "Move up", "down": "Move down", "undo": "Undo", "redo": "Redo"}
	var short_texts := {"add": "+ Add", "dup": "Copy", "del": "Del", "up": "Up", "down": "Down", "undo": "Undo", "redo": "Redo"}
	for k in _bar_btns:
		_bar_btns[k].text = (short_texts if narrow else long_texts)[k]
		if narrow: _bar_btns[k].add_theme_font_size_override("font_size", 14)
		else: _bar_btns[k].remove_theme_font_size_override("font_size")
	if palette != null and palette.visible: _place_center(palette)
	if _ask != null and _ask.visible: _place_center(_ask)
	if pid > 0 and visible: _update_dirty()   # the mark in the title is shorter when it is narrow

## A popup sits in the middle of the editor and follows its own size (anchors in the middle, growing both ways).
func _center_anchored(c: Control) -> void:
	c.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH
	c.grow_vertical = Control.GROW_DIRECTION_BOTH

func _place_center(c: Control) -> void:
	c.reset_size()
	# wrapped text needs a layout pass before its height is known: shrink to it once more a frame later
	c.reset_size.call_deferred()
	if not get_tree().process_frame.is_connected(c.reset_size): get_tree().process_frame.connect(c.reset_size, CONNECT_ONE_SHOT)

## Reads the text into blocks again (now; edits in the text call it 0.15 s after the last key).
func _reread() -> void:
	if view == null or not view.visible: return
	_reread_timer.stop()
	if code.text.length() > BIG_PROGRAM and not _big_ok:
		model = null
		view.set_big(code.text.length())
		_show_hints([])
	else:
		model = BlockRows.build(code.text, _pre)
		_pre = {}
		view.editable = can_edit
		view.set_model(model, _pending_sel_line)
		_refresh_hints()
	var hint := "Click a field to change it. Insert or typing a name adds a block. Ctrl+Z undoes." if can_edit else "Read-only: this is not your chip."
	if model != null and model.error != "": hint = model.error.replace("\n", " ")
	view.set_note(hint)
	_update_bar()

func _refresh_hints() -> void:
	if model == null or not can_edit:   # nobody who cannot change the chip needs hints, and looking at a chip must stay cheap
		_show_hints([]); view.set_hints([]); return
	var ctx := {}
	if lm != null and pid > 0:
		var wi: Array = []
		var wo: Array = []
		for w in lm.wires:
			if w[0] == pid and not wo.has(w[1]): wo.append(w[1])
			if w[2] == pid and not wi.has(w[3]): wi.append(w[3])
		ctx = {"wired_in": wi, "wired_out": wo}
	_show_hints(BlockHints.compute(model, ctx))
	view.set_hints(_hints)

func _show_hints(list: Array) -> void:
	_hints = list
	if _hints_label == null: return
	_hints_label.visible = not list.is_empty()
	var lines: PackedStringArray = ["Hints"]
	for h in list.slice(0, 5): lines.append("Line %d: %s" % [h.line, h.text])
	if list.size() >= BlockHints.MAX: lines.append("and more")
	elif list.size() > 5: lines.append("and %d more" % (list.size() - 5))
	_hints_label.text = "\n".join(lines)

func _update_bar() -> void:
	if _bar_btns.is_empty(): return
	_blockbar.visible = view.visible and can_edit
	_bar_btns["undo"].disabled = not code.has_undo()
	_bar_btns["redo"].disabled = not code.has_redo()

func _on_block_selected(line_from: int, line_to: int) -> void:
	_clear_sel()
	if not code.visible: return
	var last := mini(line_to, line_from + 400) - 1
	for ln in range(line_from - 1, mini(last, code.get_line_count() - 1) + 1):
		if ln == _error_line: continue
		code.set_line_background_color(ln, Color(BYTheme.AMBER, 0.14))
		_sel_lines.append(ln)
	code.set_caret_line(clampi(line_from - 1, 0, code.get_line_count() - 1), false)
	code.center_viewport_to_caret()

func _clear_sel() -> void:
	for ln in _sel_lines:
		if ln < code.get_line_count() and ln != _error_line: code.set_line_background_color(ln, Color(0, 0, 0, 0))
	_sel_lines.clear()


# --- editing from the block view: every change is text surgery (BlockEdit), put into the CodeEdit as one undo step ---
func _bar_press(which: String) -> void:
	if not can_edit or not _commit_open_field(): return
	var sel := view.selected_row
	match which:
		"add": open_palette("")
		"dup": _report(_act("duplicate", sel, null))
		"del": _report(_act("delete", sel, null))
		"up": _report(_act("move", sel, -1))
		"down": _report(_act("move", sel, 1))
		"undo": _report(_act("undo", null, null))
		"redo": _report(_act("redo", null, null))

## The row of the first block whose first word is `word` (for tests and pictures), or -1.
func _row_of_word(word: String) -> int:
	if model == null: return -1
	for i in model.rows.size():
		var r: Dictionary = model.rows[i]
		if r.type in ["block", "ports", "comment"] and not r.items.is_empty() and r.items[0].s == word: return i
	return -1

func _report(err: String) -> void:
	if err != "":
		view.set_note(err)
		_result.text = err; _result.modulate = Color(1, 0.7, 0.55)

## The index of the row that holds the block when a row is meant: a closing row means its block.
func _block_row(i: int) -> int:
	if model == null or i < 0 or i >= model.rows.size(): return -1
	var r: Dictionary = model.rows[i]
	if r.type == "foot": return int(r.head)
	if r.type in ["block", "comment", "lua", "ports"]: return i
	return -1

func _act(op: String, a: Variant = null, b: Variant = null) -> String:
	if not can_edit: return "This is not your chip, so it cannot be changed."
	if view == null or not view.visible: return ""
	if model == null or model.source_text() != code.text: _reread()
	if model == null: return "This program is long: read it into blocks first."
	var ol := model.outline
	match op:
		"undo":
			if not code.has_undo(): return "There is nothing to undo."
			code.undo(); _after_text_change(); return ""
		"redo":
			if not code.has_redo(): return "There is nothing to redo."
			code.redo(); _after_text_change(); return ""
		"ports_add", "ports_remove":
			var pr := _block_row(int(a))
			if pr < 0 or model.rows[pr].type != "ports": return "Select a PORTS row first."
			return _apply(BlockEdit.ports_add(ol, model.rows[pr]) if op == "ports_add" else BlockEdit.ports_remove(ol, model.rows[pr]))
		"field", "luatext":
			var rk: int = int(a[0])
			var ik: int = int(a[1])
			if rk < 0 or rk >= model.rows.size(): return ""
			var r: Dictionary = model.rows[rk]
			if op == "luatext": return _apply(BlockEdit.set_field(ol, "luatext", r.rng, str(b)))
			var it: Dictionary = r.items[ik]
			if it.kind == "port":
				var nm := str(b).strip_edges().split(":")[0]
				var msg := BlockEdit.check_port(str(b).strip_edges())
				if msg != "": return msg
				if BlockEdit.port_taken(ol, r.node.ports, nm, it.rng): return "A port called '%s' is already declared." % nm
			return _apply(BlockEdit.set_field(ol, it.kind, it.rng, str(b), it.get("rng2", [])))
		"palette":
			open_palette(""); return ""
		"paste":
			if _clip.is_empty(): return "Nothing was copied yet."
			var tp = _target_slot(int(a), false)
			if tp is String: return tp
			return _apply(BlockEdit.insert_clip(ol, tp, _clip))
	var bi := _block_row(int(a)) if a is int else -1
	if bi < 0:
		if op == "delete" or op == "duplicate" or op == "move" or op == "copy" or op == "cut" or op == "drop":
			return "Select a block first. The rows that say ELSE or NOTHING HERE YET belong to the block around them." if (a is int and int(a) >= 0) else "Select a block first."
		return ""
	var row: Dictionary = model.rows[bi]
	var slot := BlockEdit.slot_of(row)
	match op:
		"delete": return _apply(BlockEdit.delete_block(ol, slot))
		"duplicate": return _apply(BlockEdit.duplicate_block(ol, slot))
		"copy":
			_clip = BlockEdit.clip_from(ol, slot)
			DisplayServer.clipboard_set(BlockEdit.clip_text(_clip))
			_result.text = "Copied the block."; _result.modulate = Color(1, 1, 1, 0.7)
			return ""
		"cut":
			_clip = BlockEdit.clip_from(ol, slot)
			DisplayServer.clipboard_set(BlockEdit.clip_text(_clip))
			return _apply(BlockEdit.delete_block(ol, slot))
		"move":
			var list: Array = row.list
			var idx: int = row.idx
			var u0 := BlockEdit.unit_idx(list, idx)
			if int(b) < 0:
				if u0 == 0: return "It is already the first one here."
				return _apply(BlockEdit.move_block(ol, slot, {"list": list, "idx": BlockEdit.unit_idx(list, u0 - 1), "body": row.body, "owner": row.owner}))
			var j := idx + 1
			if j >= list.size(): return "It is already the last one here."
			while j < list.size() - 1 and list[j].kind == "comment" and list[j].attached: j += 1
			return _apply(BlockEdit.move_block(ol, slot, {"list": list, "idx": j + 1, "body": row.body, "owner": row.owner}))
		"drop":
			var to_row: int = int(b[0])
			var half: int = int(b[1])
			var ts = _drop_slot(to_row, half)
			if ts is String: return ts
			return _apply(BlockEdit.move_block(ol, slot, ts))
	return ""

## Where a drop on a row lands: a slot, or a sentence saying why not.
func _drop_slot(to_row: int, half: int) -> Variant:
	if to_row < 0 or to_row >= model.rows.size(): return "Drop it on a block."
	var r: Dictionary = model.rows[to_row]
	match r.type:
		"block", "comment", "lua", "ports":
			if half == 0: return BlockEdit.slot_of(r)
			if r.get("container", false): return BlockEdit.into_slot(r.into_body, r.into_owner)
			return BlockEdit.after_slot(r)
		"sub", "empty": return BlockEdit.into_slot(r.into_body, r.into_owner)
		"foot":
			if half == 0:
				var lb: Dictionary = r.node.bodies.back()
				return {"list": lb.nodes, "idx": lb.nodes.size(), "body": lb, "owner": r.node}
			return BlockEdit.after_slot(r)
	return "Drop it on a block."

## The place a new block goes when row i is selected: inside a block that is open, else behind it. i < 0: the end of the program.
func _target_slot(i: int, top_only: bool) -> Variant:
	var ol := model.outline
	if i < 0 or i >= model.rows.size():
		return {"list": ol.nodes, "idx": ol.nodes.size(), "body": null, "owner": null}
	var r: Dictionary = model.rows[i]
	var s: Dictionary = {}
	match r.type:
		"block":
			s = BlockEdit.into_slot(r.into_body, r.into_owner) if r.get("container", false) else BlockEdit.after_slot(r)
		"comment", "lua", "ports", "foot": s = BlockEdit.after_slot(r)
		"sub", "empty": s = BlockEdit.into_slot(r.into_body, r.into_owner)
	if top_only and s.owner != null:
		var j := i
		while j >= 0 and not (model.rows[j].depth == 0 and model.rows[j].type in ["block", "comment", "lua", "ports"]): j -= 1
		if j < 0: return {"list": ol.nodes, "idx": ol.nodes.size(), "body": null, "owner": null}
		return BlockEdit.after_slot(model.rows[j])
	return s

func _apply(res: Dictionary) -> String:
	if not res.ok: return str(res.error)
	if not res.changed: return ""
	var old := code.text
	if model != null and model.source_text() != old: return "The program changed under the blocks. Try again."
	BlockEdit.apply_to(code, old, res.text)
	if code.text.replace("\r", "") != String(res.text).replace("\r", ""):
		# what is in the editor is not what was worked out (a fault in putting the change in): take it back, and say so
		if code.has_undo(): code.undo()
		if code.text != old: code.text = old
		_pre = {}
		_after_text_change()
		return "That change did not land the way it was worked out, so it was taken back. Nothing was changed."
	_pre = res.get("pre", {})
	_pending_sel_line = -1
	if int(res.sel) >= 0: _pending_sel_line = 1 + code.text.left(mini(int(res.sel), code.text.length())).count("\n")
	_after_text_change()
	_pending_sel_line = -1
	return ""

func _after_text_change() -> void:
	_clear_sel()
	_error_line = -1
	_reread()
	_update_dirty()

# --- the block list ---
func open_palette(prefill: String) -> void:
	if not can_edit or palette == null or not _commit_open_field(): return
	palette.open(prefill)
	_place_center(palette)

func _on_palette_chosen(id: String) -> void:
	var d := BlockDefs.by_id(id)
	if d.is_empty() or model == null: return
	if model.source_text() != code.text: _reread()
	var ol := model.outline
	var sel := view.selected_row
	var err := ""
	if d.get("branch", "") != "":
		var ifn: Variant = _if_node_of(sel)
		if ifn == null: err = "Select an if block first, then add an else to it."
		else: err = _apply(BlockEdit.add_branch(ol, ifn, d.branch == "elseif"))
	elif d.get("once", "") != "" and _has_function(d.once) >= 0:
		view.select_row(_has_function(d.once))
		err = ""
		_result.text = "There is already a '%s' block. Only the last one of a kind runs, so it was selected instead." % d.label
		_result.modulate = Color(1, 1, 1, 0.7)
	elif d.get("ports", "") != "" and _ports_row(d.ports) >= 0:
		view.select_row(_ports_row(d.ports))
		_result.text = "This program already has that PORTS line, so it was selected."
		_result.modulate = Color(1, 1, 1, 0.7)
	else:
		var slot: Variant
		if d.get("ports", "") == "outputs" and _ports_row("inputs") >= 0: slot = BlockEdit.after_slot(model.rows[_ports_row("inputs")])
		elif d.get("ports", "") != "": slot = {"list": ol.nodes, "idx": 0, "body": null, "owner": null}
		else: slot = _target_slot(sel, d.get("top", false))
		var tmpl: String = d.tmpl
		if id == "if" or id == "if_else": tmpl = tmpl.replace("inputs.A ~= 0", _default_cond(slot))
		err = _apply(BlockEdit.insert_clip(ol, slot, BlockEdit.clip_of_text(tmpl)))
		if err == "" and String(d.tmpl).contains("(p,") or String(d.tmpl).contains("(p)"):
			if not _in_player_loop(sel):
				_result.text = "This block uses the player p. Put it inside a 'for each player' block, or change p to the player you mean."
				_result.modulate = Color(1, 0.85, 0.5)
	_report(err)
	if view.visible: view.grab_focus()

## The test a new if block starts with. It names something that exists: the value of the event it is in, else a declared input,
## else a declared output, else just true. (A made-up input name would read as nil, and nil ~= 0 is true.)
func _default_cond(slot: Dictionary) -> String:
	var ol := model.outline
	for nd in ol.nodes:
		if nd.kind == "function" and ol.text_of(nd.name).strip_edges() == "on_input" and _holds_list(nd, slot.list):
			var ps := ol.text_of(nd.params).split(",")
			if ps.size() >= 2 and ps[1].strip_edges().is_valid_identifier(): return "%s ~= 0" % ps[1].strip_edges()
			break
	var ins := BlockEdit.port_names(ol, "inputs")
	if not ins.is_empty(): return "inputs.%s ~= 0" % ins[0]
	var outs := BlockEdit.port_names(ol, "outputs")
	if not outs.is_empty(): return "outputs.%s ~= 0" % outs[0]
	return "true"

func _holds_list(nd: Dictionary, list: Array) -> bool:
	for b in nd.bodies:
		if is_same(b.nodes, list): return true
		for x in b.nodes:
			if _holds_list(x, list): return true
	return false

func _has_function(name: String) -> int:
	for i in model.rows.size():
		var r: Dictionary = model.rows[i]
		if r.type == "block" and r.depth == 0 and r.node.kind == "function" and model.outline.text_of(r.node.name).strip_edges() == name: return i
	return -1

func _ports_row(kind: String) -> int:
	for i in model.rows.size():
		if model.rows[i].type == "ports" and model.rows[i].node.ports == kind: return i
	return -1

func _if_node_of(i: int) -> Variant:
	if i < 0 or i >= model.rows.size(): return null
	var r: Dictionary = model.rows[i]
	var nd: Variant = r.node
	if r.type == "sub" or r.type == "empty": nd = r.get("into_owner")
	if nd is Dictionary and nd.kind == "if": return nd
	return null

func _in_player_loop(i: int) -> bool:
	var j := i
	while j >= 0:
		var r: Dictionary = model.rows[j]
		if r.type == "block" and not r.items.is_empty() and r.items[0].s == "FOR EACH": return true
		if r.type == "block" and not r.items.is_empty() and r.items[0].s == "WHEN USED": return true
		j -= 1
	return false

# --- the start page of a new chip: recipes ---
func _build_start() -> ScrollContainer:
	var sc := ScrollContainer.new()
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.visible = false
	var vb := VBoxContainer.new(); vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL; vb.add_theme_constant_override("separation", 8)
	sc.add_child(vb)
	var h := Label.new(); h.text = "A new chip. Start from a recipe."; h.add_theme_font_size_override("font_size", 22)
	vb.add_child(h)
	var t := Label.new(); t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; t.modulate = BYTheme.MUTED
	t.text = "A chip is a small program that wires to other gadgets. Pick a recipe, change what you like, press Upload, then use the wire tool to connect it. Ports only exist after the first upload."
	vb.add_child(t)
	for rc in LogicExamples.RECIPES:
		var b := Button.new(); b.focus_mode = Control.FOCUS_NONE; b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text = "%s\n%s\nNeeds: %s%s" % [String(rc.name).replace(" (trusted)", ""), rc.blurb, rc.gadgets, "   (trusted)" if rc.trusted else ""]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size = Vector2(120, 0)
		b.pressed.connect(_pick_recipe.bind(String(rc.name)))
		vb.add_child(b)
	var row := HFlowContainer.new(); row.add_theme_constant_override("h_separation", 8); vb.add_child(row)
	row.add_child(_btn("Blank program", func(): _leave_start("", false)))
	row.add_child(_btn("Plain template (two inputs, one output)", func(): _leave_start(LogicExamples.TEMPLATE, false)))
	row.add_child(_btn("Write it as text", func(): _leave_start(LogicExamples.TEMPLATE, true)))
	return sc

func _pick_recipe(name: String) -> void:
	_leave_start(LogicExamples.EXAMPLES[name], false)

## Leaves the start page with `text`. mode: the view the player pressed (-1: none, then the view follows from the choice, and a recipe
## does not change the view that is saved for the next chip).
func _leave_start(text: String, as_text: bool, mode := -1) -> void:
	_start.visible = false
	_upload_btn.disabled = not can_edit
	code.text = text
	code.clear_undo_history()
	code.set_caret_line(0)
	_prev_lines = code.text.split("\n")
	if mode >= 0: _set_view(mode, true, true)
	else: _set_view(VIEW_TEXT if as_text else (VIEW_BLOCKS if view_mode == VIEW_TEXT else view_mode), true, as_text)
	_update_dirty()

func show_start() -> void:
	_start.visible = true
	_upload_btn.disabled = true   # the program is not there yet: there is nothing to send
	view.visible = false; code.visible = false; _blockbar.visible = false
	_show_hints([])

# --- unsent changes: the question on closing, and drafts ---
func _build_ask() -> PanelContainer:
	var pc := PanelContainer.new()
	pc.visible = false
	var sb := StyleBoxFlat.new(); sb.bg_color = BYTheme.PANEL_LIGHT; sb.border_color = BYTheme.AMBER; sb.set_border_width_all(1); sb.set_corner_radius_all(BYTheme.R)
	sb.set_content_margin_all(14)
	pc.add_theme_stylebox_override("panel", sb)
	pc.custom_minimum_size = Vector2(540, 0)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 10); pc.add_child(vb)
	var l := Label.new(); l.text = "This program has changes that were not uploaded."; l.add_theme_font_size_override("font_size", 18); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(l)
	var l2 := Label.new(); l2.text = "Keep draft saves it on this computer, and you can get it back the next time you open this chip or a new empty chip."
	l2.modulate = BYTheme.MUTED; l2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(l2)
	var row := HFlowContainer.new(); row.add_theme_constant_override("h_separation", 8); vb.add_child(row)
	var bu := _btn("Upload", func(): _ask.visible = false; upload(true))
	var bk := _btn("Keep draft", func(): _ask.visible = false; _save_draft(); close(true))
	var bd := _btn("Discard", func(): _ask.visible = false; ChipDrafts.drop(_draft_key()); ChipDrafts.drop(_src_key); close(true))
	var bc := _btn("Keep editing", func(): _ask.visible = false; _refocus())
	for b in [bu, bk, bd, bc]: row.add_child(b)
	return pc

func _refocus() -> void:
	if view.visible and view_mode == VIEW_BLOCKS: view.grab_focus()
	elif code.visible: code.grab_focus()
	elif view.visible: view.grab_focus()

func _world_meta() -> Dictionary:
	return {"map": Game.map_id, "mode": Game.mode_id, "sess": ChipDrafts.run_id() + "_" + str(Game.world_serial)}

## What the editor was opened in; taken now when it was not set by open() (an editor made without it).
func _om() -> Dictionary:
	if _open_meta.is_empty(): _open_meta = _world_meta()
	return _open_meta

func _server_prefix() -> String: return String(Game.server_name).md5_text().left(8)

func _base_key() -> String:
	if pid <= 0: return ""
	return "%s_%d" % [_server_prefix(), pid]

func _draft_key() -> String:
	var b := _base_key()
	return b + _key_suffix if b != "" else ""

func dirty() -> bool:
	return can_edit and pid > 0 and visible and _pending_text() != _accepted_text

## The program with the value that is being typed in an open field put in (when that value is acceptable): what Upload would send
## after the field is committed. Without an open field it is the text of the editor.
func _pending_text() -> String:
	if view == null or not view.is_editing() or model == null or model.source_text() != code.text: return code.text
	var p: Dictionary = view.pending_edit()
	if p.is_empty(): return code.text
	var res := BlockEdit.set_field(model.outline, p.kind, p.rng, p.text, p.extra)
	return String(res.text) if res.ok and res.changed else code.text

## Puts an open field into the program. false when the field was refused: the reason is shown and the action that asked must stop.
func _commit_open_field() -> bool:
	if view == null or not view.is_editing(): return true
	if view.commit_edit(): return true
	_report(view.note_error())
	return false

func _update_dirty() -> void:
	if _title == null or pid <= 0: return
	# the mark comes first, so that a title that is cut short at a large interface size still shows it
	var mark := ""
	if dirty(): mark = "* " if _is_narrow() else "(unsent) "
	_title.text = "%sChip #%d%s" % [mark, pid, "" if can_edit else "  (read-only: not your chip)"]
	_title.tooltip_text = "This program has changes that were not uploaded." if dirty() else ""

## What a draft belongs to: the map and mode, this run of the game and which world of it, and the text of the server it was made from.
func _draft_meta() -> Dictionary:
	return {"map": _om().map, "mode": _om().mode, "sess": _om().sess, "base": _loaded_text.md5_text(), "empty": _loaded_text == ""}

## A draft comes back by itself only when it is for this very world (same run and session) or for the same map and the same server text.
func _draft_is_ours(meta: Dictionary, server_text: String) -> bool:
	if meta.is_empty() or meta.get("map", "") != _om().map or meta.get("mode", "") != _om().mode: return false
	if meta.get("sess", "") == _om().sess: return true
	return server_text != "" and meta.get("base", "") == server_text.md5_text()

func _open_offered_draft() -> void:
	if not can_edit or _offered_draft == "": return
	_offer_btn.visible = false
	_start.visible = false
	_upload_btn.disabled = false
	code.text = _offered_draft
	_prev_lines = code.text.split("\n")
	_restored_draft = true
	_draft_saved = _offered_draft
	_offered_draft = ""
	_src_key = _offered_key; _offered_key = ""
	_draft_btn.visible = true
	_result.text = "This is an unsent draft that was kept on this computer. It may be from another chip or another game: check that it is the program you want before you upload it."
	_result.modulate = Color(1, 0.85, 0.5)
	_set_view(VIEW_BLOCKS if view_mode == VIEW_TEXT else view_mode, true, false)
	_update_dirty()

func _save_draft() -> void:
	if not can_edit or pid <= 0: return
	var t := _pending_text()
	if t == _accepted_text: ChipDrafts.drop(_draft_key()); _draft_saved = ""
	elif ChipDrafts.save(_draft_key(), t, _draft_meta()): _draft_saved = t

func _autosave_draft() -> void:
	if visible and dirty() and _pending_text() != _draft_saved: _save_draft()

func _discard_draft() -> void:
	ChipDrafts.drop(_draft_key()); ChipDrafts.drop(_src_key); _src_key = ""
	_draft_btn.visible = false
	_restored_draft = false
	code.text = _accepted_text
	code.clear_undo_history()
	_draft_saved = ""
	_result.text = "The draft was thrown away. This is the program on the server."
	_result.modulate = Color(1, 1, 1, 0.7)
	_prev_lines = code.text.split("\n")
	_after_text_change()

func _admin(cmd: String) -> void:
	Net.to_server(LogicManager.ADMIN, [cmd, _admin_name.text])

func _is_admin() -> bool:
	var me := Game.me()
	return me != null and (me.admin or me.id == 1 and not Net.is_dedicated())

# --- open / close ---
func open(chip_pid: int) -> void:
	var p := lm.world.props.get_prop(chip_pid)
	if p == null: return
	if lm.kind_of_prop(p) != "chip":
		Net.to_server(LogicManager.CODE_REQ, [chip_pid]); return   # the server answers with the config panel
	pid = chip_pid
	var me := Game.me()
	can_edit = me != null and (p.owner_peer == me.id or _is_admin())
	_title.text = "Chip #%d%s" % [pid, "" if can_edit else "  (read-only: not your chip)"]
	code.editable = can_edit
	_upload_btn.disabled = true; _stop_btn.disabled = not can_edit; _examples.disabled = not can_edit   # Upload waits for the program to arrive (on_code)
	_admin_box.visible = _is_admin()
	_result.text = ""; _console.clear(); _error_line = -1
	_sel_lines.clear(); _big_ok = false; _first_code = true
	_start.visible = false; _ask.visible = false; palette.visible = false; _draft_btn.visible = false
	_restored_draft = false; _close_after_upload = false; _draft_saved = ""; _upload_count = 0
	_offer_btn.visible = false; _offered_draft = ""; _offered_key = ""; _src_key = ""; _key_suffix = ""; _sent_q.clear(); _pre = {}
	_open_meta = _world_meta()
	view.editable = can_edit
	code.text = "-- loading..."
	_accepted_text = code.text
	_loaded_text = ""
	model = null
	_prev_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Engine.set_meta("ui_modal", true)
	visible = true
	_set_view(clampi(int(Config.setting("code_view", DEFAULT_VIEW)), 0, 2))
	_draft_timer.start()
	Net.to_server(LogicManager.CODE_REQ, [pid])
	on_status(pid)

## Closing while open (map change, kick, quit) must not leave the game thinking a window is up.
func _exit_tree() -> void:
	if visible:
		if can_edit and pid > 0 and code != null and _pending_text() != _accepted_text: _save_draft()
		visible = false
		Engine.set_meta("ui_modal", false)
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func close(force := false) -> void:
	if not visible: return
	if not force and not _commit_open_field(): return   # a value that was refused is not thrown away: the reason is shown
	if not force and dirty():
		if _ask.visible:
			_ask.visible = false; _refocus()
		else:
			_ask.visible = true
			_place_center(_ask)
		return
	_ask.visible = false
	_draft_timer.stop()
	visible = false
	Engine.set_meta("ui_modal", false)
	Net.to_server(LogicManager.CHIP_CTL, [pid, "unwatch"])
	Input.mouse_mode = _prev_mouse if _prev_mouse == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
	pid = 0

func _unhandled_input(event: InputEvent) -> void:
	if not visible: return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if _ask.visible: _ask.visible = false; _refocus()
		else: close()
	get_viewport().set_input_as_handled()

func _on_code_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed: return
	if event.keycode == KEY_ESCAPE:
		if _ask.visible: _ask.visible = false
		else: close()
		code.accept_event()
	elif event.keycode == KEY_B and (event.ctrl_pressed or event.meta_pressed):
		_cycle_view(); code.accept_event()
	elif (event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER) and event.ctrl_pressed:
		upload(); code.accept_event()
	elif (event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER) and code.editable:
		_smart_enter(); code.accept_event()

static func _indent_of(line: String) -> int:
	var n := 0
	while n < line.length() and line[n] == " ": n += 1
	return n

static func is_opener(line: String) -> bool:
	var s := line.strip_edges()
	if s.begins_with("--"): return false
	for w in OPENERS: if s.ends_with(" " + w) or s == w: return true
	if s.ends_with("{") or s.ends_with("("): return true
	if (s.begins_with("function ") or s.contains(" function ") or s.contains("function(")) and s.ends_with(")"): return true
	return false

func _smart_enter() -> void:
	var ln := code.get_caret_line()
	var col := code.get_caret_column()
	var before := code.get_line(ln).substr(0, col)
	var ind := _indent_of(before)
	var extra := 2 if is_opener(before) else 0
	if code.has_selection(): code.delete_selection()
	code.insert_text_at_caret("\n" + " ".repeat(ind + extra))

func _on_text_changed() -> void:
	_close_after_upload = false   # the program is no longer the one that was sent
	if _error_line >= 0 and _error_line < code.get_line_count():
		code.set_line_background_color(_error_line, Color(0, 0, 0, 0))
	_error_line = -1
	var lines := code.text.split("\n")
	# only a key typed on the caret line may re-indent that line; undo, redo and block edits never do
	var typed := lines.size() == _prev_lines.size()
	if typed:
		var ln0 := code.get_caret_line()
		for k in lines.size():
			if lines[k] != _prev_lines[k] and k != ln0: typed = false; break
	_prev_lines = lines
	_update_dirty()
	_update_bar()
	if _fixing: return
	_clear_sel()
	if view != null and view.visible and not (model != null and model.source_text() == code.text): _reread_timer.start()
	if not typed: return
	var ln := code.get_caret_line()
	var s := code.get_line(ln)
	var t := s.strip_edges()
	if t in DEDENT or t.begins_with("elseif ") and false:
		if code.get_caret_column() != s.length(): return
		var prev := ln - 1
		while prev >= 0 and code.get_line(prev).strip_edges() == "": prev -= 1
		if prev < 0: return
		var pl := code.get_line(prev)
		var target := _indent_of(pl) - (0 if is_opener(pl) else 2)
		if t == "else" and not is_opener(pl): target = _indent_of(pl) - 2
		target = maxi(target, 0)
		if _indent_of(s) > target:
			_fixing = true
			code.set_line(ln, " ".repeat(target) + t)
			code.set_caret_column(target + t.length())
			_fixing = false

func _set_text(t: String) -> void:
	if not can_edit: return
	_start.visible = false
	_upload_btn.disabled = false
	if code.visible != (view_mode != VIEW_BLOCKS) or view.visible != (view_mode != VIEW_TEXT): _set_view(view_mode, false)
	code.text = t
	_error_line = -1
	code.set_caret_line(0)
	_prev_lines = code.text.split("\n")
	_update_dirty()
	_reread()

func _on_example(i: int) -> void:
	if i > 0: _set_text(LogicExamples.EXAMPLES[LogicExamples.NAMES[i - 1]])
	_examples.select(0)

func _on_stop() -> void:
	var st: Dictionary = lm.statuses.get(pid, {})
	Net.to_server(LogicManager.CHIP_CTL, [pid, "stop" if st.get("state", 0) == Gadget.S_RUN else "start"])

# --- upload ---
func upload(close_after := false) -> void:
	if not visible or not can_edit or _start.visible: return
	if _first_code:   # the program has not arrived: sending now would replace it with the placeholder
		_result.text = "The program has not arrived yet. Upload is possible when it has."; _result.modulate = Color(1, 0.85, 0.5)
		return
	if not _commit_open_field(): return   # a value that is still being typed goes in first, or Upload does not happen
	_close_after_upload = close_after
	_sent_text = code.text
	_sent_q.append(_sent_text)
	var bytes := code.text.to_utf8_buffer()
	var count := maxi(1, ceili(float(bytes.size()) / LogicManager.PART))
	_result.text = "Uploading..."; _result.modulate = Color(1, 1, 1, 0.7)
	for i in count:
		Net.to_server(LogicManager.CODE_PART, [pid, i, count, bytes.slice(i * LogicManager.PART, (i + 1) * LogicManager.PART)])

# --- server messages ---
## A draft for this chip comes back by itself only when it is for this very world; any other is offered (never put in by itself), and new work
## is then saved under the other key so the offer is not overwritten. A new empty chip is offered the newest draft kept from this server.
func _find_draft(server_text: String, shown: String) -> void:
	var base := _base_key()
	var keys := [base, base + "_b"]
	keys.sort_custom(func(a: String, b: String) -> bool: return ChipDrafts.modified(a) > ChipDrafts.modified(b))
	var restored := ""
	var offer := ""
	for k: String in keys:
		var d: Variant = ChipDrafts.load_text(k)
		if d == null or String(d) == shown: continue
		if _draft_is_ours(ChipDrafts.load_meta(k), server_text):
			restored = k; break
		if offer == "": offer = k
	if restored != "":
		var d := String(ChipDrafts.load_text(restored))
		_key_suffix = restored.trim_prefix(base)
		code.text = d
		_prev_lines = code.text.split("\n")
		_restored_draft = true
		_draft_saved = d
		_draft_btn.visible = true
		_result.text = "Your unsent changes from last time are back. They are not uploaded yet."
		_result.modulate = Color(1, 0.85, 0.5)
		return
	if offer == "" and server_text == "":   # a chip that is new (the old one may be gone, with its number): the newest draft kept from this server
		offer = ChipDrafts.newest_with_prefix(_server_prefix() + "_", keys)
		if offer != "" and String(ChipDrafts.load_text(offer)) == shown: offer = ""
	if offer == "": return
	_offered_draft = String(ChipDrafts.load_text(offer)); _offered_key = offer
	_key_suffix = "_b" if offer == base else ""
	_offer_btn.text = "Open the unsent draft kept for a chip with this number" if offer.begins_with(base) else "Open the newest unsent draft kept from this server"
	_offer_btn.visible = true

func on_code(chip_pid: int, text: String) -> void:
	if chip_pid != pid or not visible: return
	_loaded_text = text
	var shown := text if text != "" or not can_edit else LogicExamples.TEMPLATE
	code.text = shown
	_accepted_text = shown
	code.clear_undo_history()
	_prev_lines = code.text.split("\n")
	_sel_lines.clear()
	if _first_code:
		_first_code = false
		_upload_btn.disabled = not can_edit
		# a draft left by an earlier visit comes back, and says so
		if can_edit: _find_draft(text, shown)
		# a long program opens as text; the view used last is kept for the rest
		if code.text.length() > BIG_PROGRAM and view_mode != VIEW_TEXT: _set_view(VIEW_TEXT)
		# a chip with no program yet opens on the start page
		elif text == "" and can_edit and not _restored_draft: show_start()
	_update_dirty()
	_reread()

func on_result(chip_pid: int, ok: bool, text: String) -> void:
	if chip_pid != pid or not visible: return
	if not _sent_q.is_empty(): _sent_text = _sent_q.pop_front()   # the answer is for the oldest text sent, not the newest
	_result.text = text
	_result.modulate = Color(0.6, 1, 0.65) if ok else Color(1, 0.5, 0.45)
	if ok:
		_accepted_text = _sent_text
		_loaded_text = _sent_text
		_offer_btn.visible = false; _offered_draft = ""; _offered_key = ""
		_upload_count += 1
		ChipDrafts.drop(_draft_key()); ChipDrafts.drop(_src_key); _src_key = ""; _draft_saved = ""; _draft_btn.visible = false
		_update_dirty()
		_result.text = text + _wire_sentence()
		if _close_after_upload:
			_close_after_upload = false
			if code.text == _sent_text and _pending_text() == _sent_text: close(true)
			else: _result.text = text + "  The program was changed after Upload was pressed, so the editor stays open."
		return
	_close_after_upload = false
	var rx := RegEx.new(); rx.compile("^line (\\d+)")
	var m := rx.search(text)
	if m:
		_error_line = clampi(int(m.get_string(1)) - 1, 0, code.get_line_count() - 1)
		code.set_line_background_color(_error_line, Color(1, 0.2, 0.2, 0.28))
		code.set_caret_line(_error_line)
		code.center_viewport_to_caret()

## After the first good upload of a chip with ports and no wires yet: what to do next.
func _wire_sentence() -> String:
	if lm == null: return ""
	for w in lm.wires: if w[0] == pid or w[2] == pid: return ""
	var h := GadgetDefs.parse_header(_sent_text)
	if h.error != "" or (h.ins.is_empty() and h.outs.is_empty()): return ""
	if not h.ins.is_empty() and not h.outs.is_empty(): return "  Now use the wire tool to connect %s and %s." % [h.ins[0][0], h.outs[0][0]]
	if not h.outs.is_empty(): return "  Now use the wire tool to connect %s to another gadget." % h.outs[0][0]
	return "  Now use the wire tool to connect another gadget to %s." % h.ins[0][0]

func on_console(chip_pid: int, lines: Array) -> void:
	if chip_pid != pid or not visible: return
	for l in lines: _console.add_text(str(l) + "\n")

func on_status(chip_pid: int) -> void:
	if chip_pid != pid or not visible: return
	var st: Dictionary = lm.statuses.get(pid, {})
	var s: int = st.get("state", 0)
	var names := ["empty", "RUNNING", "ERROR", "STOPPED"]
	_status.text = "Status: %s\nLast event: %d ops   Memory: %d entries" % [names[s], st.get("ops", 0), st.get("entries", 0)]
	_status.modulate = [Color(0.8, 0.8, 0.8), Color(0.55, 1, 0.6), Color(1, 0.5, 0.45), Color(1, 0.85, 0.4)][s]
	if s == Gadget.S_ERROR: _status.text += "\n" + str(st.get("text", ""))
	var pr := GadgetDefs.parse_ports_string(st.get("ports", ";"))
	_ports.text = "Inputs: %s\nOutputs: %s" % [", ".join(pr[0].map(func(x): return "%s:%s" % x)), ", ".join(pr[1].map(func(x): return "%s:%s" % x))]
	_stop_btn.text = "Stop" if s == Gadget.S_RUN else "Start"

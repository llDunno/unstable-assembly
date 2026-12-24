class_name BlockPalette
extends PanelContainer
## The list of blocks (docs/plans/BLOCK_CODING.md screen C): type to search, Up and Down to move, Enter or a click to place, Esc to close.
## Everything on it comes from BlockDefs (our words). No animation. It sits over the editor and takes the keys while it is open.
signal chosen(def_id: String)
signal closed
var _search: LineEdit
var _list: ItemList
var _hint: Label
var _ids: Array = []    ## per list item: block id, or "" for a heading

func _init() -> void:
	visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = BYTheme.PANEL_LIGHT; sb.border_color = BYTheme.AMBER; sb.set_border_width_all(1); sb.set_corner_radius_all(BYTheme.R)
	sb.set_content_margin_all(10)
	add_theme_stylebox_override("panel", sb)
	custom_minimum_size = Vector2(440, 0)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 6)
	add_child(vb)
	var title := Label.new(); title.text = "Add a block"; title.add_theme_font_size_override("font_size", 18)
	vb.add_child(title)
	_search = LineEdit.new(); _search.placeholder_text = "Type to search: timer, output, if, button..."
	_search.text_changed.connect(func(_t): _fill())
	_search.gui_input.connect(_on_search_input)
	vb.add_child(_search)
	_list = ItemList.new(); _list.custom_minimum_size = Vector2(0, 280); _list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.allow_reselect = true
	_list.item_clicked.connect(func(i: int, _p: Vector2, btn: int): if btn == MOUSE_BUTTON_LEFT: _choose(i))
	_list.item_activated.connect(_choose)
	vb.add_child(_list)
	_hint = Label.new(); _hint.add_theme_font_size_override("font_size", 13); _hint.modulate = BYTheme.MUTED
	_hint.text = "Enter places the block, Esc closes"
	vb.add_child(_hint)

func open(prefill := "") -> void:
	visible = true
	_search.text = prefill
	_fill()
	_search.grab_focus()
	_search.caret_column = _search.text.length()

func close() -> void:
	if not visible: return
	visible = false
	closed.emit()

func _fill() -> void:
	_list.clear()
	_ids.clear()
	var found := BlockDefs.search(_search.text)
	var q := _search.text.strip_edges() != ""
	for g in BlockDefs.GROUPS:
		var any := false
		for d in found:
			if d.group != g: continue
			if not any:
				any = true
				var hi := _list.add_item(g.to_upper(), null, false)
				_list.set_item_custom_fg_color(hi, BYTheme.MUTED)
				_ids.append("")
			var txt: String = d.label + "      " + d.lua + ("      needs trust" if d.get("needs", "") == "trusted" else "")
			var ii := _list.add_item(txt)
			_list.set_item_tooltip(ii, "Needs trust: an admin of this server must trust you first." if d.get("needs", "") == "trusted" else "")
			_ids.append(d.id)
	if q:
		for i in _ids.size():
			if _ids[i] != "": _list.select(i); break
	if found.is_empty():
		var ni := _list.add_item("Nothing matches. Try another word.", null, false)
		_list.set_item_custom_fg_color(ni, BYTheme.MUTED)
		_ids.append("")

func _choose(i: int) -> void:
	if i < 0 or i >= _ids.size() or _ids[i] == "": return
	var id: String = _ids[i]
	close()
	chosen.emit(id)

func _on_search_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed: return
	match event.keycode:
		KEY_ESCAPE: close(); _search.accept_event()
		KEY_DOWN: _step(1); _search.accept_event()
		KEY_UP: _step(-1); _search.accept_event()
		KEY_ENTER, KEY_KP_ENTER:
			var sel := _list.get_selected_items()
			if sel.is_empty():
				for i in _ids.size():
					if _ids[i] != "": sel = PackedInt32Array([i]); break
			if not sel.is_empty(): _choose(sel[0])
			_search.accept_event()

func _step(d: int) -> void:
	var sel := _list.get_selected_items()
	var i: int = sel[0] if not sel.is_empty() else (-1 if d > 0 else _ids.size())
	i += d
	while i >= 0 and i < _ids.size() and _ids[i] == "": i += d
	if i >= 0 and i < _ids.size():
		_list.select(i)
		_list.ensure_current_is_visible()

## For tests: ids of the entries shown now (headings left out).
func shown_ids() -> Array:
	return _ids.filter(func(x): return x != "")

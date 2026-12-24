class_name WTabAccessories
extends HBoxContainer
## Accessories tab: pieces for the ten attachment points. Search and point filters, a card per piece, the list of what is worn and
## placement with tap buttons (nudge, turn, tilt, size) held inside the 10 cm the format allows.
var s: WardrobeScreen
var _search: LineEdit
var _point_filter := ""
var _points: OptionButton
var _cards: Array[ItemCard] = []
var _flow: VBoxContainer
var _worn_flow: VBoxContainer
var _worn_caps: Label
var _place: VBoxContainer
var _selected := -1           ## index into draft.acc
var _built_for := ""

func _init(screen: WardrobeScreen) -> void:
	s = screen
	add_theme_constant_override("separation", 16)
	var left := UIKit.vbox(8)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_child(UIKit.caps("Pieces"))
	_search = UIKit.line_edit("Search by name", "", 24)
	_search.text_changed.connect(func(_t: String): _filter())
	_search.add_theme_font_size_override("font_size", 20)
	left.add_child(_search)
	var pts: Array = [""] + Wardrobe.BOX.keys()
	_points = UIKit.option(pts.map(func(p): return "All points" if p == "" else Wardrobe.POINT_TITLES[p]))
	_points.item_selected.connect(func(i: int): _point_filter = pts[i]; _filter())
	left.add_child(_points)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_flow = VBoxContainer.new()
	_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_flow.add_theme_constant_override("separation", 8)
	sc.add_child(_flow)
	left.add_child(sc)
	add_child(left)
	var right := UIKit.vbox(8)
	right.custom_minimum_size.x = 340
	_worn_caps = UIKit.caps("On the preview")
	right.add_child(_worn_caps)
	var wsc := ScrollContainer.new(); wsc.custom_minimum_size.y = 150
	wsc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_worn_flow = VBoxContainer.new(); _worn_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_worn_flow.add_theme_constant_override("separation", 4)
	wsc.add_child(_worn_flow)
	right.add_child(wsc)
	_place = _placement_panel()
	right.add_child(_place)
	add_child(right)

func refresh() -> void:
	var sig := "%d|%d" % [WardrobeStore.bank.size(), WardrobeStore.kept_ids().size()]
	if sig != _built_for: _build_cards(); _built_for = sig
	_selected = clampi(_selected, -1, s.draft.acc.size() - 1)
	_worn_caps.text = "ON YOU" if s.draft.same(s.worn) else "ON THE PREVIEW, NOT WORN YET"   # a piece that was only tried on is not worn until Wear
	_worn_list()
	_place.visible = _selected >= 0
	for c in _cards: c.set_active(_worn_count(c.item) > 0)
	_filter()

func _worn_count(it: Dictionary) -> int:
	var n := 0
	for a in s.draft.acc:
		if _is_piece(a, it): n += 1
	return n

static func _is_piece(a: Outfit.Acc, it: Dictionary) -> bool:
	var id: Variant = it.get("id")
	if a.is_custom(): return id is String and Wardrobe.hex(a.key) == id
	return id is int and a.id == id

func _build_cards() -> void:
	for c in _flow.get_children(): c.queue_free()
	_cards.clear()
	var items: Array[Dictionary] = []
	for id in WardrobeSource.accessory_ids(): items.append(WardrobeSource.item(id))
	for hex in WardrobeStore.kept_ids(): items.append(WardrobeStore.baked(hex))
	for it in items:
		if it.is_empty(): continue
		var card := ItemCard.new().setup(it, [["add", "Try on"], ["off", "Take off"]])
		card.acted.connect(func(a: String): _on_card(card, a))
		_flow.add_child(card); _cards.append(card)

func _on_card(card: ItemCard, action: String) -> void:
	var it := card.item
	var custom: bool = it.get("id") is String
	if action == "add":
		if _worn_count(it) > 0: s.say("It is already on. Use Take off to remove it."); return
		var pts := WardrobeSource.points_for(it)
		var point := Wardrobe.POINTS.find(pts[0])
		if s.draft.acc_at(point).size() >= Wardrobe.PER_POINT and pts.size() > 1: point = Wardrobe.POINTS.find(pts[1])
		if s.add_accessory(point, str(it.id).hex_decode() if custom else PackedByteArray(), 0 if custom else int(it.id)):
			_selected = s.draft.acc.size() - 1
			s.changed()
	else:
		for i in range(s.draft.acc.size() - 1, -1, -1):
			var a := s.draft.acc[i]
			if _is_piece(a, it):
				s.edit(func(o: Outfit): o.acc.remove_at(i)); break

func _filter() -> void:
	var q := _search.text.strip_edges().to_lower()
	for c in _cards:
		var it := c.item
		var ok := q == "" or q in str(it.get("name", "")).to_lower()
		if _point_filter != "": ok = ok and _point_filter in WardrobeSource.points_for(it)
		c.visible = ok

func _worn_list() -> void:
	for c in _worn_flow.get_children(): c.queue_free()
	if s.draft.acc.is_empty():
		_worn_flow.add_child(UIKit.muted("Nothing yet. Pick a piece below."))
	for i in s.draft.acc.size():
		var a := s.draft.acc[i]
		var it := WardrobeSource.resolve(a)
		var label := "%s (%s)" % [str(it.get("name", "Unknown")), Wardrobe.POINT_TITLES[Wardrobe.POINTS[clampi(a.point, 0, 11)]]]
		var b := UIKit.button(label, "Chip", func(): _selected = i if _selected != i else -1; refresh())
		b.toggle_mode = true; b.set_pressed_no_signal(i == _selected); b.custom_minimum_size = Vector2(0, 40); b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.clip_text = true
		_worn_flow.add_child(b)

# --- placement ---------------------------------------------------------------------------------------------------------
func _placement_panel() -> VBoxContainer:
	var v := UIKit.vbox(6)
	var p := UIKit.panel("Dark")
	var g := GridContainer.new(); g.columns = 4
	g.add_theme_constant_override("h_separation", 6); g.add_theme_constant_override("v_separation", 6)
	p.add_child(g)
	var cells := [["Left", "ox", -9], ["Right", "ox", 9], ["Down", "oy", -9], ["Up", "oy", 9], ["Back", "oz", -9], ["Forward", "oz", 9],
		["Turn <", "yaw", -12], ["Turn >", "yaw", 12], ["Tilt <", "tilt", -16], ["Tilt >", "tilt", 16], ["Smaller", "sc", -16], ["Larger", "sc", 16]]
	for c: Array in cells:
		var b := UIKit.button(c[0], "", func(): _nudge(c[1], c[2]))
		b.custom_minimum_size = Vector2(74, 46); b.add_theme_font_size_override("font_size", 16)
		g.add_child(b)
	v.add_child(p)
	var row := UIKit.hbox(6)
	var side := UIKit.button("Flip side", "", func(): _other_side())
	var reset := UIKit.button("Reset", "", func(): _reset_place())
	var rm := UIKit.button("Take off", "Danger", func(): _remove())
	for b: Button in [side, reset, rm]: b.custom_minimum_size = Vector2(0, 48); b.add_theme_font_size_override("font_size", 17); b.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(b)
	v.add_child(row)
	return v


func _nudge(field: String, delta: int) -> void:
	if _selected >= 0 and _selected < s.draft.acc.size(): s.edit(_apply_nudge.bind(field, delta))

func _apply_nudge(o: Outfit, field: String, delta: int) -> void:
	var a := o.acc[_selected]
	match field:
		"ox": a.ox = clampi(a.ox + delta, -127, 127)
		"oy": a.oy = clampi(a.oy + delta, -127, 127)
		"oz": a.oz = clampi(a.oz + delta, -127, 127)
		"yaw": a.yaw = posmod(a.yaw + delta, 256)
		"tilt": a.tilt = clampi(a.tilt + delta, 0, 255)
		"sc": a.sc = clampi(a.sc + delta, 0, 255)

func _reset_place() -> void:
	if _selected < 0: return
	s.edit(func(o: Outfit): var a := o.acc[_selected]; a.ox = 0; a.oy = 0; a.oz = 0; a.yaw = 0; a.tilt = 128; a.sc = 128)

func _other_side() -> void:
	if _selected < 0: return
	var a := s.draft.acc[_selected]
	var pts := WardrobeSource.points_for(WardrobeSource.resolve(a))
	if pts.size() < 2: s.say("This piece only fits one point."); return
	var cur: String = Wardrobe.POINTS[a.point]
	var other := Wardrobe.POINTS.find(pts[1] if pts[0] == cur else pts[0])
	if s.draft.acc_at(other).size() >= Wardrobe.PER_POINT: s.say("The other side is full.", true); return
	s.edit(func(o: Outfit): o.acc[_selected].point = other)

func _remove() -> void:
	if _selected < 0: return
	s.edit(func(o: Outfit): o.acc.remove_at(_selected))
	_selected = -1
	refresh()

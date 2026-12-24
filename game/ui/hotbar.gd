class_name Hotbar
extends HBoxContainer
## The nine slots from Game.hotbar. Clicking a slot selects it (only possible while the mouse is free). The selected slot rises, its
## icon pops a little and a quiet tick sounds; with reduced motion the slot just changes (no rise, no pop), the tick stays.
const SIZE := 74
const RISE := 8.0
var _slots: Array[PanelContainer] = []
var _icons: Array[TextureRect] = []
var _normal: StyleBoxFlat
var _selected: StyleBoxFlat
var _lift: Array[float] = []     ## how far each slot stands up now (0 .. RISE)
var _last := -1
var _px := SIZE                  ## the side of a slot now (narrow windows make them smaller)
var _tween: Tween

func _init() -> void:
	add_to_group("hotbar")   # ToolView keeps clear of it
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 8)
	_normal = BYTheme.box(Color(BYTheme.INK, 0.8), 3, 1, Color(1, 1, 1, 0.14), Vector4(6, 6, 6, 6))
	_selected = BYTheme.box(Color(BYTheme.PANEL_LIGHT, 0.95), 3, 1, BYTheme.AMBER, Vector4(6, 6, 6, 6))
	_selected.border_width_bottom = 4
	for i in 9:
		var s := PanelContainer.new()
		s.custom_minimum_size = Vector2(_px, _px)
		s.gui_input.connect(func(e: InputEvent): if e is InputEventMouseButton and e.is_action_pressed("primary"): Game.select(i))
		var ic := TextureRect.new()
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		s.add_child(ic)
		var n := UIKit.label(str(i + 1), 15, Color(1, 1, 1, 0.75))
		n.position = Vector2(8, 3); n.mouse_filter = Control.MOUSE_FILTER_IGNORE
		s.add_child(n)
		_slots.append(s); _icons.append(ic); _lift.append(0.0)
		add_child(s)
	Game.hotbar_changed.connect(refresh)
	Game.selected_changed.connect(_on_selected)
	refresh()
	_last = Game.selected
	_lift[Game.selected] = RISE
	_apply_lift()

func refresh() -> void:
	visible = Game.hotbar.any(func(x): return str(x) != "") and not Hud.parts_off.has("hotbar")   # a mode with no tools (Time Loop) shows no empty boxes; a script may hide it (game.hud_part)
	for i in 9:
		_icons[i].texture = UIKit.item_texture(Game.hotbar[i]) if Game.hotbar[i] != "" else null
		_slots[i].add_theme_stylebox_override("panel", _selected if i == Game.selected else _normal)
		_slots[i].size_flags_vertical = Control.SIZE_SHRINK_END

func _on_selected(slot: int) -> void:
	refresh()
	if slot == _last: return
	var old := _last
	_last = slot
	Sfx.play("hover", null, -3.0)   # the tick of a selection
	if Motion.calm():
		for i in 9: _lift[i] = RISE if i == slot else 0.0
		_apply_lift(); return
	if _tween: _tween.kill()
	_tween = create_tween().set_parallel(true)
	if old >= 0: _tween.tween_method(_set_lift.bind(old), _lift[old], 0.0, 0.09)
	_tween.tween_method(_set_lift.bind(slot), _lift[slot], RISE, 0.1)
	var ic := _icons[slot]
	ic.pivot_offset = ic.size / 2.0
	ic.scale = Vector2(1.18, 1.18)
	_tween.tween_property(ic, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _set_lift(v: float, i: int) -> void:
	_lift[i] = v
	_apply_lift()

func _apply_lift() -> void:
	for i in 9: _slots[i].custom_minimum_size = Vector2(_px, _px + _lift[i])

## The slots shrink (to 40 px at the least) when `width`, the width the screen can give the row, is less than the nine full slots need,
## so the hotbar and the hint line never leave a narrow window (1024x600 at 150 % is 683 px wide).
func fit(width: float, level := 0) -> void:
	var sep := 8 if width >= 760.0 else 4
	var px := clampi(int((width - 8.0 * sep) / 9.0), 40, SIZE - 8 * maxi(0, level - 2))   # a short window (level 3, 4) also makes them lower
	if px == _px and get_theme_constant("separation") == sep: return
	_px = px
	add_theme_constant_override("separation", sep)
	_apply_lift()

## The lift of a slot, for tests: 0 when it is not selected, RISE once the rise is over.
func lift_of(i: int) -> float: return _lift[i]

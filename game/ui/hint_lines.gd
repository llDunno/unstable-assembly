class_name HintLines
extends RefCounted
## The instructions of the item in hand, over the hotbar: no box, letters in the opposite colour of what is behind them (ui/invert_text.gdshader).
## With another item in hand its name stands there for a second; then it goes and every instruction drifts down like a feather and settles in its place.
## Other words for the same item change at once. Reduced motion: the line fades in where it is. Ammo and counts are not here: ui/ammo_view.gd.
const NAME := 1.0          ## seconds the name stands there
const NAME_OUT := 0.18     ## its fade, while the first instruction comes loose
const FALL := 0.55         ## seconds one instruction drifts
const STAGGER := 0.06      ## the next one starts this much later
const DROP := 26.0         ## pixels it comes from above
const GAP := "   "         ## what stands between two instructions

var _layer: Control
var _text: Label
var _bar: Control          ## the hotbar: the name stands right above it, also for an item without instructions
var _name := UIKit.label("", 30, Color.WHITE, "Outlined")
var _name_t := -1.0        ## seconds the name has been up, below 0 = not up
var _item := ""
var _t := -1.0             ## seconds into the drift, below 0 = settled
var _end := 0.0
var _feathers: Array[Label] = []

func _init(layer: Control, text_label: Label, bar: Control) -> void:
	_layer = layer; _text = text_label; _bar = bar
	var m := ShaderMaterial.new(); m.shader = preload("res://ui/invert_text.gdshader")
	_text.material = m; _name.material = m
	_dress(_text); _dress(_name)
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE; _name.visible = false
	_layer.add_child(_name)

func _dress(l: Label) -> void:
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	l.add_theme_constant_override("outline_size", 3)

func reset() -> void: _item = ""; settle()

func moving() -> bool: return _t >= 0.0
func naming() -> bool: return _name_t >= 0.0

## `room`: the screen has space for the instructions.
func put(item: String, title: String, text: String, room: bool) -> void:
	var want := text if room else ""
	if item == _item and want == _text.text: return
	var other := item != _item
	var waiting := _name_t >= 0.0 and _name_t < NAME
	_item = item
	if other or not waiting: settle()
	_text.text = want; _text.visible = want != ""
	if not other: return
	if title != "":
		_name.text = title; _name.reset_size(); _name_t = 0.0; _name.modulate.a = 1.0
	if want != "": _t = 0.0; _text.self_modulate.a = 0.0

## Every frame. `shown`: the line is on screen.
func step(dt: float, shown: bool) -> void:
	if not shown: settle(); return
	if _name_t >= 0.0:
		_name_t += dt
		var br := _bar.get_global_rect()
		_name.global_position = Vector2(br.get_center().x - _name.size.x * 0.5, br.position.y - _name.size.y - 6.0)
		_name.visible = true
		_name.modulate.a = clampf(1.0 - (_name_t - NAME) / NAME_OUT, 0.0, 1.0)
		if _name_t >= NAME + NAME_OUT: _name_t = -1.0; _name.visible = false
		elif _name_t < NAME: return
	if _t < 0.0: return
	if Motion.calm():
		_t += dt; _text.self_modulate.a = minf(1.0, _t / 0.12)
		if _t >= 0.12 and _name_t < 0.0: settle()
		return
	if _feathers.is_empty(): _loosen()   # not in put(): the label has its place only after the layout
	_t += dt
	var base := _text.global_position
	for i in _feathers.size():
		var l := _feathers[i]
		var k := clampf((_t - i * STAGGER) / FALL, 0.0, 1.0)
		var rest := pow(1.0 - k, 2.2)
		var sway := sin(k * PI * 2.0) * (1.0 - k) * (1.0 if i % 2 == 0 else -1.0)   # neighbours swing against each other
		l.global_position = base + (l.get_meta("at") as Vector2) + Vector2(sway * 9.0, -DROP * rest)
		l.rotation = sway * 0.07
		l.modulate.a = minf(1.0, k * 2.2)
	if _t >= _end and _name_t < 0.0: settle()

func _loosen() -> void:
	_text.self_modulate.a = 0.0
	var font := _text.get_theme_font("font"); var fs := _text.get_theme_font_size("font_size")
	var lines := _text.text.split("\n")
	var row := _text.size.y / maxf(1.0, lines.size())
	var space := font.get_string_size(GAP, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	for i in range(lines.size() - 1, -1, -1):   # the lowest row lands first
		var x := (_text.size.x - font.get_string_size(lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x) * 0.5
		for s in lines[i].split(GAP):
			var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			if s != "":
				var l := Label.new()
				l.text = s; l.theme_type_variation = _text.theme_type_variation; l.material = _text.material; l.mouse_filter = Control.MOUSE_FILTER_IGNORE
				l.add_theme_font_size_override("font_size", fs); _dress(l)
				l.modulate.a = 0.0
				_layer.add_child(l)
				l.size = Vector2(w, row); l.pivot_offset = l.size * 0.5
				l.set_meta("at", Vector2(x, row * i))
				_feathers.append(l)
			x += w + space
	_end = maxf(0, _feathers.size() - 1) * STAGGER + FALL

func settle() -> void:
	for l in _feathers: if is_instance_valid(l): l.queue_free()
	_feathers.clear()
	_t = -1.0; _text.self_modulate.a = 1.0
	_name_t = -1.0; _name.visible = false

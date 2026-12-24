class_name WTabColours
extends HBoxContainer
## Colours tab: six roles (skin, hair, main, second, trim, team) and a 64-colour muted palette. Items map their colours to roles,
## so changing "main" restyles every piece that uses it.
var s: WardrobeScreen
var _role := 2
var _role_buttons: Array[Button] = []
var _grid: GridContainer
var _note: Label
var _swatches: Array[Button] = []
var _swatch_role := -1

func _init(screen: WardrobeScreen) -> void:
	s = screen
	add_theme_constant_override("separation", 20)
	var left := UIKit.vbox(8)
	left.custom_minimum_size.x = 230
	left.add_child(UIKit.caps("Role"))
	var group := ButtonGroup.new()
	var blurbs := ["Skin of the body", "Hair pieces", "Main colour of most items", "Second colour", "Trim and details", "Team colour"]
	for i in 6:
		var b := UIKit.button("%s" % Wardrobe.ROLES[i].capitalize(), "Chip", func(): _role = i; refresh())
		b.toggle_mode = true; b.button_group = group; b.custom_minimum_size = Vector2(0, 52)
		b.tooltip_text = blurbs[i]
		_role_buttons.append(b); left.add_child(b)
	_note = UIKit.muted("")
	left.add_child(_note)
	add_child(left)
	var right := UIKit.vbox(10)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_child(UIKit.caps("Palette"))
	_grid = GridContainer.new(); _grid.columns = 8
	_grid.add_theme_constant_override("h_separation", 5); _grid.add_theme_constant_override("v_separation", 5)
	right.add_child(_grid)
	add_child(right)

func refresh() -> void:
	for i in 6:
		_role_buttons[i].set_pressed_no_signal(i == _role)
		_role_buttons[i].icon = _dot(Wardrobe.role_color(i, s.draft.colours[i]))
	var rr := Wardrobe.role_range(_role)
	var count := rr.y - rr.x + 1
	if _swatches.size() != count or _grid.get_child_count() != count or _swatch_role != _role:
		_swatch_role = _role
		for c in _grid.get_children(): c.queue_free()
		_swatches.clear()
		for k in count:
			var b := Button.new(); b.focus_mode = Control.FOCUS_NONE; b.toggle_mode = true
			b.custom_minimum_size = Vector2(54, 50)
			var idx := Wardrobe.role_range(_role).x + k
			b.pressed.connect(func(): Sfx.play("click"); s.edit(func(o: Outfit): o.colours[_role] = idx))
			_grid.add_child(b); _swatches.append(b)
	for k in count:
		var pal := rr.x + k
		var col := Wardrobe.role_color(_role, pal)
		var sb := BYTheme.box(col, 3, 3 if s.draft.colours[_role] == pal else 1, Color.WHITE if s.draft.colours[_role] == pal else Color(0, 0, 0, 0.5), Vector4(2, 2, 2, 2))
		for st in ["normal", "hover", "pressed", "hover_pressed"]: _swatches[k].add_theme_stylebox_override(st, sb)
	_note.text = _role_note()

func _role_note() -> String:
	match _role:
		0: return "Skin and hair colour the new bodies. Classic bodies keep their own colours."
		5: return "In team games the mode sets this colour to your team's, so teams stay easy to tell apart." if str(WardrobeHub.policy.uniform) != "none" else "Items that use the team role show this colour; in team games the mode replaces it with your team's colour."
		_: return "Items that use this role take this colour."

static func _dot(c: Color) -> Texture2D:
	var img := Image.create(22, 22, false, Image.FORMAT_RGBA8)
	for y in 22: for x in 22:
		var d := Vector2(x - 10.5, y - 10.5).length()
		img.set_pixel(x, y, c if d < 9.5 else (Color(1, 1, 1, 0.8) if d < 10.7 else Color(0, 0, 0, 0)))
	return ImageTexture.create_from_image(img)

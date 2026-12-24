class_name MainMenu
extends Control
## Title screen: wordmark and a left-aligned text menu (Continue when there is a last world, Play with others, Play, Settings, Quit); player card top right.
signal play
signal join
signal others
signal cont   ## Continue: the last world (connect/world_keep.gd)
signal host
signal lessons
signal settings
signal store
signal quit
signal wardrobe

var _col: VBoxContainer
var _cont: Button
var _cont_note: Label
var _play_btn: Button
var _notice: Label
var _items: Array[Button] = []
var _mark: Label
var _sub_box: MarginContainer
var _fitted_for := 0.0
var tier := 0   ## 0 = roomy; 1..3 are tighter looks for a short screen (150 percent interface size), so that Quit is always on the screen

## font size, height of an entry, space under the subtitle, size of the wordmark
const TIERS := [[34, 52, 40, 104], [28, 42, 18, 76], [24, 36, 6, 58], [21, 32, 2, 46]]

func _init() -> void:
	UIKit.full_rect(self)
	_left()
	_player_card()
	resized.connect(_fit_height)
	var ver := UIKit.label("v%s" % ProjectSettings.get_setting("application/config/version", ""), 15, BYTheme.MUTED)
	ver.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 28)
	ver.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(ver)

func _left() -> void:
	var v := UIKit.vbox(2)
	v.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE, Control.PRESET_MODE_MINSIZE, 0)
	v.offset_left = 96; v.offset_right = 620
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(v)
	var mark := UIKit.label(BYTheme.game_name().to_upper(), 96, BYTheme.TEXT, "Display")
	mark.add_theme_font_override("font", BYTheme.font(BYTheme.FONT_COND_BOLD, 5))
	_mark = mark
	_fit(mark, 500.0, 104, 54)
	var mm := MarginContainer.new(); mm.add_theme_constant_override("margin_left", 18); mm.add_child(mark)
	v.add_child(mm)
	var bar := ColorRect.new()
	bar.color = BYTheme.AMBER; bar.custom_minimum_size = Vector2(72, 3)
	var bm := MarginContainer.new(); bm.add_theme_constant_override("margin_left", 18); bm.add_child(bar)
	bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(bm)
	var sm := MarginContainer.new(); sm.add_theme_constant_override("margin_left", 18); sm.add_theme_constant_override("margin_top", 12); sm.add_theme_constant_override("margin_bottom", 40)
	_sub_box = sm
	sm.add_child(UIKit.caps("Multiplayer physics sandbox"))
	v.add_child(sm)
	_col = v
	_cont = _item("Continue", func(): cont.emit())
	_cont_note = UIKit.muted("", 16)
	var cm := MarginContainer.new(); cm.add_theme_constant_override("margin_left", 18); cm.add_theme_constant_override("margin_bottom", 6); cm.add_child(_cont_note)
	cm.name = "ContinueNote"
	v.add_child(cm)
	_item("Play with others", func(): others.emit()).name = "Others"
	_play_btn = _item("Play", func(): play.emit())
	for item in [["Lessons", lessons], ["Store", store], ["Clips", func(): if ReplayHub.instance: ReplayHub.instance.open_clips()], ["Settings", settings], ["Quit", quit]]:
		_item(item[0], func(): if item[1] is Signal: item[1].emit() else: item[1].call())
	refresh()

func _item(text: String, on_press: Callable) -> Button:
	var b := UIKit.button(text, "Menu", on_press)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(300, 52)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_col.add_child(b)
	_items.append(b)
	return b

## Looks tighter, step by step, until every entry down to Quit fits in the height of the screen.
## A hidden screen gets its new size only when it is shown, so the look is also checked while it is on screen.
func _process(_dt: float) -> void:
	if visible and not is_equal_approx(size.y, _fitted_for): _fit_height()

func _fit_height() -> void:
	if size.y < 100.0 or _col == null: return
	_fitted_for = size.y
	tier = UIKit.fit_tiers(_col, size.y - 24.0, TIERS.size(), _apply_tier)

func _apply_tier(t: int) -> void:
	var s: Array = TIERS[t]
	for b in _items:
		b.add_theme_font_size_override("font_size", int(s[0]))
		b.custom_minimum_size.y = float(s[1])
	_sub_box.add_theme_constant_override("margin_bottom", int(s[2]))
	_fit(_mark, 500.0, int(s[3]), mini(int(s[3]), 54))

## Shows or hides Continue for the last world and puts the items in order: Continue, Play with others, New world; or Play, Play with others.
func refresh() -> void:
	var w := WorldKeep.last() if Game.services != null else {}
	_cont.visible = not w.is_empty()
	_cont_note.get_parent().visible = _cont.visible
	if _cont.visible:
		_cont_note.text = "%s%s" % [str(w.name), "  (the saved file is gone: starts a new world)" if bool(w.get("fresh", false)) else ""]
		_col.move_child(_cont, 3); _col.move_child(_cont_note.get_parent(), 4)
		_col.move_child(_col.get_node("Others"), 5); _col.move_child(_play_btn, 6)
		_play_btn.text = "New world"
	else:
		_col.move_child(_play_btn, 3); _col.move_child(_col.get_node("Others"), 4)
		_play_btn.text = "Play"
	_fit_height.call_deferred()

## One quiet line at the bottom left (safe graphics, the graphics level that was picked).
func set_notice(text: String) -> void:
	if _notice == null:
		_notice = UIKit.muted("", 17)
		_notice.custom_minimum_size.x = 560
		_notice.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 28)
		_notice.offset_top = -86; _notice.offset_bottom = -52
		_notice.grow_vertical = Control.GROW_DIRECTION_BEGIN
		add_child(_notice)
	_notice.text = text
	_notice.visible = text != ""

## Shrinks the label's font until its text is at most `width` wide, so names of 6 to 14 letters all fit.
func _fit(l: Label, width: float, max_size: int, min_size: int) -> void:
	var f: Font = l.get_theme_font("font")
	var size := max_size
	while size > min_size and f.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width: size -= 2
	l.add_theme_font_size_override("font_size", size)

func _player_card() -> void:
	var p := UIKit.panel("Dark")
	p.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 28)
	p.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var h := UIKit.hbox(14)
	p.add_child(h)
	h.add_child(SkinPicker.new(true))
	var v := UIKit.vbox(6)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(UIKit.caps("Player"))
	var name_edit := UIKit.line_edit("Your name", str(Config.setting("name", Game.player_name())), 16)
	name_edit.custom_minimum_size = Vector2(180, 40)
	name_edit.text_changed.connect(func(x: String): Config.set_setting("name", x))
	name_edit.text_submitted.connect(func(_x): name_edit.release_focus())
	v.add_child(name_edit)
	var wb := UIKit.button("Wardrobe", "Primary", func(): wardrobe.emit())
	wb.custom_minimum_size = Vector2(180, 48)
	v.add_child(wb)
	h.add_child(v)
	add_child(p)

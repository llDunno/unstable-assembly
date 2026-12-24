class_name BlindScreen
extends CanvasLayer
## The hiding screen of Hide and Seek and Prop Hunt, in the shared style: the dark neutral ground of the menus (not pure black), the
## mode's words in Barlow Condensed, one big number for the seconds that are left. Above everything but the loading screen.
var _root := Control.new()
var _head: Label
var _count: Label
var _sub: Label

func _init() -> void:
	layer = 40
	_root.theme = BYTheme.build()
	UIKit.full_rect(_root)
	add_child(_root)
	var back := ColorRect.new(); back.color = Color(BYTheme.INK, 1.0)
	UIKit.full_rect(back); _root.add_child(back)
	var v := UIKit.vbox(6)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	UIKit.centered(_root, v)
	_head = UIKit.label("", 46, BYTheme.TEXT, "Display"); _count = UIKit.label("", 120, BYTheme.AMBER, "Display"); _sub = UIKit.muted("", 22)
	for l: Label in [_head, _count, _sub]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
	_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; _sub.custom_minimum_size.x = 640
	if not Motion.calm(): _root.modulate.a = 0.0; create_tween().tween_property(_root, "modulate:a", 1.0, 0.25)

## `seconds` < 0: no number (the text carries its own). `sub` is the quiet line under it.
func show_text(head: String, seconds := -1, sub := "") -> void:
	_head.text = head
	_count.text = str(seconds) if seconds >= 0 else ""
	_count.visible = seconds >= 0
	_sub.text = sub; _sub.visible = sub != ""

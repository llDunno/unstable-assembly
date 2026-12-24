class_name LessonMenu
extends Control
## The Lessons screen of the main menu: three short guided worlds, each with three tasks done by doing. Every row is one
## big button, so it works with a mouse and with a finger.
signal start(map: String)
signal back

func _init() -> void:
	UIKit.full_rect(self)
	visible = false
	var p := UIKit.panel()
	p.custom_minimum_size = Vector2(820, 0)
	UIKit.centered(self, p)
	var v := UIKit.vbox(14)
	p.add_child(v)
	v.add_child(UIKit.heading("Lessons"))
	var intro := UIKit.muted("Three short worlds, three tasks each, about four minutes apiece. You learn by doing: the tasks tick themselves off when the world sees them done. Every lesson can be restarted from its board.", 18)
	intro.custom_minimum_size.x = 760
	v.add_child(intro)
	for i in Lessons.ALL.size(): v.add_child(_row(i, Lessons.ALL[i]))
	var b := UIKit.hbox(12)
	b.add_child(UIKit.button("Back", "", func(): back.emit()))
	b.add_child(UIKit.spacer())
	v.add_child(b)

func _row(i: int, l: Dictionary) -> Control:
	var card := UIKit.panel("Dark")
	var h := UIKit.hbox(18)
	card.add_child(h)
	var n := UIKit.label(str(i + 1), 44, BYTheme.AMBER)
	n.custom_minimum_size.x = 48
	h.add_child(n)
	var t := UIKit.vbox(4)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.add_child(UIKit.label(str(l.title), 26))
	var d := UIKit.muted(str(l.blurb), 17)
	d.custom_minimum_size.x = 470
	t.add_child(d)
	t.add_child(UIKit.caps("%d minutes, three tasks" % int(l.minutes), BYTheme.MUTED))
	h.add_child(t)
	var go := UIKit.button("Start", "Success", func(): start.emit(str(l.map)))
	go.custom_minimum_size = Vector2(150, 64)
	go.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(go)
	return card

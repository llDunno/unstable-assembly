class_name ModeOptionsUI
extends RefCounted
## Draws the controls of ModeOptions.for_mode() into a container: a switch for yes/no, a drop-down for a fixed list, a slider
## for a number. `current` is a Callable(key) -> value, `changed` a Callable(key, value) called when the player edits one.
## Used by the host dialog (values are kept until Start) and by the pause menu (every edit goes to the server at once).
static func build(box: Container, mode_id: String, current: Callable, changed: Callable) -> void:
	for c in box.get_children(): c.queue_free()
	var opts := ModeOptions.for_mode(mode_id)
	if opts.is_empty(): box.visible = false; return
	box.visible = true
	box.add_child(UIKit.caps("Mode options"))
	for o: Dictionary in opts:
		var row := UIKit.hbox(12)
		var l := UIKit.label(str(o.label), 20)
		l.custom_minimum_size.x = 210; l.tooltip_text = str(o.get("help", ""))
		row.add_child(l)
		var key: String = o.key
		match o.kind:
			"bool":
				var t := UIKit.toggle("", bool(current.call(key)))
				t.tooltip_text = str(o.help)
				t.toggled.connect(func(on: bool): changed.call(key, on))
				row.add_child(t)
			"choice":
				var ob := UIKit.option(o.names, maxi(0, (o.values as Array).find(int(current.call(key)))))
				ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL; ob.tooltip_text = str(o.help)
				ob.item_selected.connect(func(i: int): changed.call(key, o.values[i]))
				row.add_child(ob)
			"int":
				var s := HSlider.new()
				s.min_value = o.min; s.max_value = o.max; s.step = 1; s.value = int(current.call(key))
				s.custom_minimum_size = Vector2(220, 30); s.focus_mode = Control.FOCUS_NONE; s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				var v := UIKit.label(str(int(s.value)), 22, BYTheme.AMBER)
				v.custom_minimum_size.x = 36
				s.value_changed.connect(func(x: float): v.text = str(int(x)))
				s.drag_ended.connect(func(done: bool): if done: changed.call(key, int(s.value)))
				s.tooltip_text = str(o.help)
				row.add_child(s); row.add_child(v)
		box.add_child(row)

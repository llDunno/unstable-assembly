class_name ScriptUiList
extends VBoxContainer
## The pause menu's "Script panels": one row per chip that shows something now (its panel titles together, and its author), each with Hide, and Hide
## all from its author; Hide all; what the player hid can be shown again. Empty (and invisible) when no script shows anything. With more than FOLD_AT
## chips the rows are folded away behind one button and scroll when open, so many signs near the player never push the server settings far down.
const FOLD_AT := 3
const BODY_H := 220.0

var open_choice := -1             ## -1 not chosen (open while the rows are few), 0 folded, 1 open: the player's own choice stays

func _init() -> void:
	add_theme_constant_override("separation", 6)
	visible = false

## Groups the panels by chip: pid -> {pid, titles, author, akey}, in the order they first show.
static func by_chip(list: Array) -> Dictionary:
	var out := {}
	for info: Dictionary in list:
		var pid := int(info.pid)
		var c: Dictionary = out.get_or_add(pid, {"pid": pid, "titles": [], "author": str(info.author), "akey": str(info.get("akey", info.author))})
		if str(info.title) not in c.titles: (c.titles as Array).append(str(info.title))
	return out

func _row(text: String, color: Color, size: int, button: String, on_press: Callable) -> HBoxContainer:
	var row := UIKit.hbox(8)
	var l := UIKit.label(text, size, color)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; l.clip_text = true; l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(l)
	row.add_child(UIKit.button(button, "", on_press))
	return row

func refresh() -> void:
	for c in get_children(): remove_child(c); c.queue_free()
	var v := ScriptUiView.current
	visible = v != null and (v.has_any() or v.parts_active() or v.standard_hud)
	if not visible: return
	add_child(UIKit.caps("Script panels"))
	var chips := by_chip(v.known.values())
	var gone := by_chip(v.hidden.values())
	var fold := chips.size() + gone.size() > FOLD_AT
	var open := open_choice == 1 or (open_choice < 0 and not fold)
	if fold:
		var n := chips.size() + gone.size()
		add_child(UIKit.button("%s the list (%d scripts)" % ["Fold" if open else "Show", n], "", func() -> void: open_choice = 0 if open else 1; refresh()))
	if open:
		var body := UIKit.vbox(6)
		body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var authors := {}
		for c: Dictionary in chips.values():
			authors[c.akey] = c
			body.add_child(_row("%s  by %s" % [", ".join(c.titles), c.author], BYTheme.TEXT, 18, "Hide", func() -> void: v.mute(int(c.pid), str(c.akey), 0, true); refresh()))
		for akey: String in authors:
			var c: Dictionary = authors[akey]
			body.add_child(UIKit.button("Hide all from %s" % c.author, "", func() -> void: v.mute(int(c.pid), akey, 1, true); refresh()))
		for c: Dictionary in gone.values():
			body.add_child(_row("%s  by %s (hidden)" % [", ".join(c.titles), c.author], BYTheme.MUTED, 17, "Show", func() -> void: v.show_again(int(c.pid), str(c.akey)); refresh()))
		if fold:
			var sc := ScrollContainer.new()   # many rows scroll here instead of pushing everything below them down
			sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			sc.custom_minimum_size.y = BODY_H
			sc.add_child(body)
			add_child(sc)
		else: add_child(body)
	if not v.known.is_empty():
		add_child(UIKit.button("Hide all scripts", "", func() -> void: v.mute(0, "", 2, true); refresh()))
	if v.hidden_all or not v.hidden_authors.is_empty() or not v.hidden_chips.is_empty():
		add_child(UIKit.button("Show all scripts", "", func() -> void: v.unhide_all(); refresh()))
	if v.standard_hud:   # the player's own choice wins over any script: the standard HUD stays whole until they say otherwise
		add_child(UIKit.button("Let scripts change the HUD again", "", func() -> void: v.set_standard_hud(false); refresh()))
	elif v.parts_active():
		add_child(UIKit.button("Show standard HUD", "", func() -> void: v.set_standard_hud(true); refresh()))

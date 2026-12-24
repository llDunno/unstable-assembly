class_name ComfortPage
extends RefCounted
## The "Comfort" page of the settings: interface size, reduced motion, view bob, camera shake slider, flash intensity, colour palette
## and captions (docs/DEPTH.md items 270, 271, 273; docs/POLISH.md 95). Every control writes its setting at once; Comfort and Palette read them.
## Every camera effect of the game is controlled from here: the table is in game/docs/DESIGN.md ("Comfort and effects").

static func build(page: VBoxContainer) -> void:
	page.add_child(UIKit.caps("Size and motion"))
	page.add_child(UIKit.slider_row("Interface size", Comfort.SCALE_MIN, Comfort.SCALE_MAX, 5, float(Config.setting("ui_scale", 100.0)),
		func(x: float) -> void: Config.set_setting("ui_scale", x); Comfort.apply_display(), "%.0f%%"))
	var calm := UIKit.toggle("Reduced motion", Comfort.reduced_motion())
	calm.toggled.connect(func(on: bool) -> void: Config.set_setting("reduced_motion", on))
	page.add_child(calm)
	page.add_child(UIKit.muted("Reduced motion: no camera shake, no bob, no widening of the view with speed, gun kick on the view cut to a quarter, the zoom of aiming snaps, menus and messages only fade.", 18))
	var bob := UIKit.toggle("View bob (hands and tool swing while walking, dip on landing)", bool(Config.setting("view_bob", true)))
	bob.toggled.connect(func(on: bool) -> void: Config.set_setting("view_bob", on))
	page.add_child(bob)
	page.add_child(UIKit.slider_row("Camera shake", 0, 100, 5, Comfort.shake_level(),
		func(x: float) -> void: Config.set_setting("shake_level", x), "%.0f%%"))
	page.add_child(UIKit.slider_row("Flash intensity", 0, 100, 5, float(Config.setting("flash_level", 100.0)),
		func(x: float) -> void: Config.set_setting("flash_level", x), "%.0f%%"))
	page.add_child(UIKit.muted("Camera shake: explosions, being hit, tool kicks; 0 removes it. Flash intensity dims muzzle flashes, explosions, shocks and break flashes; 0 turns them off. Whatever the setting, no flash covers the screen more than three times a second.", 18))
	page.add_child(UIKit.caps("Colours"))
	var row := UIKit.hbox(14)
	var l := UIKit.label("Colour palette", 20); l.custom_minimum_size.x = 210
	row.add_child(l)
	var o := UIKit.option(Palette.NAMES, Palette.index())
	o.custom_minimum_size.x = 280
	o.item_selected.connect(func(i: int) -> void: Config.set_setting("palette", i))
	row.add_child(o)
	page.add_child(row)
	var key := UIKit.hbox(18)
	for k: String in ["live", "hot", "wet"]:
		var h := UIKit.hbox(6)
		h.add_child(Palette.icon(StateBadges.ICONS[k], Palette.state(k), 24))
		h.add_child(UIKit.label(StateBadges.WORDS[k], 20, Palette.state(k)))
		key.add_child(h)
	for t: int in [1, 2]:
		var h := UIKit.hbox(6)
		h.add_child(Palette.icon(Palette.team_icon(t), Palette.team(t), 24))
		h.add_child(UIKit.label(PlayerInfo.TEAM_NAMES[t], 20, Palette.team(t)))
		key.add_child(h)
	page.add_child(key)
	page.add_child(UIKit.muted("Live, hot, wet and the teams always carry a shape as well as a colour. The palette changes the colours (shown above as they are now).", 18))
	page.add_child(UIKit.caps("Sound"))
	var cap := UIKit.toggle("Captions for sounds (with a direction arrow)", Comfort.captions_on())
	cap.toggled.connect(func(on: bool) -> void: Config.set_setting("captions", on))
	page.add_child(cap)

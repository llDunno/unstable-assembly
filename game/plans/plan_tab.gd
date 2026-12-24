class_name PlanTab
extends RefCounted
## The "Plans" tab of the workshop: every ghost plan of the world with its progress and the buttons to work on it. Built from the same few UIKit pieces as the other tabs,
## so it works with a finger. Static, drawn into the body of the SharePanel.

static func build(panel: SharePanel, body: VBoxContainer, sc: BuildShareClient) -> void:
	var pm: PlanManager = panel.sc.world.plans
	body.add_child(UIKit.muted("A plan is a blueprint laid out as a translucent ghost that anybody can fill in. Pick a blueprint in the Blueprints tab and press \"Make a plan\", then place it where it should stand. "
		+ "Build the ghost blocks by hand, or press \"Place nearby\" to set the ones within reach; \"Place a prop\" makes the nearest missing prop."))
	var list := pm.list_for_ui()
	if list.is_empty():
		body.add_child(UIKit.muted("No plans in this world yet."))
		return
	var me := Game.me()
	for e: Dictionary in list:
		var r := UIKit.panel("Row")
		var h := UIKit.hbox(14)
		r.add_child(h)
		var col := UIKit.vbox(2); col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_child(UIKit.label(str(e.name), 22, BYTheme.AMBER))
		col.add_child(UIKit.muted("%s   by %s%s" % [str(e.text), str(e.owner), ("   built by " + str(e.who)) if str(e.who) != "" else ""]))
		if str(e.where) != "": col.add_child(UIKit.label(str(e.where), 18, BYTheme.TEXT))
		h.add_child(col)
		var id: int = e.id
		h.add_child(UIKit.button("Place nearby", "Primary", func() -> void: pm.ask(id, "near")))
		h.add_child(UIKit.button("Place a prop", "", func() -> void: pm.ask(id, "prop")))
		var mine: bool = me != null and (str(e.owner) == me.name or me.admin or Net.my_id() == 1)
		if mine:
			var rm := UIKit.button("Remove", "Danger")
			rm.pressed.connect(func() -> void: _confirm_remove(rm, pm, id))   # a second press within 3 s removes it
			h.add_child(rm)
		body.add_child(r)

static func _confirm_remove(b: Button, pm: PlanManager, id: int) -> void:
	if b.has_meta("sure"):
		pm.ask(id, "remove")
		return
	b.set_meta("sure", true)
	b.text = "Sure? Remove"
	b.get_tree().create_timer(3.0).timeout.connect(func() -> void:
		if is_instance_valid(b): b.remove_meta("sure"); b.text = "Remove")

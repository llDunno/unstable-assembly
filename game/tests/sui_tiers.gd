extends "res://tests/sui_rig.gd"
## Script UI steps 4 to 6 (docs/plans/SCRIPT_UI.md sections 6 and 8), server side, no network: what an ordinary chip may do (link on E, the notice, limits, the
## script_ui settings), world panels (anchor rules, interest by distance, clean-up), ui.notify, and game.hud_part / game.hud_label with the merged UI_PARTS.
## ./gd run -- --server --map=void --port=35001 --no-save --rule-scale=0.2 --test=res://tests/sui_tiers.gd
const SHOP := """
local shop = ui.panel("shop", {title = "Mushroom stand", kind = "window"})
shop:text("gold", "")
shop:list("goods", {"Red cap  3", "Glow cap  8"}, function(player, i, text) state.row = i; state.who = player.id end)
shop:button("bye", "Done", function(player) shop:hide(player) end)
function on_use(player) state.r = shop:show(player) end
function on_show(player) state.r = shop:show(player) end
"""
const SIGN := """
local sign = ui.panel("tank", {at = "chip", range = 15, title = "Water tank"})
sign:text("name", "Water tank")
sign:bar("lvl", 0.5, {color = "blue"})
"""

func _ready() -> void:
	await rig("sui_tiers")
	_ordinary_hud()
	_ordinary_errors()
	_ordinary_window()
	_ordinary_limits()
	_settings()
	_world()
	_notify()
	_parts()
	_chips_line()
	_examples()
	_cost()
	T.finish(get_tree(), "sui_tiers")

## Takes every chip away (an owner may run 8) and forgets what the hub caught.
func _clear() -> void:
	for g: Gadget in lm.gadgets.values().duplicate():
		if g.kind == "chip": w.props.remove(g.pid)
	take()

func _near(peer: int, g: Gadget) -> void:
	Game.players[peer].position = lm.gadget_pos(g) + Vector3(0, 0, -3)

# --- step 4: an ordinary chip --------------------------------------------------------------------------------------------------
func _ordinary_hud() -> void:
	_clear()
	var g := chip("local p = ui.panel('mine', {title = 'Shop sign'})\np:text('a', 'Open today')\n", 3)
	T.ok(last_error == "" and not g.trusted, "an ordinary chip declares a panel: %s" % last_error)
	take(); flush(2)
	T.ok(of(SuiMsg.UI_PANEL).is_empty(), "nobody sees it before they press E on the chip")
	T.ok(hub.note_use(g, 4), "E on a chip that has panels is handled even without on_use")
	flush(2)
	var l := of(SuiMsg.UI_PANEL)
	T.ok(l.size() == 1 and l[0][0] == 4 and l[0][2][3].title == "Shop sign", "the player who pressed E gets it and nobody else (%d)" % l.size())
	var notes := of(SuiMsg.UI_NOTE, 4)
	T.ok(notes.size() == 1 and notes[0][2][1] == 0 and notes[0][2][3] == "", "and one notice that the chip can now show a panel")
	take()
	hub.note_use(g, 4); flush(2)
	T.ok(of(SuiMsg.UI_NOTE).is_empty(), "a second E gives no second notice")
	# the link ends when the player walks 40 m away
	Game.players[4].position = lm.gadget_pos(g) + Vector3(0, 0, 60)
	flush(8)
	T.ok(hub.linked.get(g.pid, {}).is_empty() and of(SuiMsg.UI_DROP, 4).size() == 1, "walking 40 m off ends the link and takes the panel away")
	Game.players[4].position = Vector3(64, 1, 56)
	take()

func _ordinary_errors() -> void:
	_clear()
	var cases := [
		["ui.panel('a', {to = 'all'})", "for trusted chips only"],
		["ui.panel('a', {priority = 3})", "priority is for trusted chips"],
		["ui.panel('a', {slot = 'card'})", "for trusted chips only"],
		["ui.panel('a', {at = {x = 1, y = 1, z = 1}})", "free point in the world is for trusted chips"],
		["ui.panel('a', {at = 99999})", "no prop with id"],
		["ui.notify('all', 'hi')", "for trusted chips only"],
		["game.hud_part('banner', false)", "game"]]
	for c: Array in cases:
		chip(c[0], 3)
		T.ok(last_error.contains(c[1]), "an ordinary chip is told why: %s -> %s" % [c[0], last_error])
	chip("ui.panel('a', {to = 'users'}); ui.panel('b', {to = {}})", 3)
	T.ok(last_error.contains("for trusted chips only"), "and a list of chosen players is trusted only too: " + last_error)

func _ordinary_window() -> void:
	_clear()
	var g := chip(SHOP, 3)
	_near(4, g); _near(3, g)
	take()
	call_event(g, "on_show", [player(g, 4)])
	T.ok(state(g, "r") == "refused", "a window for a player who did not press E: refused (%s)" % str(state(g, "r")))
	hub.now += 2.0
	T.ok(hub.note_use(g, 4), "E on the chip")
	call_event(g, "on_use", [player(g, 4)])
	T.ok(state(g, "r") == "ok", "after E the window opens (%s)" % str(state(g, "r")))
	flush(2)
	T.ok(of(SuiMsg.UI_PANEL, 4).filter(func(m: Array) -> bool: return m[2][1] == "shop").size() == 1 and of(SuiMsg.UI_PANEL, 3).is_empty(), "only that player gets the window")
	# a click from the player who has it, and from one who has not
	var ver: int = hub.panel_of(g, "shop").version
	hub._sv_click(3, [g.pid, "shop", ver, "goods", 2])
	T.ok(state(g, "row") == null, "a click from a player who has no window is ignored")
	hub._sv_click(4, [g.pid, "shop", ver, "goods", 2])
	T.ok(state(g, "row") == 2.0 and state(g, "who") == 4.0, "a click from the player runs the callback with that player (%s)" % str(state(g, "row")))
	# walking 12 m off closes it
	Game.players[4].position += Vector3(0, 0, -20)
	hub.tick(0.6)
	T.ok(not hub.window_of.has(4), "walking away closes an ordinary chip's window")
	_near(4, g)
	flush(2)
	# 30 s after E an ordinary chip cannot open a window any more
	hub.now += 40.0
	hub._use = {}
	call_event(g, "on_show", [player(g, 4)])
	T.ok(state(g, "r") == "refused", "30 s after E the window is refused (%s)" % str(state(g, "r")))
	hub.note_use(g, 4)
	call_event(g, "on_show", [player(g, 4)])
	T.ok(state(g, "r") == "ok", "and E again opens it (%s)" % str(state(g, "r")))
	take()

func _ordinary_limits() -> void:
	_clear()
	chip("for i = 1, 3 do ui.panel('p' .. i) end", 3)
	T.ok(last_error.contains("too many panels (2)"), "an ordinary chip may have 2 panels: " + last_error)
	chip("local p = ui.panel('a'); for i = 1, 13 do p:text('k' .. i, 'x') end", 3)
	T.ok(last_error.contains("too many elements"), "and 12 elements: " + last_error)
	var big := chip("local p = ui.panel('a'); local s = ''; for i = 1, 100 do s = s .. 'abcdefghij' end; p:text('long', s)", 3)
	T.ok(last_error == "" and (hub.panel_of(big, "a").elems[0].value as String).length() <= 80, "a text over 80 letters is cut")
	# viewers of a hud panel of an ordinary chip: the linked players, at most 8
	for id in range(10, 22):
		var pl := PlayerInfo.new(); pl.id = id; pl.name = "Extra%d" % id; pl.ready = true; pl.position = Vector3(64, 1, 56); pl.uid = "u%d" % id
		Game.players[id] = pl
	var ord := chip("local p = ui.panel('a'); p:text('k', 'x')", 3)
	var trusted := chip("local p = ui.panel('a'); p:text('k', 'x')", 2)
	for id in range(10, 22):
		hub.note_use(ord, id); hub.note_use(trusted, id)
	T.ok(hub.viewers(hub.panel_of(ord, "a")).size() == ScriptUiHub.USERS_MAX, "an ordinary chip's panel goes to at most 8 linked players (%d)" % hub.viewers(hub.panel_of(ord, "a")).size())
	T.ok(hub.viewers(hub.panel_of(trusted, "a")).size() == 12, "a trusted chip's to all of its users")
	take(); flush(3)
	T.ok(hub._burst_of(3) == float(lm.perm.ui_limits(false).ui_burst) and hub._burst_of(2) == float(lm.perm.ui_limits(true).ui_burst), "the byte budget of an owner is the ordinary or the trusted one (%s, %s)" % [str(hub._burst_of(3)), str(hub._burst_of(2))])
	for id in range(10, 22): Game.players.erase(id); hub.player_left(id)
	take()

func _settings() -> void:
	_clear()
	var perm := lm.perm
	perm.script_ui = "trusted"
	chip("ui.panel('a')", 3)
	T.ok(last_error.contains("only for trusted chips"), "script_ui = trusted: an ordinary chip is told: " + last_error)
	chip("ui.panel('a')", 2)
	T.ok(last_error == "", "and a trusted chip is not: " + last_error)
	perm.script_ui = "off"
	chip("ui.panel('a')", 2)
	T.ok(last_error.contains("switched off"), "script_ui = off: nobody (%s)" % last_error)
	perm.script_ui = "all"
	perm.script_ui_world = false
	chip(SIGN, 3)
	T.ok(last_error.contains("script_ui_world"), "script_ui_world = false: " + last_error)
	perm.script_ui_world = true
	perm.script_ui_windows = false
	var g := chip(SHOP, 3)
	hub.note_use(g, 4); _near(4, g)
	call_event(g, "on_show", [player(g, 4)])
	T.ok(state(g, "r") == "off", "script_ui_windows = false: show gives 'off' (%s)" % str(state(g, "r")))
	perm.script_ui_windows = true
	perm.ui_panels = 3
	chip("for i = 1, 3 do ui.panel('p' .. i) end", 3)
	T.ok(last_error == "", "script_ui_panels = 3 lets an ordinary chip have 3: " + last_error)
	perm.ui_panels = 0
	take()

# --- step 5: world panels ---------------------------------------------------------------------------------------------------
func _world() -> void:
	_clear()
	var g := chip(SIGN, 3)
	T.ok(last_error == "" and hub.panel_of(g, "tank").kind == "world" and hub.panel_of(g, "tank").range_m == 15.0, "ui.panel with at = chip is a world panel (range 15): " + last_error)
	Game.players[3].position = lm.gadget_pos(g) + Vector3(0, 0, -9)
	Game.players[4].position = lm.gadget_pos(g) + Vector3(0, 0, 80)
	take(); flush(8)
	var l := of(SuiMsg.UI_PANEL).filter(func(m: Array) -> bool: return m[2][1] == "tank")
	T.ok(l.size() == 1 and l[0][0] == 3, "a world panel goes to the players near it, not to the one 80 m off (%d messages)" % l.size())
	var head: Dictionary = l[0][2][3]
	T.ok(head.kind == "world" and head.at == [g.pid] and head.range == 15.0 and l[0][2][4].size() == 2, "its head says where it hangs and how far it shows: %s" % str(head))
	# the second player walks up: they get it within a second
	Game.players[4].position = lm.gadget_pos(g) + Vector3(0, 0, -20)
	take(); flush(8)
	T.ok(of(SuiMsg.UI_PANEL, 4).filter(func(m: Array) -> bool: return m[2][1] == "tank").size() == 1, "a player who comes within range + 10 m gets it")
	# and loses it when far enough (range + 16)
	Game.players[4].position = lm.gadget_pos(g) + Vector3(0, 0, -50)
	take(); flush(8)
	T.ok(of(SuiMsg.UI_DROP, 4).filter(func(m: Array) -> bool: return m[2][1] == "tank").size() == 1, "and it is dropped again when they walk off")
	# values change in place
	take()
	var pnl: ScriptUiHub.SuiPanel = hub.panel_of(g, "tank")
	hub.set_value(g, pnl, "lvl", 0.9, {})
	flush(2)
	T.ok(of(SuiMsg.UI_SET, 3).size() == 1 and of(SuiMsg.UI_SET, 4).is_empty(), "a changed value goes to the viewers only")
	# hidden by the player
	take()
	hub._sv_mute(3, [g.pid, 0, true]); flush(3)
	T.ok(of(SuiMsg.UI_DROP, 3).size() >= 1, "Hide in the pause menu takes a world panel off too")
	hub._sv_mute(3, [g.pid, 0, false]); flush(3)
	T.ok(of(SuiMsg.UI_PANEL, 3).size() >= 1, "and Show brings it back")
	# another prop of the same owner within 12 m, another owner's prop, one too far away
	var mine := w.props.spawn("proto_box_a", Transform3D(Basis(), lm.gadget_pos(g) + Vector3(3, 0, 0)), 3, true)
	var theirs := w.props.spawn("proto_box_a", Transform3D(Basis(), lm.gadget_pos(g) + Vector3(3, 0, 2)), 4, true)
	var far := w.props.spawn("proto_box_a", Transform3D(Basis(), lm.gadget_pos(g) + Vector3(20, 0, 0)), 3, true)
	chip("ui.panel('a', {at = %d})" % mine.pid, 3)
	T.ok(last_error == "", "an ordinary chip may hang a panel on a prop of its owner: " + last_error)
	chip("ui.panel('a', {at = %d})" % theirs.pid, 3)
	T.ok(last_error.contains("same owner"), "not on another player's: " + last_error)
	chip("ui.panel('a', {at = %d})" % far.pid, 3)
	T.ok(last_error.contains("more than 12 m"), "not on one farther than 12 m from the chip: " + last_error)
	var t := chip("ui.panel('a', {at = {x = 5, y = 1, z = 5}, range = 100})", 2)
	T.ok(last_error == "" and hub.panel_of(t, "a").at == Vector3(5, 1, 5) and hub.panel_of(t, "a").range_m == 40.0, "a trusted chip may use a free point; the range is held at 40 m: " + last_error)
	# element kinds
	chip("local p = ui.panel('a', {at = 'chip'}); p:list('l', {'a', 'b'})", 3)
	T.ok(last_error == "", "a world panel may show a list of rows: " + last_error)
	# the prop it hangs on goes: the panel is taken away
	var h := chip("local p = ui.panel('a', {at = %d}); p:text('k', 'on a box')" % mine.pid, 3)
	Game.players[3].position = lm.gadget_pos(h) + Vector3(0, 0, -3)
	take(); flush(8)
	T.ok(of(SuiMsg.UI_PANEL, 3).filter(func(m: Array) -> bool: return m[2][0] == h.pid).size() == 1, "a panel on a box shows")
	take()
	w.props.remove(mine.pid)
	flush(8)
	T.ok(of(SuiMsg.UI_DROP, 3).filter(func(m: Array) -> bool: return m[2][0] == h.pid).size() == 1, "removing the prop it hangs on takes the panel away")
	# the owner loses trust: the free point goes, the one on the chip stays
	var both := chip("ui.panel('free', {at = {x = 1, y = 1, z = 1}}); ui.panel('onchip', {at = 'chip'})", 2)
	Game.players[2].admin = false
	lm._refresh_trust()
	T.ok(not both.trusted and hub.panel_of(both, "free") == null and hub.panel_of(both, "onchip") != null, "losing trust takes a free point away and keeps a panel on the chip itself")
	Game.players[2].admin = true
	lm._refresh_trust()
	take()

# --- ui.notify --------------------------------------------------------------------------------------------------------------
func _notify() -> void:
	_clear()
	var g := chip("local p = ui.panel('a', {title = 'Bell'}); p:text('k', 'x')\nfunction on_ring(player) ui.notify(player, 'Ding', 'good') end", 3)
	take()
	call_event(g, "on_ring", [player(g, 4)])
	T.ok(of(SuiMsg.UI_NOTE, 4).is_empty(), "an ordinary chip cannot notify a player who is not linked to it")
	hub.note_use(g, 4)
	take()
	call_event(g, "on_ring", [player(g, 4)])
	var n := of(SuiMsg.UI_NOTE, 4)
	T.ok(n.size() == 1 and n[0][2][1] == 2 and n[0][2][2] == "Bell" and n[0][2][3] == "Ding", "a linked player gets the line with the chip's title and the kind (%s)" % str(n))
	call_event(g, "on_ring", [player(g, 4)])
	T.ok(of(SuiMsg.UI_NOTE, 4).size() == 1, "a second line within 3 s is dropped")
	hub.now += 3.5
	call_event(g, "on_ring", [player(g, 4)])
	T.ok(of(SuiMsg.UI_NOTE, 4).size() == 2, "and one after 3 s is sent")
	var t := chip("function on_all() ui.notify('all', 'Hello everyone <b>') end", 2)
	take()
	call_event(t, "on_all")
	var all := of(SuiMsg.UI_NOTE)
	T.ok(all.size() == 3 and all[0][2][1] == 1 and all[0][2][3] == "Hello everyone b" and all[0][2][2] == "Chip", "a trusted chip can notify everybody (%d), text cleaned, kind info" % all.size())
	hub._sv_mute(3, [t.pid, 0, true])
	take()
	hub.now += 1.0
	call_event(t, "on_all")
	T.ok(of(SuiMsg.UI_NOTE, 3).is_empty() and of(SuiMsg.UI_NOTE, 4).size() == 1, "a player who hid the chip gets nothing from it")
	hub._sv_mute(3, [t.pid, 0, false])
	take()

# --- step 6: HUD parts and labels ---------------------------------------------------------------------------------------------
func _parts() -> void:
	_clear()
	var a := chip("function on_go() game.hud_part('banner', false); game.hud_part('ammo', false, 3); game.hud_label('title', 'Mushroom hunt, a very long name that has to be cut somewhere') end", 2)
	var b := chip("function on_go() game.hud_part('hotbar', false); game.hud_label('title', 'Second chip'); game.hud_label('objective', 'Pick 40') end", 2)
	take()
	call_event(a, "on_go"); flush(2)
	var p2 := of(SuiMsg.UI_PARTS, 2)
	T.ok(p2.size() == 1 and p2[0][2][0] == ["banner"] and (p2[0][2][1] as Dictionary).title.length() == SuiMsg.LABEL_LEN, "everybody: banner hidden, the title replaced and cut at 40 letters (%s)" % str(p2))
	var p3 := of(SuiMsg.UI_PARTS, 3)
	T.ok(p3.size() == 1 and p3[0][2][0] == ["ammo", "banner"], "one player's own hide is added for them only (%s)" % str(p3))
	take(); flush(3)
	T.ok(of(SuiMsg.UI_PARTS).is_empty(), "nothing changed, nothing more is sent")
	call_event(b, "on_go"); flush(2)
	var q := of(SuiMsg.UI_PARTS, 2)
	T.ok(q.size() == 1 and q[0][2][0] == ["banner", "hotbar"] and q[0][2][1].title == "Second chip" and q[0][2][1].objective == "Pick 40", "two chips: hidden while any hides it, the last label wins (%s)" % str(q))
	# stopping a chip undoes what it did, in the same second
	take()
	lm.stop_chip(b); flush(2)
	var r := of(SuiMsg.UI_PARTS, 2)
	T.ok(r.size() == 1 and r[0][2][0] == ["banner"] and r[0][2][1].title.begins_with("Mushroom hunt"), "stopping a chip brings its parts and words back (%s)" % str(r))
	take()
	lm.halt(a, "line 0: test error"); flush(2)
	var s := of(SuiMsg.UI_PARTS, 2)
	T.ok(s.size() == 1 and s[0][2] == [[], {}] and of(SuiMsg.UI_PARTS, 3).size() == 1, "a chip that halts takes all of it away: the standard HUD is whole again (%s)" % str(s))
	# a player who hid the chip keeps the standard HUD from it
	var c := chip("function on_go() game.hud_part('feed', false) end", 2)
	hub._sv_mute(4, [c.pid, 0, true])
	take()
	call_event(c, "on_go"); flush(2)
	T.ok(of(SuiMsg.UI_PARTS, 4).is_empty() and of(SuiMsg.UI_PARTS, 2).size() == 1, "a player who hid the chip does not lose a HUD part to it")
	hub._sv_mute(4, [c.pid, 0, false]); flush(2)
	T.ok(of(SuiMsg.UI_PARTS, 4).size() == 1, "and gets it when they show the chip again")
	# a late joiner gets the parts again
	take()
	hub.sync_to(4); flush(2)
	T.ok(of(SuiMsg.UI_PARTS, 4).size() == 1 and of(SuiMsg.UI_PARTS, 4)[0][2][0] == ["feed"], "UI_SYNC sends the parts again")
	# showing a part again
	take()
	var d := chip("function on_go() game.hud_part('feed', false); game.hud_part('feed', true) end", 2)
	call_event(d, "on_go"); flush(2)
	T.ok((hub.part_hides.get(d.pid, {}) as Dictionary).is_empty(), "hide then show again leaves nothing hidden by that chip (%s)" % str(hub.part_hides.get(d.pid)))
	# mistakes
	for e: Array in [["game.hud_part('health', false)", "unknown HUD part 'health'"], ["game.hud_label('banner', 'x')", "unknown HUD label"]]:
		var m := chip("function on_go() %s end" % e[0], 2)
		call_event(m, "on_go")
		T.ok(m.state != Gadget.S_RUN and m.err.contains(e[1]), "%s -> %s" % [e[0], m.err])
	lm.perm.script_ui_hud_parts = false
	var off := chip("function on_go() game.hud_part('feed', false) end", 2)
	call_event(off, "on_go")
	T.ok(off.state != Gadget.S_RUN and off.err.contains("script_ui_hud_parts"), "script_ui_hud_parts = false: " + off.err)
	lm.perm.script_ui_hud_parts = true
	take()

## The three examples of the chip editor load and do what they say.
func _examples() -> void:
	_clear()
	for n: String in ["Script UI: shop stand", "Script UI: round HUD (trusted)", "Script UI: sign in the world"]:
		T.ok(n in LogicExamples.NAMES and LogicExamples.EXAMPLES.has(n), "'%s' is in the editor's list" % n)
	# A: an ordinary player's chip
	var a := chip(LogicExamples.EXAMPLES["Script UI: shop stand"], 3)
	T.ok(last_error == "" and not a.trusted, "the shop stand runs on an ordinary chip: " + last_error)
	_near(4, a); hub.now += 5.0
	hub.note_use(a, 4)
	call_event(a, "on_use", [player(a, 4)])
	flush(2)
	T.ok(of(SuiMsg.UI_PANEL, 4).filter(func(m: Array) -> bool: return m[2][1] == "shop").size() == 1 and of(SuiMsg.UI_PANEL, 3).is_empty(), "E opens the window for that player only")
	var shop := hub.panel_of(a, "shop")
	hub._sv_click(4, [a.pid, "shop", shop.version, "goods", 2])
	T.ok(a.outs.get("Sold") == 2.0, "choosing row 2 puts 2 on the Sold output (%s)" % str(a.outs.get("Sold")))
	take(); flush(2)
	var line := of(SuiMsg.UI_SET, 4).filter(func(m: Array) -> bool: return str(m[2][3]).contains("You chose item 2"))
	T.ok(line.size() == 1 and of(SuiMsg.UI_SET, 3).is_empty(), "and only that player sees 'You chose item 2'")
	# B: a trusted chip in a scripted mode
	var b := chip(LogicExamples.EXAMPLES["Script UI: round HUD (trusted)"], 2)
	T.ok(last_error == "" and b.trusted, "the round HUD runs on a trusted chip: " + last_error)
	var data: Variant = LogicApi.to_lua(b.vm, {"peer": 3, "score": 7})
	call_event(b, "on_game", ["score", data])
	take(); flush(3)
	var hud := of(SuiMsg.UI_PANEL, 4).filter(func(m: Array) -> bool: return m[2][1] == "round")
	T.ok(hud.size() == 1 and hub.parts_for(4)[0] == ["banner"], "everybody has the panel and the banner is hidden")
	var mine: Variant = hub.value_for(hub.panel_of(b, "round"), "mine", 3)
	T.ok(mine == "You: 7" and hub.value_for(hub.panel_of(b, "round"), "mine", 4) == "You: 0", "one player's own line differs (%s)" % str(mine))
	T.ok(absf(float(hub.panel_of(b, "round").elems[1].value) - 0.025) < 0.001, "the basket bar moved to 1 of 40")
	lm.stop_chip(b); flush(2)
	T.ok(hub.parts_for(4)[0].is_empty(), "stopping the chip brings the banner back")
	# C: a sign
	var c := chip(LogicExamples.EXAMPLES["Script UI: sign in the world"], 3)
	T.ok(last_error == "" and hub.panel_of(c, "tank").kind == "world", "the sign is a world panel on an ordinary chip: " + last_error)
	call_event(c, "on_input", ["Level", 50.0])
	var lvl: Dictionary = hub.panel_of(c, "tank").elems[1]
	T.ok(absf(float(lvl.value) - 0.5) < 0.001 and lvl.opts.get("text") == "50 %", "wired Level 50 fills the bar to half with its text")
	take()

## The hub's cost per tick with world panels: 10 signs and a HUD panel, 12 viewers, a value changed on every one each tick (the plan's soak case, measured
## without the rest of the server; the budget of a whole tick is 16.6 ms).
func _cost() -> void:
	_clear()
	for id in range(10, 18):
		var pl := PlayerInfo.new(); pl.id = id; pl.name = "Extra%d" % id; pl.ready = true; pl.position = Vector3(64, 1, 56); pl.uid = "u%d" % id
		Game.players[id] = pl
	var chips: Array[Gadget] = []
	for i in 6:
		var g := chip("local s = ui.panel('sign', {at = 'chip', range = 40}); s:text('n', 'tank'); s:bar('lvl', 0)\nlocal h = ui.panel('hud', {to = 'all'}); h:text('a', 'x'); h:bar('b', 0)", 2)
		Game.players[2].position = lm.gadget_pos(g)
		chips.append(g)
	for id in Game.players: Game.players[id].position = lm.gadget_pos(chips[0])
	flush(8); take()
	var worst := 0
	var total := 0
	var n := 40
	for k in n:
		for g: Gadget in chips:
			hub.set_value(g, hub.panel_of(g, "sign"), "lvl", float(k % 10) / 10.0, {})
			hub.set_value(g, hub.panel_of(g, "hud"), "b", float(k % 10) / 10.0, {})
		hub._buckets.clear()
		var t0 := Time.get_ticks_usec()
		hub.tick(0.11)
		var dt := Time.get_ticks_usec() - t0
		total += dt; worst = maxi(worst, dt)
		msgs.clear()
	print("[b] hub tick with 6 signs and 6 hud panels for 11 viewers, a value changing on all of them: mean %d us, worst %d us" % [total / n, worst])
	T.ok(total / n < 3000 and worst < 8000, "the hub's tick stays far under a frame (mean %d us, worst %d us)" % [total / n, worst])
	for id in range(10, 18): Game.players.erase(id); hub.player_left(id)
	take()

func _chips_line() -> void:
	_clear()
	chip("local p = ui.panel('a'); p:text('k', 'x')", 3)
	chip("local p = ui.panel('a', {to = 'all'}); p:text('k', 'x'); function on_x() p:set('k', 'y') end", 2)
	flush(12)
	var line := lm.admin_command("chips", "")
	T.ok(line.contains("Tester2=1 (1 panels, ") and line.contains("B/s") and line.find("Tester2") < line.find("Tester3"), "/chips names panels and bytes a second per player, the busiest first: %s" % line)

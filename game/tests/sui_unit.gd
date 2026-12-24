extends "res://tests/sui_rig.gd"
## Script UI, server side, no network (docs/plans/SCRIPT_UI.md section 9): the store, the limits and their messages, text cleaning, merged sets, versions,
## per-player values, the byte budget, cooldowns, windows, clicks and their checks, callbacks that survive the collector.
## ./gd run -- --server --map=void --port=35001 --no-save --test=res://tests/sui_unit.gd
const HUD := """
local hud = ui.panel("round", {title = "Hunt", to = "all", slot = "right"})
hud:text("a", "Hello", {color = "amber"})
hud:bar("b", 0.25, {label = "Basket", color = "green"})
hud:timer("t", 30, {label = "Time"})
hud:icon("i", "goal", {text = "Flag"})
function on_x(player) for i = 1, 10 do hud:set("b", i / 10) end end
function on_who(player) hud:set_for(player, "a", "Hi " .. player.name) end
function on_all() hud:set("a", "Shared") end
function on_clear(player) hud:clear_for(player, "a") end
function on_more() hud:text("extra", "new element") end
function on_ghost() hud:set_for({id = 99}, "a", "x"); state.shown = hud:show({id = 99}) end
"""
const WINDOW := """
local step = {n = 1}
local win = ui.panel("w", {title = "Shop", kind = "window"})
win:text("t", "hi")
win:button("go", "Go", function(player) state.pressed = (state.pressed or 0) + step.n; state.who = player.id end)
win:list("l", {"a", "b", "c"}, function(player, i, text) state.row = i; state.rowtext = text end)
function on_open(player) state.r = win:show(player) end
function on_off() win:set("go", nil, {enabled = false}) end
function on_rows() win:set("l", {"x", "y", "z"}) end
"""

func _ready() -> void:
	await rig("sui_unit")
	_basic()
	_keyed()
	_errors()
	_cleaning()
	_sets()
	_overlay()
	_budget()
	_cooldown()
	await _windows()
	T.finish(get_tree(), "sui_unit")

func _basic() -> void:
	var g := chip(HUD)
	T.ok(last_error == "", "the panel script runs: " + last_error)
	flush()
	var list := of(SuiMsg.UI_PANEL)
	T.ok(list.size() == 3 and list.map(func(m: Array) -> int: return m[0]) .has(2) and list.map(func(m: Array) -> int: return m[0]).has(4), "a panel for \"all\" goes to every ready player (%d messages)" % list.size())
	var d: Array = of(SuiMsg.UI_PANEL, 3)[0][2]
	T.ok(d[0] == g.pid and d[1] == "round" and d[3].title == "Hunt" and d[3].author == "Tester2" and d[3].kind == "hud" and d[3].slot == "right", "the head: pid, id, title, author %s" % str(d[3]))
	var el: Array = d[4]
	T.ok(el.size() == 4 and el[0][0] == "a" and el[0][1] == "text" and el[0][2] == "Hello" and el[0][3].color == "amber", "the text element carries its colour")
	T.ok(el[1][1] == "bar" and absf(el[1][2] - 0.25) < 0.001 and el[1][3].label == "Basket", "the bar")
	T.ok(el[2][1] == "timer" and el[2][2] > 29.0 and el[2][2] <= 30.001, "the timer travels as seconds left (%s)" % str(el[2][2]))
	T.ok(el[3][1] == "icon" and el[3][2] == "goal" and el[3][3].text == "Flag", "the icon")
	flush(3)
	T.ok(take().size() == 3 and true, "nothing changed, nothing more is sent")
	var before := msgs.size()
	flush(2)
	T.ok(msgs.size() == before, "and it stays quiet")

func _keyed() -> void:
	take()
	var a := chip("local p = ui.panel('same', {to = 'all'})\np:text('k', 'one')\n")
	var b := chip("local p = ui.panel('same', {to = 'all'})\np:text('k', 'two')\n")
	T.ok(hub.panel_of(a, "same") != hub.panel_of(b, "same") and hub.panel_of(a, "same").pid == a.pid and hub.panel_of(b, "same").pid == b.pid, "two chips can use the same panel id: the store is keyed by (chip, id)")
	flush()
	var l := of(SuiMsg.UI_PANEL, 3)
	T.ok(l.size() == 2 and l[0][2][0] != l[1][2][0], "each is sent as its own panel")
	take()
	var c1 := chip("function on_go() game.hud('k', 'from A') end")
	var c2 := chip("function on_go() game.hud('k', 'from B') end")
	call_event(c1, "on_go"); call_event(c2, "on_go")
	flush()
	var hl := of(SuiMsg.UI_PANEL, 3)
	T.ok(hl.size() == 2 and has_text(hl, "from A") and has_text(hl, "from B"), "two chips with the same game.hud key no longer clash")
	T.ok(hl[0][2][1] == "_hud" and hl[0][2][3].slot == "left", "game.hud is a panel of the chip in the left rail")
	call_event(c1, "on_go")
	var c3 := chip("function on_go() game.timer(30, 'Fuse') end")
	call_event(c3, "on_go"); flush()
	var tl := of(SuiMsg.UI_PANEL, 3).filter(func(m: Array) -> bool: return m[2][1] == "_timer")
	T.ok(tl.size() == 1 and tl[0][2][3].slot == "score" and tl[0][2][4][0][1] == "timer" and tl[0][2][4][0][3].label == "Fuse", "game.timer is a timer in the score slot")
	take()

func _errors() -> void:
	var cases := [
		["local p = ui.panel('a'); p.text('x', 'y')", "with a colon"],
		["for i = 1, 9 do ui.panel('p' .. i) end", "too many panels (8)"],
		["local p = ui.panel('a'); for i = 1, 33 do p:text('k' .. i, 'x') end", "too many elements"],
		["local p = ui.panel('a'); p:text('a', 'b', {color = 'pink'})", "unknown color 'pink' (allowed: white, muted, amber"],
		["local p = ui.panel('a'); p:button('b', 'ok', function() end)", "buttons need kind"],
		["ui.panel('a', {shape = 'x'})", "has no option 'shape'"],
		["ui.panel('_x')", "does not start with _"],
		["ui.panel('a', {slot = 'middle'})", "unknown slot 'middle'"],
		["local p = ui.panel('a'); p:set('nokey', 'x')", "has no element 'nokey'"],
		["local p = ui.panel('a', {at = 'nowhere'})", "'at' is \"chip\""],
		["local p = ui.panel('a', {kind = 'hud', at = 'chip'})", "belong to a world panel"],
		["local p = ui.panel('a', {at = 'chip'}); p:button('b', 'x', function() end)", "buttons need kind"],
		["local p = ui.panel('a'); p:text('', 'x')", "an element key is 1 to"],
		["local p = ui.panel('a', {kind = 'window'}); p:show()", "needs a player"]]
	for c: Array in cases:
		chip(c[0])
		T.ok(last_error.contains(c[1]), "the message says what to do: %s -> %s" % [c[1], last_error])
	var big := chip("local p = ui.panel('a'); local s = ''; for i = 1, 100 do s = s .. 'abcdefghij' end; p:text('long', s)")
	T.ok(last_error == "" and (hub.panel_of(big, "a").elems[0].value as String).length() <= 200, "a text over the limit is cut at 200 letters")
	var ord := chip("ui.panel('a')", 3)
	T.ok(last_error == "" and hub.panels_of(ord).size() == 1, "a chip of an ordinary player has ui too: %s" % last_error)
	var bar := chip("local p = ui.panel('a'); p:bar('z', 0 / 0); p:bar('y', 5); p:bar('x', -2)")
	var pp := hub.panel_of(bar, "a")
	T.ok(last_error == "" and pp.elems[0].value == 0.0 and pp.elems[1].value == 1.0 and pp.elems[2].value == 0.0, "a bar value that is not a number counts as 0, the others are held in 0..1: %s" % last_error)
	var g := chip("local p = ui.panel('a', {title = 'x'}); p:text('k', 'v')")
	T.ok(hub.budget_of(g).panels == 7 and hub.budget_of(g).elements == 32 * 7 + 31, "ui.budget counts what is left: %s" % str(hub.budget_of(g)))

func _cleaning() -> void:
	take()
	var g := chip("local p = ui.panel('a', {to = 'all', title = 'T[i]tle<b>'}); p:text('k', 'he[b]llo<i>x')")
	flush()
	var d: Array = of(SuiMsg.UI_PANEL, 3)[0][2]
	T.ok(d[4][0][2] == "hebllo" + "ix", "brackets are cleaned out of the text: '%s'" % d[4][0][2])
	T.ok(d[3].title == "Title" + "b", "and out of the title: '%s'" % d[3].title)
	take()
	g = g

func _sets() -> void:
	take()
	var g := chip(HUD)
	flush(); take()
	var v0 := hub.panel_of(g, "round").version
	call_event(g, "on_x")
	flush()
	var s := of(SuiMsg.UI_SET, 3)
	T.ok(s.size() == 1 and s[0][2][3].size() == 1 and absf(s[0][2][3][0][2] - 1.0) < 0.001, "ten sets in one tick are one value: %s" % str(s.map(func(m: Array) -> Variant: return m[2][3])))
	T.ok(hub.panel_of(g, "round").version == v0 and of(SuiMsg.UI_PANEL).is_empty(), "a value change does not change the version")
	take()
	call_event(g, "on_more")
	flush()
	T.ok(hub.panel_of(g, "round").version == v0 + 1 and of(SuiMsg.UI_PANEL, 3).size() == 1 and of(SuiMsg.UI_PANEL, 3)[0][2][4].size() == 5, "a new element raises the version and the whole panel goes out again")
	take()

func _overlay() -> void:
	take()
	var g := chip(HUD)
	flush(); take()
	call_event(g, "on_who", [player(g, 3)])
	flush()
	T.ok(of(SuiMsg.UI_SET, 3).size() == 1 and of(SuiMsg.UI_SET, 3)[0][2][3][0][2] == "Hi Tester3", "set_for reaches that player")
	T.ok(of(SuiMsg.UI_SET, 2).is_empty() and of(SuiMsg.UI_SET, 4).is_empty(), "and nobody else")
	take()
	call_event(g, "on_all")
	flush()
	T.ok(of(SuiMsg.UI_SET, 2).size() == 1 and of(SuiMsg.UI_SET, 4).size() == 1 and of(SuiMsg.UI_SET, 3).is_empty(), "a shared set skips the player who has their own value")
	take()
	call_event(g, "on_clear", [player(g, 3)])
	flush()
	T.ok(of(SuiMsg.UI_SET, 3).size() == 1 and of(SuiMsg.UI_SET, 3)[0][2][3][0][2] == "Shared", "clear_for gives them the shared value back")
	take()
	call_event(g, "on_ghost")
	T.ok(g.state == Gadget.S_RUN and state(g, "shown") == "refused", "a player who has left is no error: show says refused")
	# a player who joins later gets the same and their own value
	hub.sync_to(4); call_event(g, "on_who", [player(g, 4)])
	flush()
	var lj := of(SuiMsg.UI_PANEL, 4).filter(func(m: Array) -> bool: return m[2][0] == g.pid)   # a sync sends every panel that player should see: the other chips too
	T.ok(lj.size() == 1 and lj[0][2][4][0][2] == "Hi Tester4", "a late joiner gets the whole panel with their own value in it (%d panels, %s)" % [lj.size(), str(lj.map(func(m: Array) -> Variant: return [m[2][1], m[2][4][0][2]]))])
	take()

func _budget() -> void:
	take()
	var g := chip("""
local p = ui.panel("big", {to = "all"})
for i = 1, 32 do p:text("k" .. i, "") end
local s = ""
for i = 1, 190 do s = s .. "x" end
function on_burn(n) for i = 1, 32 do p:set("k" .. i, s .. n) end end
""")
	T.ok(last_error == "", "a panel of 32 elements: " + last_error)
	flush(); take()
	var total := 0
	var spent := 0
	for i in 30:
		call_event(g, "on_burn", [float(i)])
		var t0 := Time.get_ticks_usec()
		hub.tick(0.1)
		spent += Time.get_ticks_usec() - t0
	for m: Array in msgs: total += var_to_bytes(m[2]).size()
	var allowed := 65536 + 16384 * 3 + 30000
	T.ok(total < allowed, "a chip that sets 32 values every tick sends %d bytes in 3 s, under its budget (%d)" % [total, allowed])
	T.ok(spent / 30 < 5000, "the hub's tick costs %d us on average with 32 values changing for 3 viewers (not a budget test: a machine that is busy may see more)" % (spent / 30))
	take()
	for i in 80: hub.tick(0.1)
	var last := ""
	for m: Array in of(SuiMsg.UI_SET, 3): for ch: Array in m[2][3]: if ch[0] == "k32": last = ch[2]
	T.ok(last.ends_with("29"), "what was held back is sent when the budget refills, latest value only: ...%s" % last.right(4))
	take()

func _cooldown() -> void:
	hub.now = 0.0
	hub._note_close(3, 77)
	T.ok(hub._cool_on(3, 77) and hub.cool[3][77].step == 10.0, "a closed window cannot be opened again for 10 s")
	hub.now = 5.0
	T.ok(hub._cool_on(3, 77), "still shut after 5 s")
	hub.now = 11.0
	T.ok(not hub._cool_on(3, 77), "open after 10 s")
	hub._note_close(3, 77)
	T.ok(hub.cool[3][77].step == 20.0, "closed again within a minute: 20 s")
	hub.now = 40.0; hub._note_close(3, 77)
	T.ok(hub.cool[3][77].step == 40.0, "and 40 s")
	hub.now = 41.0
	for i in 5: hub._note_close(3, 77)
	T.ok(hub.cool[3][77].step == 300.0, "never more than 5 minutes")
	hub.now = 1000.0; hub._note_close(3, 77)
	T.ok(hub.cool[3][77].step == 10.0, "a quiet minute starts it over")
	hub.cool.clear()

func _windows() -> void:
	take()
	var g := chip(WINDOW)
	T.ok(last_error == "", "a window script runs: " + last_error)
	hub.now += 10.0
	call_event(g, "on_open", [player(g, 3)])
	T.ok(state(g, "r") == "ok", "show says ok: %s" % str(state(g, "r")))
	call_event(g, "on_open", [player(g, 3)])
	T.ok(state(g, "r") == "cooldown", "a second window within a second is refused: %s" % str(state(g, "r")))
	flush()
	var pm := of(SuiMsg.UI_PANEL)
	T.ok(pm.size() == 1 and pm[0][0] == 3 and pm[0][2][3].kind == "window", "a window goes only to the player it was shown to")
	var els: Array = pm[0][2][4]
	T.ok(els[1][3].get("click", false) and els[2][3].get("click", false) and not els[0][3].has("click"), "buttons and clickable lists are marked")
	var version: int = pm[0][2][2]
	var other := chip(WINDOW)
	hub.now += 2.0
	call_event(other, "on_open", [player(other, 3)])
	T.ok(state(other, "r") == "busy", "another chip's window while one is open: busy (%s)" % str(state(other, "r")))
	take()
	# clicks
	hub._sv_click(3, [g.pid, "w", version, "go", 0])
	T.ok(state(g, "pressed") == 1.0 and state(g, "who") == 3.0, "a click runs the callback with the player the server knows")
	hub._sv_click(3, [g.pid, "w", version, "l", 2])
	T.ok(state(g, "row") == 2.0 and state(g, "rowtext") == "b", "a list row gives the index and its text")
	var before: Variant = state(g, "pressed")
	hub._sv_click(3, [g.pid, "w", version + 1, "go", 0])
	hub._sv_click(3, [g.pid, "w", version, "nokey", 0])
	hub._sv_click(3, [g.pid, "w", version, "go", 1])
	hub._sv_click(3, [g.pid, "w", version, "l", 0])
	hub._sv_click(3, [g.pid, "w", version, "l", 4])
	hub._sv_click(3, [g.pid, "nopanel", version, "go", 0])
	hub._sv_click(4, [g.pid, "w", version, "go", 0])
	hub._sv_click(3, [g.pid + 999, "w", version, "go", 0])
	hub._sv_click(3, [g.pid, "w", version, "t", 0])
	T.ok(state(g, "pressed") == before, "wrong version, key, index, panel, player or element: no callback runs")
	g.vm.gc()
	hub._sv_click(3, [g.pid, "w", version, "go", 0])
	T.ok(state(g, "pressed") == 2.0, "the callback still works after a collection (%s)" % str(state(g, "pressed")))
	g.vm.since_gc = 1000; lm.run_event(g, "on_off", [], 0)
	hub._sv_click(3, [g.pid, "w", version, "go", 0])
	T.ok(state(g, "pressed") == 2.0, "a disabled button does not answer a click")
	flush()
	call_event(g, "on_rows")
	flush()
	hub._sv_click(3, [g.pid, "w", version, "l", 1])
	T.ok(state(g, "row") == 2.0, "a click on a row that has just moved is dropped (the version changed)")
	var v2: int = hub.panel_of(g, "w").version
	T.ok(v2 > version, "the rows of a clickable list changed the version")
	hub._sv_click(3, [g.pid, "w", v2, "l", 1])
	T.ok(state(g, "row") == 1.0 and state(g, "rowtext") == "x", "with the new version it works")
	# a burst of clicks does not stop the chip
	for i in 60: hub._sv_click(3, [g.pid, "w", v2, "l", 1])
	T.ok(g.state == Gadget.S_RUN, "a burst of 60 clicks leaves the chip running")
	# a window with a hidden panel
	hub._sv_mute(3, [g.pid, 0, true])
	hub._sv_click(3, [g.pid, "w", v2, "l", 2])
	T.ok(state(g, "row") == 1.0, "a click on a panel the player hid is dropped")
	take()

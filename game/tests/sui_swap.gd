extends "res://tests/sui_rig.gd"
## Script UI: a new upload (hot swap). The same ids update in place (nothing dropped, an open window stays), a panel the new code does not declare goes with
## one drop, a failed upload changes nothing, and callbacks are the new code's.
## ./gd run -- --server --map=void --port=35003 --no-save --test=res://tests/sui_swap.gd
const V1 := """
local win = ui.panel("w", {title = "Shop", kind = "window"})
win:text("t", "version one")
win:button("go", "Go", function(player) state.which = "one" end)
local hud = ui.panel("hud", {to = "all"})
hud:text("a", "old")
hud:bar("b", 0.1)
local gone = ui.panel("gone", {to = "all"})
gone:text("x", "soon gone")
function on_open(player) state.r = win:show(player) end
"""
const V2 := """
local win = ui.panel("w", {title = "Shop", kind = "window"})
win:text("t", "version two")
win:button("go", "Go", function(player) state.which = "two" end)
local hud = ui.panel("hud", {to = "all"})
hud:text("a", "new")
hud:bar("b", 0.9)
function on_open(player) state.r = win:show(player) end
"""
const BAD := """
local hud = ui.panel("hud", {to = "all"})
hud:text("a", "never")
local other = ui.panel("other", {to = "all"})
other:text("z", "never")
error("this upload fails")
"""
const GROWN := """
local win = ui.panel("w", {title = "Shop", kind = "window"})
win:text("t", "version three")
win:text("more", "one more line")
win:button("go", "Go", function(player) state.which = "three" end)
function on_open(player) state.r = win:show(player) end
"""

func _ready() -> void:
	await rig("sui_swap")
	var g := chip(V1)
	T.ok(last_error == "", "version one runs: " + last_error)
	hub.now += 10.0
	call_event(g, "on_open", [player(g, 3)])
	flush(2)
	var v_win := hub.panel_of(g, "w").version
	T.ok(of(SuiMsg.UI_PANEL, 3).size() == 3, "window, hud and the one that will go are up")
	take()
	hub._sv_click(3, [g.pid, "w", v_win, "go", 0])
	T.ok(state(g, "which") == "one", "the button of version one answers")
	# a failed upload changes nothing
	var err := lm.upload_code(g, BAD)
	T.ok(err.contains("this upload fails"), "the failing upload says why: " + err)
	flush(3)
	T.ok(take().is_empty(), "a failed upload sends nothing")
	T.ok(hub.panel_of(g, "other") == null and hub.panel_of(g, "gone") != null and (hub.panel_of(g, "hud").elems[0].value == "old"), "and the old panels stay as they were")
	g.vm.gc()
	hub._sv_click(3, [g.pid, "w", v_win, "go", 0])
	T.ok(state(g, "which") == "one" and g.state == Gadget.S_RUN, "the old callback still works after the failed upload and a collection")
	# the same ids: updated in place
	err = lm.upload_code(g, V2)
	T.ok(err == "", "version two uploads: " + err)
	flush(2)
	var m := take()
	var drops := of(SuiMsg.UI_DROP, 3, m)
	T.ok(drops.size() == 1 and drops[0][2][1] == "gone", "a panel the new code does not declare is dropped, once (%s)" % str(drops.map(func(x: Array) -> Variant: return x[2])))
	T.ok(of(SuiMsg.UI_PANEL, -1, m).is_empty(), "the others are not sent again: no flicker")
	var sets := of(SuiMsg.UI_SET, 3, m)
	var seen := {}
	for s: Array in sets: for ch: Array in s[2][3]: seen[ch[0] + "." + ch[1]] = ch[2]
	T.ok(seen.get("a.value") == "new" and absf(float(seen.get("b.value", 0.0)) - 0.9) < 0.001 and seen.get("t.value") == "version two", "only the changed values go out: %s" % str(seen))
	T.ok(hub.window_of.has(3) and hub.panel_of(g, "w").shown_to.has(3), "the open window stays open")
	hub._sv_click(3, [g.pid, "w", hub.panel_of(g, "w").version, "go", 0])
	g.vm.gc()
	hub._sv_click(3, [g.pid, "w", hub.panel_of(g, "w").version, "go", 0])
	T.ok(state(g, "which") == "two", "buttons are the new code's, and they survive a collection: %s" % str(state(g, "which")))
	# a new layout: the whole panel again, the window still open
	err = lm.upload_code(g, GROWN)
	T.ok(err == "", "version three uploads: " + err)
	flush(2)
	m = take()
	var full := of(SuiMsg.UI_PANEL, 3, m)
	T.ok(full.size() == 1 and full[0][2][1] == "w" and full[0][2][4].size() == 3, "a new element sends that panel whole (once)")
	T.ok(of(SuiMsg.UI_DROP, 3, m).filter(func(x: Array) -> bool: return x[2][1] == "w").is_empty() and hub.window_of.has(3), "without closing the window")
	T.finish(get_tree(), "sui_swap")

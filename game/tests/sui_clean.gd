extends "res://tests/sui_rig.gd"
## Script UI: every way a chip's panels can end leaves nothing behind, and the callbacks of a window say why it closed.
## ./gd run -- --server --map=void --port=35002 --no-save --test=res://tests/sui_clean.gd
const SHOWING := """
local p = ui.panel("hud", {to = "all", title = "Mine"})
p:text("a", "hello")
local win = ui.panel("w", {kind = "window", title = "Win"})
win:button("b", "Go", function(player) state.went = 1 end)
win.on_close = function(player, reason) state.reason = reason; state.closer = player.id end
function on_open(player) state.r = win:show(player) end
game.hud("line", "a game line")
"""

func _ready() -> void:
	await rig("sui_clean")
	await _paths()
	_reasons()
	T.finish(get_tree(), "sui_clean")

func _showing() -> Gadget:
	var g := chip(SHOWING)
	T.ok(last_error == "", "a chip with a hud, a window and a game line: " + last_error)
	hub.now += 10.0
	call_event(g, "on_open", [player(g, 3)])
	flush(2)
	return g

func _gone(g: Gadget, how: String) -> void:
	var drops := of(SuiMsg.UI_DROP, 3).filter(func(m: Array) -> bool: return m[2][0] == g.pid and m[2][1] == "")
	T.ok(not hub.panels.has(g.pid) and hub.linked.get(g.pid, {}).is_empty() and g.ui_roots.is_empty(), "%s: the store, the links and the callbacks are empty" % how)
	T.ok(drops.size() == 1, "%s: every viewer is told once (%d)" % [how, drops.size()])
	T.ok(not hub.window_of.has(3), "%s: the player has no window open any more" % how)
	flush(3)
	T.ok(of(SuiMsg.UI_PANEL).filter(func(m: Array) -> bool: return m[2][0] == g.pid).is_empty(), "%s: and nothing comes back" % how)
	take()

func _paths() -> void:
	# 1 the prop is removed
	var g := _showing()
	T.ok(of(SuiMsg.UI_PANEL, 3).filter(func(m: Array) -> bool: return m[2][0] == g.pid).size() == 3, "the viewer has the hud, the game line and the window up")
	take()
	w.props.remove(g.pid)
	_gone(g, "chip removed")
	# 2 halted by an error
	g = _showing(); take()
	lm.halt(g, "line 0: test error")
	_gone(g, "chip halted")
	# 3 stopped by the owner
	g = _showing(); take()
	lm.stop_chip(g)
	_gone(g, "chip stopped")
	# 4 its author loses trust: what an ordinary chip may have stays (for its linked players only), game.hud and what was for everybody goes
	g = _showing(); take()
	Game.players[2].admin = false
	lm._refresh_trust()
	flush(3)
	var left: Dictionary = hub.panels.get(g.pid, {})
	T.ok(left.has("hud") and left.has("w") and not left.has("_hud") and (left.hud as ScriptUiHub.SuiPanel).to == "users", "author untrusted: the panels within the ordinary limits stay, for linked players only, game.hud is gone")
	var ids := of(SuiMsg.UI_DROP, 3).map(func(m: Array) -> String: return m[2][1])
	T.ok("_hud" in ids and "hud" in ids and "w" in ids, "author untrusted: the viewer is told what went (%s)" % str(ids))
	T.ok(not hub.window_of.has(3) and state(g, "reason") == "away", "author untrusted: the window of a player who is not linked closes ('away': %s)" % str(state(g, "reason")))
	Game.players[2].admin = true
	lm._refresh_trust()
	take()
	lm.stop_chip(g)
	# 5 the viewer leaves
	g = _showing(); take()
	lm.player_left(3)
	var p := hub.panel_of(g, "hud")
	T.ok(not p.sent.has(3) and not p.shown_to.has(3) and not hub.window_of.has(3) and not hub.panel_of(g, "w").shown_to.has(3), "a viewer who leaves is forgotten everywhere")
	T.ok(state(g, "reason") == "away", "and the window's on_close hears 'away': %s" % str(state(g, "reason")))
	Game.players[3].ready = true
	take()
	lm.stop_chip(g)
	# a restart of the code does not reset cooldowns
	g = _showing()
	hub._note_close(3, g.pid)
	lm.stop_chip(g)
	T.ok(hub._cool_on(3, g.pid), "a stop does not clear the cooldown (a restart must not be a way round it)")
	w.props.remove(g.pid)
	T.ok(not hub.cool.get(3, {}).has(g.pid), "it goes with the chip prop")

func _reasons() -> void:
	var g := _showing()
	# the player closes it
	hub._sv_closed(3, [g.pid, "w", "player"])
	T.ok(state(g, "reason") == "player" and state(g, "closer") == 3.0, "closed by the player: 'player' and the player table: %s" % str(state(g, "reason")))
	T.ok(hub._cool_on(3, g.pid), "and the window cannot be opened again at once")
	T.ok(not hub.window_of.has(3), "the one-window slot is free")
	hub.now += 20.0
	call_event(g, "on_open", [player(g, 3)])
	T.ok(state(g, "r") == "ok", "after the wait it opens again")
	flush()
	hub._sv_closed(3, [g.pid, "w", "busy"])
	T.ok(state(g, "reason") == "busy" and not hub._cool_on(3, g.pid), "the client could not open it: busy, and that is no cooldown")
	hub.now += 30.0
	call_event(g, "on_open", [player(g, 3)])
	flush()
	hub._sv_mute(3, [g.pid, 0, true])
	T.ok(state(g, "reason") == "hidden", "hidden from the pause menu: 'hidden'")
	flush(2)
	T.ok(of(SuiMsg.UI_DROP, 3).filter(func(m: Array) -> bool: return m[2][1] == "hud").size() >= 1, "and its hud panel is taken off that player's screen")
	hub._sv_mute(3, [g.pid, 0, false])
	flush(2)
	T.ok(of(SuiMsg.UI_PANEL, 3).filter(func(m: Array) -> bool: return m[2][1] == "hud").size() >= 1, "showing it again brings it back")
	# forged closes
	var st: Variant = state(g, "reason")
	hub._sv_closed(4, [g.pid, "w", "player"]); hub._sv_closed(3, [g.pid, "w", "bogus"]); hub._sv_closed(3, [g.pid + 5000, "w", "player"])
	T.ok(state(g, "reason") == st, "a close from a player who has no window, or with a made-up reason, is ignored")
	take()

extends "res://tests/sui_rig.gd"
## Script UI: the findings of the review after the first build, one check group each (docs/plans/SCRIPT_UI.md): two players at once in ui.confirm and
## ui.choose, the shop stand with many customers, HUD parts across uploads, game.timer for one player, fair sending over the byte budget, E on a shop,
## show(player) after the link ends, close and E inside one flush, a failed upload that opened a window, game.hud keys, mute by author key, text limits.
## ./gd run -- --server --map=void --port=35006 --no-save --rule-scale=0.2 --test=res://tests/sui_fix.gd
const SHOP := """
local shop = ui.panel("shop", {title = "Stand", kind = "window"})
shop:text("gold", "Pick")
shop:button("b", "Buy", function(player) shop:set_for(player, "gold", "You bought") end)
function on_use(player) state.r = shop:show(player) end
"""

func _ready() -> void:
	await rig("sui_fix", 120.0)
	_confirm_choose()
	_shop_stand()
	_hud_parts()
	_timer_one()
	_shows()
	_hud_show_link()
	_close_then_e()
	_failed_window()
	_hud_keys()
	_text_limit()
	_mute_key()
	_budget()
	await _parts_without_players()
	T.finish(get_tree(), "sui_fix")

func _clear() -> void:
	for g: Gadget in lm.gadgets.values().duplicate():
		if g.kind == "chip": w.props.remove(g.pid)
	hub.attempts.clear(); hub.cool.clear(); hub._try_at.clear(); hub.window_of.clear(); hub.muted.clear(); hub._buckets.clear()
	take()

func _use(g: Gadget, peer: int) -> void:
	Game.players[peer].position = lm.gadget_pos(g) + Vector3(0, 0, -3)
	hub.note_use(g, peer)
	call_event(g, "on_use", [player(g, peer)])

func _click(g: Gadget, peer: int, id: String, key: String, i := 0) -> void:
	hub._sv_click(peer, [g.pid, id, (hub.panels[g.pid][id] as ScriptUiHub.SuiPanel).version, key, i])

func _panel_text(m: Array) -> String: return str(m[2][4][0][2])

# --- 1: ui.confirm and ui.choose for two players ----------------------------------------------------------------------------------
func _confirm_choose() -> void:
	_clear()
	var g := chip("function on_use(p) ui.confirm(p, 'Pay, '..p.name..'?', function(who, yes) state.log = (state.log or '')..'asked '..p.name..' answered '..who.name..'='..tostring(yes)..'; ' end) end", 3)
	T.ok(last_error == "", "confirm chip: " + last_error)
	_use(g, 2); flush(2); take(); _use(g, 4); flush(2)
	var seen := of(SuiMsg.UI_PANEL)
	var to2 := seen.filter(func(m: Array) -> bool: return m[0] == 2)
	var to4 := seen.filter(func(m: Array) -> bool: return m[0] == 4)
	T.ok(to2.is_empty() and to4.size() == 1 and "Tester4" in _panel_text(to4[0]), "player 4's question goes to player 4 only and player 2's window is not touched (%d / %d)" % [to2.size(), to4.size()])
	var pan: Dictionary = hub.panels[g.pid]
	T.ok(pan.has("_confirm:2") and pan.has("_confirm:4") and pan["_confirm:2"].shown_to.has(2) and not pan["_confirm:2"].shown_to.has(4), "each player has a panel of their own")
	_click(g, 2, "_confirm:2", "yes"); flush(2)
	T.ok(state(g, "log") == "asked Tester2 answered Tester2=true; ", "player 2 answers their own question: %s" % state(g, "log"))
	_click(g, 4, "_confirm:4", "no"); flush(2)
	T.ok(str(state(g, "log")).ends_with("asked Tester4 answered Tester4=false; "), "and player 4 theirs: %s" % state(g, "log"))
	T.ok(not hub.panels.get(g.pid, {}).has("_confirm:2") and not hub.panels.get(g.pid, {}).has("_confirm:4") and not hub.window_of.has(2), "answered questions leave no panel behind")
	# a click on the other player's question is nothing
	state_clear(g)
	_use(g, 2); flush(2); _use(g, 4); flush(2)
	hub._sv_click(4, [g.pid, "_confirm:2", hub.panels[g.pid]["_confirm:2"].version, "yes", 0])
	T.ok(state(g, "log") == null, "player 4 cannot answer player 2's question")
	# asked again: the old question ends with no, once
	_use(g, 2); flush(2)
	T.ok(str(state(g, "log")) == "asked Tester2 answered Tester2=false; ", "asked again: the old question was answered no, once (%s)" % state(g, "log"))
	_click(g, 2, "_confirm:2", "yes"); flush(2)
	T.ok(str(state(g, "log")).count("asked Tester2") == 2, "and the new one runs its own function once: %s" % state(g, "log"))
	# closing counts as no; leaving counts as no and the panel goes
	state_clear(g)
	hub._sv_closed(4, [g.pid, "_confirm:4", "player"]); flush(2)
	T.ok(str(state(g, "log")) == "asked Tester4 answered Tester4=false; " and not hub.panels[g.pid].has("_confirm:4"), "closing player 4's window is a no for them: %s" % state(g, "log"))
	state_clear(g)
	_use(g, 2); flush(2)
	hub.player_left(2); flush(2)
	T.ok(str(state(g, "log")) == "asked Tester2 answered Tester2=false; " and not hub.panels.get(g.pid, {}).has("_confirm:2"), "a player who leaves answers no and the panel goes: %s" % state(g, "log"))
	# choose: two players
	_clear()
	g = chip("function on_use(p) local mine = p.name; ui.choose(p, 'For '..mine, {'a','b'}, function(who,i,t) state.log=(state.log or '')..'menu of '..mine..' picked by '..who.name..' '..t..'; ' end) end", 3)
	_use(g, 2); flush(2); take(); _use(g, 4); flush(2)
	T.ok(of(SuiMsg.UI_PANEL, 4).size() == 1 and of(SuiMsg.UI_PANEL, 4)[0][2][3].title == "For Tester4" and of(SuiMsg.UI_PANEL, 2).is_empty(), "choose: the second player gets their own menu, the first one is left alone")
	_click(g, 2, "_choose:2", "rows", 1); flush(2)
	T.ok(state(g, "log") == "menu of Tester2 picked by Tester2 a; ", "choose: player 2 picks from their menu: %s" % state(g, "log"))
	_click(g, 4, "_choose:4", "rows", 2); flush(2)
	T.ok(str(state(g, "log")).ends_with("menu of Tester4 picked by Tester4 b; ") and hub.panels.get(g.pid, {}).is_empty(), "and player 4 from theirs; both menus are gone: %s" % state(g, "log"))
	_use(g, 2); flush(2)
	hub._sv_closed(2, [g.pid, "_choose:2", "player"]); flush(2)
	T.ok(hub.panels.get(g.pid, {}).is_empty() and not hub.window_of.has(2), "closing a menu takes it away")
	_clear()
	Game.players[2].position = Vector3(64, 1, 56); Game.players[4].position = Vector3(64, 1, 56)

func state_clear(g: Gadget) -> void: g.state_t.hash.erase("log")

# --- 2: the shop stand with many customers ------------------------------------------------------------------------------------------
func _extra_players(from: int, to: int) -> void:
	for id in range(from, to + 1):
		var p := PlayerInfo.new(); p.id = id; p.name = "T%d" % id; p.ready = true; p.alive = true; p.position = Vector3(64, 1, 500); p.uid = "u%d" % id; p.bound = true
		Game.players[id] = p

func _shop_stand() -> void:
	_clear()
	_extra_players(5, 16)
	var g := chip(LogicExamples.EXAMPLES["Script UI: shop stand"], 3)
	T.ok(last_error == "", "the shop stand uploads as an ordinary chip: " + last_error)
	var ids := range(4, 17)
	var ok := true
	for id in ids:
		_use(g, id); flush(2)
		hub.now += 3.0
		if g.state != Gadget.S_RUN: ok = false; break
		var sh: ScriptUiHub.SuiPanel = hub.panels[g.pid]["shop"]
		if hub.window_of.has(id): _click(g, id, "shop", "goods", 2); flush(1)
		hub._sv_closed(id, [g.pid, "shop", "player"])
		Game.players[id].position = Vector3(64, 1, 500); flush(20)
		hub.now += 12.0
		if g.state != Gadget.S_RUN: ok = false; break
	T.ok(ok and g.state == Gadget.S_RUN, "13 customers one after another: the shop stand never stops (%s)" % g.err)
	T.ok((hub.panels[g.pid]["shop"] as ScriptUiHub.SuiPanel).overlay.size() <= 1, "customers who walked off take their own values with them (%d kept)" % (hub.panels[g.pid]["shop"] as ScriptUiHub.SuiPanel).overlay.size())
	# players who stay near but closed their window: the cap makes room, never an error
	_clear()
	g = chip(SHOP, 3)
	for id in range(4, 17):
		Game.players[id].position = lm.gadget_pos(g) + Vector3(0, 0, -3)
		hub.note_use(g, id); call_event(g, "on_use", [player(g, id)]); flush(1)
		hub._sv_click(id, [g.pid, "shop", hub.panels[g.pid]["shop"].version, "b", 0]); hub._sv_closed(id, [g.pid, "shop", "player"])
		hub.now += 3.0; flush(1)
	T.ok(g.state == Gadget.S_RUN and (hub.panels[g.pid]["shop"] as ScriptUiHub.SuiPanel).overlay.size() <= 8, "13 players near who each got their own text: still running, at most 8 kept (%d, %s)" % [(hub.panels[g.pid]["shop"] as ScriptUiHub.SuiPanel).overlay.size(), g.err])
	for id in range(5, 17): Game.players.erase(id)
	Game.players[4].position = Vector3(64, 1, 56)
	_clear()

# --- 3: HUD parts and words across uploads ----------------------------------------------------------------------------------------------
func _hud_parts() -> void:
	_clear()
	var g := chip("game.hud_part('banner', false)\ngame.hud_label('title','Mine')")
	flush(2)
	T.ok(hub.parts_for(3)[0] == ["banner"] and hub.parts_for(3)[1].get("title") == "Mine", "the first upload hides the banner and sets the word: %s / %s" % [hub.parts_for(3), last_error])
	var e := lm.upload_code(g, "game.hud_part('hotbar', false)\nerror('x')"); flush(2)
	T.ok(e != "" and hub.parts_for(3)[0] == ["banner"] and hub.parts_for(3)[1].get("title") == "Mine", "a failed upload applies none of its hides: %s" % [hub.parts_for(3)])
	e = lm.upload_code(g, "print('nothing')"); flush(2)
	T.ok(e == "" and hub.parts_for(3)[0].is_empty() and hub.parts_for(3)[1].is_empty(), "a new upload without the lines gives the banner and the word back: %s" % [hub.parts_for(3)])
	e = lm.upload_code(g, "game.hud_part('hotbar', false, 4)\ngame.hud_label('objective', 'Go', 4)"); flush(2)
	T.ok(hub.parts_for(4)[0] == ["hotbar"] and hub.parts_for(3)[0].is_empty() and hub.parts_for(4)[1].get("objective") == "Go", "for one player only: %s / %s" % [hub.parts_for(4), hub.parts_for(3)])
	e = lm.upload_code(g, "game.hud_part('banner', false)")
	T.ok(e == "" and hub.parts_for(3)[0] == ["banner"], "a trusted chip hides again: %s" % [hub.parts_for(3)])
	g.author_uid = "u3"   # now an ordinary player uploads harmless code to the same chip
	e = lm.upload_code(g, "print('harmless')"); flush(2)
	T.ok(e == "" and not g.trusted and hub.parts_for(3)[0].is_empty() and hub.parts_for(4)[0].is_empty(), "code of an ordinary author on the same chip: nothing stays hidden (trusted %s, %s)" % [g.trusted, hub.parts_for(3)])
	_clear()

# --- 4: game.timer for one player ------------------------------------------------------------------------------------------------
func _timer_one() -> void:
	_clear()
	var g := chip("game.timer(30, 'only 2', 2)")
	flush(2)
	var seen := {}
	for m in of(SuiMsg.UI_PANEL): seen[m[0]] = m[2][4][0]
	T.ok(seen.has(2) and bool(seen[2][3].get("visible", true)) and seen[2][3].get("label") == "only 2" and float(seen[2][2]) > 20.0, "player 2 sees the timer: %s" % [seen.get(2)])
	var others := true
	for peer in [3, 4]:
		if seen.has(peer) and bool(seen[peer][3].get("visible", true)): others = false
	T.ok(others, "the others do not get it: %s" % [seen])
	g = chip("game.timer(60, 'everyone')\ngame.timer(10, 'me', 2)")
	flush(2)
	seen = {}
	for m in of(SuiMsg.UI_PANEL): if m[2][1] == "_timer": seen[m[0]] = m[2][4][0]
	T.ok(seen.get(3, [0, 0, 0, {}])[3].get("label") == "everyone" and bool(seen[3][3].get("visible", true)) and seen.get(2, [0, 0, 0, {}])[3].get("label") == "me", "a timer for all plus one for a player: both work (%s)" % [seen])
	_clear()

# --- 5: E on a shop ------------------------------------------------------------------------------------------------------------------------
func _shows() -> void:
	_clear()
	var g := chip(SHOP, 3)
	var r := []
	for i in 9:
		_use(g, 4); flush(2); r.append(state(g, "r")); hub._sv_closed(4, [g.pid, "shop", "player"]); hub.now += 6.0
	T.ok(r.all(func(x: Variant) -> bool: return x == "ok"), "E every 6 s on a shop: the window opens every time (%s)" % [r])
	_clear()
	var bad := chip("local p = ui.panel('w', {kind='window'})\nfunction on_use(q) state.q = q.id end\nfunction go() p:show(state.q) end", 3)
	g = chip(SHOP, 4)
	_use(bad, 4); call_event(bad, "go"); hub._sv_closed(4, [bad.pid, "w", "player"])
	flush(1)
	for i in 8: call_event(bad, "go")
	hub.now += 2.0
	_use(g, 4); flush(2)
	T.ok(state(g, "r") == "ok", "a chip that nags with show() does not stop another chip's window (%s)" % state(g, "r"))
	hub._sv_closed(4, [g.pid, "shop", "player"])
	call_event(bad, "go"); call_event(bad, "go")
	T.ok(hub.attempts.get(4, {}).get(bad.pid, []).size() >= 8 and hub.attempts.get(4, {}).get(g.pid, []).is_empty(), "attempts are counted per player and chip")
	_clear()

# --- 6: show(player) on a hud panel after the link ends -----------------------------------------------------------------------------------
func _hud_show_link() -> void:
	_clear()
	var g := chip("local p = ui.panel('h', {title='Stats'})\np:text('a','hello')\nfunction on_use(q) p:show(q) end", 3)
	_use(g, 4); flush(2)
	var h: ScriptUiHub.SuiPanel = hub.panels[g.pid]["h"]
	T.ok(hub.viewers(h) == [4], "show(player) on a hud panel shows it to that player")
	take()
	Game.players[4].position = Vector3(64, 1, 900); flush(30)
	T.ok(of(SuiMsg.UI_DROP, 4).size() == 1 and hub.viewers(h).is_empty() and h.shown_to.is_empty(), "walking off takes it away: drops %d, viewers %s" % [of(SuiMsg.UI_DROP, 4).size(), hub.viewers(h)])
	# many players shown with show(player): at most 8 see it
	_extra_players(5, 14)
	for id in range(4, 15):
		Game.players[id].position = lm.gadget_pos(g) + Vector3(0, 0, -3)
		hub.note_use(g, id); call_event(g, "on_use", [player(g, id)])
	T.ok(hub.viewers(h).size() <= ScriptUiHub.USERS_MAX, "an ordinary chip's hud panel has at most %d viewers, show(player) included (%d)" % [ScriptUiHub.USERS_MAX, hub.viewers(h).size()])
	for id in range(5, 15): Game.players.erase(id)
	Game.players[4].position = Vector3(64, 1, 56)
	_clear()

# --- 7: a close and the next E inside one flush ----------------------------------------------------------------------------------------------
func _close_then_e() -> void:
	_clear()
	var g := chip(SHOP, 3)
	_use(g, 4); flush(2); take()
	hub._sv_closed(4, [g.pid, "shop", "player"]); _use(g, 4); flush(3)
	T.ok(state(g, "r") == "ok" and of(SuiMsg.UI_PANEL, 4).size() == 1, "close and E inside one flush: the whole window is sent again (%d)" % of(SuiMsg.UI_PANEL, 4).size())
	hub.now += 30.0
	hub._sv_closed(4, [g.pid, "shop", "player"]); take(); hub.now += 5.0
	var other := chip(SHOP, 3)
	_use(other, 4); flush(3)
	T.ok(state(other, "r") == "ok" or state(other, "r") == "busy" and not hub.window_of.has(4), "and another chip's window is not 'busy' because of it (%s)" % state(other, "r"))
	_clear()

# --- 8: a failed upload that opened a window ------------------------------------------------------------------------------------------------------
func _failed_window() -> void:
	_clear()
	var g := chip("print('ok')")
	lm.upload_code(g, "local q=ui.panel('w',{kind='window'})\nq:show(4)\nerror('oops')"); flush(3)
	T.ok(not hub.window_of.has(4), "a failed upload leaves no window slot taken: %s" % [hub.window_of])
	var s2 := chip(SHOP, 3)
	_use(s2, 4)
	T.ok(state(s2, "r") == "ok", "so another shop opens for that player (%s)" % state(s2, "r"))
	# an open window of the same chip stays when an upload fails
	_clear()
	g = chip("local q=ui.panel('w',{kind='window'})\nq:text('t','one')\nfunction on_open(p) state.r = q:show(p) end")
	call_event(g, "on_open", [player(g, 4)]); flush(2)
	var before: Dictionary = hub.window_of.get(4, {})
	lm.upload_code(g, "local q=ui.panel('w2',{kind='window'})\nq:show(4)\nerror('oops')"); flush(2)
	T.ok(hub.window_of.get(4, {}) == before and (hub.panels[g.pid]["w"] as ScriptUiHub.SuiPanel).shown_to.has(4), "an upload that fails keeps the window that was open: %s" % [hub.window_of.get(4)])
	# a stale entry of a panel that is gone is ignored
	hub.window_of[2] = {"pid": 999999, "id": "nothing"}
	var s3 := chip(SHOP, 3)
	_use(s3, 2)
	T.ok(state(s3, "r") == "ok", "a window slot that names a panel that does not exist does not block (%s)" % state(s3, "r"))
	_clear()

# --- 9: game.hud keys -----------------------------------------------------------------------------------------------------------------------------------
func _hud_keys() -> void:
	_clear()
	var g := chip("for i = 1, 12 do game.hud('k'..i, 'x'); game.hud('k'..i, '') end\ngame.hud('new','VISIBLE')\nfor i = 1, 12 do game.hud('q'..i, 'x', 2); game.hud('q'..i, '', 2) end\ngame.hud('newer', 'ALSO')")
	T.ok(last_error == "", "game.hud with many keys set and cleared: " + last_error)
	var hp: ScriptUiHub.SuiPanel = hub.panels[g.pid]["_hud"]
	var live := hp.elems.filter(func(e: Dictionary) -> bool: return e.value != "" or not hub._dead_line(hp, e.key))
	T.ok(hp.find("new") >= 0 and hp.find("newer") >= 0 and live.size() == 2 and hp.elems.size() <= ScriptUiHub.HUD_LINES, "cleared lines do not count against the 8: new keys are kept (%d showing, %d places used)" % [live.size(), hp.elems.size()])
	g = chip("for i = 1, 8 do game.hud('a'..i, 'x') end\ngame.hud('a1', '')\ngame.hud('extra', 'fits')\ngame.hud('toomany', 'no room')")
	hp = hub.panels[g.pid]["_hud"]
	T.ok(hp.find("extra") >= 0 and hp.find("a1") < 0 and hp.find("toomany") < 0 and hp.elems.size() == 8, "with 8 live lines a ninth is not stored; a cleared line made room for one: %d lines" % hp.elems.size())
	_clear()

# --- 10: text limits ---------------------------------------------------------------------------------------------------------------------------------------
func _text_limit() -> void:
	_clear()
	var row := "x".repeat(40)
	var rows := ", ".join(range(12).map(func(_i: int) -> String: return "'%s'" % row))
	var g := chip("local p = ui.panel('a')\nfor i=1,12 do pcall(function() p:list('l'..i, {%s}) end) end" % rows, 3)
	var pa: ScriptUiHub.SuiPanel = hub.panels[g.pid]["a"]
	T.ok(hub._text_bytes(pa) <= 2048, "pcall cannot get a panel over its text limit: %d bytes (error: %s)" % [hub._text_bytes(pa), last_error])
	g = chip("local p = ui.panel('b', {kind='window'})\np:text('t', 'a')\nfunction big() pcall(function() p:set('t', string.rep('y', 70)) end) end\nfunction mine(q) for i = 1, 40 do pcall(function() p:set_for(q, 't', string.rep('z', 79)) end) end end", 3)
	call_event(g, "big")
	var pb: ScriptUiHub.SuiPanel = hub.panels[g.pid]["b"]
	T.ok(pb.elems[0].value.length() <= 80, "set keeps within the text length")
	var t := chip("local p = ui.panel('c', {kind='window'})\nfor i=1,12 do p:text('t'..i, '') end\nfunction go() for i=1,12 do pcall(function() p:set('t'..i, string.rep('q', 80)) end) end end\nfunction go2(q) for i=1,12 do pcall(function() p:set_for(q, 't'..i, string.rep('r', 80)) end) end end", 3)
	call_event(t, "go")
	var pc: ScriptUiHub.SuiPanel = hub.panels[t.pid]["c"]
	T.ok(hub._text_bytes(pc) <= 2048, "set cannot take a panel over its limit: %d bytes" % hub._text_bytes(pc))
	call_event(t, "go2", [player(t, 4)])
	T.ok(hub._text_bytes(pc, 4) <= 2048, "and a player's own values count: %d bytes in their view" % hub._text_bytes(pc, 4))
	_clear()

# --- 11: Hide all from an author, then the chip goes, then Show ------------------------------------------------------------------------------------------------
func _mute_key() -> void:
	_clear()
	var g := chip("local p=ui.panel('a',{to='all'})\np:text('x','y')")
	g.author_uid = "u2"
	var key := hub.akey_of(g)
	T.ok(key != "" and key.length() <= 16 and key != "unknown", "the head carries a key for the author: %s" % key)
	flush(2)
	T.ok(of(SuiMsg.UI_PANEL, 4)[0][2][3].get("akey") == key, "and it is in the panel the client gets")
	hub._sv_mute(4, [g.pid, 1, true, key]); flush(2)
	var old := g.pid
	_clear()
	hub._sv_mute(4, [old, 1, false, key])
	g = chip("local p=ui.panel('a',{to='all'})\np:text('x','y')")
	g.author_uid = "u2"; flush(3)
	T.ok(hub.viewers(hub.panels[g.pid]["a"]).has(4), "Show works after the chip is gone: the author's next panel reaches the player again")
	hub._sv_mute(4, [g.pid, 1, true, key]); hub._sv_mute(4, [g.pid, 0, true, ""])
	hub._sv_mute(4, [0, 3, false, ""]); flush(3)
	T.ok(not hub.muted.has(4) and hub.viewers(hub.panels[g.pid]["a"]).has(4), "'Show all scripts' clears every Hide of the player on the server")
	var same := chip("local p=ui.panel('a',{to='all'})\np:text('x','y')")
	same.author_name = g.author_name; same.author_uid = "u9"
	T.ok(hub.akey_of(same) != hub.akey_of(g), "two authors with the same name have different keys")
	var u1 := chip("print('x')"); u1.author_name = ""; u1.author_uid = "a"
	var u2 := chip("print('x')"); u2.author_name = ""; u2.author_uid = "b"
	T.ok(hub.akey_of(u1) == "unknown" and hub.akey_of(u2) == "unknown", "the chips that show as unknown are one author on both sides")
	_clear()

# --- 12: the byte budget is shared fairly ----------------------------------------------------------------------------------------------------------------------------
func _budget() -> void:
	_clear()
	for nv in [1, 3]:
		for k in [1, 3]:
			hub._buckets.clear(); hub.attempts.clear(); hub.cool.clear(); hub._try_at.clear(); hub._cursor.clear(); hub._wait_since.clear(); hub._wait_told.clear()
			for q in [2, 3]: Game.players[q].position = Vector3(64, 1, 900)
			var decl := ""; var sets := ""
			for i in k: decl += "s:text('t%d','')\n" % i; sets += "s:set('t%d','Value '..n)\n" % i
			var g := chip("local n=0\nlocal s = ui.panel('sign', {at='chip'})\n" + decl + "local q = ui.panel('w',{kind='window'})\nq:text('a','Shop')\nfunction on_use(p) state.r=q:show(p) end\nfunction go() n=n+1\n" + sets + "end", 3)
			Game.players[4].position = lm.gadget_pos(g) + Vector3(0, 0, -3)
			if nv == 3: for q in [2, 3]: Game.players[q].position = lm.gadget_pos(g) + Vector3(0, 0, -3)
			for i in 200: call_event(g, "go"); hub.tick(0.05)
			_use(g, 4); take()
			var t := -1.0
			var per := {}
			for i in 400:
				call_event(g, "go"); hub.tick(0.05)
				if t < 0.0 and msgs.any(func(m: Array) -> bool: return m[1] == SuiMsg.UI_PANEL and m[2][1] == "w"): t = float(i) * 0.05
			for m in of(SuiMsg.UI_SET): per[m[0]] = int(per.get(m[0], 0)) + 1
			T.ok(state(g, "r") == "ok" and t >= 0.0 and t < 3.0, "%d viewers, %d changing texts: the window opens within 3 s of E (%.2f s)" % [nv, k, t])
			var lo := 9999; var hi := 0
			var viewers_list: Array = [4] if nv == 1 else [2, 3, 4]
			for q: int in viewers_list: lo = mini(lo, int(per.get(q, 0))); hi = maxi(hi, int(per.get(q, 0)))
			T.ok(lo > 0 and lo * 3 >= hi, "%d viewers, %d changing texts: every viewer keeps getting updates (%s)" % [nv, k, str(per)])
			if nv == 3 and k == 3: T.ok(g.console.any(func(l: String) -> bool: return "waiting for the send budget" in l), "the owner is told once, in the console, when panels wait (%s)" % [g.console.slice(-2)])
			_clear()
	for q in [2, 3, 4]: Game.players[q].position = Vector3(64, 1, 56)

# --- 13: hud_part and hud_label with nobody near ----------------------------------------------------------------------------------------------------------------------------
func _parts_without_players() -> void:
	_clear()
	w.factory.pause_unwatched = true
	for q in [2, 3, 4]: Game.players[q].position = Vector3(9000, 1, 9000)
	await get_tree().create_timer(2.0).timeout
	var g := chip("game.hud_part('banner', false)\ngame.hud_label('title', 'Far')")
	T.ok(last_error == "", "game.hud_part and game.hud_label work where nobody is near: '%s'" % last_error)
	var h := chip("game.hud('a', 'x')")
	T.ok(last_error.contains("nobody is near"), "the rest of the game API still does not: '%s'" % last_error)
	w.factory.pause_unwatched = false
	for q in [2, 3, 4]: Game.players[q].position = Vector3(64, 1, 56)
	_clear()

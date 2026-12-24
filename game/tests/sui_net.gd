extends Node
## Script UI over a real connection (tests/sui_net.sh): a dedicated server and two clients. A sees a panel for "all", B joins late and gets the same; one
## player's own value differs; a click from A calls the callback with A; a window opens and closes with its reasons; forged clicks do nothing; a client that
## floods clicks is kicked while a client that presses as fast as it can is not; a chip that opens windows nonstop does not get anybody kicked.
const T := preload("res://tests/b_util.gd")
const CODE := """
local hud = ui.panel("net", {title = "Net", to = "all"})
hud:text("a", "shared")
hud:bar("b", 0.5)
local win = ui.panel("w", {title = "Shop", kind = "window"})
win:text("t", "hello")
win:button("go", "Go", function(p) state.who = p.id; state.n = (state.n or 0) + 1 end)
win.on_close = function(p, r) state.closed = r; state.closer = p.id end
function on_open(p) state.open = win:show(p) end
function on_mine(p) hud:set_for(p, "a", "only you") end
function on_pulse(p) hud:set("b", (state.b or 0) % 1); state.b = (state.b or 0) + 0.1 end
"""
var role := ""
var w: World
var _peers := {}
var _acked := {}
var _ready_peers := {}
var win: ScriptUiWindow

func _ready() -> void:
	role = "server" if Config.is_dedicated() else str(Config.args.get("name", "Bot"))
	get_tree().create_timer(85.0).timeout.connect(func(): T.ok(false, role + " timeout"); _end())
	if role == "server":
		Net.on_server(PropNet.TEST_B, _sv_msg, [Proto.S, Proto.S], 40.0, false)
		_server()
	else:
		Net.on_client(PropNet.TEST_A, _cl_msg)
		Game.session_ready.connect(func():
			w = Game.world
			if role == "Bot1":   # this one has a window node (a real interface has one); Bot2 has none, so it must answer "busy" to every window
				win = ScriptUiWindow.new(); add_child(win); _view().attach_window(win)
			Net.to_server(PropNet.TEST_B, ["ready", role]))
		Game.session_ended.connect(func(r): print("[b] ", role, " session ended: ", r); T.finish(get_tree(), role))

func _end() -> void: T.finish(get_tree(), role)
func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

# ============================= server =============================
func _sv_msg(peer: int, d: Array) -> void:
	if d[0] == "ready":
		_peers[d[1]] = peer; _ready_peers[d[1]] = true
		print("[b] server: ", d[1], " ready")
	elif str(d[0]).begins_with("ack:"):
		_acked[str(d[0]).substr(4)] = d[1]

func _cmd(who: String, name: String, arg := "") -> String:
	_acked.erase(name)
	Net.send(_peers[who], PropNet.TEST_A, [name, arg])
	var t := 0.0
	while not _acked.has(name) and t < 12.0:
		await _wait(0.1); t += 0.1
	if not _acked.has(name): T.ok(false, "no answer to " + name); return ""
	return _acked[name]

func _until(cond: Callable, seconds := 8.0) -> bool:
	var t := 0.0
	while t < seconds:
		if cond.call(): return true
		await _wait(0.1); t += 0.1
	return false

func _server() -> void:
	T.add_floor(Game.world)
	await _until(func(): return _ready_peers.has("Bot1"), 25.0)
	w = Game.world
	var lm := w.logic
	var hub := lm.sui
	var pr := w.props.spawn("gadget_chip", Transform3D(Basis(), Vector3(64, 2.2, 64)), 0, true)
	var g: Gadget = lm.gadgets[pr.pid]
	g.scratch["cart_trust"] = true; g.author_name = "Host"   # a chip that is trusted without a person behind it
	var e := lm.upload_code(g, CODE)
	T.ok(e == "" and g.trusted, "the chip runs, trusted: " + e)
	var b1: int = _peers.Bot1
	await _wait(0.8)
	T.ok(await _cmd("Bot1", "text", "net:a") == "shared", "A sees the panel for everybody")
	T.ok(await _cmd("Bot1", "head", "net") == "Net|Host", "with the title and who uploaded it")
	print("phase2-ready")
	await _until(func(): return _ready_peers.has("Bot2"), 30.0)
	await _wait(0.8)
	var b2: int = _peers.Bot2
	T.ok(await _cmd("Bot2", "text", "net:a") == "shared", "B joined late and got the same panel")
	T.ok(await _cmd("Bot2", "text", "net:t") == "" , "and not the window nobody showed them")
	# a value for one player
	lm.run_event(g, "on_mine", [LogicApi.player_table(g.vm, Game.players[b1])], 0)
	await _wait(0.6)
	T.ok(await _cmd("Bot1", "text", "net:a") == "only you" and await _cmd("Bot2", "text", "net:a") == "shared", "a value for one player reaches that player only")
	# a window for A
	hub.now += 10.0
	lm.run_event(g, "on_open", [LogicApi.player_table(g.vm, Game.players[b1])], 0)
	await _wait(0.8)
	T.ok(g.state_t.hash.get("open") == "ok", "show says ok")
	T.ok(await _cmd("Bot1", "winopen") == "yes", "the window opens on A's screen")
	T.ok(await _cmd("Bot2", "winopen") == "no", "and not on B's")
	await _wait(0.5)
	T.ok(await _cmd("Bot1", "press", "go") == "ok", "A presses the button")
	await _wait(0.6)
	T.ok(g.state_t.hash.get("n") == 1.0 and int(g.state_t.hash.get("who", 0)) == b1, "the callback ran once, with A (%s)" % str(g.state_t.hash.get("who")))
	# forged clicks from B: the panel is not shown to them
	T.ok(await _cmd("Bot2", "forge") == "sent", "B forges clicks")
	await _wait(0.8)
	T.ok(g.state_t.hash.get("n") == 1.0, "a click on a panel that is not shown to that player calls nothing")
	T.ok(Game.players.has(b2), "a few forged clicks are not a kick")
	# A mashes the button: no kick
	T.ok(await _cmd("Bot1", "mash") == "ok", "A presses as fast as it can for three seconds")
	T.ok(Game.players.has(b1), "an honest client is not kicked")
	T.ok(int(g.state_t.hash.get("n", 0)) <= 20, "and the chip got at most a handful of clicks (%s)" % str(g.state_t.hash.get("n")))
	# A closes it
	T.ok(await _cmd("Bot1", "close") == "ok", "A presses Esc")
	await _wait(0.8)
	T.ok(g.state_t.hash.get("closed") == "player" and int(g.state_t.hash.get("closer", 0)) == b1, "the chip hears 'player' and who")
	T.ok(g.state == Gadget.S_RUN, "the chip is still running after all of it")
	# a chip that opens windows nonstop for B, who cannot show them (no window node): the closes are rate limited on the client
	for i in 30:
		hub.now += 1.5
		lm.run_event(g, "on_open", [LogicApi.player_table(g.vm, Game.players[b2])], 0)
		await _wait(0.12)
	await _wait(1.0)
	T.ok(Game.players.has(b2), "a chip that opens windows nonstop does not get anybody kicked")
	await _tiers(lm, hub, b1, b2)
	# B floods
	Net.send(b2, PropNet.TEST_A, ["flood", ""])   # no answer is expected: the sender is kicked
	var kicked := await _until(func(): return not Game.players.has(b2), 8.0)
	T.ok(kicked, "a client that sends 200 forged clicks at once is kicked")
	T.ok(Game.players.has(b1), "the other one is still here")
	print("[b] server ticks: ", Time.get_ticks_msec())
	_end()

## Steps 4 and 5 over the wire: an ordinary chip's panel reaches only the player who pressed E; a world panel comes and goes with distance.
func _tiers(lm: LogicManager, hub: ScriptUiHub, b1: int, b2: int) -> void:
	var at2: Vector3 = Game.players[b2].position
	var pr := w.props.spawn("gadget_chip", Transform3D(Basis(), at2 + Vector3(0, 0.5, 2.0)), b2, true)
	var o: Gadget = lm.gadgets[pr.pid]
	o.author_name = "Bot2"
	T.ok(lm.upload_code(o, "local p = ui.panel('mine', {title = 'Stand'})\np:text('a', 'Open today')\n") == "" and not o.trusted, "an ordinary chip with a panel runs, not trusted")
	await _wait(1.0)
	T.ok(await _cmd("Bot2", "text", "mine:a") == "" and await _cmd("Bot1", "text", "mine:a") == "", "nobody sees an ordinary chip's panel before E")
	T.ok(lm.on_use(Game.players[b2], {"kind": "prop", "ref": o.pid}), "B presses E on the chip")
	await _wait(0.8)
	T.ok(await _cmd("Bot2", "text", "mine:a") == "Open today", "B sees the panel")
	T.ok(await _cmd("Bot1", "text", "mine:a") == "", "A, who did not press E, still does not")
	# a world panel at a free point near A, then moved far away and back
	var at1: Vector3 = Game.players[b1].position
	var t := w.props.spawn("gadget_chip", Transform3D(Basis(), at1 + Vector3(0, 0.5, 3.0)), 0, true)
	var s: Gadget = lm.gadgets[t.pid]
	s.scratch["cart_trust"] = true; s.author_name = "Host"
	var code := "local sign = ui.panel('sign', {at = {x = %f, y = %f, z = %f}, range = 15, title = 'Tank'})\nsign:text('n', 'Water tank')\n" % [at1.x, at1.y + 1.0, at1.z]
	code += "function on_far() ui.panel('sign', {at = {x = 5, y = 16, z = 5}}) end\nfunction on_near() ui.panel('sign', {at = {x = %f, y = %f, z = %f}}) end\n" % [at1.x, at1.y + 1.0, at1.z]
	T.ok(lm.upload_code(s, code) == "" and s.trusted, "a trusted chip with a world panel near A")
	await _wait(1.2)
	T.ok(await _cmd("Bot1", "text", "sign:n") == "Water tank", "A, standing next to it, has the world panel")
	lm.run_event(s, "on_far", [], 0)
	await _wait(1.5)
	T.ok(await _cmd("Bot1", "text", "sign:n") == "", "moved far away from A, it is taken off A's client")
	lm.run_event(s, "on_near", [], 0)
	await _wait(1.5)
	T.ok(await _cmd("Bot1", "text", "sign:n") == "Water tank", "and brought back when it is near again")

# ============================= clients =============================
func _view() -> ScriptUiView: return Game.world.logic.sui.view

func _panel(id: String) -> ScriptUiPanel:
	for p: ScriptUiPanel in _view().panels.values(): if p.id == id: return p
	return null

func _cl_msg(d: Array) -> void:
	var out := ""
	match d[0]:
		"text":
			var parts := str(d[1]).split(":")
			var p := _panel(parts[0])
			out = p.element_text(parts[1]) if p != null else ""
		"head":
			var p := _panel(str(d[1]))
			out = "%s|%s" % [p.title, p.author] if p != null else "none"
		"winopen":
			out = "yes" if win != null and win.is_open() else "no"
		"press":
			if win != null and win.is_open():
				var b: Button = win.panel.element_node(str(d[1]))
				b.pressed.emit()
				out = "ok"
		"mash":
			var n := 0
			for i in 90:
				if win != null and win.is_open():
					var b: Button = win.panel.element_node("go")
					win.panel._locked.clear(); b.disabled = false
					b.pressed.emit(); n += 1
				await _wait(0.033)
			out = "ok" if n > 50 else "only %d" % n
		"close":
			if win != null and win.is_open():
				var ev := InputEventKey.new(); ev.keycode = KEY_ESCAPE; ev.pressed = true
				win._unhandled_input(ev)
				out = "ok"
		"forge":
			var p := _panel("w")
			var ver := 1 if p == null else p.version
			var pid := int(_view().panels.keys()[0].split("/")[0])
			for i in 5:
				Net.to_server(SuiMsg.UI_CLICK, [pid, "w", ver, "go", 0])
				Net.to_server(SuiMsg.UI_CLICK, [pid, "w", ver + 7, "go", 0])
				Net.to_server(SuiMsg.UI_CLICK, [pid, "nothing", ver, "go", 0])
			out = "sent"
		"flood":
			var pid := int(_view().panels.keys()[0].split("/")[0])
			for i in 200: Net.to_server(SuiMsg.UI_CLICK, [pid, "w", 1, "go", 0])
			out = "sent"
	Net.to_server(PropNet.TEST_B, ["ack:" + str(d[0]), out])

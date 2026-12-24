extends Node
## Listen host (a player who is also the server) and one guest, through tests/l2_listen.sh: the host copies, pastes and answers the
## popups itself, the guest takes the world home, hands a blueprint to the host, and the host approves and runs a cartridge from outside.
const T := preload("res://tests/b_util.gd")
const CODE := "--@inputs Press\n--@outputs Light\nstate.n = state.n or 0\nfunction on_input(name, value)\n  if value > 0 then state.n = state.n + 1 outputs.Light = state.n % 2 end\nend\n"
var role := ""
var w: World
var _guest := 0
var _acked := {}
var made: Array[String] = []

func _ready() -> void:
	role = "Host" if Config.args.has("host") else str(Config.args.get("name", "Guest"))
	get_tree().create_timer(80.0).timeout.connect(func(): T.ok(false, role + " timeout"); _end())
	if role == "Host":
		Net.on_server(PropNet.TEST_B, _sv_msg, [Proto.S, Proto.S], 40.0, false)
		Game.player_added.connect(func(p: PlayerInfo): if p.id != 1: _guest = p.id)
		_host()
	else:
		Net.on_client(PropNet.TEST_A, _cl_msg)
		Game.session_ready.connect(func(): w = Game.world; Net.to_server(PropNet.TEST_B, ["ready", role]))
		Game.session_ended.connect(func(r): print("[b] guest session ended: ", r); T.finish(get_tree(), role))

func _end() -> void:
	for f in made: DirAccess.remove_absolute(f)
	T.finish(get_tree(), role)

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _sv_msg(_peer: int, d: Array) -> void:
	if str(d[0]).begins_with("ack:"): _acked[str(d[0]).substr(4)] = d[1]
	elif d[0] == "ready": _acked["ready"] = "1"

func _cmd(name: String, arg := "") -> String:
	_acked.erase(name)
	Net.send(_guest, PropNet.TEST_A, [name, arg])
	var t := 0.0
	while not _acked.has(name) and t < 14.0:
		await _wait(0.1); t += 0.1
	if not _acked.has(name): T.ok(false, "no answer to " + name); return ""
	return _acked[name]

func _until(cond: Callable, seconds := 8.0) -> bool:
	var t := 0.0
	while t < seconds:
		if cond.call(): return true
		await _wait(0.1); t += 0.1
	return false

func _host() -> void:
	await _until(func(): return Game.me() != null and Game.me().ready and Game.me().alive, 20.0)
	w = Game.world
	var lm := w.logic
	var sc := w.share.client
	T.ok(sc != null and Net.is_server() and Net.is_client(), "the host has the server half and the client half of sharing")
	var me := Net.my_id()
	T.ok(me == 1, "listen host is peer 1")
	# a contraption of the host's own, copied and pasted through the whole client path
	var boxes := []
	for i in 2: boxes.append(w.props.spawn("proto_box_a", Transform3D(Basis(), Vector3(60 + i * 1.1, 17.0, 64)), 1, false))
	var chip := w.props.spawn("gadget_chip", Transform3D(Basis(), Vector3(60, 18.5, 66)), 1, true)
	var lamp := w.props.spawn("gadget_lamp", Transform3D(Basis(), Vector3(61, 18.5, 66)), 1, true)
	w.constraints.add("weld", boxes[0].pid, boxes[1].pid, {}, 1)
	lm.upload_code(lm.gadgets[chip.pid], CODE)
	lm.add_wire(chip.pid, "Light", lamp.pid, "On", -1)
	sc.select_contraption(boxes[0].pid)
	sc.select_contraption(chip.pid)
	await _wait(0.5)
	T.ok(sc.selected.size() == 4, "the host selected 4 props through the server's flood fill (%d)" % sc.selected.size())
	var got := []
	sc.request_copy(func(bp: Dictionary, bytes: PackedByteArray): sc.hold(bp, bytes); got.append(bp))
	await _wait(0.8)
	T.ok(got.size() == 1 and Blueprint.summary(got[0]).contains("1 chip"), "the copy came back to the host: " + (Blueprint.summary(got[0]) if not got.is_empty() else "none"))
	var up := [false]
	sc.ensure_uploaded(func(ok: bool): up[0] = ok)
	await _wait(0.8)
	T.ok(up[0], "the upload was accepted")
	sc.paste_at(Vector3(70, 16.1, 70), PI / 2.0)
	await _wait(1.0)
	T.ok(w.props.props.size() == 8 and w.constraints.cons.size() == 2, "pasted: 8 props, 2 welds (%d, %d)" % [w.props.props.size(), w.constraints.cons.size()])
	T.ok(sc.popups._open, "the host is asked about the chip that came with the paste")
	sc.popups._answer(true)
	await _wait(0.5)
	var running := lm.gadgets.values().filter(func(g: Gadget): return g.kind == "chip" and g.state == Gadget.S_RUN)
	T.ok(running.size() == 2, "both chips run now")
	# a guest takes the world home and hands the host something
	await _until(func(): return _guest != 0, 30.0)
	await _until(func(): return _acked.has("ready"), 20.0)
	await _wait(1.0)
	var r := await _cmd("worldcopy")
	T.ok(r == "asked", "the guest asked for a copy")
	T.ok(await _until(func(): return sc.popups._open, 6.0), "the host sees the request")
	sc.popups._answer(true)
	r = await _cmd("copies")
	T.ok(r == "copies=1", "the guest saved the world: " + r)
	r = await _cmd("give_host")
	T.ok(r == "offered", "the guest offered a blueprint to the host")
	T.ok(await _until(func(): return sc.popups._open, 6.0), "the host sees the offer")
	sc.popups._answer(true)
	await _wait(1.5)
	T.ok(sc.lib.list().any(func(e: Dictionary): return e.name == "Gift"), "the host received it into the library")
	for e in sc.lib.list(): sc.lib.delete(e.slug)
	# a cartridge from outside needs the host's approval
	var koth := CartLibrary.find("koth")
	var doc := Cartridge.document({"title": "Guest Game", "desc": "from outside", "author": "Guest", "map": "flatgrass", "min": 1, "max": 4}, koth.bp)
	var recv := CartLibrary.save_received(Cartridge.encode(doc), "guest_game")
	made.append(recv.cart.path)
	var c: Cartridge = recv.cart
	T.ok(not CartLibrary.approved(c) and "cart:guest_game" in Registry.modes_for("flatgrass"), "it is listed but not approved")
	Game.services.say("/cartridge play guest_game")
	await _wait(0.6)
	T.ok(w == Game.world and Game.mode_id == "sandbox", "an unapproved cartridge does not start")
	sc.popups.approve_cart(c, func(): pass)
	T.ok(sc.popups._open, "the host is shown what it contains before approving")
	sc.popups._answer(true)
	T.ok(CartLibrary.approved(c), "approved by the host")
	Game.services.say("/cartridge play guest_game")
	await _until(func(): return Game.mode_id == "cart:guest_game" and Game.me().ready and Game.me().alive, 15.0)
	w = Game.world
	await _until(func(): return w.mode.phase == GameMode.Phase.PLAY, 12.0)
	var chip2: Gadget = null
	for g: Gadget in w.logic.gadgets.values(): if g.kind == "chip": chip2 = g
	T.ok(Game.mode_id == "cart:guest_game" and chip2 != null and chip2.state == Gadget.S_RUN and chip2.trusted, "the approved cartridge runs with the game API")
	w.players.teleport(Game.me(), Transform3D(Basis(), Vector3(64, 19.1, 64)))
	await _wait(2.6)
	var lines: Array = []
	for sp: ScriptUiPanel in w.logic.sui.view.panels.values():   # the HUD of a chip is a script panel now
		if sp.id == "_hud": for k in sp.keys(): if sp.element_text(k) != "": lines.append(sp.element_text(k))
	T.ok(lines.size() == 1 and Game.me().score >= 1, "the host sees the chip's HUD text and scores (%s, score %d)" % [lines, Game.me().score])
	_end()

# ---------------------------------- guest ----------------------------------
func _cl_msg(d: Array) -> void:
	var sc: BuildShareClient = Game.world.share.client
	var out := ""
	match d[0]:
		"worldcopy":
			Game.world.share.client.world_wanted = true; Net.to_server(ShareManager.WH_REQ); await _wait(0.3); out = "asked"
		"copies":
			await _wait(4.0)
			out = "copies=%d" % WorldHome.copies().size()
			var dir: String = Game.services.save_dir()
			for c in WorldHome.copies():
				for ext in [".blocks", ".props", ".meta"]: DirAccess.remove_absolute(dir.path_join(c.slug + ext))
		"give_host":
			var box := Blueprint.capture(w, [], Vector3i(60, 15, 60), Vector3i(61, 15, 61), Net.my_id())
			var bytes := Blueprint.encode(box.bp)
			var t := sc.upload("bp", bytes)
			await _wait(0.6)
			Net.to_server(ShareManager.SHARE, [t, 1, "bp", "Gift"])
			await _wait(0.4); out = "offered"
	Net.to_server(PropNet.TEST_B, ["ack:" + d[0], out])

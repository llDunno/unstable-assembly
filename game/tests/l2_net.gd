extends Node
## Multi-process check through tests/l2_net.sh: a dedicated server and two clients (Bot1 builds, Bot2 joins late). Covers copy and
## paste over the wire, chips that start stopped, handing a blueprint to a player, the signal x-ray, a world copy approved by an admin,
## and cartridges (Hot Potato and King of the Hill) running with HUD, timer, scores and the vote. The server drives; the bots obey.
const T := preload("res://tests/b_util.gd")
const CODE := "--@inputs Press\n--@outputs Light\nstate.n = state.n or 0\nfunction on_input(name, value)\n  if value > 0 then state.n = state.n + 1 outputs.Light = state.n % 2 end\nend\n"
var role := ""
var w: World
var _peers := {}
var _acked := {}
var _ready_peers := {}

func _ready() -> void:
	role = "server" if Config.is_dedicated() else str(Config.args.get("name", "Bot"))
	get_tree().create_timer(85.0).timeout.connect(func(): T.ok(false, role + " timeout"); _end())
	if role == "server":
		Net.on_server(PropNet.TEST_B, _sv_msg, [Proto.S, Proto.S], 40.0, false)
		_server()
	else:
		Net.on_client(PropNet.TEST_A, _cl_msg)
		Game.session_ready.connect(func(): w = Game.world; Net.to_server(PropNet.TEST_B, ["ready", role]))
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
	elif d[0] == "check":
		T.ok(d[1].begins_with("1|"), d[1].substr(2))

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
	await _until(func(): return _ready_peers.has("Bot1"), 20.0)
	w = Game.world
	var lm := w.logic
	var b1: int = _peers.Bot1
	# --- a contraption of Bot1's, built here the way the tools build it
	var boxes := []
	for i in 3: boxes.append(w.props.spawn("proto_box_a", Transform3D(Basis(), Vector3(60 + i * 1.1, 17.0, 64)), b1, false))
	var btn := w.props.spawn("gadget_button", Transform3D(Basis(), Vector3(60, 18.5, 66)), b1, true)
	var chip := w.props.spawn("gadget_chip", Transform3D(Basis(), Vector3(61, 18.5, 66)), b1, true)
	var lamp := w.props.spawn("gadget_lamp", Transform3D(Basis(), Vector3(62, 18.5, 66)), b1, true)
	w.constraints.add("weld", boxes[0].pid, boxes[1].pid, {}, b1); w.constraints.add("weld", boxes[1].pid, boxes[2].pid, {}, b1)
	lm.upload_code(lm.gadgets[chip.pid], CODE)
	lm.add_wire(btn.pid, "Out", chip.pid, "Press", -1); lm.add_wire(chip.pid, "Light", lamp.pid, "On", -1)
	T.ok(w.props.props.size() == 6, "server built Bot1's contraption")
	# --- select, copy, paste over the network
	var r := await _cmd("Bot1", "copy", str(boxes[0].pid))
	T.ok(r == "3 props", "selecting one box picks the 3 welded boxes only: " + r)
	r = await _cmd("Bot1", "copyall", str([boxes[0].pid, btn.pid]))
	T.ok(r.contains("6 props") and r.contains("1 chip") and r.contains("2 wires"), "contraption selection follows welds and wires: " + r)
	r = await _cmd("Bot1", "paste")
	T.ok(r == "12", "the paste arrived at the client: %s props" % r)
	T.ok(w.props.props.size() == 12 and w.constraints.cons.size() == 4 and lm.wires.size() == 4, "server: 12 props, 4 welds, 4 wires after the paste (%d %d %d)" % [w.props.props.size(), w.constraints.cons.size(), lm.wires.size()])
	var chips := lm.gadgets.values().filter(func(g: Gadget): return g.kind == "chip")
	var stopped := chips.filter(func(g: Gadget): return g.pending_approval)
	T.ok(chips.size() == 2 and stopped.size() == 1, "the pasted chip waits for approval, the original runs")
	T.ok(stopped.size() == 1 and not stopped[0].trusted and stopped[0].owner == b1, "the pasted chip is Bot1's and untrusted")
	r = await _cmd("Bot1", "approve_chips")
	await _wait(0.5)
	T.ok(stopped.size() == 1 and stopped[0].state == Gadget.S_RUN and not stopped[0].vm.globals.has("game"), "Bot1 started it: running without the game API (%s)" % r)
	# --- Bot2 joins late and must see the whole thing
	print("[b] phase2-ready")
	await _until(func(): return _ready_peers.has("Bot2"), 30.0)
	var b2: int = _peers.get("Bot2", 0)
	await _wait(1.5)
	r = await _cmd("Bot2", "count")
	T.ok(r == "12", "late joiner sees 12 props and the wires: " + r)
	# --- hand a blueprint to Bot2
	r = await _cmd("Bot1", "share", str(b2))
	T.ok(r == "offered", "Bot1 offered the blueprint: " + r)
	T.ok(lm != null and w.share._offers.size() == 1, "the server holds one offer")
	r = await _cmd("Bot2", "accept")
	T.ok(r.begins_with("got"), "Bot2 accepted and received it: " + r)
	# --- x-ray for Bot2
	await _cmd("Bot2", "xray_on")
	lm.press(lm.gadgets[btn.pid], 0.2)
	await _wait(0.6)
	r = await _cmd("Bot2", "xray_state")
	T.ok(r.begins_with("values=") and not r.begins_with("values=0"), "x-ray values and chip events reach the client: " + r)
	# --- take the world home
	Game.players[b1].admin = true; Game.push_info(Game.players[b1])
	await _wait(0.3)
	r = await _cmd("Bot2", "worldcopy")
	T.ok(r == "asked", "Bot2 asked for a copy: " + r)
	await _wait(0.5)
	r = await _cmd("Bot1", "approve_world")
	T.ok(r == "answered", "an admin answered the request")
	r = await _cmd("Bot2", "copies")
	T.ok(r.begins_with("copies=1"), "the copy was saved at Bot2's: " + r)
	# --- cartridges
	await _cartridge_hot_potato(b1, b2)
	await _cartridge_koth(b1, b2)
	await _cmd("Bot1", "cleanup"); await _cmd("Bot2", "cleanup")
	_end()

func _both_ready() -> bool:
	for id in [_peers.Bot1, _peers.Bot2]:
		if not Game.players.has(id) or not Game.players[id].ready or not Game.players[id].alive: return false
	return true

func _cartridge_hot_potato(b1: int, b2: int) -> void:
	for n in ["Bot1", "Bot2"]: _ready_peers.erase(n)
	Game.change_session.call_deferred("flatgrass", "cart:hot_potato")
	await _until(func(): return _ready_peers.has("Bot1") and _ready_peers.has("Bot2") and _both_ready(), 20.0)
	w = Game.world
	var lm := w.logic
	T.ok(w.mode is CartMode and w.mode.title() == "Hot Potato", "the cartridge mode is running: " + w.mode.title())
	T.ok(w.voxels.get_block(Vector3i(51, 16, 51)) == Registry.block_id("neon_pink") and w.voxels.get_block(Vector3i(63, 16, 63)) == Registry.block_id("bounce") and w.voxels.get_block(Vector3i(64, 18, 64)) == 0, "its blocks are in place and the other cartridge's hill is not")
	T.ok(w.props.props.size() == 6 and lm.wires.size() == 5, "its props and wires are in place (%d, %d)" % [w.props.props.size(), lm.wires.size()])
	var chip: Gadget = null
	for g: Gadget in lm.gadgets.values(): if g.kind == "chip": chip = g
	T.ok(chip != null and chip.state == Gadget.S_RUN and chip.trusted and chip.vm.globals.has("game"), "its chip runs with the game API (approved cartridge)")
	var p1: PlayerInfo = Game.players[b1]; var p2: PlayerInfo = Game.players[b2]
	await _until(func(): return w.mode.phase == GameMode.Phase.PLAY, 15.0)
	T.ok(w.mode.phase == GameMode.Phase.PLAY, "the round started with two players")
	await _until(func(): return chip.state_t.get_v("holder") != null and float(chip.state_t.get_v("holder")) != 0.0, 8.0)
	var holder_id := int(float(chip.state_t.get_v("holder")))
	T.ok(holder_id in [b1, b2], "the chip picked a holder: %d" % holder_id)
	var hud := await _cmd("Bot1", "hud")
	T.ok(hud.contains("POTATO") and hud.contains("timer=1"), "both HUD text and the timer arrived at the client: " + hud)
	# pass it: put the other player next to the holder
	var other := p2 if holder_id == b1 else p1
	var holder := p1 if holder_id == b1 else p2
	chip.state_t.set_v("cool_until", 0.0)
	w.players.teleport(other, Transform3D(Basis(), holder.position + Vector3(1.2, 0.2, 0)))
	await _until(func(): return int(float(chip.state_t.get_v("holder"))) == other.id, 5.0)
	T.ok(int(float(chip.state_t.get_v("holder"))) == other.id, "touching passes the potato on")
	# let the fuse run out: the holder dies, the other wins, the round ends with a vote
	chip.state_t.set_v("fuse_end", lm.clock + 0.3)
	await _until(func(): return w.mode.phase == GameMode.Phase.END, 10.0)
	T.ok(w.mode.phase == GameMode.Phase.END, "the fuse ran out and the round ended")
	T.ok(not other.alive and holder.alive or other.alive and not holder.alive, "exactly one player is out")
	var winners: Array = w.mode.result.get("winners", [])
	T.ok(winners.size() == 1 and Game.players[winners[0]].alive, "the survivor is the winner (%s)" % [winners])
	var opts: Array = w.mode.vote_options
	var ids: Array = opts.map(func(o): return o[1])
	T.ok(opts.size() >= 2 and ids[0] == "cart:hot_potato" and (ids.has("cart:koth") or ids.size() >= 2), "the vote has the rematch and other choices: %s" % [ids])
	var shown := 0   # lines the cartridge chip still shows: game.hud(key, "") removed them
	for pid: int in lm.sui.panels:
		var hp: ScriptUiHub.SuiPanel = (lm.sui.panels[pid] as Dictionary).get("_hud")
		if hp != null: for el: Dictionary in hp.elems: if str(el.value) != "": shown += 1
	T.ok(shown <= 2, "the chip cleared the HUD (%d lines left)" % shown)

func _cartridge_koth(b1: int, b2: int) -> void:
	for n in ["Bot1", "Bot2"]: _ready_peers.erase(n)
	Game.change_session.call_deferred("flatgrass", "cart:koth")
	await _until(func(): return _ready_peers.has("Bot1") and _ready_peers.has("Bot2") and _both_ready(), 20.0)
	w = Game.world
	var lm := w.logic
	await _until(func(): return w.mode.phase == GameMode.Phase.PLAY, 15.0)
	var chip: Gadget = null
	for g: Gadget in lm.gadgets.values(): if g.kind == "chip": chip = g
	T.ok(w.mode is CartMode and chip != null and chip.state == Gadget.S_RUN and chip.trusted, "King of the Hill runs")
	var p1: PlayerInfo = Game.players[b1]
	w.players.teleport(p1, Transform3D(Basis(), Vector3(64, 19.1, 64)))
	await _wait(3.6)
	T.ok(p1.score >= 2 and p1.score <= 5, "standing on the hill scores a point a second (%d)" % p1.score)
	var lamp_on := lm.gadgets.values().filter(func(g: Gadget): return g.kind == "lamp" and float(g.ins.get("On", 0.0)) != 0.0)
	T.ok(lamp_on.size() == 4, "the four lamps wired to the chip light up while it is held")
	var pts: BLTable = chip.state_t.get_v("pts")
	pts.set_v(p1.name, 29.0)
	await _until(func(): return w.mode.phase == GameMode.Phase.END, 6.0)
	T.ok(w.mode.phase == GameMode.Phase.END and w.mode.result.get("winners", []) == [b1], "reaching 30 points ends the round with the hill's holder as the winner")
	await _wait(0.5)

# ============================= bots =============================
func _cl_msg(d: Array) -> void:
	var sc: BuildShareClient = Game.world.share.client
	var out := ""
	match d[0]:
		"copy":
			sc.clear_selection()
			sc.select_contraption(int(d[1]))
			await _wait(0.8)
			out = "%d props" % sc.selected.size()
		"copyall":
			sc.clear_selection()
			for pid in JSON.parse_string(d[1]): sc.select_contraption(int(pid))
			await _wait(0.8)
			var got := []
			sc.request_copy(func(bp: Dictionary, bytes: PackedByteArray): sc.hold(bp, bytes); got.append(Blueprint.summary(bp)))
			await _wait(1.0)
			out = got[0] if not got.is_empty() else "no copy"
		"paste":
			var done := [false]
			sc.ensure_uploaded(func(ok: bool): done[0] = ok)
			await _wait(1.0)
			sc.paste_at(Vector3(70, 16.1, 70), 0.0)
			await _wait(1.2)
			out = str(w.props.props.size())
		"approve_chips":
			var had: bool = sc.popups._open
			if had: sc.popups._answer(true)
			await _wait(0.6)
			out = "popup" if had else "no popup"
		"count":
			out = str(w.props.props.size()) if w.logic.wires.size() == 4 else "wires=%d" % w.logic.wires.size()
		"share":
			var t := sc.upload("bp", sc.clip_bytes)
			await _wait(0.6)
			Net.to_server(ShareManager.SHARE, [t, int(d[1]), "bp", "Shared build"])
			await _wait(0.5)
			out = "offered"
		"accept":
			await _until_popup(sc)
			sc.popups._answer(true)
			await _wait(1.0)
			var list := sc.lib.list()
			out = "got %d" % list.size() if not list.is_empty() and sc.has_clip() else "nothing"
		"xray_on":
			sc.set_xray(true); out = "on"
		"xray_state":
			await _wait(0.6)
			var chip_events := 0
			for pid: int in sc.xray.chips: if str(sc.xray.chips[pid][1]).begins_with("on_input"): chip_events += 1
			out = "values=%d chips=%d events=%d" % [sc.xray.values.size(), sc.xray.chips.size(), chip_events]
		"worldcopy":
			Game.world.share.client.world_wanted = true; Net.to_server(ShareManager.WH_REQ)
			await _wait(0.3); out = "asked"
		"approve_world":
			await _until_popup(sc)
			sc.popups._answer(true)
			out = "answered"
		"copies":
			await _wait(4.0)
			out = "copies=%d" % WorldHome.copies().size()
		"hud":
			await _wait(1.0)
			var lines := ""
			var timer := 0
			for sp: ScriptUiPanel in Game.world.logic.sui.view.panels.values():   # the HUD of a chip is a script panel now
				if sp.id == "_hud": for k in sp.keys(): if sp.element_text(k) != "": lines += sp.element_text(k) + "|"
				if sp.id == "_timer": timer = 1
			out = "%s timer=%d" % [lines, timer]
		"cleanup":
			for e in sc.lib.list(): sc.lib.delete(e.slug)
			var dir: String = Game.services.save_dir()
			for c in WorldHome.copies():
				for ext in [".blocks", ".props", ".meta"]: DirAccess.remove_absolute(dir.path_join(c.slug + ext))
			out = "clean"
	Net.to_server(PropNet.TEST_B, ["ack:" + d[0], out])

func _until_popup(sc: BuildShareClient) -> void:
	var t := 0.0
	while not sc.popups._open and t < 5.0:
		await _wait(0.1); t += 0.1

extends Node
## L0 end-to-end story (tests/l0_story.sh): a player hosts through a local relay, a friend joins by code, they build, share a
## blueprint (also placed through the AI bridge), the friend takes the world copy home, the round vote starts a cartridge with a
## twist, the friend is Game Master (chat seat and AI bridge), and the friend hosts the copy of the world.
const T := preload("res://tests/b_util.gd")
const MARK := [Vector3i(60, 22, 60), Vector3i(61, 22, 60), Vector3i(60, 22, 61)]
var role := ""
var _guest := 0
var _acked := {}
var _cells: Array[Vector3i] = []   ## guest: the blocks it placed

func _ready() -> void:
	role = "Host" if Config.args.has("host") else "Guest"
	get_tree().create_timer(150.0).timeout.connect(func(): T.ok(false, role + " timeout"); _end())
	if role == "Host":
		Net.on_server(PropNet.TEST_B, _sv_msg, [Proto.S, Proto.S], 40.0, false)
		Game.player_added.connect(func(p: PlayerInfo): if p.id != 1: _guest = p.id)
		_host()
	else:
		Net.on_client(PropNet.TEST_A, _cl_msg)
		Game.session_ready.connect(func(): if not Net.is_server(): Net.to_server(PropNet.TEST_B, ["ready", role]))
		Game.session_ended.connect(func(r): print("[b] guest session ended: ", r))

func _end() -> void: T.finish(get_tree(), role)
func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _sv_msg(_peer: int, d: Array) -> void:
	if str(d[0]).begins_with("ack:"): _acked[str(d[0]).substr(4)] = d[1]
	elif d[0] == "ready": _acked["ready"] = "1"

func _cmd(name: String, arg := "") -> String:
	_acked.erase(name)
	Net.send(_guest, PropNet.TEST_A, [name, arg])
	var t := 0.0
	while not _acked.has(name) and t < 25.0:
		await _wait(0.1); t += 0.1
	if not _acked.has(name): T.ok(false, "no answer to " + name); return ""
	return _acked[name]

func _until(cond: Callable, seconds := 8.0) -> bool:
	var t := 0.0
	while t < seconds:
		if cond.call(): return true
		await _wait(0.1); t += 0.1
	return false

func _bridge() -> AiBuildBridge: return Game.world.share.get_node("AiBridge")

func _all_alive() -> bool:
	for p: PlayerInfo in Game.players.values(): if not p.ready or not p.alive: return false
	return true

func _host() -> void:
	await _until(func(): return Game.me() != null and Game.me().ready and Game.me().alive, 20.0)
	var w: World = Game.world
	T.ok(await _until(func(): return Game.services.relay_host != null and Game.services.relay_host.is_ready(), 25.0), "the host registered with the relay")
	print("[test] CODE ", Game.services.join_code())
	await _until(func(): return _guest != 0 and _acked.has("ready"), 40.0)
	T.ok(_guest != 0, "the friend joined with the code")
	await _wait(1.0)
	var sc := w.share.client
	# --- build: both of them
	var stone := Registry.block_id("stone") if Registry.block_id("stone") > 0 else 1
	for c: Vector3i in MARK: w.voxels.set_block(c, stone, 1)
	var boxes := []
	for i in 2: boxes.append(w.props.spawn("proto_box_a", Transform3D(Basis(), Vector3(60 + i * 1.1, 24.0, 64)), 1, false))
	w.constraints.add("weld", boxes[0].pid, boxes[1].pid, {}, 1)
	var r := await _cmd("build", str(stone))
	T.ok(r.begins_with("built:"), "the friend placed blocks: " + r)
	await _wait(1.0)
	var cells: Array[Vector3i] = []
	for t in r.substr(6).split(";", false):
		var c := t.split(",")
		cells.append(Vector3i(int(c[0]), int(c[1]), int(c[2])))
	T.ok(cells.size() == 4 and cells.all(func(c: Vector3i): return w.voxels.get_block(c) == stone), "the server holds the friend's four blocks %s" % str(cells))
	# --- blueprint: the host copies the contraption and hands it over; the friend places it through the AI bridge
	sc.select_contraption(boxes[0].pid)
	await _wait(0.5)
	var got := []
	sc.request_copy(func(bp: Dictionary, bytes: PackedByteArray): sc.hold(bp, bytes); got.append(bp))
	await _until(func(): return not got.is_empty(), 5.0)
	T.ok(got.size() == 1, "the host copied the contraption")
	var up := [false]
	sc.ensure_uploaded(func(ok: bool): up[0] = ok)
	await _until(func(): return up[0], 5.0)
	Net.to_server(ShareManager.SHARE, [sc.clip_token, _guest, "bp", "Shed"])
	r = await _cmd("accept")
	T.ok(r == "got Shed", "the friend received the blueprint: " + r)
	var props_before := w.props.props.size()
	r = await _cmd("place_ai")
	T.ok(r == "placed", "the friend placed it with the AI tool path: " + r)
	T.ok(w.props.props.size() == props_before + 2, "two props appeared (%d -> %d)" % [props_before, w.props.props.size()])
	# the host saves a box of blocks as a blueprint through the AI bridge too
	var br := _bridge()
	T.ok(AiAccess.instance != null and AiAccess.instance.reg.providers.has("blueprints") and AiAccess.instance.reg.providers.has("gm"), "AI access knows the blueprint and Game Master providers")
	var s: Dictionary = await br.ai_blueprint_save("AI marks", Vector3(60, 22, 60), Vector3(61, 22, 61))
	T.ok(s.ok, "AI blueprint_save: " + str(s.message))
	var l: Dictionary = await br.ai_blueprint_list()
	T.ok(l.blueprints.any(func(e: Dictionary): return e.name == "AI marks"), "AI blueprint_list shows it")
	for e in sc.lib.list(): sc.lib.delete(e.slug)
	# --- the friend takes the world home
	r = await _cmd("worldcopy")
	T.ok(r == "asked", "the friend asked for a copy")
	T.ok(await _until(func(): return sc.popups._open, 6.0), "the host sees the request")
	sc.popups._answer(true)
	r = await _cmd("copies")
	T.ok(r == "copies=1", "the friend has a copy: " + r)
	# --- a round, its vote offers the cartridge, a twist is chosen
	Game.services.say("/mode brawl")
	await _until(func(): return Game.mode_id == "brawl" and Game.world != null and Game.world.mode.phase == GameMode.Phase.PLAY and Game.players.size() >= 2 and _all_alive(), 40.0)
	w = Game.world
	var mode: RoundMode = w.mode
	T.ok(mode.id == "brawl" and mode.phase == GameMode.Phase.PLAY, "a Brawl round is on (phase %d)" % mode.phase)
	Config.rule_scale = 1.0
	mode.end_round_now("story")
	await _until(func(): return mode.phase == GameMode.Phase.END, 5.0)
	# Refining wave 2: the vote offers the front and second row only, so a cartridge no longer comes up in it; the host starts it, with the twist the players chose.
	var tries := 0
	var any_cart := false
	while tries < 60:
		mode._make_vote(); tries += 1
		if mode.vote_options.any(func(o: Array): return CartLibrary.is_cart_mode(o[1])): any_cart = true
	T.ok(not any_cart, "the vote offers no cartridge (front and second row only; %d draws)" % tries)
	var want_twist := ""
	if not mode.mutator_options.is_empty(): want_twist = str(mode.mutator_options[0])
	T.ok(want_twist != "" and str(mode.mutator_options.back()) == "", "a twist is on the ballot, with No twist last: " + str(mode.mutator_options))
	await _wait(0.5)
	var cart_id: String = CartLibrary.vote_modes()[0]
	want_twist = str(Mutators.allowed(cart_id)[0])   # a twist a cartridge takes
	Mutators.queue = [want_twist]
	Game.switch_session.call_deferred(CartLibrary.map_of(cart_id), cart_id)
	T.ok(await _until(func(): return Game.mode_id == cart_id and Game.world != null and Game.world.mode is CartMode and Game.me().ready, 40.0), "the host started the cartridge " + cart_id)
	Config.rule_scale = 0.1
	w = Game.world
	await _until(func(): return w.mode.phase == GameMode.Phase.PLAY and _all_alive(), 30.0)
	T.ok(w.mode is CartMode and want_twist in w.mode.mx.active, "the twist %s is active in the cartridge (%s)" % [want_twist, str(w.mode.mx.active)])
	# --- the friend is Game Master
	Game.services.say("/gm Friend")
	await _until(func(): return w.mode.mx.gm.peer == _guest, 5.0)
	T.ok(w.mode.mx.gm.peer == _guest, "the friend holds the Game Master seat in the cartridge")
	await _wait(1.0)
	r = await _cmd("gm", "announce")
	var used: int = w.mode.mx.gm.used
	T.ok(used >= 1, "the friend's Game Master bar worked (%d used, %s)" % [used, r])
	await _wait(1.5)
	var ai: Dictionary = _bridge().ai_server_call(_guest, "gm_action", {"action": "fog", "args": {}})
	T.ok(ai.ok, "the AI bridge ran a Game Master action for the friend: " + str(ai.message))
	var no: Dictionary = _bridge().ai_server_call(1, "gm_action", {"action": "fog", "args": {}})
	T.ok(not no.ok, "the AI bridge refuses a player without the seat: " + str(no.message))
	var bad: Dictionary = _bridge().ai_server_call(_guest, "gm_action", {"action": "launch_missiles", "args": {}})
	T.ok(not bad.ok and str(bad.message).contains("choose one of"), "an unknown action is refused with the list")
	var cl: Dictionary = _bridge().ai_server_call(1, "cartridge_list", {})
	T.ok(cl.ok and cl.cartridges.size() >= 2, "the AI cartridge_list sees the cartridges: " + str(cl.message))
	var cp: Dictionary = _bridge().ai_server_call(_guest, "cartridge_play", {"name": "koth"})
	T.ok(not cp.ok and str(cp.message).contains("only the host"), "a friend cannot start a cartridge through the AI: " + str(cp.message))
	# --- the friend hosts the world they took home
	r = await _cmd("home")
	T.ok(r == "leaving", "the friend took the copy home: " + r)
	await _until(func(): return Game.players.size() == 1, 10.0)
	await _wait(6.0)   # the friend's own checks print in its log
	_end()

# ---------------------------------- guest ----------------------------------
func _cl_msg(d: Array) -> void:
	var out := ""
	var w: World = Game.world
	match d[0]:
		"build":
			var id := int(d[1])
			var base := Vector3i((w.players.local.global_position + Vector3(2.0, 0.2, 0.0)).floor())
			_cells.clear()
			for x in [0, 1]:
				for z in [0, 1]:
					var c := base + Vector3i(x, 0, z)
					_cells.append(c); w.voxels.request_block(c, id); await _wait(0.2)
			out = "built:" + ";".join(_cells.map(func(c: Vector3i): return "%d,%d,%d" % [c.x, c.y, c.z]))
		"accept":
			var sc := w.share.client
			await _until(func(): return sc.popups._open, 8.0)
			sc.popups._answer(true)
			await _until(func(): return sc.lib.list().any(func(e: Dictionary): return e.name == "Shed"), 8.0)
			out = "got Shed" if sc.lib.list().any(func(e: Dictionary): return e.name == "Shed") else "missing"
		"place_ai":
			var br: AiBuildBridge = w.share.get_node("AiBridge")
			var res: Dictionary = await br.ai_blueprint_place("Shed", Vector3(66, 24, 66), 0.0)
			out = "placed" if res.ok else str(res.message)
		"worldcopy":
			w.share.client.world_wanted = true; Net.to_server(ShareManager.WH_REQ); await _wait(0.3); out = "asked"
		"copies":
			await _until(func(): return WorldHome.copies().size() >= 1, 10.0)
			out = "copies=%d" % WorldHome.copies().size()
		"vote":
			var p := str(d[1]).split(",")
			var m: RoundMode = w.mode
			await _until(func(): return m.phase == GameMode.Phase.END, 5.0)
			m.client_vote(int(p[0])); m.client_mutator_vote(int(p[1])); out = "voted"
		"gm":
			Net.to_server(MxMsg.GM_ACT, [str(d[1]), "hello from the Game Master"]); out = "sent"
		"home":
			var copies := WorldHome.copies()
			var slug: String = copies[0].slug
			Net.to_server(PropNet.TEST_B, ["ack:home", "leaving"])
			await _wait(0.5)
			Game.leave("")
			await _wait(0.5)
			Game.services.queue_load(slug)
			var err := Game.host_game("flatgrass", "sandbox", int(Config.args.get("port2", 31592)))
			await _until(func(): return Game.world != null and Game.me() != null and Game.me().ready, 20.0)
			await _wait(1.5)
			var ok: bool = Game.world != null and Game.world.voxels.get_block(MARK[0]) > 0 and _cells.all(func(c: Vector3i): return Game.world.voxels.get_block(c) > 0) and Game.world.props.props.size() >= 2
			out = ("hosted err=%d props=%d" if ok else "failed err=%d props=%d") % [err, Game.world.props.props.size() if Game.world else -1]
			var dir: String = Game.services.save_dir()
			for c in WorldHome.copies():
				for ext in [".blocks", ".props", ".meta"]: DirAccess.remove_absolute(dir.path_join(c.slug + ext))
			T.ok(ok, "the friend hosts the world copy: " + out)
	if d[0] == "home": await _wait(0.5); _end(); return
	Net.to_server(PropNet.TEST_B, ["ack:" + d[0], out])

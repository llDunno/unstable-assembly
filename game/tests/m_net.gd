extends Node
## Multi-process co-editing test, run through tests/m_net.sh: a dedicated server and two bots. Bot1 owns the bench and invites
## Bot2; both edit the same model; every side must end with the same recipe hash and the same solid hash; the bake reaches both.
var role := ""
var _done := false
var _seen_ready := {}
var _left := 0
var _bench := 0
var _hash_sent := false

func out(s: String) -> void: print("[m] ", s)

func _ready() -> void:
	role = "server" if Config.is_dedicated() else str(Config.args.get("name", "Bot"))
	get_tree().create_timer(70.0).timeout.connect(func(): out("FAIL timeout (%s)" % role); get_tree().quit(1))
	if role == "server":
		Config.args["forge_bench_reach"] = "200"
		Game.player_changed.connect(func(p: PlayerInfo): if p.ready: _seen_ready[p.id] = true)
		Game.player_removed.connect(func(_p): _left += 1; if _left >= 3: _server_report())
	else:
		Game.session_ready.connect(_bot_main)

# ----------------------------------------------------------------------------------------------- server
var _t_stable := 0.0
var _last_y := -999.0
func _process(dt: float) -> void:
	if role == "server" and _bench == 0 and not Game.players.is_empty():
		var p: PlayerInfo = Game.players.values()[0]
		if absf(p.position.y - _last_y) < 0.001 and p.alive: _t_stable += dt
		else: _t_stable = 0.0
		_last_y = p.position.y
	if role != "server" or Game.world == null or _bench != 0 or _seen_ready.size() < 2: return
	var w := Game.world
	var p0: PlayerInfo = Game.players.values()[0]
	if not p0.alive or _t_stable < 2.0: return
	var owner := 0
	for p: PlayerInfo in Game.players.values(): if p.name == "Bot1": owner = p.id
	var bench := w.props.spawn("forge_bench", Transform3D(Basis(), p0.position + Vector3(1.4, 0.45, 0.0)), owner, true)
	_bench = bench.pid
	out("server: bench %d placed" % _bench)

func _server_report() -> void:
	var fg := Game.world.forge
	var m: Dictionary = fg.models.values()[0] if not fg.models.is_empty() else {}
	if m.is_empty(): out("FAIL server has no model"); get_tree().quit(1); return
	fg.sv_settle(m.id)
	if m.info.is_empty(): out("FAIL server never rebuilt"); get_tree().quit(1); return
	out("SERVER HASH %s %d %d" % [m.info.hash, m.info.sh, m.seq])
	out("SERVER DEFS %d %s" % [fg.defs.size(), str(fg.defs.keys())])
	out("SERVER STATS " + str(fg.stats()))
	get_tree().quit(0)

# ----------------------------------------------------------------------------------------------- bots
func _wait(sec: float) -> void: await get_tree().create_timer(sec).timeout

func _find_bench() -> Prop:
	for p: Prop in Game.world.props.props.values():
		if str(Registry.prop(p.def_id).get("forge", "")) == "bench": return p
	return null

func _late_joiner(fg: ForgeManager) -> void:
	var t0 := Time.get_ticks_msec()
	while (fg.cmodels.is_empty() or fg.cdefs.is_empty()) and Time.get_ticks_msec() - t0 < 15000: await _wait(0.2)
	if fg.cmodels.is_empty() or fg.cdefs.is_empty(): out("FAIL Bot3 got no state"); get_tree().quit(1); return
	var mid: int = fg.cmodels.keys()[0]
	fg.cl_settle(mid)
	var cm: Dictionary = fg.cmodels[mid]
	out("Bot3 HASH %s %d %d" % [cm.result.recipe_hash, cm.result.solid.content_hash(), cm.seq])
	var id: String = fg.cdefs.keys()[0]
	t0 = Time.get_ticks_msec()
	while not ForgeStore.has_bake(id) and Time.get_ticks_msec() - t0 < 15000: await _wait(0.2)
	out("Bot3 DEF %s hulls=%d bake=%s mass=%.1f" % [id, Registry.prop(id).get("hulls", []).size(), str(ForgeStore.has_bake(id)), Registry.prop(id).get("mass", 0.0)])
	var held := 0
	for p: Prop in Game.world.props.props.values(): if p.def_id == id: held += 1
	out("Bot3 sees %d forged props, definition slot %d" % [held, int(Registry.prop(id).get("slot", -1))])
	await _wait(0.5)
	out("Bot3 DONE")
	get_tree().quit(0)

func _bot_main() -> void:
	var w := Game.world
	var fg := w.forge
	if role == "Bot3": await _late_joiner(fg); return
	var t0 := Time.get_ticks_msec()
	var bench := _find_bench()
	while bench == null and Time.get_ticks_msec() - t0 < 15000: await _wait(0.2); bench = _find_bench()
	if bench == null: out("FAIL %s: no bench" % role); get_tree().quit(1); return
	await _wait(1.0)
	fg.note.connect(func(t): out("%s note: %s" % [role, t]))
	var got := {"mid": 0}
	fg.opened.connect(func(id): got.mid = id)
	t0 = Time.get_ticks_msec()
	while got.mid == 0 and Time.get_ticks_msec() - t0 < 20000:
		fg.request_open(bench.pid)
		await _wait(1.5)
	var mid: int = got.mid
	if mid == 0: out("FAIL %s: bench did not open" % role); get_tree().quit(1); return
	out("%s: opened model %d" % [role, mid])
	if role == "Bot1": await _bot1(fg, mid)
	else: await _bot2(fg, mid)
	await _final(fg, mid)

func _bot1(fg: ForgeManager, mid: int) -> void:
	var bob2 := 0
	for p: PlayerInfo in Game.players.values(): if p.name == "Bot2": bob2 = p.id
	Net.to_server(ForgeNet.HELPER_REQ, [mid, bob2, true])
	var box := ForgeSchema.default_feature("box"); box.name = "Base"
	fg.send_op(mid, {"o": "add", "f": box})
	await _wait(0.2)
	fg.send_op(mid, {"o": "var", "k": "w", "v": "0.6"})
	var cyl := ForgeSchema.default_feature("cylinder"); cyl.p.size = [0.2, 1.0, 0.2]; cyl.p.op = "cut"; cyl.name = "Hole"
	fg.send_op(mid, {"o": "add", "f": cyl})
	await _wait(0.2)
	for i in 8:
		var cm: Dictionary = fg.cmodels[mid]
		fg.send_op(mid, {"o": "set", "id": cm.recipe.features[0].id, "p": {"size": ["w", 0.5, 0.0 + 0.5 + i * 0.01]}})
		await _wait(0.05)
	# wait for Bot2's feature
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 20000:
		var cm2: Dictionary = fg.cmodels[mid]
		if cm2.recipe.features.any(func(f): return f.name == "FromBot2"): break
		await _wait(0.2)

func _bot2(fg: ForgeManager, mid: int) -> void:
	var t0 := Time.get_ticks_msec()
	var f := ForgeSchema.default_feature("sphere"); f.name = "FromBot2"; f.p.size = [0.3, 0.3, 0.3]; f.p.pos = [0.3, 0.3, 0.0]
	var tries := 0
	while Time.get_ticks_msec() - t0 < 20000:
		var cm: Dictionary = fg.cmodels[mid]
		if cm.recipe.features.any(func(x): return x.name == "FromBot2"): return
		if cm.helpers.has(Net.my_id()) and (tries == 0 or Time.get_ticks_msec() - t0 > tries * 1500):
			tries += 1; fg.send_op(mid, {"o": "add", "f": f})
		await _wait(0.2)
	out("FAIL Bot2 could not edit")

func _final(fg: ForgeManager, mid: int) -> void:
	await _wait(1.0)
	fg.cl_settle(mid)
	var cm: Dictionary = fg.cmodels[mid]
	out("%s HASH %s %d %d" % [role, cm.result.recipe_hash, cm.result.solid.content_hash(), cm.seq])
	if role == "Bot1": fg.cl_settle(mid); Net.to_server(ForgeNet.BAKE_REQ, [mid, "Bot made", false])
	var t0 := Time.get_ticks_msec()
	while fg.cdefs.is_empty() and Time.get_ticks_msec() - t0 < 15000: await _wait(0.2)
	var id: String = fg.cdefs.keys()[0] if not fg.cdefs.is_empty() else ""
	t0 = Time.get_ticks_msec()
	while id != "" and not ForgeStore.has_bake(id) and Time.get_ticks_msec() - t0 < 15000: await _wait(0.2)
	out("%s DEF %s hulls=%d bake=%s mass=%.1f" % [role, id, Registry.prop(id).get("hulls", []).size(), str(ForgeStore.has_bake(id)), Registry.prop(id).get("mass", 0.0)])
	await _wait(1.0)
	out("%s DONE" % role)
	get_tree().quit(0)

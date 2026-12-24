extends Node
## Electricity over the network: a dedicated server builds a metal line with a Spark, a Probe, a lamp and a puddle, then cuts the
## line with a plank; a client and a late joiner must see the same live cells, the same terminal rows (probe, lamp, spark),
## the lit lamp and, after the cut, the same dark far end. Run through tests/p1_net.sh. --role=server | client | late
const Y := 1
var role := "server"
var _done := false
var _built := false
var _left := 0
var _server_hash := ""

func _ready() -> void:
	role = str(Config.args.get("role", "server"))
	get_tree().create_timer(58.0).timeout.connect(func(): _finish(false, "timeout"))
	if role == "server":
		Game.player_changed.connect(_on_player)
		Game.player_removed.connect(func(_p): _left += 1; if _left >= 2 and not _done: _finish(_server_hash != "", "both clients left"))
	else:
		Game.session_ready.connect(func(): _client.call_deferred())
		Game.session_ended.connect(func(r): _finish(false, "session ended: " + r))

func _say(msg: String) -> void: print("[p1_net:", role, "] ", msg)

func _wait(cond: Callable, secs: float) -> bool:
	var t := 0.0
	while t < secs:
		if cond.call(): return true
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	return false

func _find(w: World, def: String) -> Prop:
	for p: Prop in w.props.props.values(): if p.def_id == def: return p
	return null

func _fingerprint(w: World) -> String:
	var el := w.sim.electric
	var cells := el.live.keys()
	cells.sort()
	var rows := []
	var pids := el.info.keys()
	pids.sort()
	for pid in pids: rows.append([pid, el.info[pid]])
	var lamp := _find(w, "furniture_lamp_standing")
	var probe := _find(w, "gadget_probe")
	var sink := _find(w, "kitchen_kitchencounter_sink")
	var pillow := _find(w, "furniture_pillow_a")
	return "live=%d:%d rows=%d:%d lamp=%s dim=%.2f probe=%s sink=%s wet=%s" % [cells.size(), hash(cells), rows.size(), hash(rows),
		str(w.matter.is_lit(lamp)) if lamp else "none", el.dim(lamp.pid) if lamp else -1.0, str(el.info.get(probe.pid)) if probe else "none",
		str(w.matter.is_lit(sink)) if sink else "none", str(w.matter.is_wet(pillow)) if pillow else "none"]

# --- server ---------------------------------------------------------------------------------------------

func _on_player(p: PlayerInfo) -> void:
	if not p.ready or _built: return
	_built = true
	var w := Game.world
	var v := w.voxels
	var metal := Registry.block_id("metal")
	for x in range(0, 40): for z in range(0, 40): v.set_block(Vector3i(x, 0, z), Registry.block_id("stone"))
	for x in range(10, 30): v.set_block(Vector3i(x, Y, 20), metal)
	w.props.spawn("gadget_spark", Transform3D(Basis(), Vector3(10.5, Y + 1.31, 20.5)), 0, true)
	w.props.spawn("gadget_probe", Transform3D(Basis(), Vector3(12.5, Y + 1.26, 20.5)), 0, true)
	w.props.spawn("furniture_lamp_standing", Transform3D(Basis(), Vector3(20.5, Y + 1.945, 20.5)), 0, true)
	var sink := w.props.spawn("kitchen_kitchencounter_sink", Transform3D(Basis(), Vector3(5.5, Y + 0.54, 5.5)), 0, true)
	w.matter.set_lit(sink, true)
	w.matter.douse(w.props.spawn("furniture_pillow_a", Transform3D(Basis(), Vector3(8.5, Y + 0.3, 5.5)), 0, true), 600.0)
	_say("built the scene for " + p.name)
	get_tree().create_timer(8.0).timeout.connect(func() -> void:
		v.set_block(Vector3i(24, Y, 20), Registry.block_id("planks"))   # the far end goes dark
		get_tree().create_timer(3.0).timeout.connect(_freeze))

func _freeze() -> void:
	var w := Game.world
	w.sim.set_frozen(true, "ServerTest")
	_server_hash = _fingerprint(w)
	_say("frozen, fingerprint " + _server_hash)
	print("[p1_net:server] FINGERPRINT ", _server_hash)

# --- clients -----------------------------------------------------------------------------------------------

func _client() -> void:
	var w := Game.world
	var el := w.sim.electric
	if not await _wait(func(): return el.live.size() > 0, 30.0): _finish(false, "never saw a live cell"); return
	_say("sees live cells")
	if role == "client":
		if not await _wait(func(): return el.live.size() == 14 or el.live.size() == 15, 25.0): _finish(false, "never saw the line cut (%d live)" % el.live.size()); return
		_say("saw the cut: %d live cells" % el.live.size())
	if not await _wait(func(): return w.sim.frozen, 30.0): _finish(false, "never learned about /freeze"); return
	await get_tree().create_timer(1.5).timeout
	var fp := _fingerprint(w)
	print("[p1_net:", role, "] FINGERPRINT ", fp)
	_finish(true, "all checks (" + fp + ")")

func _finish(ok: bool, why: String) -> void:
	if _done: return
	_done = true
	print("[p1_net:", role, "] ", "PASS " if ok else "FAIL ", why)
	get_tree().quit(0 if ok else 1)

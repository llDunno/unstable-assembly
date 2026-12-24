extends Node
## Millrace over the network (tests/r_mill_net.sh): a dedicated server with the Millrace mode, a client and a late client. Crops grow, ripen and are
## harvested (CROPS, CROP_DELTA), the orders board window arrives (BOARD), the mode state carries the goal line, tier and stock, the Lighthouse windows light
## when a phase is done, an Anchor's State port arrives. A late client gets all of it from sync_to.   --role=server | client | late
var role := "server"
var _done := false
var _built := false
var _pids := {}
var _keys: Array = []

func _ready() -> void:
	role = str(Config.args.get("role", "server"))
	get_tree().create_timer(100.0).timeout.connect(func() -> void: _finish(false, "timeout"))
	if role == "server": Game.player_changed.connect(_on_player)
	else:
		Game.session_ready.connect(func() -> void: _client.call_deferred())
		Game.session_ended.connect(func(r: String) -> void: _finish(false, "session ended: " + r))

func _say(msg: String) -> void: print("[r_mill_net:", role, "] ", msg)

func _wait(cond: Callable, secs: float) -> bool:
	var t := 0.0
	while t < secs:
		if cond.call(): return true
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	return false

func _finish(ok: bool, why: String) -> void:
	if _done: return
	_done = true
	_say("%s (%s)" % ["PASS" if ok else "FAIL", why])
	get_tree().quit(0 if ok else 1)

# --- server ------------------------------------------------------------------------------------------------

func _on_player(p: PlayerInfo) -> void:
	if not p.ready or _built or p.id == 1: return
	_built = true
	_serve.call_deferred(p)

func _serve(p: PlayerInfo) -> void:
	var w := Game.world
	var fm := w.factory
	var m: Node = w.mode
	await _wait(func() -> bool: return false, 2.0)
	var o := Vector3i(int(p.position.x) + 8, int(w.map.surface_y(p.position.x + 8, p.position.z)), int(p.position.z))
	w.voxels.set_block(o + Vector3i(2, -1, 0), Registry.block_id("water"), 0)
	for i in 3:
		var c := o + Vector3i(i, 0, 0)
		w.voxels.set_block(c + Vector3i(0, -1, 0), Registry.block_id("grass"), 0)
		_say("plant %s: %s" % [c, fm.farm.plant(p.id, c, FarmManager.kinds[i])])
		_keys.append(BeltSim.key_of(c))
	var dep: FMachine = m.depots()[0]
	var anchor := fm._place("f_anchor", o + Vector3i(0, 0, 6), 0.0, p.id)
	for i in 5: fm.machine_of_pid(anchor.pid).accept("coal")
	_pids.anchor = anchor.pid
	await _wait(func() -> bool: return false, 6.0)
	# ripen, then harvest one: the client sees stage 3, then the seed again
	for k: int in _keys:
		fm.farm.crops[k].ok = true
		fm.farm._grow_by(k, 1000.0)
	await _wait(func() -> bool: return false, 5.0)
	fm.farm.harvest_or_uproot(p, BeltSim.cell_of(_keys[0]))
	_say("harvested one")
	await _wait(func() -> bool: return false, 3.0)
	# the board window and the first phase
	p.position = Vector3(w.map.points("board")[0]) + Vector3(1.5, 0, 0)
	dep.outbuf["iron_plate"] = 100
	m.deliver_phase(p)
	m.board_use(p)
	_say("phase %d, tier %d" % [m.lh_phase, m.tier])
	await _wait(func() -> bool: return false, 45.0)
	_finish(true, "served")

# --- clients -----------------------------------------------------------------------------------------------

func _client() -> void:
	var w := Game.world
	var fm := w.factory
	var m: RoundMode = w.mode
	if not await _wait(func() -> bool: return not Game.mode_state.get("ml", {}).is_empty(), 20.0): _finish(false, "no mode state"); return
	var s: Dictionary = Game.mode_state
	_say("goal line: %s" % str(s.get("objective", "")))
	if role == "client":
		if not str(s.get("objective", "")).begins_with("Place a Drill") and int(s.ml.phase) == 0: _finish(false, "goal line: " + str(s.get("objective", ""))); return
	if not await _wait(func() -> bool: return fm.farm.shown.size() >= 3, 25.0): _finish(false, "crops did not arrive (%d)" % fm.farm.shown.size()); return
	_say("%d crops arrived" % fm.farm.shown.size())
	var late: bool = role == "late"
	var ripe: bool = await _wait(func() -> bool:
		var n := 0
		for k: int in fm.farm.shown: if int(fm.farm.shown[k][1]) == 3: n += 1
		return n >= 2, 25.0)
	if not ripe: _finish(false, "crops did not ripen on the client"); return
	_say("ripe crops seen")
	if not late:
		var one_seed: bool = await _wait(func() -> bool:
			for k: int in fm.farm.shown: if int(fm.farm.shown[k][1]) == 0: return true
			return false, 12.0)
		if not one_seed: _finish(false, "the harvest did not arrive"); return
	if not await _wait(func() -> bool: return int(Game.mode_state.get("ml", {}).get("phase", 0)) >= 1, 40.0): _finish(false, "phase 1 did not arrive"); return
	_say("the Lighthouse phase arrived: tier %d, goal %s" % [int(Game.mode_state.ml.tier), str(Game.mode_state.objective)])
	var ring: Array = w.map.ring_cells(0)
	if not await _wait(func() -> bool: return w.voxels.get_block(ring[0]) == Registry.block_id("lamp"), 10.0): _finish(false, "the first ring of windows is not lit on the client"); return
	_say("lit window seen")
	var mc: MlClient = m._client
	if not late:
		if not await _wait(func() -> bool: return mc != null and mc._panel != null and mc._panel.visible, 10.0): _finish(false, "the board window did not open"); return
		_say("the board window opened: phase %s" % str(mc.info.get("phase")))
		Net.to_server(FMsg.BOARD_ACT, ["refresh", ""])
		var again: bool = await _wait(func() -> bool: return int(mc.info.get("tier", 0)) == 2, 5.0)
		if not again: _finish(false, "board info did not update"); return
		mc.close()
	var anchor_ok: bool = await _wait(func() -> bool:
		for pid: int in fm.machines.keys() if false else w.logic.vis.keys():
			var p := w.props.get_prop(pid)
			if p != null and str(p.def_id) == "f_anchor":
				var v: Array = w.logic.vis[pid]
				if v.size() > FactoryKinds.ANCHOR_STATE and float(v[FactoryKinds.ANCHOR_STATE]) == 1.0: return true
		return false, 12.0)
	if not anchor_ok: _finish(false, "the Anchor's State port did not arrive"); return
	_say("anchor running seen")
	await _wait(func() -> bool: return false, 2.0)
	_finish(true, "crops, board, goal line, windows and the anchor reached the %s client" % role)

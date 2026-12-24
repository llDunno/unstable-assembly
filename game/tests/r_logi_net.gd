extends Node
## Factory wave 2 over the network: a dedicated server builds a generator without fuel, a pylon, an assembler, an order board and a monitor next to the
## first client. The client must see the problem (Problem port 1 = no power) on the replicated machine, open the monitor and the board through the real
## message path, post a contract (the marks leave its balance on the server). Then the server fuels the generator: the client sees the machine work.
## A late client must get the same state (the machine working, the contract on the board). Run through tests/r_logi_net.sh. --role=server | client | late
var role := "server"
var _done := false
var _built := false
var _ids := {}
var _first := 0
var _moved := {}

func _ready() -> void:
	role = str(Config.args.get("role", "server"))
	get_tree().create_timer(85.0).timeout.connect(func() -> void: _finish(false, "timeout"))
	if role == "server":
		Game.player_changed.connect(_on_player)
	else:
		Game.session_ready.connect(func() -> void: _client.call_deferred())
		Game.session_ended.connect(func(r: String) -> void: _finish(false, "session ended: " + r))

func _say(msg: String) -> void: print("[r_logi_net:", role, "] ", msg)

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

# --- server ---------------------------------------------------------------------------------------------

func _on_player(p: PlayerInfo) -> void:
	if not p.ready or p.id == 1: return
	if _built:   # the late client is put beside the board: panels only answer players within 10 m
		if p.id != _first and not _moved.has(p.id) and _ids.has("board"):
			_moved[p.id] = true
			_bring.call_deferred(p)
		return
	_built = true; _first = p.id
	_build.call_deferred(p)

func _bring(p: PlayerInfo) -> void:
	await get_tree().create_timer(3.0).timeout   # after the spawn
	var bp := Game.world.props.get_prop(_ids.board).global_position
	Game.world.players.teleport(p, Transform3D(Basis(), bp + Vector3(1.6, 0.3, 0.0)))
	_say("late client %d moved beside the board" % p.id)

func _put(kind: String, c: Vector3i, turns := 0) -> FMachine:
	var fm := Game.world.factory
	var pr := fm._place("f_" + kind, c, float(turns) * PI * 0.5, 0)
	return fm.machine_of_pid(pr.pid)

func _build(p: PlayerInfo) -> void:
	var w := Game.world
	var fm := w.factory
	var o := Vector3i(int(floor(p.position.x)), int(floor(p.position.y)), int(floor(p.position.z)))
	var gen := _put("generator", o + Vector3i(4, 0, 4))
	_put("pylon", o + Vector3i(4, 0, 1))
	var asm := _put("assembler", o + Vector3i(4, 0, -2))
	(w.logic.gadgets[asm.pid] as Gadget).ins["Recipe"] = "gear"
	asm.inbuf["iron_plate"] = 20
	var board := _put("board", o + Vector3i(-3, 0, 2))
	var mon := _put("monitor", o + Vector3i(-3, 0, -3))
	_ids = {"gen": gen.pid, "asm": asm.pid, "board": board.pid, "mon": mon.pid}
	_say("built generator %d, assembler %d, board %d, monitor %d around %s" % [gen.pid, asm.pid, board.pid, mon.pid, str(p.position)])
	await _wait(func() -> bool: return false, 18.0)
	_say("fuelling the generator, assembler problem was %d" % asm.problem)
	for i in 4: gen.accept("coal")
	await _wait(func() -> bool: return false, 30.0)
	var posted := fm.orders.open.filter(func(e: Dictionary) -> bool: return e.contract)
	var key := FactoryOrders.key_of(p)
	var ok: bool = not posted.is_empty() and fm.orders.balance(p) == FactoryOrders.START_MARKS - 25 and asm.stock("gear") >= 3
	_finish(ok, "contract on the board: %d, client marks %d, gears made %d" % [posted.size(), fm.orders.balance(p), asm.stock("gear")])

# --- clients ----------------------------------------------------------------------------------------------

func _machine(def_id: String) -> Prop:
	for pr: Prop in Game.world.props.props.values(): if pr.def_id == def_id: return pr
	return null

func _problem(pr: Prop) -> int:
	var v: Array = Game.world.logic.vis.get(pr.pid, [])
	return int(v[5]) if v.size() > 5 else -1

func _power(pr: Prop) -> float:
	var v: Array = Game.world.logic.vis.get(pr.pid, [])
	return float(v[4]) if v.size() > 4 else -1.0

func _client() -> void:
	var w := Game.world
	var fm := w.factory
	if not await _wait(func() -> bool: return _machine("f_assembler") != null and _machine("f_board") != null and _machine("f_monitor") != null, 30.0): _finish(false, "machines did not arrive"); return
	var asm := _machine("f_assembler")
	var board := _machine("f_board")
	var mon := _machine("f_monitor")
	_say("machines arrived")
	if role == "late":
		if not await _wait(func() -> bool: return _problem(asm) == 0 and _power(asm) > 0.0, 25.0): _finish(false, "late client: the assembler is not seen working (problem %d, power %.1f)" % [_problem(asm), _power(asm)]); return
		_say("the assembler works: power %.1f kW" % _power(asm))
		await _wait(func() -> bool: return false, 5.0)   # the server moves a late player beside the board after its spawn
		Net.to_server(FMsg.PANEL_ACT, [board.pid, "refresh", ""])
		var pnl := fm.view.panel
		if not await _wait(func() -> bool: return pnl.visible and pnl.pid == board.pid and not pnl.last_info.get("orders", []).is_empty(), 10.0): _finish(false, "late client: no board info"); return
		var contracts := (pnl.last_info.orders as Array).filter(func(e: Dictionary) -> bool: return e.contract)
		_finish(contracts.size() >= 1 and (pnl.last_info.orders as Array).size() >= 4, "late client sees %d orders, %d contracts, %d marks" % [pnl.last_info.orders.size(), contracts.size(), int(pnl.last_info.marks)])
		return
	if not await _wait(func() -> bool: return _problem(asm) == FMachine.P_POWER, 20.0): _finish(false, "the client does not see the power problem (port %d)" % _problem(asm)); return
	_say("sees the assembler's Problem port = %d (no power)" % _problem(asm))
	var sign_ok := true
	var view := asm.get_node_or_null("MachineView") as MachineView
	await _wait(func() -> bool: return view != null and view._sign != null and view._sign.visible, 3.0)
	if view != null: sign_ok = view._sign.visible and view._sign.text == "NO POWER"
	_say("the sign over it reads '%s' (visible %s)" % [view._sign.text if view != null else "?", str(view._sign.visible if view != null else false)])
	if not sign_ok: _finish(false, "no world sign"); return
	var pnl := fm.view.panel
	Net.to_server(FMsg.PANEL_ACT, [mon.pid, "refresh", ""])
	if not await _wait(func() -> bool: return pnl.visible and pnl.pid == mon.pid and pnl.last_info.has("report"), 10.0): _finish(false, "monitor panel did not open"); return
	_say("monitor: %d machines, %s a minute" % [int(pnl.last_info.report.machines), str(pnl.last_info.report.total)])
	pnl.close()
	Net.to_server(FMsg.PANEL_ACT, [board.pid, "refresh", ""])
	if not await _wait(func() -> bool: return pnl.visible and pnl.pid == board.pid and pnl.last_info.has("orders"), 10.0): _finish(false, "board panel did not open"); return
	var marks0 := int(pnl.last_info.marks)
	_say("board: %d marks, %d open orders" % [marks0, pnl.last_info.orders.size()])
	Net.to_server(FMsg.PANEL_ACT, [board.pid, "post", "gear|10|25|10"])
	if not await _wait(func() -> bool: return int(pnl.last_info.marks) == marks0 - 25, 8.0): _finish(false, "posting a contract did not change the marks (%d)" % int(pnl.last_info.marks)); return
	_say("posted a contract, marks now %d" % int(pnl.last_info.marks))
	pnl.close()
	if not await _wait(func() -> bool: return _problem(asm) == 0 and _power(asm) > 0.0, 40.0): _finish(false, "the assembler does not run after the generator got fuel (problem %d)" % _problem(asm)); return
	_finish(true, "client: problem seen and cleared, monitor and board opened, contract posted")

extends Node
## The factory over the network: a dedicated server runs nine belt rings with 2,000 items around the client, which must receive under 2 kB/s
## (before the transport's own compression) and whose belts must match the server's at every 5 s correction; a late client gets the layout
## and the items from sync_to. Run through tests/r_net.sh. --role=server | client | late
const RINGS := 9
const SIDE := 16
var role := "server"
var _done := false
var _built := false
var _factory_cells := 0

func _ready() -> void:
	role = str(Config.args.get("role", "server"))
	get_tree().create_timer(85.0).timeout.connect(func() -> void: _finish(false, "timeout"))
	if role == "server":
		Game.player_changed.connect(_on_player)
	else:
		Game.session_ready.connect(func() -> void: _client.call_deferred())
		Game.session_ended.connect(func(r: String) -> void: _finish(false, "session ended: " + r))

func _say(msg: String) -> void: print("[r_net:", role, "] ", msg)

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

# --- server --------------------------------------------------------------------------------------------

func _on_player(p: PlayerInfo) -> void:
	if not p.ready or _built or p.id == 1: return
	_built = true
	_build.call_deferred(p)

func _build(p: PlayerInfo) -> void:
	var w := Game.world
	var fm := w.factory
	var o := Vector3i(int(p.position.x) - 27, int(p.position.y), int(p.position.z) - 27)
	var items := FactoryItems.ids()
	var n := 0
	for r in RINGS:
		var base := o + Vector3i((r % 3) * 20, 0, (r / 3) * 20)
		var cells: Array[Vector3i] = []
		for i in SIDE: cells.append(base + Vector3i(i, 0, 0))
		for i in SIDE: cells.append(base + Vector3i(SIDE, 0, i))
		for i in SIDE: cells.append(base + Vector3i(SIDE - i, 0, SIDE))
		for i in SIDE: cells.append(base + Vector3i(0, 0, SIDE - i))
		for i in cells.size():
			var d := cells[(i + 1) % cells.size()] - cells[i]
			fm.set_belt(cells[i], 1 if d.x > 0 else (3 if d.x < 0 else (2 if d.z > 0 else 0)), 0)
		for c in cells:
			for f in [0.1, 0.35, 0.6, 0.85]:
				if (n % 8) != 0 and fm.sim.insert(c, FactoryItems.idx(items[n % items.size()]), f): n += 1
				else: n += 1
	var d := FactoryDemo.build(w, Vector3i(o.x + 6, o.y, o.z - 12))   # drills, smelter and bin make events too
	fm.machine_in(d.cells.hopper).outbuf["coal"] = 40
	_factory_cells = fm.sim.belt_count()
	_say("built %d belts with %d items around the player at %s" % [_factory_cells, fm.sim.item_count(), str(p.position)])
	await _wait(func() -> bool: return false, 12.0)
	# measure the bandwidth of the factory messages for 20 s
	var ids := [FMsg.BELTS, FMsg.BELT_DELTA, FMsg.EVENTS, FMsg.STATE, FMsg.CRATE]
	var b0 := 0
	for m: int in ids: b0 += int(Net.tx_bytes.get(m, 0))
	var t0 := Time.get_ticks_msec()
	var acc := [0, 0, 0]   # cost, samples, worst (a lambda sees copies of plain variables)
	var sampler := Timer.new(); sampler.wait_time = 0.1; add_child(sampler)
	sampler.timeout.connect(func() -> void: acc[0] += fm.sim.step_us; acc[1] += 1; acc[2] = maxi(acc[2], fm.sim.step_us))
	sampler.start()
	await _wait(func() -> bool: return false, 20.0)
	sampler.stop()
	_say("belt step on the server: %.0f us average over %d samples, worst %d us (%d segments, %d items)" % [float(acc[0]) / maxf(acc[1], 1), acc[1], acc[2], fm.sim.seg_list.size(), fm.sim.item_count()])
	var b1 := 0
	for m: int in ids: b1 += int(Net.tx_bytes.get(m, 0))
	var secs := (Time.get_ticks_msec() - t0) / 1000.0
	var rate := float(b1 - b0) / secs
	_say("factory messages: %.0f bytes/s to the client over %.0f s (items %d, belts %d, STATE %d B, EVENTS %d B total)" % [rate, secs, fm.sim.item_count(), fm.sim.belt_count(), int(Net.tx_bytes.get(FMsg.STATE, 0)), int(Net.tx_bytes.get(FMsg.EVENTS, 0))])
	_say("RATE %d" % int(rate))
	await _wait(func() -> bool: return false, 14.0)
	_finish(rate < 2000.0, "under 2 kB/s: %.0f B/s" % rate)

# --- clients -------------------------------------------------------------------------------------------

func _client() -> void:
	var w := Game.world
	var fm := w.factory
	var want := RINGS * SIDE * 4 + 8
	if not await _wait(func() -> bool: return fm.sim.belt_count() >= want, 30.0): _finish(false, "belts did not arrive (%d)" % fm.sim.belt_count()); return
	_say("%d belts arrived" % fm.sim.belt_count())
	if role == "late":
		await _wait(func() -> bool: return fm.sim.item_count() > 1500, 8.0)
		_finish(fm.sim.belt_count() == want and fm.sim.item_count() > 1500, "late client: %d belts, %d items" % [fm.sim.belt_count(), fm.sim.item_count()])
		return
	await _wait(func() -> bool: return false, 8.0)
	fm.sim.stats = {"checked": 0, "replaced": 0, "max_drift": 0.0}
	await _wait(func() -> bool: return false, 24.0)
	var st: Dictionary = fm.sim.stats
	var items := fm.sim.item_count()
	_say("corrections checked %d, replaced %d, largest drift %.3f cells; %d items" % [st.checked, st.replaced, st.max_drift, items])
	_say("DRIFT %.3f" % st.max_drift)
	var ok: bool = st.checked >= RINGS * 4 and float(st.replaced) <= float(st.checked) * 0.1 and st.max_drift < 0.5 and items > 1500
	_finish(ok, "belts match: %d of %d corrections needed" % [st.replaced, st.checked])

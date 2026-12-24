extends Node
## V2 on a dedicated server with real clients (tests/v2_net.sh): signal blocks, a plan with progress, and an impact break are made on the server; clients (one of them joining late)
## must see the lit lamp and the broken wall through the ordinary block sync, and the plan ghost with its progress; a client asks for the nearest pieces of the plan and the server places them.
const T := preload("res://tests/b_util.gd")
const G := 16
var fails := 0

func _check(ok: bool, what: String) -> void:
	print("[v2s] ", "ok   " if ok else "FAIL ", what)
	if not ok: fails += 1

func _until(pred: Callable, timeout: float) -> bool:
	var t := Time.get_ticks_msec()
	while not pred.call() and Time.get_ticks_msec() - t < timeout * 1000.0: await get_tree().create_timer(0.05).timeout
	return pred.call()

func _ready() -> void:
	get_tree().create_timer(float(Config.args.get("limit", 85))).timeout.connect(func(): print("[v2s] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func b(key: String) -> int: return Registry.block_id(key)

func _run() -> void:
	_check(await _until(func(): return Game.world != null and Game.players.values().filter(func(p): return p.ready).size() >= 1, 40.0), "a player is in")
	var w: World = Game.world
	var lb := w.lblocks
	await get_tree().create_timer(1.0).timeout
	for p: PlayerInfo in Game.players.values(): w.players.teleport(p, Transform3D(Basis(), Vector3(44, G + 0.2, 52)))
	# the circuit: switch, four wires, NOT gate, lamp
	var o := Vector3i(40, G, 40)
	w.voxels.set_block(o, LbDefs.id_for(LbDefs.SWITCH), 0)
	for x in range(1, 5): w.voxels.set_block(o + Vector3i(x, 0, 0), LbDefs.id_for(LbDefs.WIRE), 0)
	w.voxels.set_block(o + Vector3i(5, 0, 0), LbDefs.id_for(LbDefs.LAMP), 0)
	# the plan: a wall of planks 4 x 2, half of it set
	var wall := Vector3i(60, G, 60)
	var bp := {}
	for x in 4: for y in 2: w.voxels.set_block(wall + Vector3i(x, y, 0), b("planks"), 0)
	var cap := Blueprint.capture(w, [], wall, wall + Vector3i(3, 1, 0), 1)
	_check(cap.ok, "a blueprint of the wall")
	bp = cap.bp
	for x in 4: for y in 2: w.voxels.set_block(wall + Vector3i(x, y, 0), 0, 0)
	_check(w.plans.create(1, bp, Vector3(60.5, G, 60.5), 0.0, "Garden wall") == "", "the plan is laid")
	var pl: PlanManager.Plan = w.plans.plans.values()[0]
	for x in 2: for y in 2: w.voxels.set_block(wall + Vector3i(x, y, 0), b("planks"), 1)
	_check(pl.blocks_done() == 4, "half of it stands (%d of %d)" % [pl.blocks_done(), pl.want.size()])
	# the impact: a planks wall far from the plan, a crate through it
	Config.args["impact_blocks"] = "2"
	var iw := Vector3i(80, G, 40)
	for dz in 5: for y in 3: w.voxels.set_block(iw + Vector3i(0, y, dz), b("planks"), 0)
	await get_tree().create_timer(0.8).timeout
	var crate := w.props.spawn("city_box_a", Transform3D(Basis(), Vector3(72, G + 1.5, 42.5)), 1, false)
	await get_tree().create_timer(0.5).timeout
	crate.sleeping = false; crate.linear_velocity = Vector3(16, 0, 0)
	await get_tree().create_timer(1.5).timeout
	var left := 0
	for dz in 5: for y in 3: if w.voxels.get_block(iw + Vector3i(0, y, dz)) == b("planks"): left += 1
	_check(left < 15, "the crate went through the planks (%d of 15 left)" % left)
	# switch on
	await get_tree().create_timer(0.5).timeout
	for p: PlayerInfo in Game.players.values(): w.players.teleport(p, Transform3D(Basis(), Vector3(42, G + 0.2, 44)))
	_check(lb.on_use(Game.players.values()[0], {"kind": "block", "cell": o}), "E flips the switch")
	_check(await _until(func(): return LbDefs.is_on(w.voxels.get_block(o + Vector3i(5, 0, 0))), 4.0), "the lamp is lit on the server")
	print("[v2s] READY circuit lit, plan at %d of %d, wall broken" % [pl.blocks_done(), pl.want.size()])
	# the clients check; the first one asks for the plan's nearest pieces
	for p: PlayerInfo in Game.players.values(): w.players.teleport(p, Transform3D(Basis(), Vector3(62, G + 0.2, 57)))
	_check(await _until(func(): return pl.blocks_done() == pl.want.size(), 60.0), "a client asked for the nearest pieces and they were placed (%d of %d, credited %s)" % [pl.blocks_done(), pl.want.size(), str(pl.contrib)])
	_check(await _until(func(): return Game.players.values().filter(func(p): return p.ready).size() >= 2, 50.0), "a second player joined late")
	await get_tree().create_timer(7.0).timeout
	print("[v2s] ", "PASS" if fails == 0 else "FAIL", " v2_net_server")
	get_tree().quit(0 if fails == 0 else 1)

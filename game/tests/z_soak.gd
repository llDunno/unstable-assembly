extends Node
## Soak: bots join and leave, shop, die and get revived through accelerated waves; the match must keep moving and log no errors.
## ./zt.sh soak_b 26611 z_soak --mode=barricade --rule-scale=0.03   |   --mode=laststand --map=bunker
var failures := 0
func _check(ok: bool, msg: String) -> void:
	print("[test] ", "ok   " if ok else "FAIL ", msg)
	if not ok: failures += 1
func _ready() -> void:
	get_tree().create_timer(float(Config.args.get("limit", 80))).timeout.connect(_end)
	_run()
func _run() -> void:
	await get_tree().create_timer(0.5).timeout
	var mode: Node = Game.world.mode
	var ls: bool = mode.get("lay") != null
	if not ls: for k in [["count_base", 2], ["count_per_wave", 1.5], ["gate_ring_radius", 24.0]]: mode.tune.set_key(k[0], k[1])
	var bots := ZBots.new(mode); add_child(bots)
	if ls: bots.buy_order = ["door:d_hall", "wall:w_repeater_56", "door:d_barracks"]
	bots.add(3)
	var rng := RandomNumberGenerator.new(); rng.seed = 7
	var progress := 0
	var last_key := ""
	var stuck := 0.0
	while true:
		await get_tree().create_timer(1.0).timeout
		if mode.phase == GameMode.Phase.END: break
		var r := rng.randf()
		if r < 0.15 and bots.bots.size() < 7: bots.add(1)
		elif r < 0.3 and bots.bots.size() > 2: bots.remove(bots.bots.pick_random())
		elif r < 0.4 and not bots.bots.is_empty():
			var v: PlayerInfo = bots.bots.pick_random()
			if v.alive: Game.world.combat.damage(v, 500, null, "soak")
		var key := "%s%d%d" % [mode.sub, mode.wave if not ls else mode.round_no, mode.wz.remaining()]
		if key == last_key: stuck += 1.0
		else: stuck = 0.0
		last_key = key
		if stuck > 40.0: _check(false, "match stuck for 40 s in " + key); break
	_end()
func _end() -> void:
	var mode: Node = Game.world.mode
	var ls: bool = mode.get("lay") != null
	var reached: int = mode.round_no if ls else mode.wave
	print("[test] soak ended: phase %s, wave/round %d, players %d, zombies %d" % [mode.PHASE_NAMES[mode.phase], reached, mode.members().size(), Game.world.npcs.count()])
	_check(reached >= 2 or mode.phase == GameMode.Phase.END, "the match progressed")
	print("[test] ", "PASS" if failures == 0 else "FAIL", " soak")
	get_tree().quit(0 if failures == 0 else 1)

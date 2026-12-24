extends Node
## Debug probe: prints the state of a Barricade match every few seconds. ./zt.sh probe 26309 z_probe --mode=barricade --rule-scale=0.05
func _ready() -> void:
	get_tree().create_timer(float(Config.args.get("limit", 60))).timeout.connect(func(): get_tree().quit(0))
	_run()
func _run() -> void:
	await get_tree().create_timer(0.5).timeout
	var mode: Node = Game.world.mode
	for k in [["count_base", 2], ["count_per_wave", 1.5], ["gate_ring_radius", 20.0]]: mode.tune.set_key(k[0], k[1])
	mode._layout()
	var bots := ZBots.new(mode); add_child(bots); bots.accuracy = 0.0; bots.shop = false; bots.abilities = false
	bots.add(int(Config.args.get("bots", 1)))
	print("[test] beacon ", mode.beacon, " gates ", mode.gates)
	var b0 := bots.bots[0]
	var before := b0.health
	Game.world.combat.damage(b0, 5, null, "zombie")
	print("[test] manual damage ", before, " -> ", b0.health, " can_damage ", mode.can_damage(null, b0))
	Game.world.npcs.hit_player.connect(func(n, p, d): print("[test] HIT ", n.kind, " -> ", p.name, " dmg ", d, " hp ", p.health))
	for b in bots.bots: print("[test] ", b.name, " role ", mode.pd[b.id].role, " inv ", Game.world.items.inventory(b))
	while true:
		await get_tree().create_timer(4.0).timeout
		var s := "t=%d sub=%s wave=%d left=%d bhp=%d" % [Time.get_ticks_msec() / 1000, mode.sub, mode.wave, mode.wz.remaining() if mode.wz else -1, mode.beacon_hp]
		for n: Npc in Game.world.npcs.list().slice(0, 4): s += " | %s %s hp%d st%d idle%s tp%s fk%s ready%s cell%s next%d tgt%d" % [n.kind, n.pos.snappedf(0.1), n.hp, n.state, n.idle, n.to_point, n.fkey, Game.world.npcs._fields[n.fkey].flow.ready, n.cell, n.next, n.target]
		for p in bots.bots: s += " | bot hp%d alive%s pos%s" % [p.health, p.alive, p.position.snappedf(0.1)]
		print("[test] ", s)
func _unused() -> void: pass

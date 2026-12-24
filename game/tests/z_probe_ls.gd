extends Node
func _ready() -> void:
	get_tree().create_timer(float(Config.args.get("limit", 40))).timeout.connect(func(): get_tree().quit(0))
	_run()
func _run() -> void:
	await get_tree().create_timer(0.5).timeout
	var mode: Node = Game.world.mode
	var bots := ZBots.new(mode); add_child(bots); bots.accuracy = 0.0; bots.shop = false; bots.abilities = false
	bots.add(2)
	mode.cfg.round_hard_cap_s = 9999.0; mode.cfg.round_soft_cap_s = 9999.0
	while true:
		await get_tree().create_timer(3.0).timeout
		var s := "sub=%s r=%d left=%d" % [mode.sub, mode.round_no, mode.wz.remaining() if mode.wz else -1]
		for n: Npc in Game.world.npcs.list().slice(0, 5): s += " | %s %s st%d hp%d bc%s fk%s tgt%d" % [n.kind, n.pos.snappedf(0.1), n.state, n.hp, n.block_cell, n.fkey, n.target]
		for p in bots.bots: s += " | bot %s hp%d" % [p.position.snappedf(0.1), p.health]
		print("[test] ", s)

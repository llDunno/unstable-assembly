extends Node
## Regression: eight players spawning one after another with the mode's own pick_spawn never share a spot.
## ./gd run -- --host --no-ui --map=meadow --mode=sandbox --no-save --port=28310 --test=res://tests/x_spawn_stack.gd
func _ready() -> void:
	get_tree().create_timer(40.0).timeout.connect(func() -> void: print("[x] FAIL timeout"); get_tree().quit(1))
	_run()
func _run() -> void:
	while Game.world == null or Game.world.mode == null or not Game.players.has(1) or not Game.players[1].alive: await get_tree().create_timer(0.2).timeout
	await get_tree().create_timer(2.0).timeout
	var w := Game.world
	var me: PlayerInfo = Game.players[1]
	me.alive = false
	var worst := 0; var total := 0
	for _r in 40:
		var fakes: Array[PlayerInfo] = []
		for i in 8:
			var p := PlayerInfo.new(); p.id = 5000 + i; p.alive = false; p.position = Vector3(-50, 0, -50); p.team = 0
			Game.players[p.id] = p; fakes.append(p)
		var stacked := 0
		for p in fakes:
			p.position = w.mode.pick_spawn(p).origin; p.alive = true
		for i in 8: for j in range(i + 1, 8):
			if fakes[i].position.distance_to(fakes[j].position) < 0.9: stacked += 1
		worst = maxi(worst, stacked); total += stacked
		for p in fakes: Game.players.erase(p.id)
	print("[x] stacked pairs: worst round ", worst, ", average ", total / 40.0)
	print("[x] ", "PASS" if worst == 0 else "FAIL")
	get_tree().quit(0 if worst == 0 else 1)

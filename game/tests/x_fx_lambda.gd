extends Node
## Regression: effects whose timers or tweens outlive their world print no "Lambda capture ... was freed" errors.
## ./gd run -- --host --no-ui --map=meadow --mode=sandbox --no-save --port=28309 --test=res://tests/x_fx_lambda.gd 2>&1 | grep -c "Lambda capture"
func _ready() -> void:
	get_tree().create_timer(40.0).timeout.connect(func() -> void: print("[x] FAIL timeout"); get_tree().quit(1))
	_run()
func _run() -> void:
	while Game.world == null or Game.world.mode == null or not Game.players.has(1) or not Game.players[1].alive: await get_tree().create_timer(0.2).timeout
	await get_tree().create_timer(2.0).timeout
	var w := Game.world
	var p := Vector3(64, 20, 64)
	for i in 10:
		Fx.tracer(w, p, p + Vector3(5, 0, i))
		Fx.explosion(w, p + Vector3(i, 0, 0), 2.0)
	await get_tree().create_timer(0.02).timeout
	Game.leave()            # the world and every effect node go away while their timers and tweens are still pending
	await get_tree().create_timer(3.0).timeout
	print("[x] done")
	get_tree().quit(0)

extends Node
## Regression: entering the Yard's car must not launch it (the seated player's server proxy used to collide with the car).
## ./gd run -- --host --no-ui --map=yard --mode=sandbox --no-save --port=28301 --test=res://tests/x_yard_car.gd
func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func() -> void: print("[x] FAIL timeout"); get_tree().quit(1))
	_run()

func _run() -> void:
	var t := Time.get_ticks_msec()
	while Game.world == null or Game.world.mode == null or not Game.players.has(1) or not Game.players[1].alive:
		await get_tree().create_timer(0.2).timeout
	await get_tree().create_timer(5.0).timeout
	var w: World = Game.world
	var car: Prop = null
	for pr: Prop in w.props.props.values():
		if Registry.prop(pr.def_id).get("vehicle", false): car = pr; break
	if car == null: print("[x] FAIL no vehicle in the yard"); get_tree().quit(1); return
	var me: PlayerInfo = Game.players[1]
	var start := car.global_position
	w.players.teleport(me, Transform3D(Basis(), start + Vector3(2.5, 0.3, 0)))
	await get_tree().create_timer(1.0).timeout
	var entered := w.vehicles.enter(me, car)
	var peak := 0.0
	for i in 20:
		await get_tree().create_timer(0.1).timeout
		peak = maxf(peak, car.linear_velocity.length())
	var moved := car.global_position.distance_to(start)
	print("[x] entered=", entered, " peak speed ", snappedf(peak, 0.01), " moved ", snappedf(moved, 0.01))
	var ok := entered and peak < 1.5 and moved < 1.0
	w.vehicles.exit(me)
	await get_tree().create_timer(0.5).timeout
	print("[x] ", "PASS" if ok else "FAIL")
	get_tree().quit(0 if ok else 1)

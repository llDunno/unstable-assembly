extends Node
## The Yard's skittles: which prop, bowled by the pumpkin at a given speed, really falls over (the first six barrels only slid: they are as wide as tall).
##   APPDATA=<fresh folder in scratch/> ./gd run -- --host --map=yard --port=34517 --no-save --beacon=false --test=res://tests/p2y_pins.gd [--pins=a,b] [--speeds=12,18] (a gravity gun punt is 18 m/s, the pumpkin is 21 kg)
## Prints one line per prop and speed: how many of the six stood after settling, how many were tipped (up axis more than 45 degrees off) or gone, and the
## furthest one moved. Without --pins it checks the prop the Yard really uses (Yard.PIN) and fails when fewer than 3 of 6 fall at the weakest speed.
var fails := 0
var _ball: Prop = null

func _ready() -> void:
	get_tree().create_timer(100.0).timeout.connect(func() -> void: print("[p2y-pins] FAIL timeout"); get_tree().quit(1))
	if not "scratch" in OS.get_user_data_dir(): print("[p2y-pins] FAIL not an isolated data folder"); get_tree().quit(1); return
	while Game.world == null or Game.world.props == null or Game.me() == null or not Game.me().ready: await get_tree().process_frame
	await get_tree().create_timer(2.0).timeout
	var w: World = Game.world
	var ids: Array = str(Config.args.get("pins", Yard.PIN)).split(",")
	var speeds: Array = str(Config.args.get("speeds", "12,18")).split(",")
	for id: String in ids:
		for sp in speeds:
			var r := await _round(w, id, float(sp))
			print("[p2y-pins] %s at %s m/s: stood %d, fell %d of 6, moved %.1f m" % [id, sp, r[0], r[1], r[2]])
			if not Config.args.has("pins") and sp == speeds[0] and int(r[1]) < 3: fails += 1; print("[p2y-pins] FAIL fewer than 3 of 6 fell")
	print("[p2y-pins] ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	get_tree().quit(1 if fails else 0)

func _round(w: World, id: String, speed: float) -> Array:
	var ball: Prop = _ball
	for p: Prop in w.props.props.values().duplicate():
		if not is_instance_valid(p): continue
		if p.def_id == "halloween_pumpkin_orange" and absf(p.global_position.x - Yard.BOWL_X) < 1.0 and absf(p.global_position.z - (Yard.TOYS_Z + 2.4)) < 3.0: ball = p
		elif absf(p.global_position.x - Yard.BOWL_X) < 2.0 and absf(p.global_position.z - Yard.TOYS_Z + 2.0) < 2.0 and p.global_position.y < Yard.G + 3.0 and p.def_id != "halloween_pumpkin_orange": w.props.remove(p.pid)
	_ball = ball
	var pins: Array[Prop] = []
	for r in 3: for k in r + 1:
		pins.append(w.props.spawn(id, MapUtil.prop_xf(id, Vector3(Yard.BOWL_X + (k - r * 0.5) * 0.82, Yard.G, Yard.TOYS_Z - 0.9 - r * 0.8), 0.0), 1, false))
	var home := Vector3(Yard.BOWL_X, Yard.G, Yard.TOYS_Z + 2.4)
	ball.global_transform = MapUtil.prop_xf(ball.def_id, home, 0.0); ball.linear_velocity = Vector3.ZERO; ball.angular_velocity = Vector3.ZERO
	await get_tree().create_timer(2.0).timeout
	var stood := 0
	var start: Array[Vector3] = []
	for p in pins:
		start.append(p.global_position)
		if p.global_transform.basis.y.y > 0.9: stood += 1
	ball.linear_velocity = Vector3(0, 0, -speed)
	await get_tree().create_timer(3.5).timeout
	var fell := 0; var moved := 0.0
	for i in pins.size():
		var p := pins[i]
		if not is_instance_valid(p) or p.global_transform.basis.y.y < 0.7: fell += 1
		if is_instance_valid(p): moved = maxf(moved, p.global_position.distance_to(start[i]))
	for p in pins: if is_instance_valid(p): w.props.remove(p.pid)
	return [stood, fell, moved]

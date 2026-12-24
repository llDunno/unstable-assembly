extends Node
## TESTER probe (T_spawns): puts the host player on listed points and takes a first-person picture of each.
## ./gd shot 80 -- --host --map=town --mode=traitor --no-save --port=P --tag=x --at="name:x,y,z,yawdeg;name2:..." --test=res://tests/t_spawn_shots.gd
## yawdeg 999 = look at the map centre. PNGs: shot_t_<tag>_<name>.png next to game/. A third-person pass is "name:...,3p".
var w: World
var me: PlayerInfo

func _ready() -> void:
	get_tree().create_timer(75.0).timeout.connect(func() -> void: print("[tshot] TIMEOUT"); get_tree().quit(1))
	_run()

func _snap(tag: String, name: String) -> void:
	await get_tree().create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://../shot_t_%s_%s.png" % [tag, name])
	print("[tshot] saved ", name)

func _run() -> void:
	var until := func(cond: Callable, secs: float) -> void:
		var t := Time.get_ticks_msec()
		while not cond.call() and Time.get_ticks_msec() - t < secs * 1000.0: await get_tree().create_timer(0.1).timeout
	await until.call(func() -> bool: return Game.world != null and Game.players.has(1) and Game.players[1].alive and Game.world.mode != null, 40.0)
	w = Game.world; me = Game.players[1]
	var tag := str(Config.args.get("tag", "x"))
	await get_tree().create_timer(4.0).timeout
	for item: String in str(Config.args.get("at", "")).split(";", false):
		var name := item.get_slice(":", 0)
		var f := item.get_slice(":", 1).split(",")
		var pos := Vector3(float(f[0]), float(f[1]), float(f[2]))
		var yaw := float(f[3]) if f.size() > 3 else 999.0
		var look := Vector3(64, pos.y, 64) - pos
		var rad := atan2(-look.x, -look.z) if yaw == 999.0 else deg_to_rad(yaw)
		w.players.teleport(me, Transform3D(Basis(Vector3.UP, rad), pos))
		await get_tree().create_timer(0.8).timeout
		await _snap(tag, name)
	print("[tshot] done")
	get_tree().quit(0)

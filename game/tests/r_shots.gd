extends Node
## Release screenshots: the host player at its own spawn, turned in steps, one picture per view.
## ./gd shot 80 -- --host --map=arena --mode=fortwars --no-save --port=P --tag=fortwars --rule-scale=0.1 --test=res://tests/r_shots.gd
## PNGs: shot_r_<tag>_<n>.png next to game/.
func _ready() -> void:
	get_tree().create_timer(75.0).timeout.connect(func() -> void: print("[rshot] TIMEOUT"); get_tree().quit(1))
	_run()
func _run() -> void:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < 40000:
		if Game.world != null and Game.players.has(1) and Game.players[1].alive and Game.world.mode != null and Game.world.mode.can_use_weapon(Game.players[1]): break
		await get_tree().create_timer(0.2).timeout
	await get_tree().create_timer(3.0).timeout
	var w := Game.world
	var me: PlayerInfo = Game.players[1]
	var tag := str(Config.args.get("tag", "x"))
	var origin := me.position
	var yaw0 := float(Config.args.get("yaw", 0.0))
	for i in int(Config.args.get("n", 3)):
		w.players.teleport(me, Transform3D(Basis(Vector3.UP, deg_to_rad(yaw0 + i * 120.0)), origin))
		await get_tree().create_timer(1.0).timeout
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://../shot_r_%s_%d.png" % [tag, i])
		print("[rshot] saved ", tag, " ", i)
	get_tree().quit(0)

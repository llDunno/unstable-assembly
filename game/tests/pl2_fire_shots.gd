extends Node
## Picture of a big fire (polish wave 4: the fire slots count against the particle budget). 144 cells burn in front of the player; the view
## prints how many particles the fire runs. Listen host with rendering:
##   APPDATA=<fresh> ./gd shot 90 -- --host --port=P --no-save --no-first-run --map=meadow --mode=sandbox --no-ui --no-vsync --test=res://tests/pl2_fire_shots.gd --out=<prefix>
var out := "pl2fire"

func _ready() -> void:
	out = Config.args.get("out", "pl2fire")
	get_tree().create_timer(85.0).timeout.connect(func() -> void: print("[pl2fs] FAIL timeout"); get_tree().quit(1))
	await get_tree().create_timer(2.0).timeout
	for i in 80:
		if Game.world and Game.world.players.local and Game.world.players.local.alive: break
		await get_tree().create_timer(0.25).timeout
	await get_tree().create_timer(2.5).timeout
	var w := Game.world
	var l := w.players.local
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../deliver"))
	var fwd := -Vector3(sin(l.yaw), 0.0, cos(l.yaw))
	var c0 := Vector3i((l.global_position + fwd * 14.0).floor())
	var on := PackedInt32Array()
	for i in 144:
		var c := c0 + Vector3i(i % 12 - 6, 0, i / 12 - 6)
		c.y = w.voxels.height_at(c.x, c.z)
		on.append_array([c.x, c.y, c.z, 0])
	(w.sim.view.fire as FireView).apply(on, PackedInt32Array())
	var d := (Vector3(c0) + Vector3(0.5, 0.8, 0.5) - l.eye_pos()).normalized()
	l.yaw = atan2(-d.x, -d.z); l.pitch = asin(d.y)
	await get_tree().create_timer(3.5).timeout
	print("[pl2fs] fire particles ", FxPool.ambient_particles(), " (budget cap ", FxPool.cap(), ")")
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../deliver/%s_fire.png" % out)
	get_tree().quit(0)

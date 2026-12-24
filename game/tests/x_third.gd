extends Node
## Third person view of every held item (shots/x_third_<key>.png) and a check of the held value. Run:
## ./gd shot 150 -- --host --port=28353 --no-save --map=yard --mode=sandbox --test=res://tests/x_third.gd
var ui: CanvasLayer
func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://").path_join("../shots"))
	get_tree().create_timer(140.0).timeout.connect(func(): print("[x] TIMEOUT"); get_tree().quit(1))
	for ch in get_parent().get_children(): if ch is CanvasLayer: ui = ch
	_run.call_deferred()

func _run() -> void:
	while Game.me() == null or not Game.me().ready or ui.state != "game": await get_tree().process_frame
	await _wait(2.5)
	var w := Game.world; var c := w.players.local
	w.players.teleport(Game.me(), Transform3D(Basis(), Vector3(64, 16, 86)))
	c.bot = {"yaw": 0.0, "pitch": 0.0}
	c.third = true
	var bad := 0
	var items := ["weapon:blaster", "weapon:shotgun", "weapon:rifle", "weapon:launcher", "weapon:knife", "weapon:bat", "weapon:axe", "tool:physgun", "block:grass"]
	for it: String in items:
		Game.hotbar[0] = it; Game.select(0)
		await _wait(0.8)
		var want := Avatar.held_for_item(it)
		var ok: bool = c.avatar.held == want and (want == 0) == (c.avatar._weapon == null)
		if not ok: bad += 1
		print("[x] %-16s held=%d want=%d weapon_node=%s %s" % [it, c.avatar.held, want, c.avatar._weapon != null, "ok" if ok else "FAIL"])
		c.avatar.shoot()
		await _wait(0.12)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://../shots/x_third_%s.png" % it.get_slice(":", 1))
	# an avatar in its own little world, seen from the front-right
	var vp := SubViewport.new(); vp.size = Vector2i(700, 700); vp.own_world_3d = true; vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var cam := Camera3D.new(); vp.add_child(cam); cam.fov = 40.0
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-40, 30, 0); vp.add_child(sun)
	var env := Environment.new(); env.background_mode = Environment.BG_COLOR; env.background_color = Color(0.55, 0.65, 0.8)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color(0.8, 0.85, 1.0); cam.environment = env
	var av := Avatar.new(); av.show_tag = false; vp.add_child(av); av.set_skin(0)
	cam.position = Vector3(-2.2, 1.5, -2.4); cam.look_at(Vector3(0.0, 1.1, 0.0))
	for k: int in range(1, Avatar.HELD_KEYS.size()):
		av.set_held(k)
		for _i in 6:
			av.update_motion(0.05, Vector3.ZERO, 0.0, 0.0, PMsg.F_ALIVE | PMsg.F_GROUND)
			await get_tree().process_frame
		await get_tree().create_timer(1.2).timeout
		av.update_motion(0.05, Vector3.ZERO, 0.0, 0.0, PMsg.F_ALIVE | PMsg.F_GROUND)
		await get_tree().process_frame
		var bs := av._weapon.global_basis
		print("[x] basis %s x=%s y=%s z=%s" % [Avatar.HELD_KEYS[k], bs.x.snapped(Vector3.ONE * 0.01), bs.y.snapped(Vector3.ONE * 0.01), bs.z.snapped(Vector3.ONE * 0.01)])
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png("res://../shots/x_hand_%s.png" % Avatar.HELD_KEYS[k])
		av.shoot()
		await get_tree().create_timer(0.25).timeout
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png("res://../shots/x_hands_%s.png" % Avatar.HELD_KEYS[k])
	print("[x] ", "PASS" if bad == 0 else "FAIL")
	get_tree().quit(bad)

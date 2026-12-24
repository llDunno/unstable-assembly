extends Node
## Screenshots of the Sandbox ramp editor: ./gd shot 80 -- --host --no-ui --no-save --port=26516 --map=flatgrass --mode=sandbox --test=res://tests/s_lab_shot.gd
func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../shot_s_lab_%s.png" % name)
	print("[shot] saved ", name)

func _ready() -> void:
	get_tree().create_timer(70.0).timeout.connect(func(): print("[test] FAIL shot timeout"); get_tree().quit(1))
	var c: LocalController
	var lab: SurfLab
	while true:
		await get_tree().create_timer(0.4).timeout
		if Game.world == null: continue
		c = Game.world.players.local; lab = Game.world.get_node_or_null("SurfLab")
		if c != null and c.alive and lab != null and lab.tool != null: break
	Game.set_slot(0, "tool:ramp"); Game.select(0)
	await get_tree().create_timer(0.5).timeout
	var o := c.global_position
	var prog := SLab.new_program("Shot course")
	prog.items.append({"t": "start", "p": Vector3(o.x, o.y + 1.5 + 14.0, o.z - 6.0), "yaw": 0.0})
	for i in 4: prog.items.append(SLab.run_item("V", 8.0, 7.0, 13.0, 55.0, 8.0))
	prog.items.append(SLab.run_item("V", 8.0, -14.0, 13.0, 55.0, 8.0)); prog.items.append(SLab.run_item("V", 8.0, -14.0, 13.0, 55.0, 8.0))
	prog.items.append({"t": "cp"})
	prog.items.append({"t": "gap", "len": 4.0})
	for i in 3: prog.items.append(SLab.run_item("R", 7.0, 8.0, 14.0, 58.0, 5.0))
	lab.request(prog)
	await get_tree().create_timer(1.0).timeout
	var look := func(from: Vector3, at: Vector3) -> void:
		Game.world.players.teleport(Game.me(), Transform3D(Basis(), from))
		var d := at - (from + Vector3(0, 1.6, 0))
		c.yaw = atan2(-d.x, -d.z); c.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	await get_tree().create_timer(1.0).timeout
	look.call(o + Vector3(18, 0, 6), o + Vector3(0, 12, -34))
	await get_tree().create_timer(0.8).timeout
	await _snap("editor1")
	look.call(o + Vector3(-16, 0, -40), o + Vector3(2, 11, -12))
	await get_tree().create_timer(0.8).timeout
	await _snap("editor2")
	print("[test] PASS lab shots")
	get_tree().quit(0)

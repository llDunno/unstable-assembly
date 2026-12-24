extends Node
## Screenshots of the Forge: the bench in the world, clay mode, workshop mode with a sketch, a spectator's view, forged props in use.
## ./gd shot 90 --host --port=26230 --no-save --map=flatgrass --test=res://tests/m_shot.gd     (writes shot_m_*.png next to game/)
var w: World
var fg: ForgeManager
var ed: ForgeEditor
var world_cam: Camera3D

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://../shot_m_%s.png" % n)
	print("[m] saved ", n, " ", img.get_size())

func _ready() -> void:
	get_tree().create_timer(85.0).timeout.connect(func(): print("[m] timeout"); get_tree().quit(1))
	await get_tree().process_frame
	await wait(2.0)
	w = Game.world; fg = w.forge
	var me: PlayerInfo = Game.me()
	me.admin = true
	var base: Vector3 = me.position
	print("[m] player at ", base)
	var bench := w.props.spawn("forge_bench", Transform3D(Basis(Vector3.UP, 0.4), base + Vector3(2.2, 0.45, -0.2)), 1, true)
	await wait(0.5)
	fg.sv_open(1, bench.pid)
	await wait(0.5)
	ed = fg.ui.editor
	ed.visible = true
	var mid: int = ed.model_id
	print("[m] editor open: ", ed.visible, " model ", mid)
	# a table of shapes made by the same actions the buttons use
	ed.act_add_primitive("box", Vector3(0, 0.125, 0), Vector3(0.9, 0.25, 0.5))
	ed.act_add_primitive("cylinder", Vector3(-0.25, 0.45, 0), Vector3(0.18, 0.4, 0.18))
	ed.act_add_primitive("cylinder", Vector3(0.25, 0.45, 0), Vector3(0.18, 0.4, 0.18))
	ed.act_add_primitive("sphere", Vector3(0, 0.7, 0), Vector3(0.34, 0.34, 0.34))
	ed.act_add_primitive("cylinder", Vector3(0, 0.125, 0), Vector3(0.22, 0.4, 0.22), "cut")
	ed.act_round(0.02)
	await wait(1.5)
	# the bench from outside
	ed.visible = false; ed.view.set_editing(false)
	if ed.cam: ed.cam.current = false
	world_cam = Camera3D.new(); w.add_child(world_cam); world_cam.current = true; world_cam.fov = 60.0
	world_cam.global_position = bench.global_position + Vector3(-1.2, 1.55, 3.0)
	world_cam.look_at(bench.global_position + Vector3(0, 0.95, 0), Vector3.UP)
	await wait(0.3)
	await snap("bench")
	if Config.args.has("thumb"):
		var timg := get_viewport().get_texture().get_image()
		var sp := world_cam.unproject_position(bench.global_position + Vector3(0, 0.45, 0))
		var half := 190
		var rect := Rect2i(int(sp.x) - half, int(sp.y) - half - 20, half * 2, half * 2)
		var crop := timg.get_region(rect); crop.resize(256, 256, Image.INTERPOLATE_LANCZOS)
		crop.save_webp("res://data/thumbs/forge_bench.webp", true)
		print("[m] thumbnail saved")
	# clay mode
	world_cam.current = false
	ed.visible = true; ed.view.set_editing(true); ed.cam.current = true
	ed.act_frame(); ed.yaw = 0.75; ed.pitch = -0.4; ed.dist *= 1.05; ed._apply_camera()
	ed.act_select(ed.recipe().features[3].id)
	ed.gizmo_tool = "move"
	await wait(0.6)
	await snap("clay")
	# workshop with a sketch
	ed.act_set_mode("workshop")
	var sid := ed.sketcher.new_sketch({"k": "xz", "off": 0.0})
	await wait(0.4)
	var sk := ed.sketcher
	sk.set_tool("rect"); sk.cursor = Vector2(-0.8, -0.5); sk.chain = [Vector2(-0.8, -0.5)]; sk.cursor = Vector2(-0.3, -0.1); sk._two_click(func(a, b): sk._make_rect(a, b)); sk._commit(true)
	sk.sel_ents = [sk.sk.ents.size() - 4]; sk.apply_constraint("distance")
	sk.sel_ents = [sk.sk.ents.size() - 3]; sk.apply_constraint("distance")
	sk.sel_ents = []; sk.sel_pts = [0]; sk.apply_constraint("fixed")
	var ci := ForgeSketch.add_point(sk.sk, 0.55, 0.0)
	ForgeSketch.add_circle(sk.sk, ci, 0.18)
	sk._commit(true)
	await wait(0.8)
	ed.view_along(sk.frame.n); ed.target = Vector3(0, 0, 0); ed.dist = 2.4; ed._apply_camera()
	await wait(0.5)
	await wait(0.3)
	await snap("workshop_sketch")
	print("[m] sketch status ", sk.status.get("dof"), " ", sk.status.get("ok"), " ents ", sk.sk.ents.size(), " pts ", sk.sk.pts, " frame ", sk.frame,)
	sk.finish()
	ed.act_add_feature("extrude", {"sketch": sid, "h": 0.15})
	await wait(1.0)
	ed.yaw = 0.7; ed.pitch = -0.45; ed.dist = 3.0; ed._apply_camera()
	await wait(0.4)
	await snap("workshop_tree")
	# another player watching: a second cursor on the model, seen from outside
	ed.close()
	var other := PlayerInfo.new(); other.id = 77; other.name = "Mika"; other.team = 2; Game.players[77] = other
	ed.cm().cursors[77] = {"pos": Vector3(0.3, 0.2, 0.1), "sel": 0, "t": Time.get_ticks_msec() + 60000}
	world_cam = Camera3D.new(); w.add_child(world_cam); world_cam.current = true; world_cam.fov = 55.0
	world_cam.global_position = bench.global_position + Vector3(0.9, 1.45, 2.0)
	world_cam.look_at(bench.global_position + Vector3(0, 0.85, 0), Vector3.UP)
	await wait(0.5)
	await snap("spectator")
	ed.open(fg, ed.view, mid)
	ed.act_set_mode("clay")
	# make it real, then show forged props in use
	ed.act_make_real("Test piece", false)
	var t0 := Time.get_ticks_msec()
	while fg.defs.is_empty() and Time.get_ticks_msec() - t0 < 20000: await wait(0.2)
	await wait(1.0)
	ed.close()
	world_cam = Camera3D.new(); w.add_child(world_cam); world_cam.current = true; world_cam.fov = 60.0
	var def_id: String = fg.defs.keys()[0] if not fg.defs.is_empty() else ""
	if def_id != "":
		var made: Array[Prop] = []
		for i in 4:
			var p := w.props.spawn(def_id, Transform3D(Basis(Vector3.UP, 0.5 * i), bench.global_position + Vector3(-1.6 + i * 0.8, 0.7 + i * 0.3, 2.2 - i * 0.1)), 1)
			if p: made.append(p)
		if made.size() >= 2: w.constraints.add("weld", made[0].pid, made[1].pid, {}, 1)
	await wait(3.0)
	world_cam.global_position = bench.global_position + Vector3(-0.6, 1.5, 5.2)
	world_cam.look_at(bench.global_position + Vector3(-0.1, 0.5, 2.0), Vector3.UP)
	await wait(0.3)
	await snap("props")
	get_tree().quit(0)

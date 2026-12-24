extends Node
## Close-up pictures for the graphics work, run through ./gd shot:
##   ./gd shot 70 -- --host --port=25701 --no-save --map=<map> --mode=sandbox --test=res://tests/g_shots.gd --out=<prefix> --scene=<guns|fx|chars|night>
## Saves shots/<prefix>_<name>.png next to game/.
var out := "g"
var w: World

func _ready() -> void:
	out = Config.args.get("out", "g")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://").path_join("../shots"))
	get_tree().create_timer(65.0).timeout.connect(func(): print("[g] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _run() -> void:
	await _wait(4.0)
	w = Game.world
	var pm := w.players
	if pm.local == null: print("[g] FAIL no local player"); get_tree().quit(1); return
	var hud := get_tree().root.find_children("*", "CanvasLayer", true, false)
	if Config.args.has("nohud"):
		for h in hud: (h as CanvasLayer).visible = false
	match str(Config.args.get("scene", "guns")):
		"guns": await _guns()
		"fx": await _fx()
		"chars": await _chars()
		"fx2": await _fx2()
		"fx3": await _fx3()
		"beam": await _beam()
		"fire": await _fire()
		"blocks": await _blocks()
		"night": await _night()
		"wall": await _wall()
		"horizon": await _horizon()
		"props": await _props()
		"vehicle": await _vehicle()
	print("[g] PASS")
	get_tree().quit(0)

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../shots/%s_%s.png" % [out, n])

func _guns() -> void:
	for i in 9:
		Game.select(i); await _wait(0.9); await _snap("hotbar%d" % i)

func _fx() -> void:
	var pm := w.players
	var eye: Vector3 = pm.eye(Game.me())
	var fwd: Vector3 = -pm.camera().global_basis.z; fwd.y = 0.0; fwd = fwd.normalized()
	w.props.spawn("proto_barrel_c", Transform3D(Basis(), eye + fwd * 9.0 + Vector3.DOWN * 1.0), 1)
	await _wait(1.0)
	w.combat.explode(eye + fwd * 9.0 + Vector3.DOWN * 0.6, 4.0, 40.0, 1)
	await _wait(0.22); await _snap("expl_a")
	await _wait(0.35); await _snap("expl_b")
	await _wait(1.2); await _snap("expl_c")

func _chars() -> void:
	var pm := w.players
	pm.local.third = true
	var eye: Vector3 = pm.eye(Game.me())
	var yaw0: float = pm.local.yaw
	var fwd := Vector3(-sin(yaw0), 0, -cos(yaw0))
	var side := fwd.cross(Vector3.UP)
	if Registry.has_prop("vehicle_car_taxi"):
		w.props.spawn("vehicle_car_taxi", Transform3D(Basis(Vector3.UP, yaw0 + 2.2), eye + fwd * 6.5 + side * 2.5 + Vector3.UP * 0.5), 1)
	w.props.spawn("dungeon_barrel_large", Transform3D(Basis(), eye + fwd * 3.5 - side * 2.0 + Vector3.UP * 0.5), 1)
	w.props.spawn("proto_barrel_c", Transform3D(Basis(), eye + fwd * 4.5 - side * 3.5 + Vector3.UP * 0.5), 1)
	await _wait(2.5)
	await _snap("third")
	pm.local.yaw += 0.6
	await _wait(0.5)
	await _snap("third2")

func _fx2() -> void:
	var pm := w.players
	var eye: Vector3 = pm.eye(Game.me())
	var fwd: Vector3 = -pm.camera().global_basis.z; fwd.y = 0.0; fwd = fwd.normalized()
	var at := eye + fwd * 10.0 + Vector3.DOWN * 1.6
	Fx.explosion(w, at, 4.0)
	for i in 6:
		await _wait(0.07); await _snap("f%d" % i)

func _mk(at: Vector3, v: int) -> void:
	var p := CPUParticles3D.new()
	var bm := BoxMesh.new(); bm.size = Vector3.ONE * 0.3
	p.mesh = bm; p.amount = 14; p.lifetime = 1.4
	p.direction = Vector3.UP; p.initial_velocity_min = 3.0; p.initial_velocity_max = 5.0
	if v >= 1: p.one_shot = true; p.explosiveness = 1.0
	if v >= 2: p.randomness = 0.6; p.spread = 75.0
	if v >= 3: p.gravity = Vector3(0, -18, 0)
	if v >= 4: p.angle_min = 0; p.angle_max = 360; p.angular_velocity_min = -540; p.angular_velocity_max = 540
	if v >= 5: p.scale_amount_min = 0.5; p.scale_amount_max = 1.5
	w.add_child(p); p.global_position = at; p.emitting = true

func _fx3() -> void:
	var cam := w.players.camera()
	var side := cam.global_basis.x
	var at := cam.global_position - cam.global_basis.z * 6.0 - Vector3(0, 1.5, 0)
	for v in 6: _mk(at + side * (v - 2.5) * 1.2, v)
	for i in 3:
		await _wait(0.12); print("[g] fps ", Engine.get_frames_per_second(), " frame ", Engine.get_frames_drawn()); await _snap("t%d" % i)

func _aim_at(target: Vector3) -> void:
	var l := w.players.local
	var d := target - w.players.eye(Game.me())
	l.yaw = atan2(-d.x, -d.z)
	l.pitch = atan2(d.y, Vector2(d.x, d.z).length())

func _beam() -> void:
	var pm := w.players
	var eye: Vector3 = pm.eye(Game.me())
	var yaw0: float = pm.local.yaw
	var fwd := Vector3(-sin(yaw0), 0, -cos(yaw0))
	var tgt := eye + fwd * 5.0 + Vector3(0, -0.8, 0)
	var box = w.props.spawn("proto_box_a", Transform3D(Basis(), tgt), 1)
	w.props.spawn("dungeon_barrel_large", Transform3D(Basis(), tgt + fwd.cross(Vector3.UP) * 3.0), 1)
	await _wait(1.0)
	Game.select(4); await _wait(0.6)
	_aim_at(tgt)
	Net.to_server(PropNet.TOOL_REQ, ["physgun", "primary", box.pid, box.global_position, Vector3.UP, 1.0])
	for i in 40:
		Net.to_server(PropNet.TOOL_AIM, [fwd, 5.0], Proto.CH_INPUT)
		await _wait(0.033)
	await _snap("beam_a")
	for i in 30:
		var d := fwd.rotated(Vector3.UP, 0.04 * i)
		Net.to_server(PropNet.TOOL_AIM, [d, 4.0], Proto.CH_INPUT)
		await _wait(0.033)
	await _snap("beam_b")
	for i in 12:
		var d := fwd.rotated(Vector3.UP, 1.2 - 0.12 * i)
		Net.to_server(PropNet.TOOL_AIM, [d, 6.0], Proto.CH_INPUT)
		await _wait(0.033)
	await _snap("beam_c")

func _fire() -> void:
	var pm := w.players
	Game.select(8); await _wait(0.8)
	var h := w.handler_for("weapon:blaster")
	for i in 3:
		h.primary(true); h.primary(false)
		await _wait(0.03)
		await _snap("fire%d" % i)
		await _wait(0.35)

func _row(keys: Array, origin: Vector3i, dir: Vector3i, up := 0) -> void:
	for i in keys.size():
		w.voxels.request_block(origin + dir * i + Vector3i(0, up, 0), Registry.block_id(keys[i]))

func _blocks() -> void:
	var pm := w.players
	var cam := pm.camera()
	var yaw0: float = pm.local.yaw
	var f := Vector3(-sin(yaw0), 0, -cos(yaw0))
	var base := Vector3i((pm.eye(Game.me()) + f * 5.0).floor())
	var gy := w.map.surface_y(base.x, base.z)
	var o := Vector3i(base.x, int(gy), base.z)
	var side := Vector3i(roundi(-f.z), 0, roundi(f.x))
	if side == Vector3i.ZERO: side = Vector3i(1, 0, 0)
	_row(["leaves", "glass", "ice", "lamp", "neon_pink", "neon_cyan", "tnt", "metal"], o - side * 4, side)
	_row(["planks", "brick", "stone", "cobble", "sand", "snow", "obsidian", "bounce"], o - side * 4 + Vector3i(0, 0, 0) + Vector3i(roundi(f.x), 0, roundi(f.z)) * -2, side)
	_row(["red", "orange", "yellow", "green", "blue", "purple", "white", "black"], o - side * 4 + Vector3i(roundi(f.x), 0, roundi(f.z)) * -4, side)
	_row(["glass", "glass", "glass"], o - side + Vector3i(0, 1, 0), side * 0, 0)
	await _wait(1.2)
	pm.local.pitch = -0.35
	await _wait(0.4)
	await _snap("blocks")
	var tcam := cam.global_position
	await _snap("blocks2")

func _night() -> void:
	var g := w.get_node("Gfx") as GfxEnv
	g.sun.light_energy = 0.06; g.sun.light_color = Color(0.5, 0.6, 1.0)
	g.env.tonemap_exposure = 1.6
	g.env.ambient_light_energy = 0.12
	g.sky_mat.set_shader_parameter("top_color", Color(0.01, 0.015, 0.05)); g.sky_mat.set_shader_parameter("horizon_color", Color(0.05, 0.07, 0.14))
	g.sky_mat.set_shader_parameter("ground_color", Color(0.02, 0.03, 0.05)); g.sky_mat.set_shader_parameter("cloud_cover", 0.1)
	g.sky_mat.set_shader_parameter("sun_power", 0.0)
	g.env.fog_light_color = Color(0.04, 0.06, 0.1)
	await _blocks()

func _wall() -> void:
	var pm := w.players
	var eye: Vector3 = pm.eye(Game.me())
	var yaw0: float = pm.local.yaw
	var f := Vector3(-sin(yaw0), 0, -cos(yaw0))
	var c := Vector3i((eye + f * 0.75).floor())
	for dy in range(-2, 2):
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var cc := c + Vector3i(dx, dy, dz)
				if Vector3(cc) + Vector3(0.5, 0.5, 0.5) != Vector3.ZERO and (Vector3(cc) + Vector3(0.5, 0.5, 0.5)).distance_to(eye) > 0.6: w.voxels.request_block(cc, Registry.block_id("brick"))
	Game.select(4); await _wait(1.0)
	await _snap("wall_physgun")
	Game.select(8); await _wait(1.0)
	await _snap("wall_blaster")

func _props() -> void:
	var pm := w.players
	var eye: Vector3 = pm.eye(Game.me())
	var yaw0: float = pm.local.yaw
	var fwd := Vector3(-sin(yaw0), 0, -cos(yaw0))
	var side := fwd.cross(Vector3.UP)
	var ids := ["dungeon_barrel_large", "furniture_couch", "proto_barrel_c", "kitchen_fridge_a", "furniture_armchair", "proto_box_a", "dungeon_chest"]
	for i in ids.size():
		if Registry.has_prop(ids[i]): w.props.spawn(ids[i], Transform3D(Basis(Vector3.UP, 0.3 * i), eye + fwd * 5.0 + side * (i - 3) * 1.4 + Vector3.UP * 0.2), 1)
	pm.local.pitch = -0.12
	await _wait(2.5)
	await _snap("props")

func _vehicle() -> void:
	var pm := w.players
	var eye: Vector3 = pm.eye(Game.me())
	var yaw0: float = pm.local.yaw
	var fwd := Vector3(-sin(yaw0), 0, -cos(yaw0))
	var side := fwd.cross(Vector3.UP)
	w.props.spawn("vehicle_car_taxi", Transform3D(Basis(Vector3.UP, yaw0 + 0.7), eye + fwd * 7.0 + side * 1.0 + Vector3.UP * 0.8), 1)
	w.props.spawn("vehicle_car_police", Transform3D(Basis(Vector3.UP, yaw0 - 0.5), eye + fwd * 11.0 - side * 4.0 + Vector3.UP * 0.8), 1)
	pm.local.pitch = -0.1
	await _wait(3.0)
	await _snap("vehicle")

func _horizon() -> void:
	w.players.local.pitch = 0.0
	for q in [2, 1]:
		Config.set_setting("quality", q)
		await _wait(1.0)
		await _snap("hz%d" % q)

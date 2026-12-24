extends Node
## Pictures of the matter layer through ./gd shot (real rendering on an invisible desktop). Scenes: lights (night:
## candles, torches, lamps, a stove), fire (burning props by day), water (a pool, floaters, splashes in a row of frames),
## smash (glass, wood, stone, cloth, metal breaking), hits (bullet impacts per material).
##   ./gd shot 60 -- --host --map=void --port=27220 --no-ui --no-save --test=res://tests/t_shots.gd --scene=lights
## Writes shot_depth_<scene>_<name>.png next to game/.
const T := preload("res://tests/b_util.gd")
var w: World
var cam: Camera3D
var scene := "lights"

func _ready() -> void:
	scene = str(Config.args.get("scene", "lights"))
	get_tree().create_timer(55.0).timeout.connect(func(): print("[shots] timeout"); get_tree().quit(1))
	await get_tree().process_frame
	w = Game.world
	T.add_floor(w)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = Vector2(160, 160)
	var m := StandardMaterial3D.new(); m.albedo_color = Color(0.36, 0.52, 0.3); m.roughness = 0.95
	pm.material = m; mi.mesh = pm
	w.add_child(mi)
	T.player(1, Vector3(0, 0.05, 30)).admin = true
	cam = Camera3D.new(); cam.fov = 62.0; cam.current = true
	w.add_child(cam)
	match scene:
		"lights": await _lights()
		"fire": await _fire()
		"water": await _water()
		"smash": await _smash()
		"hits": await _hits()
	print("[shots] done ", scene)
	get_tree().quit(0)

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func look(from: Vector3, at: Vector3) -> void:
	cam.global_position = from
	cam.look_at(at, Vector3.UP)

func snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../shot_depth_%s_%s.png" % [scene, n])

func sp(id: String, pos: Vector3, yaw := 0.0, frozen := true) -> Prop:
	return w.props.spawn(id, Transform3D(Basis(Vector3.UP, yaw), pos), 1, frozen)

func night() -> void:
	var g := w.get_node("Gfx") as GfxEnv
	g.sun.light_energy = 0.05; g.sun.light_color = Color(0.5, 0.6, 1.0)
	g.env.tonemap_exposure = 1.5
	g.env.ambient_light_energy = 0.1
	g.sky_mat.set_shader_parameter("top_color", Color(0.01, 0.015, 0.05)); g.sky_mat.set_shader_parameter("horizon_color", Color(0.05, 0.07, 0.14))
	g.sky_mat.set_shader_parameter("ground_color", Color(0.02, 0.03, 0.05)); g.sky_mat.set_shader_parameter("cloud_cover", 0.1)
	g.sky_mat.set_shader_parameter("sun_power", 0.0)
	g.env.fog_light_color = Color(0.04, 0.06, 0.1)

func dusk() -> void:
	var g := w.get_node("Gfx") as GfxEnv
	g.sun.light_energy = 0.35; g.sun.light_color = Color(1.0, 0.7, 0.5)
	g.env.ambient_light_energy = 0.3

func _lights() -> void:
	night()
	var m := w.matter
	var row := {"dungeon_candle_lit": -4.2, "dungeon_candle_thin_lit": -3.4, "dungeon_torch_lit": -2.4, "halloween_lantern_standing": -1.2,
		"furniture_lamp_table": 0.0, "halloween_pumpkin_orange_jackolantern": 1.4, "halloween_candle_triple": 2.5, "dungeon_torch_mounted": 3.3}
	for id: String in row:
		var p := sp(id, Vector3(row[id], 0.2 + Registry.prop_size(id).y * 0.5, -2.0))
		if not PropState.fixture(id).is_empty() and PropState.toggles(id): m.event(p, "use", 1)
	var lamp := sp("furniture_lamp_standing", Vector3(5.2, 1.0, -2.5)); m.event(lamp, "use", 1)
	var street := sp("city_streetlight", Vector3(-6.5, 2.6, -3.0)); m.event(street, "use", 1)
	var stove := sp("kitchen_stove_single", Vector3(7.5, 0.4, -2.0)); m.event(stove, "use", 1)
	sp("kitchen_food_ingredient_burger_uncooked", Vector3(7.5, 0.82, -2.0))
	var shelf := sp("dungeon_shelf_small_candles", Vector3(-8.0, 0.4, -2.0)); m.event(shelf, "use", 1)
	await wait(1.2)
	print("[shots] street lit ", m.is_lit(street), " fix ", m.view._fix.size(), " lamp ", m.is_lit(lamp), " stove ", m.is_lit(stove), " lights ", m.view._lights.size())
	for l in m.view._lights: print("[shots] light ", l.global_position, " e ", l.light_energy, " r ", l.omni_range)
	look(Vector3(0.4, 1.5, 3.5), Vector3(0.2, 0.5, -2.0))
	await wait(0.4)
	await snap("row")
	look(Vector3(-3.4, 0.9, 0.6), Vector3(-3.2, 0.45, -2.0))
	await wait(0.2)
	await snap("candles_close")
	look(Vector3(1.0, 1.0, 0.0), Vector3(-1.2, 0.5, -2.0))
	await wait(0.2)
	await snap("torch_close")
	look(Vector3(6.0, 1.3, 1.4), Vector3(7.5, 0.7, -2.0))
	await wait(0.2)
	await snap("stove")
	look(Vector3(-4.0, 2.0, 4.0), Vector3(-6.5, 2.2, -3.0))
	await wait(0.5)
	for l in m.view._lights: print("[shots] light2 ", l.global_position, " e ", l.light_energy, " r ", l.omni_range, " col ", l.light_color)
	var e: Dictionary = m.view._fix[street.pid]
	print("[shots] street entry near ", e.near, " halo ", e.halo, " base ", e.base, " energy ", e.energy, " root ", (e.root as Node3D).global_position, " street ", street.global_position)
	await snap("streetlight")
	look(Vector3(0.0, 2.4, 14.0), Vector3(-0.5, 1.8, -2.0))
	await wait(0.3)
	await snap("wide")
	look(Vector3(4.0, 1.4, 2.2), Vector3(5.2, 1.3, -2.5))
	await wait(0.3)
	await snap("lamp_standing")

func _fire() -> void:
	dusk()
	var m := w.matter
	var cr: Array[Prop] = []
	for i in 5: cr.append(sp("kitchen_crate", Vector3(-3.0 + i * 1.4, 0.3, -4.0), 0.0, false))
	var table := sp("dungeon_table_long", Vector3(-3.0, 0.4, -7.5), 0.0, false)
	var barrel := sp("dungeon_barrel_small", Vector3(2.5, 0.5, -7.5), 0.0, false)
	var chair := sp("furniture_chair_a", Vector3(4.2, 0.5, -7.2), 0.5, false)
	await wait(1.0)
	Config.set_rule("fire", "on")
	m.fire.rng.seed = 4
	m.ignite(cr[0], 1); m.ignite(table, 1); m.ignite(barrel, 1)
	await wait(0.3)
	look(Vector3(0.5, 1.7, 3.0), Vector3(0.0, 0.5, -5.0))
	await wait(1.6)
	await snap("a")
	look(Vector3(-3.0, 1.2, -1.0), Vector3(-3.0, 0.5, -4.0))
	await wait(0.4)
	await snap("close")
	await wait(3.0)
	look(Vector3(0.5, 1.7, 3.0), Vector3(0.0, 0.5, -5.0))
	await snap("later")
	look(Vector3(2.0, 1.5, -3.0), Vector3(3.0, 0.5, -7.5))
	await snap("barrel")
	Config.reset_rule("fire")

func _water() -> void:
	var id := Registry.block_id("water")
	for x in range(-6, 7): for z in range(-14, -2): for y in 2: w.voxels.set_block(Vector3i(x, y, z), id)
	for i in 400:
		if w.voxels.is_idle(): break
		await get_tree().physics_frame
	var sheet := MeshInstance3D.new()   # stand-in for the water surface: the mesher draws no water in the void map
	var wq := QuadMesh.new(); wq.size = Vector2(13, 12); wq.orientation = PlaneMesh.FACE_Y
	var wm := StandardMaterial3D.new(); wm.albedo_color = Color(0.25, 0.5, 0.8, 0.55); wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; wm.roughness = 0.1
	wq.material = wm; sheet.mesh = wq; w.add_child(sheet); sheet.global_position = Vector3(0, 2.0, -8.0)
	var floaters: Array[Prop] = []
	var plan := ["proto_barrel_a", "proto_pallet_small", "dungeon_barrel_small", "kitchen_crate", "furniture_chair_a", "dungeon_bottle_a_green"]
	for i in plan.size(): floaters.append(sp(plan[i], Vector3(-3.5 + i * 1.5, 3.0 + i * 0.4, -8.0), i * 0.7, false))
	var fridge := sp("kitchen_fridge_a", Vector3(1.0, 5.5, -11.0), 0.0, false)
	look(Vector3(0.0, 2.7, 1.2), Vector3(0.0, 1.5, -8.0))
	await wait(0.5)
	await snap("fall")
	for k in 4:
		await wait(0.22)
		await snap("splash%d" % k)
	await wait(4.0)
	await snap("floating")
	look(Vector3(0.0, 3.1, -3.5), Vector3(-1.0, 1.9, -8.0))
	await wait(0.2)
	await snap("floating_close")
	if fridge == null: return

func _smash() -> void:
	var specs := [["dungeon_bottle_a_green", "glass"], ["kitchen_crate", "wood"], ["kitchen_plate", "stone"], ["furniture_rug_oval_a", "cloth"],
		["kitchen_fridge_a", "metal"], ["proto_box_c", "box"]]
	for s: Array in specs:
		var h := Registry.prop_size(s[0]).y
		var p := sp(s[0], Vector3(0, h * 0.5 + 0.05, -3.0), 0.0, false)
		await wait(0.6)
		look(Vector3(0.0, 0.8 + h * 0.3, -3.0 + 1.5 + h), Vector3(0.0, h * 0.45, -3.0))
		await wait(0.1)
		await snap("%s_before" % s[1])
		w.props.damage(p, 5000.0, 1)
		for k in 3:
			await wait(0.07 if k == 0 else 0.16)
			await snap("%s_%d" % [s[1], k])
		await wait(0.9)

func _hits() -> void:
	var specs := [["kitchen_fridge_a", -5.0], ["dungeon_table_long", -2.5], ["kitchen_plate", 0.0], ["furniture_couch_a", 2.5], ["dungeon_bottle_a_green", 5.0]]
	look(Vector3(0.0, 1.6, 3.0), Vector3(0.0, 0.8, -4.0))
	for s: Array in specs:
		var id: String = s[0]
		if not Registry.has_prop(id): id = "proto_box_c"
		sp(id, Vector3(s[1], 0.1 + Registry.prop_size(id).y * 0.5, -4.0))
	var blocks := {"stone": -3.8, "dirt": -1.2, "planks": 1.3}
	for k: String in blocks: for y in 3: w.voxels.set_block(Vector3i(int(floor(float(blocks[k]))) + 20, y, -10), Registry.block_id(k))
	await wait(1.0)
	for s: Array in specs:
		var from := cam.global_position
		var h := w.aim(from, Vector3(s[1], 0.7, -4.0) - from, 30.0)
		if not h.is_empty(): MatterFx.impact(w, h.pos, h.normal)
		else: print("[shots] miss ", s[0])
	for k in blocks:
		var from := cam.global_position
		var h := w.aim(from, Vector3(float(blocks[k]) + 20.5, 1.0, -9.5) - from, 40.0)
		if not h.is_empty(): MatterFx.impact(w, h.pos, h.normal)
	await wait(0.18)
	await snap("a")
	await wait(0.2)
	await snap("b")

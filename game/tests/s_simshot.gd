extends Node
## Screenshots of the simulation on a flat map. --scene=water | fire | sand | all. PNGs land in <work>/shots/s_<scene>_<n>.png.
## ./gd shot 90 -- --no-ui --host --no-save --port=27110 --map=flatgrass --scene=water --test=res://tests/s_simshot.gd
var _cam: Camera3D
var _dir := ""
var w: World
var v: VoxelWorld
var sim: CellSim
const G := 16   ## flatgrass ground: blocks up to y = 15, you stand at y = 16

func _ready() -> void:
	get_tree().create_timer(85.0).timeout.connect(func() -> void: print("[s_simshot] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _snap(name_: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	_cam.get_viewport().get_texture().get_image().save_png("%s/s_%s.png" % [_dir, name_])
	print("[s_simshot] ", name_)

func _look(pos: Vector3, at: Vector3, fov := 70.0) -> void:
	_cam.fov = fov; _cam.position = pos; _cam.look_at(at)

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _run() -> void:
	while Game.world == null: await get_tree().process_frame
	w = Game.world; v = w.voxels; sim = w.sim
	var t0 := Time.get_ticks_msec()
	while not v.is_idle() or Time.get_ticks_msec() - t0 < 2500: await get_tree().process_frame
	_cam = Camera3D.new(); _cam.far = 400; w.add_child(_cam); _cam.current = true
	_dir = ProjectSettings.globalize_path("res://../shots")
	DirAccess.make_dir_recursive_absolute(_dir)
	var scene: String = Config.args.get("scene", "all")
	if scene in ["water", "all"]: await _water()
	if scene in ["fire", "all"]: await _fire()
	if scene in ["sand", "all"]: await _sand()
	if scene == "meadow": await _meadow()
	print("[s_simshot] PASS")
	get_tree().quit(0)

func _b(n: String) -> int: return Registry.block_id(n)

func _box(lo: Vector3i, hi: Vector3i, id: int) -> void:
	for x in range(lo.x, hi.x + 1): for y in range(lo.y, hi.y + 1): for z in range(lo.z, hi.z + 1): v.set_block(Vector3i(x, y, z), id)

func _water() -> void:
	# a basin with a sand beach, a stone step with a waterfall, a plank jetty
	_box(Vector3i(50, G - 3, 50), Vector3i(66, G - 1, 66), _b("sand"))
	_box(Vector3i(52, G - 3, 52), Vector3i(64, G - 1, 64), 0)
	_box(Vector3i(52, G - 4, 52), Vector3i(64, G - 4, 64), _b("sand"))
	_box(Vector3i(54, G - 3, 54), Vector3i(62, G - 3, 62), _b("sand"))
	_box(Vector3i(56, G - 3, 56), Vector3i(60, G - 3, 60), _b("gravel"))
	_box(Vector3i(40, G, 56), Vector3i(44, G + 3, 60), _b("stone"))
	_box(Vector3i(46, G - 1, 58), Vector3i(50, G - 1, 58), _b("stone"))
	_box(Vector3i(48, G - 1, 56), Vector3i(66, G - 1, 56), 0)
	for x in range(53, 64): _box(Vector3i(x, G - 3, 53), Vector3i(x, G - 3, 53), _b("planks"))
	for x in range(41, 52): for z in range(52, 65): v.set_block(Vector3i(x, G - 1, z), _b("grass")) if false else null
	# map water: the pond is part of the map, written before anything wakes
	for x in range(52, 65): for z in range(52, 65):
		var d := Vector2(x - 58, z - 58).length()
		if d < 6.6:
			var floor_y := G - 4 if d < 3.0 else (G - 3 if d < 5.0 else G - 2)
			v.set_block(Vector3i(x, floor_y, z), _b("sand"))
			for y in range(floor_y + 1, G - 1): v.set_block(Vector3i(x, y, z), _b("water"))
	for i in 8: await get_tree().process_frame
	# a source on a step spills a stream over the edge and into the pond
	sim.pour(Vector3i(44, G + 4, 58), 0)
	await _wait(6.0)
	_look(Vector3(46, G + 3.2, 44), Vector3(58, G - 2, 58))
	await _snap("water_1")
	_look(Vector3(70, G + 2.0, 70), Vector3(58, G - 2, 57), 62)
	await _snap("water_2")
	_look(Vector3(58, G + 1.2, 49.5), Vector3(58, G - 2.2, 60), 75)
	await _snap("water_3")
	_look(Vector3(58.5, G - 1.35, 56.5), Vector3(58.5, G - 1.8, 63.0), 80)
	await _snap("water_under")

func _fire() -> void:
	# a plank floor with a wall, a stack of planks, two trees; the fire starts at the stack
	_box(Vector3i(68, G - 1, 66), Vector3i(86, G - 1, 84), _b("grass"))
	_box(Vector3i(70, G, 70), Vector3i(80, G, 80), _b("planks"))
	_box(Vector3i(70, G + 1, 70), Vector3i(80, G + 2, 70), _b("planks"))
	_box(Vector3i(73, G + 1, 73), Vector3i(75, G + 2, 74), _b("planks"))
	_box(Vector3i(77, G + 1, 77), Vector3i(77, G + 1, 77), _b("log"))
	_box(Vector3i(83, G, 72), Vector3i(83, G + 4, 72), _b("log"))
	_box(Vector3i(82, G + 4, 71), Vector3i(84, G + 6, 73), _b("leaves"))
	_box(Vector3i(83, G, 78), Vector3i(83, G + 3, 78), _b("log"))
	_box(Vector3i(82, G + 3, 77), Vector3i(84, G + 5, 79), _b("leaves"))
	_look(Vector3(64, G + 5, 62), Vector3(76, G + 1, 75))
	await _snap("fire_0")
	sim.ignite(Vector3i(74, G + 1, 73), 0)
	await _wait(4.0)
	_look(Vector3(64, G + 5, 62), Vector3(76, G + 1, 75))
	await _snap("fire_1")
	await _wait(4.0)
	_look(Vector3(70.5, G + 2.4, 78), Vector3(74.2, G + 1.8, 73.5), 60)
	await _snap("fire_2")
	await _wait(5.0)
	_look(Vector3(66, G + 4, 76), Vector3(75, G + 1.5, 74), 70)
	await _snap("fire_3")
	await _wait(5.0)
	_look(Vector3(64, G + 6, 70), Vector3(76, G + 1, 75), 75)
	await _snap("fire_4")
	sim.fire.extinguish_all()

func _sand() -> void:
	_box(Vector3i(90, G - 1, 90), Vector3i(100, G - 1, 100), _b("stone"))
	_box(Vector3i(94, G, 94), Vector3i(96, G + 1, 96), _b("stone"))
	_box(Vector3i(94, G + 2, 94), Vector3i(96, G + 9, 96), _b("sand"))
	_box(Vector3i(92, G, 94), Vector3i(92, G + 5, 96), _b("gravel"))
	_look(Vector3(88, G + 5, 88), Vector3(95, G + 5, 95), 68)
	await _snap("sand_0")
	_box(Vector3i(94, G, 94), Vector3i(96, G + 1, 96), 0)
	await _wait(0.9)
	await _snap("sand_1")
	await _wait(0.5)
	await _snap("sand_2")
	await _wait(2.5)
	await _snap("sand_3")

func _meadow() -> void:
	await _wait(2.0)
	_look(Vector3(82, 21.0, 74), Vector3(94, 15.5, 90), 70)
	await _snap("meadow_1")
	_look(Vector3(86, 18.2, 82), Vector3(97, 16.7, 93), 75)
	await _snap("meadow_2")
	_look(Vector3(108, 24, 108), Vector3(94, 15, 90), 60)
	await _snap("meadow_3")
	_look(Vector3(94.5, 15.7, 86.5), Vector3(94.5, 14.8, 94), 80)
	await _snap("meadow_under")

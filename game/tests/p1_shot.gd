extends Node
## Pictures of electricity on a flat map: a live fence with a pool, lamps, a Probe; the same at a brown-out; a tripped net; a player
## in live water. PNGs land in <work>/shots/p1_<name>.png.
## ./gd shot 90 -- --no-ui --host --no-save --port=32520 --map=flatgrass --test=res://tests/p1_shot.gd
var _cam: Camera3D
var _dir := ""
var w: World
var v: VoxelWorld
var sim: CellSim
const G := 16

func _ready() -> void:
	get_tree().create_timer(85.0).timeout.connect(func() -> void: print("[p1_shot] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _snap(name_: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	_cam.get_viewport().get_texture().get_image().save_png("%s/p1_%s.png" % [_dir, name_])
	print("[p1_shot] ", name_)

func _look(pos: Vector3, at: Vector3, fov := 70.0) -> void:
	_cam.fov = fov; _cam.position = pos; _cam.look_at(at)

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _b(n: String) -> int: return Registry.block_id(n)

func _box(lo: Vector3i, hi: Vector3i, id: int) -> void:
	for x in range(lo.x, hi.x + 1): for y in range(lo.y, hi.y + 1): for z in range(lo.z, hi.z + 1): v.set_block(Vector3i(x, y, z), id)

func _spawn(def: String, pos: Vector3, yaw := 0.0) -> Prop:
	return w.props.spawn(def, Transform3D(Basis(Vector3.UP, yaw), pos), 1, true)

func _run() -> void:
	while Game.world == null: await get_tree().process_frame
	w = Game.world; v = w.voxels; sim = w.sim
	var t0 := Time.get_ticks_msec()
	while not v.is_idle() or Time.get_ticks_msec() - t0 < 2500: await get_tree().process_frame
	_cam = Camera3D.new(); _cam.far = 400; w.add_child(_cam); _cam.current = true
	_dir = ProjectSettings.globalize_path("res://../shots")
	DirAccess.make_dir_recursive_absolute(_dir)
	Config.set_rule("electric", "on")
	Config.args["sandbox_damage"] = true
	# a stone yard, a metal fence two blocks high, a pool against it, lamps on top, a Spark at one end and a Probe
	const Z := 84   # the fence row (the records board of the map stands further south)
	_box(Vector3i(58, G - 1, Z - 6), Vector3i(84, G - 1, Z + 8), _b("stone"))
	_box(Vector3i(60, G, Z), Vector3i(78, G + 1, Z), _b("metal"))
	for x in range(64, 73): v.set_block(Vector3i(x, G, Z + 3), _b("stone"))
	_box(Vector3i(64, G, Z + 1), Vector3i(64, G, Z + 2), _b("stone")); _box(Vector3i(72, G, Z + 1), Vector3i(72, G, Z + 2), _b("stone"))
	_box(Vector3i(65, G, Z + 2), Vector3i(71, G, Z + 2), _b("stone"))
	for x in range(65, 72): v.set_block(Vector3i(x, G, Z + 1), _b("water"))
	var spark := _spawn("gadget_spark", Vector3(60.5, G + 2.31, Z + 0.5))
	var probe := _spawn("gadget_probe", Vector3(78.5, G + 2.26, Z + 0.5), PI)
	var lamps: Array[Prop] = []
	for x in [66.5, 70.5, 74.5]: lamps.append(_spawn("furniture_lamp_standing", Vector3(x, G + 2.945, Z + 0.5)))
	lamps.append(_spawn("city_streetlight", Vector3(76.5, G + 2.0 + 2.4, Z + 0.5)))
	for i in 10: await get_tree().process_frame
	await _wait(2.0)
	var fence_view := [Vector3(66, G + 3.4, Z - 10), Vector3(69, G + 1.0, Z + 0.5)]
	var probe_view := [Vector3(82, G + 3.5, Z - 5.5), Vector3(76, G + 2.8, Z + 0.5)]
	_look(fence_view[0], fence_view[1], 70)
	await _snap("fence_live")
	_look(Vector3(67, G + 5.2, Z + 9), Vector3(68.5, G + 0.2, Z + 1.2), 60)
	await _snap("fence_water")
	_look(probe_view[0], probe_view[1], 55)
	await _snap("probe_close")
	# a brown-out: the probe asks for twice the supply
	sim.electric.set_demand(probe.pid, 600.0)
	await _wait(1.5)
	_look(fence_view[0], fence_view[1], 70)
	await _snap("brown_out")
	_look(probe_view[0], probe_view[1], 55)
	await _snap("probe_brown")
	sim.electric.set_demand(probe.pid, 0.0)
	# a player stands in the live pool
	var me: PlayerInfo = Game.players.get(1)
	if me != null:
		me.ready = true; me.alive = true; me.health = 100
		me.position = Vector3(68.5, G, Z + 1.5)
		await _wait(1.0)
		_look(Vector3(66, G + 4.0, Z + 8), Vector3(68.5, G + 0.8, Z + 1.4), 60)
		await _snap("shock")
		print("[p1_shot] health ", me.health)
		me.position = Vector3(40, G, 40)
	# a net that trips: the Spark is set to trip when water touches it, and the pool does
	w.logic.gadgets[spark.pid].cfg["safe"] = 1.0
	await _wait(1.5)
	_look(probe_view[0], probe_view[1], 55)
	await _snap("tripped")
	print("[p1_shot] PASS")
	get_tree().quit(0)

extends Node
## Pictures of the depth wave 2 world items on a flat map: --scene=smoke | lights | climb | text | crater | bush | all. PNGs land in <work>/shots/g1_<name>.png.
## ./gd shot 90 -- --no-ui --host --no-save --port=32913 --map=flatgrass --scene=smoke --test=res://tests/g1_shots.gd
const T := preload("res://tests/b_util.gd")
const U := preload("res://tests/u_util.gd")
const G := 16
var _cam: Camera3D
var _dir := ""
var w: World
var v: VoxelWorld
var me: PlayerInfo
var lc: LocalController

func _ready() -> void:
	get_tree().create_timer(85.0).timeout.connect(func() -> void: print("[g1_shots] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _snap(name_: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	_cam.get_viewport().get_texture().get_image().save_png("%s/g1_%s.png" % [_dir, name_])
	print("[g1_shots] ", name_)

func _look(pos: Vector3, at: Vector3, fov := 70.0) -> void:
	_cam.fov = fov; _cam.global_position = pos; _cam.look_at(at)

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _b(n: String) -> int: return Registry.block_id(n)

func _box(lo: Vector3i, hi: Vector3i, id: int) -> void:
	for x in range(lo.x, hi.x + 1): for y in range(lo.y, hi.y + 1): for z in range(lo.z, hi.z + 1): v.set_block(Vector3i(x, y, z), id)

func _run() -> void:
	while Game.world == null: await get_tree().process_frame
	w = Game.world; v = w.voxels
	var t0 := Time.get_ticks_msec()
	while not v.is_idle() or Time.get_ticks_msec() - t0 < 2500: await get_tree().process_frame
	me = T.player(1, Vector3(64.5, G, 90.5)); lc = w.players.local
	_cam = Camera3D.new(); _cam.far = 400; w.add_child(_cam); _cam.current = true
	_dir = ProjectSettings.globalize_path("res://../shots")
	DirAccess.make_dir_recursive_absolute(_dir)
	var scene: String = Config.args.get("scene", "all")
	if scene in ["smoke", "all"]: await _smoke()
	if scene in ["lights", "all"]: await _lights()
	if scene in ["climb", "all"]: await _climb()
	if scene in ["text", "all"]: await _text()
	if scene in ["crater", "all"]: await _crater()
	if scene in ["bush", "all"]: await _bush()
	print("[g1_shots] PASS")
	get_tree().quit(0)

func _place_me(pos: Vector3, yaw := 0.0) -> void:
	me.position = pos; w.players.server_player(1).reset_motion(pos)
	lc.place(pos, yaw, lc.corr_echo)

func _smoke() -> void:
	var o := Vector3i(20, G, 60)
	_box(o, o + Vector3i(10, 3, 10), _b("brick"))
	_box(o + Vector3i(1, 0, 1), o + Vector3i(9, 2, 9), 0)
	_box(o + Vector3i(0, 3, 0), o + Vector3i(10, 3, 10), _b("concrete"))     # the ceiling
	_box(o + Vector3i(1, 0, 1), o + Vector3i(9, 0, 9), _b("stone"))
	_box(o + Vector3i(2, 1, 6), o + Vector3i(7, 2, 8), _b("planks"))                # something to burn
	_box(o + Vector3i(1, 0, 0), o + Vector3i(9, 2, 0), 0)                  # the front is open like a dollhouse
	_box(o + Vector3i(7, 3, 7), o + Vector3i(8, 3, 8), 0)                  # a hole in the ceiling
	_place_me(Vector3(o.x + 4.5, G, o.z - 6.0), 0.0)
	await _wait(1.0)
	w.sim.ignite(o + Vector3i(4, 2, 7), 0)
	w.sim.ignite(o + Vector3i(3, 1, 6), 0)
	w.sim.ignite(o + Vector3i(6, 2, 7), 0)
	for i in 3: await _wait(2.0)
	_look(Vector3(o.x + 5.0, G + 1.3, o.z + 0.6), Vector3(o.x + 5.0, G + 2.0, o.z + 9.0), 78.0)
	await _wait(6.0)
	await _snap("smoke_room")
	_look(Vector3(o.x + 14.0, G + 2.0, o.z - 6.0), Vector3(o.x + 5.0, G + 2.0, o.z + 5.0), 62.0)
	await _wait(0.5)
	await _snap("smoke_side")
	w.sim.fire.extinguish_all()

func _lights() -> void:
	for env: WorldEnvironment in get_tree().root.find_children("*", "WorldEnvironment", true, false):
		env.environment.ambient_light_energy = 0.25
		env.environment.background_energy_multiplier = 0.06
		env.environment.tonemap_exposure = 1.0
		env.environment.fog_enabled = false
		env.environment.sdfgi_enabled = false
	for sun: DirectionalLight3D in get_tree().root.find_children("*", "DirectionalLight3D", true, false): sun.light_energy = 0.04
	var car := U.prop(w, "vehicle_car_sedan", Vector3(104, G + 0.9, 100), 0.0, false)   # +Z is the front, so it faces +Z
	var car2 := U.prop(w, "vehicle_car_taxi", Vector3(108, G + 0.9, 104), PI * 0.8, false)
	await _wait(1.0)
	_place_me(Vector3(102.4, G, 100.0), 0.0)
	w.vehicles.enter(me, car, 0)
	await _wait(0.3)
	w.ping.headlights.request(true)
	w.ping.headlights._put(car2.pid, true); Net.broadcast(Headlights.STATE, [car2.pid, true, w.session])
	await _wait(1.5)
	_look(Vector3(100.0, G + 2.4, 92.0), Vector3(105.0, G + 0.5, 104.0), 70.0)
	await _snap("lights_front")
	_look(Vector3(104.0, G + 1.6, 93.0), Vector3(104.0, G + 0.8, 100.0), 55.0)
	await _snap("lights_rear")
	w.vehicles.exit(me)
	await _wait(0.3)

func _climb() -> void:
	_box(Vector3i(40, G, 40), Vector3i(43, G + 4, 43), _b("stone"))
	_box(Vector3i(39, G, 41), Vector3i(39, G + 4, 41), _b("ladder"))
	_box(Vector3i(46, G, 41), Vector3i(49, G + 1, 43), _b("stone"))
	_box(Vector3i(46, G + 2, 41), Vector3i(49, G + 2, 43), _b("stone"))
	_place_me(Vector3(39.5, G, 41.5), -PI * 0.5)
	lc.third = true
	lc.bot = {"yaw": -PI * 0.5, "pitch": 0.0, "move": Vector2(0, -1)}
	await _wait(0.9)
	_cam.global_position = lc.global_position + Vector3(-3.4, 0.9, 1.2); _cam.look_at(lc.global_position + Vector3(0, 0.9, 0))
	await _snap("climb_ladder")
	await _wait(2.5)
	lc.bot = {"yaw": -PI * 0.5, "pitch": 0.0}
	_place_me(Vector3(45.4, G, 42.5), -PI * 0.5)
	await _wait(0.4)
	lc.bot = {"yaw": -PI * 0.5, "pitch": 0.0, "jump": true}
	await _wait(0.22)
	_cam.global_position = lc.global_position + Vector3(-0.6, 0.7, 3.4); _cam.look_at(lc.global_position + Vector3(0.6, 0.9, 0))
	await _snap("climb_mantle")
	lc.bot = {"yaw": -PI * 0.5, "pitch": 0.0}
	lc.third = false

func _text() -> void:
	var stone := U.prop(w, "halloween_gravestone", Vector3(30, G + 0.6, 30), PI, true)
	var plaque := U.prop(w, "halloween_plaque", Vector3(33, G + 0.15, 30), 0.0, true)
	U.prop(w, "furniture_book_set", Vector3(31.5, G + 0.2, 28), 0.5, true)
	w.verbs.text.set_text(stone.pid, "Here lies Bob. He tried the fire.")
	w.verbs.text.set_text(plaque.pid, "Built by the Yard crew, 2026")
	await _wait(1.0)
	_look(Vector3(30, G + 1.5, 25.5), Vector3(31.5, G + 0.6, 30.0), 60.0)
	await _snap("text_stone")
	_place_me(Vector3(31.5, G, 27.0), PI)
	me.yaw = PI
	await _wait(0.5)
	w.verbs.text.panel.show_text(stone.pid, "Here lies Bob. He tried the fire.", true, 120, "Gravestone")
	await _wait(0.5)
	_look(Vector3(30, G + 1.5, 25.5), Vector3(31.5, G + 0.6, 30.0), 60.0)
	await _snap("text_panel")
	w.verbs.text.panel.close()

func _crater() -> void:
	var o := Vector3i(80, G, 40)
	for i in 4:
		var id := _b(["dirt", "stone", "concrete", "obsidian"][i])
		_box(o + Vector3i(i * 12, 0, 0), o + Vector3i(i * 12 + 8, 8, 8), id)
	await _wait(1.0)
	for i in 4: w.combat.explode(Vector3(o.x + i * 12 + 4.5, G + 4.5, o.z + 0.2), 6.0, 90.0, 0)
	await _wait(1.5)
	_look(Vector3(o.x + 22, G + 9, o.z - 22), Vector3(o.x + 22, G + 3, o.z + 4), 62.0)
	await _snap("crater_row")

func _bush() -> void:
	U.prop(w, "city_bush", Vector3(50.5, G + 0.95, 70.5), 0.0, true)
	U.prop(w, "city_bush", Vector3(52.5, G + 0.95, 70.5), 0.3, true)
	await _wait(0.6)
	_place_me(Vector3(47.5, G, 70.5), -PI * 0.5)
	lc.third = true
	lc.bot = {"yaw": -PI * 0.5, "pitch": 0.0, "move": Vector2(0, -1)}
	await _wait(0.66)
	_cam.global_position = Vector3(50.5, G + 1.7, 74.0); _cam.look_at(Vector3(50.5, G + 1.0, 70.5))
	await _snap("bush_through")
	lc.bot = {"yaw": -PI * 0.5, "pitch": 0.0}
	lc.third = false

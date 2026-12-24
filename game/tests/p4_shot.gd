extends Node
## Pictures of falling debris on flatgrass: a brick and glass tower is cut at its foot (before, creaking, falling, landed),
## and an exploded bridge. PNGs land in <work>/shots/p4_<name>.png.
## ./gd shot 80 -- --no-ui --host --no-save --port=32653 --map=flatgrass --test=res://tests/p4_shot.gd
var _cam: Camera3D
var _dir := ""
var w: World
var v: VoxelWorld
const G := 16   ## flatgrass ground: blocks up to y = 15

func _ready() -> void:
	get_tree().create_timer(75.0).timeout.connect(func() -> void: print("[p4_shot] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _snap(name_: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	_cam.get_viewport().get_texture().get_image().save_png("%s/p4_%s.png" % [_dir, name_])
	print("[p4_shot] ", name_)

func _look(pos: Vector3, at: Vector3, fov := 65.0) -> void:
	_cam.fov = fov; _cam.position = pos; _cam.look_at(at)

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout
func _b(n: String) -> int: return Registry.block_id(n)

func _box(lo: Vector3i, hi: Vector3i, id: int) -> void:
	for x in range(lo.x, hi.x + 1): for y in range(lo.y, hi.y + 1): for z in range(lo.z, hi.z + 1): v.set_block(Vector3i(x, y, z), id)

func _run() -> void:
	while Game.world == null: await get_tree().process_frame
	w = Game.world; v = w.voxels
	var t0 := Time.get_ticks_msec()
	while not v.is_idle() or Time.get_ticks_msec() - t0 < 2500: await get_tree().process_frame
	_cam = Camera3D.new(); _cam.far = 400; w.add_child(_cam); _cam.current = true
	_dir = ProjectSettings.globalize_path("res://../shots")
	DirAccess.make_dir_recursive_absolute(_dir)
	Config.set_rule("debris", "on")
	# a tower: stone foot, brick walls, glass windows, wooden roof
	_box(Vector3i(50, G, 50), Vector3i(55, G + 11, 55), _b("brick"))
	_box(Vector3i(51, G + 1, 51), Vector3i(54, G + 10, 54), 0)
	for y in [G + 3, G + 4, G + 7, G + 8]:
		for x in [52, 53]: v.set_block(Vector3i(x, y, 50), _b("glass")); v.set_block(Vector3i(x, y, 55), _b("glass"))
	_box(Vector3i(50, G + 12, 50), Vector3i(55, G + 12, 55), _b("planks"))
	_box(Vector3i(50, G, 50), Vector3i(55, G, 55), _b("stone"))
	await _wait(0.5)
	_look(Vector3(66, G + 8, 74), Vector3(52.5, G + 5, 52.5))
	await _snap("tower_standing")
	_box(Vector3i(50, G, 50), Vector3i(55, G + 3, 55), 0)    # the lower floors go
	await _wait(0.3)
	await _snap("tower_creak")
	await _wait(0.6)
	await _snap("tower_falling")
	await _wait(0.35)
	await _snap("tower_falling2")
	await _wait(5.0)
	await _snap("tower_landed")
	print("[p4_shot] bodies %d  stats %s" % [w.debris.bodies.size(), str(w.debris.stats)])
	# a bridge shot out in the middle
	_box(Vector3i(70, G, 60), Vector3i(70, G + 6, 62), _b("stone"))
	_box(Vector3i(90, G, 60), Vector3i(90, G + 6, 62), _b("stone"))
	_box(Vector3i(71, G + 6, 60), Vector3i(89, G + 6, 62), _b("planks"))
	await _wait(0.5)
	_look(Vector3(80, G + 9, 80), Vector3(80, G + 5, 61))
	await _snap("bridge_standing")
	_box(Vector3i(70, G, 60), Vector3i(70, G + 5, 62), 0)    # both pillars are shot away
	_box(Vector3i(90, G, 60), Vector3i(90, G + 5, 62), 0)
	await _wait(0.3)
	await _snap("bridge_cut")
	await _wait(0.9)
	await _snap("bridge_falling")
	await _wait(6.0)
	await _snap("bridge_landed")
	print("[p4_shot] bodies %d  stats %s" % [w.debris.bodies.size(), str(w.debris.stats)])
	print("[p4_shot] PASS")
	get_tree().quit(0)

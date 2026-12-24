extends Node
## Team V6: pictures of the moving pieces. ./gd shot 60 -- --host --no-ui --no-save --port=33768 --map=surf_clockwork --mode=slipstream --test=res://tests/v6_kin_shot.gd --prefix=shot_kin
## Camera at the first moving piece of stage 1, taken with the piece in place (clock 0) and out of place (half a cycle later), then a view of a Metronome door.
var _prefix := ""

func _ready() -> void:
	_prefix = str(Config.args.get("prefix", "shot_kin"))
	get_tree().create_timer(50.0).timeout.connect(func() -> void: print("[test] FAIL shot timeout"); get_tree().quit(1))
	_run()

func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../%s_%s.png" % [_prefix, name])
	print("[shot] saved ", name)

func _run() -> void:
	await get_tree().create_timer(3.0).timeout
	var m = Game.world.mode
	var course: SCourse = m.course
	var cam := Camera3D.new(); cam.far = 600.0; cam.fov = 65.0
	Game.world.add_child(cam)
	var first: Dictionary = {}
	for pc: Dictionary in course.stages[0].pieces: if pc.has("mv"): first = pc; break
	var pts := SMover.points_of(first)
	var ctr := Vector3.ZERO
	for v in pts: ctr += v
	ctr /= pts.size()
	var back := Vector3(0, 0, 1)
	cam.look_at_from_position(ctr + Vector3(9, 7, 14), ctr, Vector3.UP); cam.current = true
	var kv: SKineticView = Game.world.decor.find_child("Kinetic0", true, false)
	kv.set_physics_process(false)
	for st in [["a_in_place", 0], ["b_half_open", 150], ["c_open", 0]]:
		var mv: Dictionary = first.mv
		var t: int = int(st[1])
		if st[0] == "b_half_open": t = int(mv.hold) + (int(mv.per) / 2 - int(mv.hold)) / 2 + (int(mv.per) - int(mv.ph)) % int(mv.per)
		elif st[0] == "c_open": t = int(mv.per) / 2 + 5 + (int(mv.per) - int(mv.ph)) % int(mv.per)
		else: t = (int(mv.per) - int(mv.ph)) % int(mv.per)
		kv._place(t)
		await get_tree().create_timer(0.4).timeout
		await _snap(st[0])
	get_tree().quit(0)

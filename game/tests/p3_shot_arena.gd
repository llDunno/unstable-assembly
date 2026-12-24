extends Node
## Pictures of the robot arena: the empty hall, a garage with a machine, a fight in progress. Writes shot_p3_robot_*.png in the work folder.
## ./gd shot 120 -- --no-ui --host --no-save --port=32613 --map=robot_arena --test=res://tests/p3_shot_arena.gd [--pair=hunter,rammer]
var w: World
var cam: Camera3D
var m: RobotMatch

func _ready() -> void:
	await get_tree().create_timer(2.0).timeout
	w = Game.world
	cam = Camera3D.new(); cam.fov = 60.0; cam.current = true
	w.add_child(cam)
	await _scene()
	get_tree().quit(0)

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func snap(name_: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../shot_%s.png" % name_)

func look(from: Vector3, at: Vector3) -> void:
	cam.global_position = from
	cam.look_at(at, Vector3.UP)

func _entry(id: String) -> Dictionary:
	var bp := RobotExamples.blueprint(id, RobotArena.CX, RobotArena.CZ)
	var info := RobotRules.inspect(bp)
	return {"name": RobotExamples.NAMES[id], "bp": bp, "mass": info.mass, "owner_name": "House", "id": 1}

func _scene() -> void:
	var cx := RobotArena.CX; var cz := RobotArena.CZ; var g := float(RobotArena.G)
	look(Vector3(cx, g + 14.0, cz + 30.0), Vector3(cx, g, cz))
	await snap("p3_robot_hall")
	look(Vector3(cx + 3.0, g + 9.0, cz + 15.0), Vector3(cx, g, cz))
	await snap("p3_robot_arena")
	var pair: PackedStringArray = str(Config.args.get("pair", "hunter,rammer")).split(",")
	m = RobotMatch.create(w, _entry(pair[0]), _entry(pair[1]), 100)
	await wait(1.0)
	look(Vector3(cx, g + 4.5, cz + 12.0), Vector3(cx, g + 0.5, cz))
	await snap("p3_robot_intro")
	m.start()
	var t := 0.0
	var n := 0
	while t < 24.0:
		await wait(0.5); t += 0.5
		if m.check(0.5).size() > 0: break
		var mid := (m.position_of(0) + m.position_of(1)) * 0.5
		if mid.is_finite():
			look(Vector3(mid.x + 1.0, g + 5.0, mid.z + 7.5), mid)
		if int(t) % 5 == 0 and n < 4 and t - floorf(t) < 0.1:
			await snap("p3_robot_fight_%d" % n); n += 1
	look(Vector3(cx + 2.0, g + 5.0, cz + 8.0), Vector3(cx, g + 0.5, cz))
	await snap("p3_robot_fight_end")
	m.cleanup()
	# a garage
	var bp := RobotExamples.blueprint("dodger", cx, cz)
	var res := Blueprint.paste(w, bp, 0, Vector3(RobotArena.bay_x0(2) + 6.0, g + 0.02, RobotArena.BAY_Z0 + 5.0), 0.4, false)
	await wait(2.0)
	look(Vector3(RobotArena.bay_x0(2) + 6.0 + 3.5, g + 2.6, RobotArena.BAY_Z0 + 5.0 + 4.0), Vector3(RobotArena.bay_x0(2) + 6.0, g + 0.4, RobotArena.BAY_Z0 + 5.0))
	await snap("p3_robot_garage")

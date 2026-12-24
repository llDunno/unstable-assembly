extends Node
## Integration (N0): pictures of the Yard's lamp counter with its pixel screen. Writes shot_n0_yard_*.png in the work folder.
## ./gd shot 60 -- --host --map=yard --port=32886 --no-save --no-ui --test=res://tests/n0_yard_shot.gd
var w: World
var cam: Camera3D

func _ready() -> void:
	await get_tree().create_timer(2.5).timeout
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

func _scene() -> void:
	await wait(1.0)
	look(Vector3(46, 18.0, 72), Vector3(47, 16.8, 80))
	await snap("n0_yard_counter0")
	var chip: Gadget = null
	var btn: Gadget = null
	for pid: int in w.logic.gadgets:
		var g: Gadget = w.logic.gadgets[pid]
		if g.kind == "chip": chip = g
	for pid: int in w.logic.gadgets:
		var g2: Gadget = w.logic.gadgets[pid]
		if g2.kind == "button" and Vector3(w.props.get_prop(pid).global_position).distance_to(Vector3(45.2, 16.75, 80.3)) < 0.5: btn = g2
	for i in 5:
		w.logic.set_out(btn, "Out", 1.0); await wait(0.15); w.logic.set_out(btn, "Out", 0.0); await wait(0.25)
	await wait(1.0)
	look(Vector3(46, 18.0, 72), Vector3(47, 16.8, 80))
	await snap("n0_yard_counter5")

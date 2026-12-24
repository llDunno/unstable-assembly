extends Node
## Pictures of the arcade plaza: the three cabinets idle and in play. Writes shot_p3_arcade_*.png in the work folder.
## ./gd shot 60 --host --map=arcade_hall --port=32602 --no-save --no-ui --test=res://tests/p3_shot.gd
var w: World
var cam: Camera3D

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

func _gadget(tag: String) -> Gadget:
	for pid: int in w.logic.gadgets:
		var p := w.props.get_prop(pid)
		if p != null and p.def_id == tag: return w.logic.gadgets[pid]
	return null

func _scene() -> void:
	var lm := w.logic
	var seats: Array[Gadget] = []
	for pid: int in lm.gadgets:
		if lm.gadgets[pid].kind == "controlseat": seats.append(lm.gadgets[pid])
	await wait(1.0)
	look(Vector3(64, 15.5, 36), Vector3(64, 14.5, 46))
	await snap("p3_arcade_idle")
	for g in seats:
		lm.set_out(g, "Seated", 1.0)
	for g in seats:
		lm.set_out(g, "Fire", 1.0)
	await wait(0.5)
	for g in seats: lm.set_out(g, "Fire", 0.0)
	await wait(2.0)
	look(Vector3(64, 15.5, 36), Vector3(64, 14.5, 46))
	await snap("p3_arcade_play")
	look(Vector3(40.5, 14.2, 41.5), Vector3(40.5, 13.7, 46.5))
	await snap("p3_arcade_pong")
	look(Vector3(88.5, 14.6, 41.0), Vector3(88.5, 14.3, 46.5))
	await snap("p3_arcade_breaker")
	look(Vector3(64.5, 14.0, 41.5), Vector3(64.5, 13.6, 46.5))
	await snap("p3_arcade_snake")
	look(Vector3(100, 17.0, 60), Vector3(104.5, 13.0, 77))
	await snap("p3_arcade_bench")

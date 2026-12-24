extends Node
## Pictures of a running sink and a hydrant that lifts a barrel. ./gd shot 60 -- --no-ui --host --no-save --port=32531 --map=flatgrass --test=res://tests/p1_taps_shot.gd
var _cam: Camera3D
var w: World
const G := 16

func _ready() -> void:
	get_tree().create_timer(55.0).timeout.connect(func() -> void: print("[p1_taps_shot] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	_cam.get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../shots") + "/p1_%s.png" % n)
	print("[p1_taps_shot] ", n)

func _look(pos: Vector3, at: Vector3, fov := 60.0) -> void:
	_cam.fov = fov; _cam.position = pos; _cam.look_at(at)

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _run() -> void:
	while Game.world == null: await get_tree().process_frame
	w = Game.world
	await _wait(2.5)
	_cam = Camera3D.new(); _cam.far = 300; w.add_child(_cam); _cam.current = true
	var sink := w.props.spawn("kitchen_kitchencounter_sink", Transform3D(Basis(), Vector3(60.5, G + 0.54, 100.5)), 1, true)
	w.props.spawn("kitchen_plate_dirty", Transform3D(Basis(), (MatterTaps.nozzle(sink, PropState.fixture(sink.def_id))[0] as Vector3) + Vector3(0, 0.05, 0)), 1, true)
	var h := w.props.spawn("city_firehydrant", Transform3D(Basis(), Vector3(66.5, G + 0.56, 100.5)), 1, true)
	await _wait(1.0)
	w.matter.set_lit(sink, true)
	w.matter.on_damage(h, 40.0, 1, "")
	w.props.spawn("proto_barrel_a", Transform3D(Basis(), Vector3(66.6, G + 1.7, 100.55)), 1, false)
	w.props.spawn("proto_box_a", Transform3D(Basis(), Vector3(66.3, G + 2.6, 100.3)), 1, false)
	_look(Vector3(62, G + 1.8, 96.5), Vector3(60.5, G + 0.7, 100.2), 50)
	await _wait(1.5)
	var vw: MatterView = w.matter.view
	for pid in vw._fix:
		var e: Dictionary = vw._fix[pid]
		print("[p1_taps_shot] fixture ", pid, " ", e.def, " particles ", e.particles.size(), " emitting ", e.particles.map(func(q): return q.emitting))
	_look(Vector3(62, G + 1.8, 96.5), Vector3(60.5, G + 0.7, 100.2), 50)
	await _snap("sink_run")
	_look(Vector3(71, G + 3.0, 95), Vector3(66.5, G + 3.0, 100.5), 62)
	await _wait(0.5)
	await _snap("hydrant_jet")
	print("[p1_taps_shot] PASS")
	get_tree().quit(0)

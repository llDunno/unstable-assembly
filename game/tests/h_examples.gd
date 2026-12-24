extends Node
## H: makes the example clips (a 16:9 orbit with slow motion and a 9:16 free-camera fly-by) from the canned scene, and
## copies them to --out=<folder>. Run: ./gd run -- --no-ui --no-save --host --map=flatgrass --port=26170 --test=res://tests/h_examples.gd --out=C:/x
var scene: HScene
var render: ClipRender
var _id := ""
var _data: ReplayData
var _out := ""
var _queue: Array = []
var _t0 := 0

func _ready() -> void:
	_out = str(Config.args.get("out", ""))
	scene = HScene.new(); add_child(scene); scene.finished.connect(_make)
	get_tree().create_timer(280.0).timeout.connect(func() -> void: print("[test] FAIL timeout"); get_tree().quit(1))

func _look(from: Vector3, at: Vector3) -> Array:
	var d := (at - from).normalized()
	return [from.x, from.y, from.z, atan2(-d.x, -d.z), asin(d.y)]

func _make() -> void:
	await get_tree().create_timer(1.0).timeout
	_data = scene.rec.extract(12.0)
	_id = ClipStore.save_replay(_data, "h_example")
	var c := scene.tower + Vector3(0, 1.5, 0)
	var t_blast: float = float(_data.meta.t_out) - (HScene.T_END - HScene.T_BLAST) - 0.4
	var a := ClipSpec.default(_data)
	a["in"] = t_blast - 1.5; a["out"] = t_blast + 4.5
	a.camera = "orbit"; a.orbit = {"center": [c.x, c.y, c.z], "radius": 13.0, "height": 4.0, "speed": 16.0}
	a.slow = {"on": true, "t0": t_blast - 0.2, "t1": t_blast + 1.4, "factor": 0.25}
	a.caption = "Pyramid versus blast"
	ClipSpec.apply_preset(a, "discord")
	var b := ClipSpec.default(_data)
	b["in"] = t_blast - 1.0; b["out"] = t_blast + 4.0
	b.camera = "free"
	var k0 := _look(c + Vector3(-14, 3, 9), c); var k1 := _look(c + Vector3(2, 2, 13), c); var k2 := _look(c + Vector3(14, 7, 4), c + Vector3(0, 3, 0))
	b.keys = [{"t": 0.0, "pos": k0.slice(0, 3), "yaw": k0[3], "pitch": k0[4], "fov": 70.0}, {"t": 2.0, "pos": k1.slice(0, 3), "yaw": k1[3], "pitch": k1[4], "fov": 60.0},
		{"t": 5.0, "pos": k2.slice(0, 3), "yaw": k2[3], "pitch": k2[4], "fov": 75.0}]
	b.caption = "Boom"; b.caption_pos = "top"; b.watermark = true
	ClipSpec.apply_preset(b, "vertical")
	_queue = [[a, "example_16x9"], [b, "example_9x16"]]
	render = ClipRender.new(); add_child(render)
	render.finished.connect(_done)
	_next()

func _next() -> void:
	if _queue.is_empty(): print("[test] PASS examples"); get_tree().quit(0); return
	var q: Array = _queue[0]
	_t0 = Time.get_ticks_msec()
	if not render.start(_id, q[0], "_" + q[1]): print("[test] FAIL start"); get_tree().quit(1)

func _done(ok: bool, file: String, msg: String) -> void:
	var q: Array = _queue.pop_front()
	print("[h] %s: ok=%s %s in %.1f s (%s) size %d KB" % [q[1], ok, file.get_file(), (Time.get_ticks_msec() - _t0) / 1000.0, msg, ClipShare.file_size(file) / 1024])
	if not ok: print("[test] FAIL render"); get_tree().quit(1); return
	if _out != "": DirAccess.make_dir_recursive_absolute(_out); DirAccess.copy_absolute(file, _out.path_join(q[1] + "." + file.get_extension()))
	_next()

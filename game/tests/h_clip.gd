extends Node
## H test: renders a clip with a second game instance (no window), encodes it with the bundled FFmpeg, and checks the file
## with ffprobe: it exists, has the requested resolution and a duration within 0.2 s of the trimmed length.
## Run: ./gd run -- --no-ui --no-save --host --map=meadow --port=26110 --test=res://tests/h_clip.gd [--aspect=9:16] [--out=path]
var rec: ReplayRecorder
var render: ClipRender
var t := 0.0
var _id := ""
var _spec := {}
var _t_render := 0.0
var _secs := 6.0
var _dts_before := []
var _dts_during := []
var _fps_limit := 60

func _ready() -> void:
	_secs = float(Config.args.get("secs", 6))
	get_tree().create_timer(170.0).timeout.connect(func(): _finish(false, "timeout"))
	if Game.me() != null and Game.me().ready: _begin()
	else: Game.session_ready.connect(_begin)

func _begin() -> void:
	await get_tree().create_timer(1.0).timeout
	Engine.max_fps = 60
	rec = ReplayRecorder.new(); add_child(rec); rec.start(Game.world)
	var w := Game.world
	for i in 20:
		w.props.spawn("proto_box_a", Transform3D(Basis(Vector3.UP, i * 0.4), Vector3(60 + (i % 4) * 1.2, 21 + i * 1.1, 60 + (i % 3) * 1.1)))
	w.players.local.bot = {"move": Vector2(0, 1), "yaw": 0.0}
	set_physics_process(true)

func _process(dt: float) -> void:
	if rec == null: return
	if render == null: _dts_before.append(dt)
	elif render.busy(): _dts_during.append(dt)

func _physics_process(dt: float) -> void:
	if rec == null: return
	t += dt
	var w := Game.world
	if t > 3.0 and t < 3.02:
		w.combat.explode(Vector3(62, 21, 60), 5.0, 30.0, 0)
	if t > _secs + 3.0 and render == null:
		var d := rec.extract(_secs + 2.0)
		_id = ClipStore.save_replay(d, "h_test_clip")
		_spec = ClipSpec.default(d)
		_spec["in"] = float(d.meta.t_in) + 0.5; _spec["out"] = float(d.meta.t_in) + 0.5 + _secs
		_spec["caption"] = "Boom!"
		if Config.args.get("aspect", "16:9") == "9:16": ClipSpec.apply_preset(_spec, "vertical")
		else: ClipSpec.apply_preset(_spec, str(Config.args.get("preset", "discord")))
		render = ClipRender.new(); add_child(render)
		render.finished.connect(_done)
		_t_render = Time.get_ticks_msec()
		if not render.start(_id, _spec): _finish(false, "could not start")

func _done(ok: bool, file: String, msg: String) -> void:
	var secs := (Time.get_ticks_msec() - _t_render) / 1000.0
	print("[h] render+encode wall time %.1f s for %.1f s of video" % [secs, _secs])
	print("[h] frame time before render: %s; during render: %s" % [_stat(_dts_before), _stat(_dts_during)])
	print("[h] render finished ok=%s file=%s in %.1f s (%s)" % [ok, file, secs, msg])
	if not ok or not FileAccess.file_exists(file): _finish(false, "render failed"); return
	var probe := Ffmpeg.find("ffprobe")
	var out := []
	OS.execute(probe, ["-v", "error", "-show_entries", "stream=codec_name,width,height,duration", "-show_entries", "format=duration,size", "-of", "compact", file], out, true)
	print("[h] ffprobe: ", str(out[0]).replace("\n", " | "))
	var want := ClipSpec.out_duration(ClipSpec.normalise(_spec, ReplayData.load_file(ClipStore.path(_id, "byr"))))
	var dur := 0.0
	for line in str(out[0]).split("\n"): if line.begins_with("format|"): for kv in line.split("|"): if kv.begins_with("duration="): dur = float(kv.get_slice("=", 1))
	var size_ := ClipSpec.size(_spec)
	var res_ok := str(out[0]).contains("width=%d" % size_.x) and str(out[0]).contains("height=%d" % size_.y)
	print("[h] duration %.2f s (wanted %.2f), resolution ok=%s, size %d KB" % [dur, want, res_ok, FileAccess.open(file, FileAccess.READ).get_length() / 1024])
	var dest := str(Config.args.get("out", ""))
	if dest != "": DirAccess.copy_absolute(file, dest)
	_finish(absf(dur - want) <= 0.2 and res_ok, "clip file")

func _stat(a: Array) -> String:
	if a.size() < 5: return "n/a"
	var b := a.duplicate(); b.sort()
	var sum := 0.0
	for x in a: sum += x
	return "avg %.1f ms, p95 %.1f ms, max %.1f ms (%d frames)" % [sum / a.size() * 1000.0, b[int(b.size() * 0.95)] * 1000.0, b.back() * 1000.0, a.size()]

func _finish(ok: bool, why: String) -> void:
	print("[test] ", "PASS" if ok else "FAIL", " ", why)
	get_tree().quit(0 if ok else 1)

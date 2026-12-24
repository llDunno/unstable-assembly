extends Node
## H test: cost of the recorder in the worst case (many props flying all the time). Budget: under 0.3 ms per frame on average and
## under 24 MB held. Run: ./gd run -- --no-ui --no-save --host --map=meadow --port=26160 --test=res://tests/h_overhead.gd [--secs=50]
var rec: ReplayRecorder
var props: Array = []
var t := 0.0
var frames := 0
var _secs := 50.0
var _mem0 := 0.0
var _go := false
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	_secs = float(Config.args.get("secs", 50))
	Engine.max_fps = 60
	if Game.me() != null and Game.me().ready: _begin.call_deferred()
	else: Game.session_ready.connect(_begin)

func _begin() -> void:
	await get_tree().create_timer(1.0).timeout
	var w := Game.world
	var base := w.players.local.global_position
	for i in 380:
		var p := w.props.spawn("proto_box_a", Transform3D(Basis(), base + Vector3(-10 + (i % 20) * 1.3, 3.0 + (i / 20) * 1.2, -20 + ((i / 7) % 6) * 1.3)))
		if p != null: props.append(p)
	print("[h] props: ", w.props.props.size())
	await get_tree().create_timer(2.0).timeout
	_mem0 = OS.get_static_memory_usage() / 1048576.0
	rec = ReplayRecorder.new(); add_child(rec); rec.start(w)
	w.players.local.bot = {"move": Vector2(0.3, 0.3), "yaw": 0.3}
	_go = true

func _process(_dt: float) -> void:
	if not _go: return
	frames += 1

func _physics_process(dt: float) -> void:
	if not _go: return
	t += dt
	if int(t * 4.0) != int((t - dt) * 4.0):          # keep every prop moving: a kick four times a second
		for p in props:
			if is_instance_valid(p): p.sleeping = false; p.linear_velocity = Vector3(rng.randf_range(-4, 4), rng.randf_range(2, 6), rng.randf_range(-4, 4)); p.angular_velocity = Vector3(1, 2, 3)
	if t > _secs: _go = false; _report()

func _report() -> void:
	var s := rec.stats
	var per_frame := float(s.total_us) / maxf(frames, 1.0)
	var mem := OS.get_static_memory_usage() / 1048576.0
	print("[h] %d frames, %d samples; sample avg %.0f us, max %d us, keyframe %d us" % [frames, s.samples, float(s.total_us) / maxf(s.samples, 1), s.max_us, s.key_us])
	print("[h] recorder cost per frame: %.0f us (%.3f ms); held %.2f MB (frames %.1f MB total written), process memory %+.1f MB; buffer %.1f s" % [per_frame, per_frame / 1000.0, rec.memory_bytes() / 1048576.0, s.frame_bytes / 1048576.0, mem - _mem0, rec.buffered_seconds()])
	var d := rec.extract(30.0)
	var p := "user://h_overhead.byr"
	d.save(p)
	print("[h] 30 s clip of the worst case: %.1f MB file, %d frames" % [FileAccess.open(p, FileAccess.READ).get_length() / 1048576.0, d.frames.size()])
	var ok: bool = per_frame < 300.0 and rec.memory_bytes() < 24 * 1048576
	print("[test] ", "PASS" if ok else "FAIL", " overhead")
	get_tree().quit(0 if ok else 1)

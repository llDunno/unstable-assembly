extends Node
## H test: a listen host plays for a few seconds while the recorder runs; the recording is extracted, written to a file,
## read back and played by ReplayStage; every prop and the local player must be within 5 cm of what the live world
## showed at the same frame. Also prints the recorder's cost. Run: ./gd run -- --no-ui --no-save --host --map=meadow
## --port=26100 --test=res://tests/h_replay.gd
var rec: ReplayRecorder
var truth := {}                 ## frame time -> {pid: Vector3, "me": Vector3}
var t := 0.0
var _started := false
var _stage_done := false

func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func(): _finish(false, "timeout"))
	if Game.me() != null and Game.me().ready: _begin()
	else: Game.session_ready.connect(_begin)

func _begin() -> void:
	await get_tree().create_timer(1.0).timeout
	rec = ReplayRecorder.new(); add_child(rec)
	rec.sampled.connect(_truth)
	rec.start(Game.world)
	_started = true
	var w := Game.world
	for i in 14:
		w.props.spawn("proto_box_a", Transform3D(Basis(Vector3.UP, i * 0.4), Vector3(60 + (i % 4) * 1.2, 22 + i * 1.1, 60 + (i % 3) * 1.1)))
	w.players.local.bot = {"move": Vector2(0, 1), "yaw": 0.5, "jump": false}

func _truth(ft: float) -> void:
	var w := Game.world
	var d := {}
	for p: Prop in w.props.props.values(): d[p.pid] = p.global_position
	d["me"] = w.players.local.global_position
	truth[ft] = d

func _physics_process(dt: float) -> void:
	if not _started: return
	t += dt
	var w := Game.world
	if t > 2.0 and t < 2.02:
		for x in range(58, 66): for y in range(20, 23): for z in range(58, 63): w.voxels.set_block(Vector3i(x, y, z), 0, 0)
		w.combat.explode(Vector3(62, 21, 60), 5.0, 30.0, 0)
	if t > 3.0 and t < 3.02: w.players.local.bot = {"move": Vector2(1, 0), "yaw": 1.5, "jump": true}
	if t > 8.0 and not _stage_done:
		_stage_done = true
		_verify()

func _verify() -> void:
	print("[h] recorder: %d samples, avg %.0f us, max %d us, keyframe %d us, %.1f s buffered, %.2f MB held" % [rec.stats.samples, rec.stats.total_us / maxf(rec.stats.samples, 1), rec.stats.max_us, rec.stats.key_us, rec.buffered_seconds(), rec.memory_bytes() / 1048576.0])
	var d := rec.extract(6.0)
	if d == null: _finish(false, "nothing extracted"); return
	var path := "user://h_replay_test.byr"
	if d.save(path) != OK: _finish(false, "save failed"); return
	var bytes := FileAccess.open(path, FileAccess.READ).get_length()
	var d2 := ReplayData.load_file(path)
	if d2 == null or d2.frames.size() != d.frames.size() or d2.events.size() != d.events.size(): _finish(false, "reload differs"); return
	print("[h] clip: %d frames, %d events, file %d KB, %.1f s" % [d2.frames.size(), d2.events.size(), bytes / 1024, d2.duration()])
	var stage := ReplayStage.new(); add_child(stage); stage.setup(d2, "none")
	stage.me = Net.my_id()
	var worst := 0.0; var worst_me := 0.0; var n := 0; var moved := 0
	var times := d2.times
	for i in range(0, times.size(), 3):
		var ft: float = times[i]
		if not truth.has(ft): continue
		stage.seek(ft)
		var tr: Dictionary = truth[ft]
		for pid in tr.keys():
			if pid is String: continue
			var p: Prop = stage._props.get(pid)
			if p == null: continue          # spawned before the first keyframe? it must exist
			var e := p.global_position.distance_to(tr[pid]); worst = maxf(worst, e); n += 1
			if e > 0.05: print("[h] prop %d off by %.3f at t=%.2f" % [pid, e, ft])
		var av := stage.avatar_of(stage.me)
		if av != null: worst_me = maxf(worst_me, av.position.distance_to(tr.me))
	var missing := 0
	for pid in truth[times[times.size() - 1]].keys():
		if pid is String: continue
		if not stage._props.has(pid): missing += 1
	print("[h] compared %d prop poses: worst %.4f m, local player worst %.4f m, missing props %d, block events %d" % [n, worst, worst_me, missing, d2.events.filter(func(e): return e[1] == "blk").size()])
	_finish(n > 100 and worst < 0.05 and worst_me < 0.05 and missing == 0, "replay accuracy")

func _finish(ok: bool, why: String) -> void:
	print("[test] ", "PASS" if ok else "FAIL", " ", why)
	get_tree().quit(0 if ok else 1)

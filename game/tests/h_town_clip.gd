extends Node
## Clip check and show clip: a dressed player runs down a street of Town past a row of explosive barrels that go off behind them; the clip
## follows the player, with slow motion. Works in the exported game too (packaging check):
## ./gd run -- --no-ui --no-save --host --map=town --port=33550 --test=res://tests/h_town_clip.gd --out=C:/x/town.mp4 [--preset=3]
var rec: ReplayRecorder
var render: ClipRender
var t := -1.0
var blast := 0.0
var blast_clock := 0.0      ## the same moment on the recorder clock (real time: it runs ahead of physics time on a busy computer)
var _t0 := 0
var p0 := Vector3.ZERO
var track: Array = []       ## [clip clock, position] of the runner
var before := 0             ## solid blocks in the street chunk before the blast

func _ready() -> void:
	get_tree().create_timer(280.0).timeout.connect(func() -> void: _end(false, "timeout"))
	if Game.me() != null and Game.me().ready: _begin()
	else: Game.session_ready.connect(_begin)

func _begin() -> void:
	await get_tree().create_timer(1.5).timeout
	var o: Dictionary = HumanChar.presets()[int(Config.args.get("preset", 3))]
	WardrobeHub.my_bytes = WardrobeSource.from_x1(o).to_bytes(); WardrobeHub._send_mine()
	await get_tree().create_timer(1.0).timeout
	var w := Game.world
	var lc: LocalController = w.players.local
	p0 = Vector3(34.0, lc.global_position.y, 76.0)   # the middle of the first street, running toward -Z
	w.players.teleport(Game.me(), Transform3D(Basis(), p0))
	lc.bot = {"move": Vector2.ZERO, "yaw": 0.0}
	for i in 9: w.props.spawn("proto_barrel_c", Transform3D(Basis(Vector3.UP, i * 0.7), Vector3(32.2 + (i % 3) * 1.8, p0.y + 1.0, 62.0 - (i / 3) * 2.2)))
	for i in 6: w.props.spawn("proto_box_a", Transform3D(Basis(Vector3.UP, i * 0.4), Vector3(31.0 + (i % 2) * 6.0, p0.y + 1.0 + (i / 2) * 1.1, 58.0)))
	await get_tree().create_timer(1.5).timeout
	rec = ReplayRecorder.new(); add_child(rec); rec.start(w)
	before = VoxelCodec.solid_count(w.voxels._chunks[_ci()].data)
	t = 0.0

## The chunk with the street under the blast.
func _ci() -> int: return (60 >> 4) * 8 + (34 >> 4)

func _physics_process(dt: float) -> void:
	if t < 0.0 or render != null: return
	t += dt
	var w := Game.world
	track.append([rec.now(), w.players.local.global_position])
	if t > 1.0: w.players.local.bot = {"move": Vector2(0, -1), "yaw": 0.0, "sprint": true, "jump": t > 5.2 and t < 5.4}
	if blast == 0.0 and w.players.local.global_position.z < 50.0:
		blast = t; blast_clock = rec.now()
		w.combat.explode(Vector3(34, p0.y + 0.5, 59.8), 6.0, 60.0, 0)
	if blast > 0.0 and t > blast + 4.5: _make()
	elif t > 20.0: _end(false, "the player did not get down the street (%s)" % w.players.local.global_position)

func _make() -> void:
	var d := rec.extract(rec.now() - blast_clock + 5.0)
	var after := VoxelCodec.solid_count(Game.world.voxels._chunks[_ci()].data)
	var kept := VoxelCodec.solid_count(d.key.chunks[_ci()])
	print("[h] street blocks: before %d, after %d, start of the clip %d" % [before, after, kept])
	if after >= before or kept != before: _end(false, "the clip starts with the street as it was before the blast"); return
	var rv := ReplayVoxels.new(); rv.load_chunks(d.key.chunks)
	for y in 16: rv._edit((y * 128 + 60) * 128 + 34, 0)
	var same := VoxelCodec.solid_count(d.key.chunks[_ci()]) == before
	rv.free()
	if not same: _end(false, "playing a clip leaves its start untouched"); return
	var l: Array = d.meta.looks[1]
	if l[0] != WardrobeHub.my_bytes: _end(false, "the clip knows what the player wears"); return
	var id := ClipStore.save_replay(d, "h_town")
	var s := ClipSpec.default(d)
	var tb: float = blast_clock
	s["in"] = tb - 3.0; s["out"] = tb + 2.6
	s.slow = {"on": true, "t0": tb - 0.1, "t1": tb + 1.1, "factor": 0.25}
	s.camera = "free"          # ahead of the runner, looking back at the blast
	for i in 4:
		var at := (float(s["out"]) - float(s["in"])) * i / 3.0    # camera points are in clip time, slow motion does not shift them
		var p := _at(float(s["in"]) + at)
		var from := p + Vector3(1.6 - i * 0.9, 1.5 + i * 0.35, -4.5 - i * 0.9)
		var dir := (p + Vector3(0, 1.1, 0) - from).normalized()
		s.keys.append({"t": at, "pos": [from.x, from.y, from.z], "yaw": atan2(-dir.x, -dir.z), "pitch": asin(dir.y), "fov": 62.0})
	s.caption = "Run!"
	ClipSpec.apply_preset(s, "hd")
	render = ClipRender.new(); add_child(render)
	render.finished.connect(_done)
	_t0 = Time.get_ticks_msec()
	if not render.start(id, s): _end(false, "could not start")

func _at(clock: float) -> Vector3:
	for e: Array in track: if e[0] >= clock: return e[1]
	return track.back()[1]

func _done(ok: bool, file: String, msg: String) -> void:
	print("[h] ok=%s %s in %.1f s (%s) %d KB" % [ok, file, (Time.get_ticks_msec() - _t0) / 1000.0, msg, ClipShare.file_size(file) / 1024])
	var dest := str(Config.args.get("out", ""))
	if ok and dest != "": DirAccess.copy_absolute(file, dest)
	_end(ok and file.get_extension() == "mp4", "clip made and encoded")

func _end(ok: bool, why: String) -> void:
	print("[test] ", "PASS " if ok else "FAIL ", why); get_tree().quit(0 if ok else 1)

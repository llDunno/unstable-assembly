extends Node
## Limits and host tools on a listen host. ./gd run -- --host --port=26211 --no-ui --no-save --map=void --test=res://tests/m_limits.gd
const T := preload("res://tests/b_util.gd")
var w: World
var fg: ForgeManager

func ok(c: bool, m: String) -> void: print("[m] ", "ok   " if c else "FAIL ", m); T.fails += 0 if c else 1

func _ready() -> void:
	get_tree().create_timer(110.0).timeout.connect(func(): ok(false, "timeout"); get_tree().quit(1))
	await get_tree().process_frame
	w = Game.world; fg = w.forge
	T.add_floor(w)
	Game.players[1].admin = true
	T.player(1, Vector3.ZERO)
	await _run()
	print("[m] m_limits RESULT ", "PASS" if T.fails == 0 else "FAIL (%d)" % T.fails)
	get_tree().quit(0 if T.fails == 0 else 1)

func bench_at(x: float) -> Prop: return w.props.spawn("forge_bench", Transform3D(Basis(), Vector3(x, 0.45, -1.5)), 1, true)

func wait_defs(n: int) -> void:
	var t0 := Time.get_ticks_msec()
	while fg.defs.size() < n and Time.get_ticks_msec() - t0 < 12000: fg._finish_jobs(); await get_tree().process_frame

func box_model(mid: int, size := [0.3, 0.3, 0.3]) -> void:
	var m: Dictionary = fg.models[mid]
	for f in m.recipe.features.duplicate(): fg.sv_apply(1, mid, {"o": "del", "id": f.id})
	var f := ForgeSchema.default_feature("box"); f.p.size = size
	fg.sv_apply(1, mid, {"o": "add", "f": f})

func _run() -> void:
	# models per player
	Config.args["forge_models_per_player"] = "2"
	var b1 := bench_at(0.0); var b2 := bench_at(2.0); var b3 := bench_at(4.0)
	var m1 := fg.sv_open(1, b1.pid); var m2 := fg.sv_open(1, b2.pid); var m3 := fg.sv_open(1, b3.pid)
	ok(m1 > 0 and m2 > 0 and m3 == 0, "a player may own 2 benches in use, the third is refused (%d %d %d)" % [m1, m2, m3])
	Config.args.erase("forge_models_per_player")
	m3 = fg.sv_open(1, b3.pid)
	# definitions per player
	Config.args["forge_defs_per_player"] = "2"
	box_model(m1, [0.3, 0.3, 0.3]); fg.sv_bake(1, m1, "A", false); await wait_defs(1)
	box_model(m1, [0.31, 0.3, 0.3]); fg.sv_bake(1, m1, "B", false); await wait_defs(2)
	box_model(m1, [0.32, 0.3, 0.3])
	ok(fg.sv_apply(1, m1, {"o": "mat", "v": 3}).ok, "material op accepted")
	Game.players[1].admin = false
	ok(not fg.sv_bake(1, m1, "C", false), "the third object of one player is refused at 2 per player")
	Game.players[1].admin = true
	Config.args.erase("forge_defs_per_player")
	# the same model baked twice is not duplicated
	fg.sv_bake(1, m1, "C", false); await wait_defs(3)
	var n := fg.defs.size()
	fg.sv_bake(1, m1, "C again", false)
	var t0 := Time.get_ticks_msec()
	while not fg._jobs.is_empty() and Time.get_ticks_msec() - t0 < 8000: fg._finish_jobs(); await get_tree().process_frame
	fg._finish_jobs()
	ok(fg.defs.size() == n, "baking an identical model again does not add a second definition (%d)" % fg.defs.size())
	# total definitions
	Config.args["forge_defs_total"] = "3"
	box_model(m1, [0.4, 0.3, 0.3])
	ok(not fg.sv_bake(1, m1, "D", false), "the server-wide object limit is enforced")
	Config.args.erase("forge_defs_total")
	# size and triangle limits
	box_model(m2, [9.0, 1.0, 1.0])
	fg.sv_bake(1, m2, "Big", false)
	t0 = Time.get_ticks_msec()
	var before := fg.defs.size()
	while not fg._jobs.is_empty() and Time.get_ticks_msec() - t0 < 8000: fg._finish_jobs(); await get_tree().process_frame
	fg._finish_jobs()
	ok(fg.defs.size() == before, "a 9 m object is refused at the default 8 m limit")
	Config.args["forge_max_size"] = "16"
	fg.sv_bake(1, m2, "Big", false); await wait_defs(before + 1)
	ok(fg.defs.size() == before + 1, "the host can raise the size limit to 16 m")
	Config.args.erase("forge_max_size")
	# forge off, blocked player, mode rule
	fg.sv_host("off", "")
	ok(fg.sv_open(1, b1.pid) == 0, "with the Forge off nobody can open a bench")
	ok(not fg.sv_apply(1, m1, {"o": "mat", "v": 1}).ok, "with the Forge off edits are refused")
	fg.sv_host("on", "")
	fg.sv_host("block", "1")
	ok(fg.sv_open(1, b1.pid) == 0, "a blocked player cannot open a bench")
	fg.sv_host("unblock", "1")
	ok(fg.sv_open(1, b1.pid) == m1, "unblocked again")
	# imports are off by default and the host decides
	var solid := ForgeSolid.box(Vector3(0.3, 0.2, 0.2), true)
	var r1 := fg.sv_import(1, m1, "Thing", solid.pack_mesh(), 2)
	ok(not r1.ok and "switched off" in r1.err, "import is off by default: %s" % r1.err)
	Config.args["allow_model_import"] = "true"
	var junk := fg.sv_import(1, m1, "Junk", PackedByteArray([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17]), 2)
	ok(not junk.ok, "a broken upload is refused even when import is on: %s" % junk.err)
	var before2 := fg.defs.size()
	var r2 := fg.sv_import(1, m1, "Thing", solid.pack_mesh(), 2)
	ok(r2.ok, "with allow_model_import on a valid mesh is accepted")
	await wait_defs(before2 + 1)
	ok(fg.defs.size() == before2 + 1, "the imported mesh became a custom prop")
	Config.args.erase("allow_model_import")
	# rate and size of ops: a flood of edits does not stall the server
	var t1 := Time.get_ticks_msec()
	for i in 400: fg.sv_apply(1, m2, {"o": "set", "id": fg.models[m2].recipe.features[0].id, "p": {"size": [0.2 + (i % 7) * 0.01, 0.3, 0.3]}})
	ok(Time.get_ticks_msec() - t1 < 1500, "400 edits are applied in %d ms" % (Time.get_ticks_msec() - t1))
	ok(fg.sv_settle(m2, 20000), "and the rebuilds coalesce and finish")
	ok(fg.models[m2].seq >= 400, "every edit was counted (%d)" % fg.models[m2].seq)
	var stats := fg.stats()
	ok(stats.rebuilds < 200, "rebuilds were coalesced: %d for 400+ edits" % stats.rebuilds)

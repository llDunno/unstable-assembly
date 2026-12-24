extends Node
## Map load time with and without the dressing (wave 6 part two): the same in-process steps the game does (new_map, generate, finish_generation, build_decor),
## alternating off / on so that the noise of a shared PC hits both alike; prints the median of N pairs per phase.
## Run: ./gd run -- --no-ui --no-save --test=res://tests/pl1d_load.gd [-- --maps=yard,arena --pairs=9]
const MAPS := ["yard", "arena", "echo_works", "whisper_hall", "vault_row", "race_ring", "tidewater", "town"]

func _ready() -> void: _run.call_deferred()

func _once(id: String, off: bool) -> Array:
	MapDress.off = off
	var t0 := Time.get_ticks_usec()
	var m := Registry.new_map(id)
	var v := VoxelWorld.new(); add_child(v); v.setup(null)
	m.generate(v, 1234)
	var t1 := Time.get_ticks_usec()
	v.finish_generation()
	var t2 := Time.get_ticks_usec()
	var decor := Node3D.new(); add_child(decor)
	m.build_decor(decor)
	var t3 := Time.get_ticks_usec()
	decor.queue_free(); v.queue_free()
	MapDress.off = false
	return [(t1 - t0) / 1000.0, (t2 - t1) / 1000.0, (t3 - t2) / 1000.0]

func _med(a: Array) -> float:
	var b := a.duplicate(); b.sort(); return b[b.size() / 2]

func _run() -> void:
	var only := str(Config.args.get("maps", ""))
	var pairs := int(Config.args.get("pairs", 9))
	for id: String in MAPS:
		if only != "" and not (id in only.split(",")): continue
		var res := {true: [[], [], [], []], false: [[], [], [], []]}
		_once(id, false); _once(id, true)   # warm up: the first run loads the meshes and scripts
		await get_tree().process_frame
		for i in pairs:
			for off in [true, false]:
				var r := _once(id, off)
				for k in 3: res[off][k].append(r[k])
				res[off][3].append(r[0] + r[1] + r[2])
				await get_tree().process_frame
		var s := "[pl1d_load] %-13s" % id
		for k in 4:
			var a := _med(res[true][k]); var b := _med(res[false][k])
			s += "  %s %5.0f -> %5.0f ms (%+.0f%%)" % [["gen", "mesh", "decor", "TOTAL"][k], a, b, (b / maxf(a, 0.01) - 1.0) * 100.0]
		print(s)
	print("[pl1d_load] done")
	get_tree().quit(0)

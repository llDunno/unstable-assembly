extends Node
## World start-up time of finish_generation() (every chunk meshed and given collision, the main thread waiting): docs/plans/WEAK_PCS.md B1.
## Headless is enough.   ./gd run -- --no-ui --no-save --test=res://tests/wp_load.gd [-- --maps=town,meadow --reps=5]
## To imitate a 4-thread PC write  [threading]\nworker_pool/max_threads=4  into user://ovr.cfg (the APPDATA folder of the run) first.
func _ready() -> void: _run.call_deferred()

func _run() -> void:
	print("[wp_load] processors %d" % OS.get_processor_count())
	var reps := int(Config.args.get("reps", 5))
	for id: String in str(Config.args.get("maps", "town,meadow")).split(","):
		var gen: Array[float] = []; var fin: Array[float] = []
		for r in reps + 1:
			var t0 := Time.get_ticks_usec()
			var m := Registry.new_map(id)
			var v := VoxelWorld.new(); add_child(v); v.setup(null)
			m.generate(v, 1234)
			var t1 := Time.get_ticks_usec()
			v.finish_generation()
			var t2 := Time.get_ticks_usec()
			v.queue_free()
			await get_tree().process_frame
			if r > 0: gen.append((t1 - t0) / 1000.0); fin.append((t2 - t1) / 1000.0)   # the first round warms caches and is dropped
		gen.sort(); fin.sort()
		print("[wp_load] map=%s generate median %.0f ms | finish_generation median %.0f ms (min %.0f max %.0f) of %d" % [id, gen[gen.size() / 2], fin[fin.size() / 2], fin[0], fin[-1], reps])
	print("[wp_load] PASS")
	get_tree().quit(0)

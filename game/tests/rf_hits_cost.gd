extends Node
## What the server pays with 200 undead (docs/finish/guns_combat.md, gap 1): the cost of a simulation step (NpcManager.perf(), microseconds) and of one shot.
##   ./gd run -- --host --map=flatgrass --port=P --no-ui --no-save --test=res://tests/rf_hits_cost.gd
## The same file runs on the code before and after the change (the rewind is asked for only when the ray accepts it).
var w: World

func _w(s: float) -> void: await get_tree().create_timer(s).timeout

func _ready() -> void:
	await _w(4.0)
	w = Game.world
	var me := Game.me()
	var c := me.position
	for i in 200:
		var a := TAU * float(i) / 200.0
		var r := 14.0 + float(i % 7) * 4.0
		w.npcs.spawn("walker" if i % 3 != 0 else "runner", c + Vector3(cos(a) * r, 0, sin(a) * r), {"hp": 1.0e9})
	print("[rf] cost: ", w.npcs.count(), " undead")
	await _w(6.0)
	var reads := []
	for k in 4:
		await _w(4.5)
		reads.append(w.npcs.perf())
	var p50 := []; var p95 := []; var mx := []
	for r: Array in reads: p50.append(r[0]); p95.append(r[1]); mx.append(r[2])
	p50.sort(); p95.sort(); mx.sort()
	print("[rf] cost: step of the undead (us) over 4 readings of 240 ticks: p50 median %d, p95 median %d, worst %d" % [p50[1], p95[1], mx[3]])
	# the same layout in every run, standing still: the rays below then meet the same undead before and after the change
	w.npcs.process_mode = Node.PROCESS_MODE_DISABLED
	var lst: Array = w.npcs.list()
	for i in lst.size():
		var n: Npc = lst[i]
		var a := TAU * float(i) / lst.size(); var r := 8.0 + float(i % 11) * 3.0
		n.pos = c + Vector3(cos(a) * r, 0, sin(a) * r)
		if "hist" in n: n.hist.fill(n.pos)
	var eye := c + Vector3.UP * 1.6   # a fixed place (the player may have been eaten by now)
	var rng := RandomNumberGenerator.new(); rng.seed = 7
	var dirs := []
	for i in 2000: dirs.append(Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.2, 0.2), rng.randf_range(-1, 1)).normalized())
	var has_back: bool = w.npcs.has_method("_rewind")
	for back: float in ([0.0, 0.15] if has_back else [0.15]):
		var best_npc := 1.0e9; var best_all := 1.0e9; var hits := 0
		for pass_i in 7:   # the least of 7 passes: other programs on the PC only ever add time
			var t0 := Time.get_ticks_usec()
			hits = 0
			for d: Vector3 in dirs:
				if not _ray(eye, d, back, has_back).is_empty(): hits += 1
			best_npc = minf(best_npc, float(Time.get_ticks_usec() - t0) / dirs.size())
			var t1 := Time.get_ticks_usec()
			for d: Vector3 in dirs: Hitscan.trace(w, me, eye, d, back, 60.0)
			best_all = minf(best_all, float(Time.get_ticks_usec() - t1) / dirs.size())
		print("[rf] cost: one ray against 200 undead, back %.2f: %.1f us (npc part), whole Hitscan.trace %.1f us, %d of %d rays met an npc" % [back, best_npc, best_all, hits, dirs.size()])
	print("[rf] RESULT DONE")
	get_tree().quit(0)

func _ray(eye: Vector3, d: Vector3, back: float, has_back: bool) -> Dictionary:
	return w.npcs.callv("ray", [eye, d, 60.0, back]) if has_back else w.npcs.ray(eye, d, 60.0)

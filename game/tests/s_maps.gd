extends Node
## Surf map checks: ./gd run -- --no-ui --no-save --test=res://tests/s_maps.gd [--map=surf_light]. Geometry sanity per stage
## and a no-input ride of every stage (chutes carry the player to the gate by themselves on the easy map).
func _ready() -> void:
	await get_tree().process_frame
	var ids: Array = [Config.args.get("map", "surf_light")] if Config.args.has("map") else ["surf_light", "surf_spiral", "surf_over"]
	var bad := 0
	for id: String in ids:
		var m: SurfBase = Registry.new_map(id)
		var c := m.course()
		print("== ", id, " ", c.name, " stages ", c.stage_count(), " vmax ", c.vmax)
		for i in c.stage_count():
			var bb := c.stage_bounds(i)
			var s := c.stages[i]
			print("  stage %d: bounds x %.0f..%.0f y %.0f..%.0f z %.0f..%.0f, %d pieces, kill %.0f" % [i, bb.position.x, bb.end.x, bb.position.y, bb.end.y, bb.position.z, bb.end.z, s.pieces.size(), s.kill])
			if bb.position.x < -6.0 or bb.end.x > 134.0 or bb.position.z < -6.0 or bb.end.z > 134.0: print("  !! outside the area the server accepts (-8..136)"); bad += 1
		var sim := SSim.new(c)
		var t := 0
		var finished := false
		var auto := SAuto.new(c)
		var limit := int(Config.args.get("seconds", 150)) * 60
		var falls := 0
		while t < limit and not finished:
			var inp := auto.inputs(sim)
			var keys := SLog.keys_from(inp.move, false, false, false)
			var ev := sim.tick(keys, SLog.quant_yaw(inp.yaw))
			t += 1
			if Config.args.has("trace") and t % 20 == 0 and t < int(Config.args.get("trace", 700)): print("   t=%d pos %s vel %s sp %.1f touching %s" % [t, sim.st.pos, sim.st.vel, sim.st.vel.length(), sim.st.touching])
			for e in ev:
				if e.k == SSim.GATE or e.k == SSim.FINISH: print("  stage %d done at tick %d (stage clock %.2f s, speed %.1f)" % [e.stage, t, e.stage_ticks / 60.0, sim.st.vel.length()])
				if e.k == SSim.FALL: falls += 1; print("  stage %d fell at tick %d pos %s" % [sim.stage, t, sim.st.pos])
				if e.k == SSim.FINISH: finished = true
		print("  finished: ", finished, " in ", t / 60.0, " s, falls ", falls)
		if not finished: bad += 1
	print("[test] ", "PASS s_maps" if bad == 0 else "FAIL s_maps %d" % bad)
	get_tree().quit(1 if bad else 0)

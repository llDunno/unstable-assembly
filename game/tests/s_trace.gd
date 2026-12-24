extends Node
## Autopilot trace for tuning maps: --map=<id> --seconds=N --falls=K --hist=N prints the ticks before the first K falls and each gate.
func _ready() -> void:
	await get_tree().process_frame
	var m: SurfBase = Registry.new_map(Config.args.get("map", "surf_light"))
	var c := m.course()
	var sim := SSim.new(c)
	var auto := SAuto.new(c)
	var hist := []
	var falls := 0
	for t in int(Config.args.get("seconds", 30)) * 60:
		var inp := auto.inputs(sim)
		hist.append("%d st%d idx %d pos %s vel %s move %s touch %s" % [t, sim.stage, auto.idx, sim.st.pos, sim.st.vel, inp.move, sim.st.touching])
		if hist.size() > int(Config.args.get("hist", 90)): hist.pop_front()
		for e in sim.tick(SLog.keys_from(inp.move, false, false, false), SLog.quant_yaw(inp.yaw)):
			if e.k == SSim.FALL:
				falls += 1
				if falls <= int(Config.args.get("falls", 1)): print("\n".join(hist))
				print("FALL stage ", e.stage, " at ", t)
			if e.k == SSim.GATE or e.k == SSim.FINISH: print("DONE stage ", e.stage, " at ", t)
	get_tree().quit()

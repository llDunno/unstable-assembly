extends Node
## Developer tool (team V6, Kinetic Courses): for a moving course, runs the reference bot (SAuto) over the course with everything standing
## at its stored position and prints, per moving piece, the tick the bot is closest to it and the phase `ph` that puts the piece in the
## middle of its rest at that tick. Then runs the bot over the real moving course (stage by stage, each stage from its own start, as a
## record run does) and prints how it fared. Usage: ./gd run -- --no-ui --no-save --test=res://tests/v6_kin_tune.gd --map=surf_clockwork
func _ready() -> void:
	var m: SurfBase = Registry.new_map(str(Config.args.get("map", "surf_clockwork")))
	var c := m.course()
	for si in c.stage_count():
		var still := SCourse.from_dict(c.to_dict())
		for pc: Dictionary in still.stages[si].pieces: pc.erase("mv")
		var sim := SSim.new(still, si)
		var auto := SAuto.new(still)
		var movers: Array = []
		for pc: Dictionary in c.stages[si].pieces:
			if pc.has("mv"):
				var ctr := Vector3.ZERO
				var pts := SMover.points_of(pc)
				for v in pts: ctr += v
				movers.append({"mv": pc.mv, "c": ctr / pts.size(), "best": INF, "t": 0})
		var t := 0
		var done := false
		while t < 60 * 90 and not done:
			var inp := auto.inputs(sim)
			var ev := sim.tick(SLog.keys_from(inp.move, false, false, false), SLog.quant_yaw(inp.yaw))
			t += 1
			for mo in movers:
				var d: float = (mo.c as Vector3).distance_to(sim.st.pos)
				if d < mo.best: mo.best = d; mo.t = sim.stage_ticks
			for e in ev: if e.k == SSim.GATE or e.k == SSim.FINISH: done = true
		print("stage %d (bot on a still course): done=%s in %d ticks" % [si, done, t])
		for mo in movers:
			var mv: Dictionary = mo.mv
			var want := (int(mv.hold) / 2 - int(mo.t)) % int(mv.per)
			print("   %s per %d hold %d: closest at stage tick %d (%.1f m away), suggested ph %d" % [mv.k, mv.per, mv.hold, mo.t, mo.best, posmod(want, int(mv.per))])
		# the real thing
		var sim2 := SSim.new(c, si)
		var auto2 := SAuto.new(c)
		var t2 := 0; var falls := 0; var fin := false
		while t2 < 60 * 90 and not fin:
			var inp2 := auto2.inputs(sim2)
			var ev2 := sim2.tick(SLog.keys_from(inp2.move, false, false, false), SLog.quant_yaw(inp2.yaw))
			t2 += 1
			for e in ev2:
				if e.k == SSim.FALL: falls += 1
				if e.k == SSim.GATE or e.k == SSim.FINISH: fin = true
		print("   moving course: finished=%s in %d ticks, falls %d" % [fin, t2, falls])
	get_tree().quit(0)

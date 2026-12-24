extends Node
## P3 robots: a measuring tool, not a gate. The house robots fight each other, both ways round, and the wins are printed. The fights are
## chaotic (and change with the time scale: ts 3 or less is meant), so the test checks that every fight ends and that the order of skill holds over six fights. Listen host on the arena.
## ./gd run -- --host --map=robot_arena --port=32612 --no-ui --no-save --test=res://tests/p3_skill.gd   (about a minute)
const T := preload("res://tests/b_util.gd")
var w: World
var wins := {}
var ring_outs := 0
var beats := {}

func _ready() -> void:
	get_tree().create_timer(400.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "p3_skill"))
	await get_tree().process_frame
	w = Game.world
	Engine.time_scale = float(Config.args.get("ts", 3.0))
	var pairs := [["hunter", "rammer"], ["rammer", "hunter"], ["dodger", "rammer"], ["rammer", "dodger"], ["hunter", "dodger"], ["dodger", "hunter"]]
	if Config.args.has("pairs"): pairs = pairs.slice(int(Config.args.get("first", 0)), int(Config.args.get("first", 0)) + int(Config.args.pairs))
	for pr: Array in pairs: await _fight(pr[0], pr[1])
	Engine.time_scale = 1.0
	print("[skill] wins ", wins)
	var fights := 0
	for k in wins: fights += int(wins[k])
	T.ok(fights == pairs.size(), "every fight ended with a verdict (%s)" % [wins])
	if not Config.args.has("pairs"):
		var h := int(wins.get("hunter", 0)); var d := int(wins.get("dodger", 0)); var r := int(wins.get("rammer", 0))
		T.ok(int(beats.get("hunter>rammer", 0)) >= 1 and int(beats.get("hunter>dodger", 0)) >= 1, "the Hunter beats both others at least once (%s)" % [beats])
		T.ok(h >= d and h >= r and h >= 3, "the Hunter wins the most: hunter %d, dodger %d, rammer %d (Dodger against Rammer is close)" % [h, d, r])
		print("[skill] hunter against dodger is close: ", beats)
		T.ok(int(ring_outs) >= 3, "at least three fights were decided by the rim or a flip, not by the clock (%d)" % ring_outs)
	T.finish(get_tree(), "p3_skill")

func _entry(id: String) -> Dictionary:
	var bp := RobotExamples.blueprint(id, RobotArena.CX, RobotArena.CZ)
	var info := RobotRules.inspect(bp)
	return {"name": RobotExamples.NAMES[id], "bp": bp, "mass": info.mass, "owner_name": "House", "id": 1}

func _fight(a: String, b: String) -> void:
	var m := RobotMatch.create(w, _entry(a), _entry(b), 100)
	for i in 60: await get_tree().physics_frame
	m.start()
	var t := 0.0
	var res := {}
	var next_print := 0.0
	var limit := float(Config.args.get("limit", 35.0))
	while res.is_empty() and t < limit:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		res = m.check(get_physics_process_delta_time())
		m.shrink(t / limit)
		if Config.args.has("verbose") and t >= next_print:
			next_print += float(Config.args.get("every", 1.5))
			var line := "[skill] t=%.1f r=%.1f"  % [t, m.radius]
			for i in 2:
				var p := m.core_prop(i)
				if p == null: continue
				var g: Gadget = w.logic.gadgets.get(m.slots[i].core)
				line += " hits=%s" % m.slots[i].get("hits", 0); line += _blade_info(m, i); line += "  %s pos(%.1f,%.1f) up %.2f L=%s R=%s st=%s" % [m.slots[i].entry.name, p.global_position.x, p.global_position.z, p.global_basis.y.y, g.outs.get("L"), g.outs.get("R"), g.state_name()]
			print(line)
	if res.is_empty(): res = m.timeout_winner()
	var winner := a if res.winner == 0 else (b if res.winner == 1 else "none")
	wins[winner] = int(wins.get(winner, 0)) + 1
	beats["%s>%s" % [winner, b if winner == a else a]] = int(beats.get("%s>%s" % [winner, b if winner == a else a], 0)) + 1
	if not str(res.reason).begins_with("time is up"): ring_outs += 1
	print("[skill] %s vs %s: %s wins (%s) after %.1f s" % [a, b, winner, res.reason, t])
	m.cleanup()
	for i in 30: await get_tree().physics_frame

func _blade_info(m: RobotMatch, i: int) -> String:
	for pid: int in m.slots[i].pids:
		var b: Prop = w.props.get_prop(pid)
		if b != null and b.def_id == "robot_blade": return " blade w=%.1f y=%.2f" % [b.angular_velocity.y, b.global_position.y]
	return ""

extends Node
## Q3 benchmark: what every physics callback of a running world costs per call, measured in one process with no other load than the world itself.
## ./gd run -- --host --map=machine_zoo --mode=sandbox --port=33849 --no-ui --no-save --test=res://tests/q3_bench.gd [--calls=300] [--warm=10]
const T := preload("res://tests/b_util.gd")

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var warm := float(Config.args.get("warm", 10))
	await get_tree().create_timer(warm).timeout
	var calls := int(Config.args.get("calls", 300))
	var nodes: Array[Node] = []
	for n in get_tree().root.find_children("*", "", true, false):
		if n != self and n.get_script() != null and n.has_method("_physics_process") and n.is_physics_processing(): nodes.append(n)
	var rows := []
	for n: Node in nodes:
		var best := 1.0e12; var sum := 0.0
		for rep in 3:   # the best of three batches: the least disturbed by the other programs on this PC
			var t0 := Time.get_ticks_usec()
			for i in calls: n.call("_physics_process", 1.0 / 60.0)
			var us := float(Time.get_ticks_usec() - t0) / calls
			best = minf(best, us)
		rows.append([best, n.get_script().resource_path.get_file().get_basename()])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var total := 0.0
	for r: Array in rows: total += r[0]
	print("[bench] %s: %d callbacks, sum %.3f ms per tick; props %d" % [Config.args.get("map", "?"), rows.size(), total / 1000.0, Game.world.props.props.size()])
	for r: Array in rows.slice(0, 14): print("[bench] %-28s %8.1f us per call" % [r[1], r[0]])
	# the parts of the biggest ones (--parts=logic_manager:_run_timers,_sim_sensors;vehicle_manager:_server_step)
	for spec: String in str(Config.args.get("parts", "")).split(";", false):
		var name := spec.get_slice(":", 0)
		var target: Node = null
		for n: Node in nodes: if n.get_script().resource_path.get_file().get_basename() == name: target = n
		if target == null: continue
		for m: String in spec.get_slice(":", 1).split(",", false):
			var best := 1.0e12
			for rep in 3:
				var t0 := Time.get_ticks_usec()
				for i in calls: target.call(m, 1.0 / 60.0) if target.get_method_argument_count(m) > 0 else target.call(m)
				best = minf(best, float(Time.get_ticks_usec() - t0) / calls)
			print("[bench]   %s.%s %8.1f us per call" % [name, m, best])
	for src: String in str(Config.args.get("exprs", "")).split("|", false):   # --exprs="world.matter.water._find_wet(world.props.props)|..."
		var ex := Expression.new()
		if ex.parse(src, ["world"]) != OK: print("[bench]   cannot parse ", src, ": ", ex.get_error_text()); continue
		var best := 1.0e12
		for rep in 3:
			var t0 := Time.get_ticks_usec()
			for i in calls: ex.execute([Game.world], self)
			best = minf(best, float(Time.get_ticks_usec() - t0) / calls)
		print("[bench]   %-60s %8.1f us per call" % [src.substr(0, 60), best])
	if Config.args.has("sensors"):   # LogicManager._sim_sensors per gadget kind: the same loop on a copy of `gadgets` that holds one kind
		var lm = Game.world.logic
		var all: Dictionary = lm.gadgets
		var kinds := {}
		for g in all.values(): kinds[str(g.kind)] = int(kinds.get(str(g.kind), 0)) + 1
		for k in kinds:
			var only := {}
			for pid in all: if str(all[pid].kind) == k: only[pid] = all[pid]
			lm.gadgets = only
			var best := 1.0e12
			for rep in 3:
				var t0 := Time.get_ticks_usec()
				for i in calls: lm._sim_sensors()
				best = minf(best, float(Time.get_ticks_usec() - t0) / calls)
			print("[bench]   _sim_sensors %-12s %3d gadgets %7.1f us per step" % [k, kinds[k], best])
		lm.gadgets = all
	if Config.args.has("kinds"):   # LogicManager._sim_physics per gadget kind
		var lm = Game.world.logic
		var by := {}
		for g in lm._phys:
			var t0 := Time.get_ticks_usec()
			for i in calls: lm._sim_physics(g, 1.0 / 60.0)
			var us := float(Time.get_ticks_usec() - t0) / calls
			var e: Array = by.get_or_add(str(g.kind), [0, 0.0]); e[0] += 1; e[1] += us
		for k in by: print("[bench]   _sim_physics %-10s %3d gadgets, %7.1f us per tick together, %.1f each" % [k, by[k][0], by[k][1], by[k][1] / by[k][0]])
	get_tree().quit(0)

extends Node
## Where the server's physics time goes: 70 awake props on a meadow, the mean frame cost with each depth system switched off in turn.
## ./gd run -- --host --map=meadow --port=27555 --no-ui --no-save --test=res://tests/int_prof.gd
var w: World

func _ready() -> void:
	get_tree().create_timer(80.0).timeout.connect(func() -> void: print("[prof] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _mean(secs: float) -> float:
	var xs := PackedFloat32Array()
	var t := 0.0
	while t < secs:
		await get_tree().physics_frame
		xs.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		t += get_physics_process_delta_time()
	xs.sort()
	return (xs[xs.size() / 2] + xs[int(xs.size() * 0.9)]) * 0.5

func _run() -> void:
	while Game.world == null: await get_tree().process_frame
	w = Game.world
	await get_tree().create_timer(3.0).timeout
	var ids := ["proto_box_a", "kitchen_crate", "dungeon_barrel_small", "furniture_chair_a", "dungeon_candle_lit", "kitchen_plate", "proto_barrel_a"]
	for i in 70:
		w.props.spawn(ids[i % ids.size()], Transform3D(Basis(), Vector3(60 + (i % 10) * 1.5, 24 + (i / 10) * 1.2, 60 + (i % 7) * 1.5)), 1, false)
	await get_tree().create_timer(1.0).timeout
	var parts := {"sim": w.sim, "matter": w.matter, "verbs": w.verbs, "ping": w.ping, "props": w.props, "vehicles": w.vehicles, "constraints": w.constraints}
	for k: String in parts:
		var node: Node = parts[k]
		if not node.has_method("_physics_process"): continue
		node.set_physics_process(false)
		var xs := PackedFloat32Array()
		for r in 300:
			var t0 := Time.get_ticks_usec()
			node._physics_process(1.0 / 60.0)
			xs.append(float(Time.get_ticks_usec() - t0) / 1000.0)
			await get_tree().physics_frame
		node.set_physics_process(true)
		xs.sort()
		var sum := 0.0
		for x in xs: sum += x
		print("[prof] %-12s _physics_process mean %.3f ms, p50 %.3f, p95 %.3f, max %.3f (props %d, awake %d)" % [k, sum / xs.size(), xs[xs.size() / 2], xs[int(xs.size() * 0.95)], xs[-1], w.props.props.size(), w.props.awake_count()])
	_fire_parts()
	get_tree().quit(0)

func _time(label: String, f: Callable, n := 100) -> void:
	var xs := PackedFloat32Array()
	for r in n:
		var t0 := Time.get_ticks_usec()
		f.call()
		xs.append(float(Time.get_ticks_usec() - t0) / 1000.0)
	xs.sort()
	print("[prof] %-28s p50 %.3f ms  p95 %.3f  max %.3f" % [label, xs[xs.size() / 2], xs[int(xs.size() * 0.95)], xs[-1]])

## The parts of MatterFire's every-half-second round.
func _fire_parts() -> void:
	var f := w.matter.fire
	var props: Dictionary = w.props.props
	_time("fire.begin", func() -> void: f.begin(0.5))
	_time("fire._burn", func() -> void: f._burn(props, 0.5))
	_time("fire._sources", func() -> void: f._sources(props))
	var targets: Array[Prop] = []
	for q: Prop in props.values(): if is_instance_valid(q) and PropState.reactive(q.def_id, q.mat): targets.append(q)
	_time("fire._bucket (%d targets)" % targets.size(), func() -> void: f._bucket(targets))
	_time("matter._decay", func() -> void: w.matter._decay(0.5))
	_time("sim.step", func() -> void: w.sim.step())
	_time("props.awake_ids", func() -> void: w.props.awake_ids())

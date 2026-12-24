extends Node
## Cost of the electric trace: 300 metal props (half of them falling, so they are re-measured), a 200-block net and a Spark. Prints
## the trace time; fails above 10 ms for the first trace and 6 ms for a later one.
## ./gd run -- --host --map=void --port=32549 --no-ui --no-save --test=res://tests/p1_perf.gd
const T := preload("res://tests/b_util.gd")

func _ready() -> void:
	get_tree().create_timer(50.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "p1_perf"))
	await get_tree().process_frame
	var w := Game.world
	T.add_floor(w)
	Config.set_rule("electric", "on")
	var metal := Registry.block_id("metal")
	for x in range(0, 120): w.voxels.set_block(Vector3i(x, 0, 0), metal)
	w.props.spawn("gadget_spark", Transform3D(Basis(), Vector3(0.5, 1.31, 0.5)), 1, true)
	for i in 300:
		var p := w.props.spawn("kitchen_fridge_a", Transform3D(Basis(Vector3.UP, i * 0.7), Vector3(float(i % 60) * 3.0, 1.0 + float(i / 60) * 2.0 + (8.0 if i % 2 == 0 else 0.0), 6.0 + float(i / 60) * 3.0)), 1, i % 2 == 1)
	var el := w.sim.electric
	w.sim.advance(1.0)
	T.ok(el.live.size() > 100, "the net is live (%d cells)" % el.live.size())
	var first := el.solve_peak_us
	print("[p1_perf] first trace peak %.2f ms with %d candidates" % [first / 1000.0, el._cand.size()])
	T.ok(first < 10000, "the first trace of 300 props costs under 10 ms (%.2f)" % (first / 1000.0))
	el.solve_peak_us = 0
	for i in 60: await get_tree().physics_frame
	w.sim.advance(2.0)
	var worst := 0
	for i in 20:
		el._dirty = true; w.sim.advance(0.3); worst = maxi(worst, el.solve_us)
	print("[p1_perf] resting/falling trace worst %.2f ms" % (worst / 1000.0))
	T.ok(worst < 6000, "a trace afterwards costs under 6 ms (%.2f)" % (worst / 1000.0))
	T.finish(get_tree(), "p1_perf")

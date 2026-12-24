extends Node
## Physgun and gravity gun handling, single-process listen server: the spring never overshoots or exceeds its limits, held
## props are weightless, welded groups stay together, walls and floors do not make it jitter, throws are capped,
## freezing eases in. ./gd run -- --host --port=30050 --no-ui --no-save --map=void --test=res://tests/b_hold_unit.gd
const T := preload("res://tests/b_util.gd")
var w: World
var me: PlayerInfo

func _ready() -> void:
	get_tree().create_timer(80.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "b_hold_unit"))
	await get_tree().process_frame
	w = Game.world
	T.add_floor(w)
	me = T.player(1, Vector3.ZERO)
	await _spring_math()
	await _run()
	T.finish(get_tree(), "b_hold_unit")

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func spawn(id: String, pos: Vector3) -> Prop:
	return w.props.spawn(id, Transform3D(Basis(), pos), 1)

func req(tool: String, action: String, prop: Prop = null) -> void:
	Net.to_server(PropNet.TOOL_REQ, [tool, action, prop.pid if prop else 0, prop.global_position if prop else Vector3.ZERO, Vector3.UP, 1.0])

## Sends the aim like the client does (30 Hz) for `seconds`, calling `each` after every message.
func aim_for(dir: Vector3, dist: float, seconds: float, each := Callable()) -> void:
	var n := int(seconds * 30.0)
	for i in n:
		Net.to_server(PropNet.TOOL_AIM, [dir.normalized(), dist], Proto.CH_INPUT)
		await wait(1.0 / 30.0)
		if each.is_valid(): each.call()

func clear_all() -> void:
	for p: Prop in w.props.props.values(): w.props.remove(p.pid)
	w.props._buckets.clear()

func _spring_math() -> void:
	# step response of the pure spring for the three masses: no overshoot, acceleration limit respected, settles
	for m in [5.0, 60.0, 500.0, 3000.0]:
		var x := Vector3.ZERO; var v := Vector3.ZERO
		var target := Vector3(0, 0, -6.0)
		var max_a := 0.0; var overshoot := 0.0; var settled_at := -1.0
		for i in 600:
			var a := HoldCtrl.accel(x, v, target, Vector3.ZERO, m, 1.0 / 60.0)
			max_a = maxf(max_a, a.length())
			v += a / 60.0; x += v / 60.0
			overshoot = maxf(overshoot, target.z - x.z)   # moving towards -z: passing the target means z < target.z
			if settled_at < 0.0 and x.distance_to(target) < 0.02 and v.length() < 0.1: settled_at = i / 60.0
		T.ok(max_a <= HoldCtrl.accel_limit(m) * 1.01, "%.0f kg: acceleration %.1f within the limit %.1f" % [m, max_a, HoldCtrl.accel_limit(m)])
		T.ok(overshoot < 0.03, "%.0f kg: no overshoot (%.3f m)" % [m, overshoot])
		T.ok(settled_at > 0.0 and settled_at < (1.2 if m < 100 else 3.5), "%.0f kg: settles in %.2f s" % [m, settled_at])
	T.ok(HoldCtrl.accel_limit(5.0) > HoldCtrl.accel_limit(500.0) and HoldCtrl.omega(5.0) > HoldCtrl.omega(500.0), "heavier means slower and softer")
	await get_tree().process_frame

func _run() -> void:
	# --- weightless while held, normal gravity after
	var a := spawn("proto_box_c", Vector3(0, 1.5, -5))
	await wait(0.6)
	req("physgun", "primary", a)
	await aim_for(Vector3(0, 0, -1), 5.0, 1.5)
	var held_y := a.global_position.y
	T.ok(a.gravity_scale == 0.0 and absf(held_y - 1.62) < 0.35, "held prop has no gravity and floats at the aim height (%.2f)" % held_y)
	# --- rest: no jitter
	var ys: Array[float] = []; var speeds: Array[float] = []
	await aim_for(Vector3(0, 0, -1), 5.0, 1.0, func(): ys.append(a.global_position.y); speeds.append(a.linear_velocity.length()))
	T.ok(speeds.max() < 0.05, "at rest the held prop is still (max speed %.3f m/s)" % speeds.max())
	# --- wheel distance: smooth, within the acceleration limit
	var wv := {"prev": a.linear_velocity, "worst": 0.0, "top": 0.0}
	var step := func():
		wv.worst = maxf(wv.worst, ((a.linear_velocity - wv.prev) as Vector3).length() * 60.0); wv.prev = a.linear_velocity; wv.top = maxf(wv.top, a.linear_velocity.length())
	for i in 20:
		Net.to_server(PropNet.TOOL_AIM, [Vector3(0, 0, -1), 5.0 + i * 0.4], Proto.CH_INPUT)
		await get_tree().physics_frame; await get_tree().physics_frame; step.call()
	T.ok(wv.top > 1.0 and wv.worst <= HoldCtrl.accel_limit(a.mass) * 1.6, "wheel distance change is smooth (top speed %.1f m/s, peak acceleration %.0f m/s2, limit %.0f)" % [wv.top, wv.worst, HoldCtrl.accel_limit(a.mass)])
	# --- throw: the speed is capped
	for i in 8:
		Net.to_server(PropNet.TOOL_AIM, [Basis(Vector3.UP, i * 0.09) * Vector3(0, 0, -1), 13.0], Proto.CH_INPUT)
		await wait(1.0 / 30.0)
	var fast := a.linear_velocity.length()
	Net.to_server(PropNet.TOOL_REQ, ["physgun", "release", 0, Vector3.ZERO, Vector3.UP, 1.0])
	T.ok(a.gravity_scale == 1.0 and a.held_by == 0, "release restores gravity")
	T.ok(a.linear_velocity.length() <= HoldCtrl.THROW_CAP + 0.1 and fast > 3.0, "a throw keeps the hand's speed (%.1f m/s), capped at %.0f" % [a.linear_velocity.length(), HoldCtrl.THROW_CAP])
	clear_all()
	# --- walls: the target is behind a wall; the prop waits in front of it and is quiet
	var wall := StaticBody3D.new()
	wall.collision_layer = Layers.WORLD; wall.collision_mask = 0; wall.set_meta("kind", "decor")
	var cs := CollisionShape3D.new(); var bs := BoxShape3D.new(); bs.size = Vector3(20, 10, 1); cs.shape = bs; wall.add_child(cs)
	w.add_child(wall); wall.global_position = Vector3(0, 5, -9.5)
	var b := spawn("proto_box_c", Vector3(0, 1.5, -4))
	await wait(0.6)
	req("physgun", "primary", b)
	await aim_for(Vector3(0, 0, -1), 14.0, 1.2)
	var wsp: Array[float] = []
	await aim_for(Vector3(0, 0, -1), 14.0, 1.0, func(): wsp.append(b.linear_velocity.length()))
	T.ok(b.global_position.z > -9.0 and absf(b.global_position.y) < 4.0, "the prop stops in front of the wall (z %.2f)" % b.global_position.z)
	T.ok(wsp.max() < 0.3, "pressing against the wall does not make it jitter (max speed %.3f)" % wsp.max())
	req("physgun", "secondary", b)
	await wait(0.6)
	wall.queue_free()
	clear_all()
	# --- floor
	var c := spawn("proto_box_c", Vector3(0, 1.5, -4))
	await wait(0.6)
	req("physgun", "primary", c)
	var yy: Array[float] = []
	await aim_for(Basis(Vector3.RIGHT, -0.5) * Vector3(0, 0, -1), 6.0, 1.6)
	await aim_for(Basis(Vector3.RIGHT, -0.5) * Vector3(0, 0, -1), 6.0, 1.0, func(): yy.append(c.global_position.y))
	T.ok(c.global_position.y > 0.2 and yy.max() - yy.min() < 0.02, "against the floor it rests above it and stays still (y %.2f, drift %.3f)" % [c.global_position.y, yy.max() - yy.min()])
	req("physgun", "secondary", c)
	clear_all()
	# --- freezing eases in
	var f := spawn("proto_box_c", Vector3(0, 1.5, -5))
	await wait(0.6)
	req("physgun", "primary", f)
	for i in 10:
		Net.to_server(PropNet.TOOL_AIM, [Basis(Vector3.UP, i * 0.07) * Vector3(0, 0, -1), 6.0], Proto.CH_INPUT)
		await wait(1.0 / 30.0)
	var v0 := f.linear_velocity.length()
	req("physgun", "secondary")
	var seq: Array[float] = []
	for i in 30:
		await get_tree().physics_frame
		seq.append(f.linear_velocity.length())
	var worst_jump := 0.0
	for i in range(1, seq.size()): worst_jump = maxf(worst_jump, absf(seq[i] - seq[i - 1]))
	T.ok(v0 > 2.0 and f.user_frozen and seq[seq.size() - 1] < 0.1 and worst_jump < v0 * 0.5, "freezing a moving prop eases it to a stop (%.1f m/s, biggest step %.1f)" % [v0, worst_jump])
	clear_all()
	# --- welded group: no explosion, moves as one
	var p1 := spawn("proto_box_c", Vector3(0, 0.6, -4)); var p2 := spawn("proto_box_c", Vector3(1.2, 0.6, -4)); var p3 := spawn("proto_box_c", Vector3(2.4, 0.6, -4))
	await wait(0.6)
	w.constraints.add("weld", p1.pid, p2.pid, {"pos": (p1.global_position + p2.global_position) * 0.5}, 1)
	w.constraints.add("weld", p2.pid, p3.pid, {"pos": (p2.global_position + p3.global_position) * 0.5}, 1)
	var d12 := p1.global_position.distance_to(p2.global_position); var d13 := p1.global_position.distance_to(p3.global_position)
	req("physgun", "primary", p1)
	var gw := {"stretch": 0.0, "speed": 0.0}
	var watch := func():
		gw.stretch = maxf(gw.stretch, maxf(absf(p1.global_position.distance_to(p2.global_position) - d12), absf(p1.global_position.distance_to(p3.global_position) - d13)))
		for q: Prop in [p1, p2, p3]: gw.speed = maxf(gw.speed, q.linear_velocity.length())
	for i in 24:
		Net.to_server(PropNet.TOOL_AIM, [Basis(Vector3.UP, sin(i * 0.4) * 0.6) * Vector3(0, 0, -1), 5.0 + sin(i * 0.3) * 2.0], Proto.CH_INPUT)
		await get_tree().physics_frame; await get_tree().physics_frame; watch.call()
	T.ok(gw.speed > 1.0 and gw.stretch < 0.25, "a welded group keeps its shape while it is swung around (stretch %.2f m, top speed %.1f m/s)" % [gw.stretch, gw.speed])
	T.ok(gw.speed < HoldCtrl.speed_limit(p1.mass * 3.0) * 1.6 + 1.0, "...and nothing is flung (top speed %.1f m/s, limit %.1f)" % [gw.speed, HoldCtrl.speed_limit(p1.mass * 3.0)])
	T.ok(p1.gravity_scale == 0.0 and p2.gravity_scale == 0.0 and p3.gravity_scale == 0.0, "the whole group is weightless while held")
	req("physgun", "secondary", p1)
	await wait(0.5)
	T.ok(p2.gravity_scale == 1.0 and p3.gravity_scale == 1.0, "...and gets its weight back")
	clear_all()
	# --- gravity gun: soft pull-in without overshoot, then a bob
	var g := spawn("proto_barrel_a", Vector3(0, 0.4, -9))
	await wait(0.6)
	req("gravgun", "secondary", g)
	var dists: Array[float] = []
	await aim_for(Vector3(0, 0, -1), 2.6, 2.2, func(): dists.append(g.global_position.distance_to(Vector3(0, 1.62, 0))))
	var mind: float = dists.min()
	T.ok(g.held_by == 1 and absf(dists[dists.size() - 1] - ToolServer.GRAV_DIST) < 0.25, "the gravity gun pulls the prop in to %.2f m (now %.2f)" % [ToolServer.GRAV_DIST, dists[dists.size() - 1]])
	T.ok(mind > ToolServer.GRAV_DIST - 0.4, "...without overshooting (closest %.2f m)" % mind)
	var first: float = dists[0]
	T.ok(first > dists[dists.size() / 4], "...softly: the distance shrinks over time (%.1f -> %.1f -> %.2f m)" % [first, dists[dists.size() / 4], dists[dists.size() - 1]])
	clear_all()

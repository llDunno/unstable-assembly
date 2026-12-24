extends Node
## Test tool: runs the physics and frame callbacks of every script by hand and times each, so a slow tick shows who took the time.
## int_soak.sh passes it with a sixth argument: tests/int_soak.sh town barricade 3 30 33540 --prof
var phys: Array[Node] = []
var procs: Array[Node] = []
var sum := {}          ## name -> [usec, calls, worst usec]
var worst: Array = []  ## [total usec, {name: usec}] of the slowest ticks
var ticks := 0
var totals: Array[float] = []
var _frame := {}
var _frame_us := 0
var _outside_us := 0
var _end_us := 0

func _ready() -> void:
	Net.prof_rx = {}
	process_priority = -100000; process_physics_priority = -100000
	for n in get_tree().root.find_children("*", "", true, false): _take(n)
	get_tree().node_added.connect(func(n: Node) -> void: _later.append(n))
var _later: Array[Node] = []

func _take(n: Node) -> void:
	if n == self or n == get_parent() or n.get_script() == null: return
	if n.is_physics_processing() and n.has_method("_physics_process"): n.set_physics_process(false); phys.append(n)
	if n.is_processing() and n.has_method("_process"): n.set_process(false); procs.append(n)

func _adopt() -> void:
	var l := _later; _later = []
	for n in l: if is_instance_valid(n) and n.is_inside_tree(): _take(n)

func _run(list: Array[Node], m: StringName, dt: float) -> void:
	var dead := false
	for n in list:
		if not is_instance_valid(n) or not n.is_inside_tree(): dead = true; continue
		var t0 := Time.get_ticks_usec()
		n.call(m, dt)
		var us := Time.get_ticks_usec() - t0
		if not is_instance_valid(n): dead = true; continue
		var k: String = n.get_script().resource_path.get_file().get_basename() + ("" if m == &"_physics_process" else " (frame)")
		_frame[k] = int(_frame.get(k, 0)) + us; _frame_us += us
	if dead: list.assign(list.filter(func(x: Variant) -> bool: return is_instance_valid(x) and (x as Node).is_inside_tree()))

func _physics_process(dt: float) -> void:
	_close()
	_adopt()
	_run(phys, &"_physics_process", dt)

func _process(dt: float) -> void:
	_run(procs, &"_process", dt)

func _close() -> void:
	if _frame_us == 0: return
	ticks += 1; totals.append(_frame_us / 1000.0)
	for k: String in _frame:
		var e: Array = sum.get(k, [0, 0, 0]); e[0] += _frame[k]; e[1] += 1; e[2] = maxi(e[2], _frame[k]); sum[k] = e
	if worst.size() < 8 or _frame_us > worst[-1][0]:
		worst.append([_frame_us, _frame, ticks]); worst.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0]); worst.resize(mini(8, worst.size()))
	_frame = {}; _frame_us = 0

func report() -> void:
	if Net.prof_rx != null and not Net.prof_rx.is_empty():
		var ms: Array = Net.prof_rx.keys(); ms.sort_custom(func(a: int, b: int) -> bool: return Net.prof_rx[a][0] > Net.prof_rx[b][0])
		var tot := 0
		for m: int in ms: tot += Net.prof_rx[m][0]
		print("[prof] client messages handled while the network is polled (outside the ticks above): %.2f ms per tick on average" % [float(tot) / 1000.0 / maxi(1, ticks)])
		for m: int in ms.slice(0, 8): print("[prof]   message %d: %d calls, mean %.3f ms, worst %.2f ms" % [m, Net.prof_rx[m][1], float(Net.prof_rx[m][0]) / 1000.0 / maxi(1, Net.prof_rx[m][1]), float(Net.prof_rx[m][2]) / 1000.0])
	if totals.is_empty(): return
	totals.sort()
	print("[prof] scripts per tick: p50 %.2f p95 %.2f p99 %.2f max %.2f ms over %d ticks" % [totals[totals.size() / 2], totals[int(totals.size() * 0.95)], totals[int(totals.size() * 0.99)], totals[-1], ticks])
	var keys := sum.keys(); keys.sort_custom(func(a: String, b: String) -> bool: return sum[a][0] > sum[b][0])
	for k: String in keys.slice(0, 14): print("[prof] %-28s mean %.3f ms  worst %.2f ms" % [k, sum[k][0] / 1000.0 / ticks, sum[k][2] / 1000.0])
	for w: Array in worst:
		var d: Dictionary = w[1]; var ks := d.keys(); ks.sort_custom(func(a: String, b: String) -> bool: return d[a] > d[b])
		print("[prof] tick %d: %.2f ms: %s" % [w[2], w[0] / 1000.0, ", ".join(ks.slice(0, 5).map(func(k: String) -> String: return "%s %.2f" % [k, d[k] / 1000.0]))])

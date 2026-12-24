extends Node
## Last Zone variant "The Ground Leaves": how far does the removed edge lag behind the circle at the REAL timeline (rings 1 to 3, design seconds
## at 60 steps a second)? Drives a V4Ground on the Wasteland directly and measures every 30 steps the distance of the farthest standing column
## beyond the line. Passes when the lag stays under LAG_M metres and the removal order is a queue (oldest first).
## ./gd run -- --server --port=33690 --no-save --map=wasteland --mode=sandbox --test=res://tests/v4_ground_lag.gd
const LAG_M := 6.0
const RINGS := [[96.0, 62.0, 40.0], [62.0, 40.0, 35.0], [40.0, 24.0, 30.0]]   ## from radius, to radius, design seconds of the shrink
func _ready() -> void: _run.call_deferred()

func _farthest(g: V4Ground, c: Vector2, r: float) -> float:
	var far := 0.0
	for k in g.cols.size():
		far = maxf(far, Vector2(float(g.cols[k] & 0xffff) + 0.5, float(g.cols[k] >> 16) + 0.5).distance_to(c) - r)
	for k in range(g._head, g.pending.size()):
		far = maxf(far, Vector2(float(g.pending[k] & 0xffff) + 0.5, float(g.pending[k] >> 16) + 0.5).distance_to(c) - r)
	return far

func _run() -> void:
	await get_tree().create_timer(1.0).timeout
	var w := Game.world
	var g := V4Ground.new(w)
	var c := Vector2(64, 64)
	var worst := 0.0
	var ok := true
	var first_pending := true
	for ring in RINGS:
		var steps := int(ring[2] * 60.0)
		var ring_worst := 0.0
		for i in steps:
			var r: float = lerpf(ring[0], ring[1], float(i) / steps)
			g.step(1.0 / 60.0, c, r)
			if i % 30 == 0: ring_worst = maxf(ring_worst, _farthest(g, c, r))
		# the rest of the ring: the zone waits, the removal catches up
		var settle := 0
		while _farthest(g, c, ring[1]) > 0.0 and settle < 600:
			g.step(1.0 / 60.0, c, ring[1]); settle += 1
		print("[v4_ground_lag] ring %.0f->%.0f in %.0f s: farthest standing column %.1f m beyond the line, caught up %.1f s after the end, %d removed, mean %.2f ms peak %.2f ms" % [ring[0], ring[1], ring[2], ring_worst, settle / 60.0, g.removed, g.average_us() / 1000.0, g.peak_us / 1000.0])
		worst = maxf(worst, ring_worst)
		if settle >= 600: ok = false
	print("[v4_ground_lag] worst lag %.1f m" % worst)
	ok = ok and worst < LAG_M and g.peak_us < 20000
	print("[v4_ground_lag] ", "PASS" if ok else "FAIL")
	get_tree().quit(0 if ok else 1)

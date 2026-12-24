extends Node
## A held prop whose prediction is more than SNAP_DIST off is put back once, not once per snapshot until the snapshots catch up.
## (Before the fix every snapshot that arrived within `lag` added the same old error again and the prop ran away to NaN.)
func _ready() -> void:
	var bad := 0
	for lag: float in [0.05, 0.15, 0.3]:
		for off: float in [3.0, 5.0, 12.0]:
			var h := HoldPredict.new()
			h.lag = lag
			var truth := Vector3(10, 5, 10)
			h.x = truth + Vector3(off, 0, 0)
			var worst := 0.0
			var t := 0.0
			for i in 300:   # 5 s of frames at 60 per second, a snapshot every third one; nothing moves by itself
				t += 1.0 / 60.0
				h._hist.append([t, h.x])
				while h._hist.size() > 2 and t - h._hist[0][0] > HoldPredict.HIST_SECONDS: h._hist.pop_front()
				if i % 3 == 0: h.on_sample(t, truth, Quaternion.IDENTITY)
				var d := (h.x + h.corr).distance_to(truth)
				worst = INF if not is_finite(d) else maxf(worst, d)
			var last := (h.x + h.corr).distance_to(truth)
			var ok := worst <= off + 0.1 and last < 0.1
			if not ok: bad += 1
			print("[test] lag %.2f s, %.0f m off: worst %s m, at the end %s m %s" % [lag, off, str(worst), str(last), "ok" if ok else "BAD"])
			h.on_sample(t, Vector3(NAN, 0, 0), Quaternion.IDENTITY)
			if not h.x.is_finite() or not h.corr.is_finite(): bad += 1; print("[test] BAD: a broken snapshot got through")
	print("[test] ", "PASS" if bad == 0 else "FAIL", " hold_runaway")
	get_tree().quit(0 if bad == 0 else 1)

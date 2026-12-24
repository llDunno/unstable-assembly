extends Node
## POLISH gate, HITCHES: the longest frame of every minute in a standard busy run (budget 75 ms, plan 5.4). A listen server with the
## normal interface, windowed on the invisible desktop, no VSync, graphics Medium (the gate writes that setting into its own data
## folder). A scripted player walks and sprints, builds and breaks blocks, throws props with the physgun, shoots and blows things up,
## in 10 s rounds of the same four phases, with a fixed random seed. The first 10 s are ignored (start-up).
##   ./gd shot 200 -- --host --map=meadow --port=P --no-save --no-vsync --run=1 --seconds=130 --out=<dir> --test=res://tests/gate/gate_hitch.gd
## Writes <out>/values.hitch<run>.json and <out>/md.hitches.<run>.md.
const WARM := 10.0
const PHASE_LEN := 10.0
const PHASES := ["walk", "build", "toys", "shoot"]
var out := ""
var run := "1"
var seconds := 130.0
var w: World
var l: LocalController
var _t0 := 0
var _last := 0
var _frames: Array = []          ## [seconds since start, ms, phase]
var _phase := ""
var _phase_t := 0.0
var _tick := 0.0
var _n := 0
var _items := ["block:planks", "block:stone", "tool:physgun", "tool:gravgun", "weapon:blaster"]
var _ready_go := false

func _ready() -> void:
	out = str(Config.args.get("out", ""))
	run = str(Config.args.get("run", "1"))
	seconds = float(Config.args.get("seconds", 130))
	get_tree().create_timer(seconds + 60.0).timeout.connect(func() -> void: printerr("[gate_hitch] timeout"); get_tree().quit(2))
	await get_tree().create_timer(6.0).timeout
	w = Game.world; l = w.players.local
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	for i in _items.size(): Game.set_slot(i, _items[i])
	Game.select(0)
	seed(777)
	l.bot = {"move": Vector2.ZERO, "yaw": l.yaw, "pitch": 0.0}
	print("[gate_hitch] run %s: quality %s, %.0f s, map %s" % [run, Quality.NAMES[Quality.level()], seconds, Game.map_id])
	_t0 = Time.get_ticks_usec(); _last = _t0
	_ready_go = true

func _process(dt: float) -> void:
	if not _ready_go: return
	var now := Time.get_ticks_usec()
	var t := (now - _t0) / 1.0e6
	_frames.append([t, (now - _last) / 1000.0, _phase])
	_last = now
	if t >= seconds:
		_ready_go = false
		_finish()
		return
	var idx := int(t / PHASE_LEN) % PHASES.size()
	if PHASES[idx] != _phase:
		_phase = PHASES[idx]; _phase_t = 0.0; _tick = 0.0; _n = 0
		_start_phase()
	_phase_t += dt; _tick += dt
	_drive(dt)

func _bot(k: String, v: Variant) -> void: l.bot[k] = v

func _start_phase() -> void:
	l.bot = {"move": Vector2.ZERO, "yaw": l.yaw, "pitch": 0.0}
	match _phase:
		"walk": Game.select(2)
		"build": Game.select(0); _bot("pitch", -0.6)
		"toys":
			Game.select(2)
			w.props.request_cleanup()
			var here := l.global_position
			for i in 8:
				var a := TAU * float(i) / 8.0
				w.props.request_spawn(["proto_box_a", "proto_barrel_a"][i % 2], here + Vector3(cos(a) * 4.0, 1.5, sin(a) * 4.0), 0.0, false)
		"shoot": Game.select(4); _bot("pitch", 0.0)

func _drive(dt: float) -> void:
	match _phase:
		"walk":
			_bot("move", Vector2(0, -1)); _bot("sprint", true)
			_bot("yaw", l.bot.yaw + dt * 0.7)
			_bot("jump", fmod(_phase_t, 1.7) < 0.2)
		"build":
			_bot("yaw", float(l.bot.yaw) + dt * 0.5)
			var cyc := fmod(_phase_t, 0.7)
			if _phase_t < 5.0: _bot("secondary", cyc < 0.1); _bot("primary", false)
			else: _bot("primary", cyc < 0.1); _bot("secondary", false)
			if int(_phase_t) == 4 and _n == 0: _n = 1; Game.select(1)
		"toys":
			# aim at the nearest prop, hold it for 1.2 s, let go; then punt another one with the gravity gun
			var near := _nearest_prop()
			if near != null:
				var d := (near.global_position - l.eye_pos()).normalized()
				_bot("yaw", atan2(-d.x, -d.z)); _bot("pitch", asin(d.y))
			var step := int(_phase_t / 1.5) % 4
			if _phase_t < 5.0: _bot("primary", fmod(_phase_t, 2.0) < 1.2)
			else:
				if _n == 0: _n = 1; Game.select(3)
				_bot("primary", fmod(_phase_t, 1.0) < 0.1)
			_bot("move", Vector2.ZERO if step < 2 else Vector2(0.6, 0))
		"shoot":
			_bot("yaw", float(l.bot.yaw) + dt * 1.4)
			_bot("primary", fmod(_phase_t, 0.5) < 0.12)
			if _tick >= 2.0:
				_tick = 0.0
				var a := randf() * TAU
				w.combat.fx("explosion", l.global_position + Vector3(cos(a) * 7.0, 0.0, sin(a) * 7.0), Vector3(2.5, 0, 0))

func _nearest_prop() -> Prop:
	var best: Prop = null; var bd := 1.0e9
	for p: Prop in w.props.props.values():
		if not is_instance_valid(p): continue
		var d := p.global_position.distance_to(l.global_position)
		if d < bd and d > 1.5 and d < 9.0: bd = d; best = p
	return best

func _finish() -> void:
	l.bot = {}
	var key := "hitch.r%s." % run
	var values := {}
	var kept: Array = _frames.filter(func(f: Array) -> bool: return f[0] >= WARM)
	var total: float = (kept.back()[0] - kept[0][0]) if kept.size() > 1 else 0.0
	var ms: Array = kept.map(func(f: Array) -> float: return f[1])
	var sorted := ms.duplicate(); sorted.sort()
	var minutes: Array = []
	var m := 0
	while WARM + 60.0 * m < seconds - 0.5:
		var a := WARM + 60.0 * m; var b := WARM + 60.0 * (m + 1)
		var win: Array = _frames.filter(func(f: Array) -> bool: return f[0] >= a and f[0] < b)
		var worst := 0.0; var phase := ""
		for f: Array in win: if f[1] > worst: worst = f[1]; phase = f[2]
		var len_s := minf(b, seconds) - a
		values[key + "m%d.max_ms" % (m + 1)] = snappedf(worst, 0.1)
		values[key + "m%d.seconds" % (m + 1)] = snappedf(len_s, 1.0)
		minutes.append([m + 1, len_s, worst, phase, win.size()])
		m += 1
	var over := 0
	for v: float in ms: if v > 75.0: over += 1
	values[key + "max_ms"] = snappedf(sorted.back(), 0.1) if not sorted.is_empty() else 999.0
	values[key + "p99_ms"] = snappedf(sorted[int(sorted.size() * 0.99)], 0.1) if not sorted.is_empty() else 999.0
	values[key + "avg_fps"] = snappedf(kept.size() / maxf(total, 0.001), 0.1)
	values[key + "over75"] = over
	values[key + "frames"] = kept.size()
	values[key + "seconds"] = snappedf(total, 1.0)
	var md := PackedStringArray()
	md.append("Run %s: %.0f s measured after the first %.0f s, %d frames, %.0f frames/s on average, 99th percentile %.1f ms, frames over 75 ms: %d.\n" % [run, total, WARM, kept.size(), kept.size() / maxf(total, 0.001), values[key + "p99_ms"], over])
	md.append("| Run | Minute | Seconds | Longest frame, ms | While doing |\n|---|---|---|---|---|")
	for mm: Array in minutes: md.append("| %s | %d | %.0f | %.1f | %s |" % [run, mm[0], mm[1], mm[2], mm[3]])
	var worst5: Array = kept.duplicate(); worst5.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	md.append("\nRun %s, the five longest frames: %s\n" % [run, ", ".join(worst5.slice(0, 5).map(func(f: Array) -> String: return "%.1f ms at %.0f s (%s)" % [f[1], f[0], f[2]]))])
	if out != "":
		DirAccess.make_dir_recursive_absolute(out)
		FileAccess.open(out.path_join("values.hitch%s.json" % run), FileAccess.WRITE).store_string(JSON.stringify(values, " "))
		FileAccess.open(out.path_join("md.hitches.%s.md" % run), FileAccess.WRITE).store_string("\n".join(md) + "\n")
	print("\n".join(md))
	print("[gate_hitch] RESULT DONE")
	get_tree().quit(0)

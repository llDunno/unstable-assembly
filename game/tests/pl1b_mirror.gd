extends Node
## Wave 2, item 83: other players' props are drawn at render rate. Measures, for every drawn frame, how far a mirror is from where the snapshots say it
## is at the time of that frame, and what riders, ropes, welds and a crowd of 300 cost. Run through tests/pl1b_mirror.sh (a dedicated server and a headless
## client; the client reports one line starting with "[m] RESULT").
##   server: ./gd run -- --server --map=flatgrass --mode=sandbox --port=P --no-save --scene=S --test=res://tests/pl1b_mirror.gd
##   client: ./gd run -- --connect=127.0.0.1:P --no-ui --no-save --scene=S --mirror=new|old --fps=N --lag=MS --loss=PERCENT --secs=T --test=...
## Scenes: fly (a box on a circle at 20 m/s), lift (the player stands on a pallet that circles and rises), car (the player sits in a car that flies a circle),
## rope (a box on a rope behind a mover), weld (two welded boxes), crowd (300 boxes). --mirror=old switches Prop.render_rate_mirrors off (the 60 Hz tick of before).
var scene := "fly"
var mode := "new"
var fps := 0
var secs := 6.0
var lag_ms := 0
var loss := 0.0
var w: World
var l: LocalController
var _movers: Array = []     ## server: [{p, f}] with f(t) -> [position, velocity]
var _t := 0.0
var _teleported := false
var _frames0 := 0           ## physics frame at which the movers began (host: to turn a drawn frame into script time)
var _car: Prop
var _pallet: Prop

func _ready() -> void:
	scene = str(Config.args.get("scene", "fly")); mode = str(Config.args.get("mirror", "new"))
	fps = int(Config.args.get("fps", 0)); secs = float(Config.args.get("secs", 6.0))
	lag_ms = int(Config.args.get("lag", 0)); loss = float(Config.args.get("loss", 0.0)) * 0.01
	set_physics_process(false)
	process_physics_priority = 1000
	if Config.args.has("host"):   # a listen host: the bodies are real, drawn interpolated (Prop._auto_smooth) when mirror=new
		Prop.render_rate_mirrors = mode == "new"
		_server.call_deferred()
		return
	if Config.is_dedicated(): _server(); return
	get_tree().create_timer(secs + 60.0).timeout.connect(func() -> void: printerr("[m] timeout"); get_tree().quit(2))
	Game.session_ready.connect(_client, CONNECT_ONE_SHOT)

# --- server ---------------------------------------------------------------------------------------
func _circle(c: Vector3, r: float, speed: float, phase: float, rise := 0.0, rise_hz := 0.0) -> Callable:
	var om := speed / r
	return func(t: float) -> Array:
		var a := om * t + phase
		var pos := c + Vector3(cos(a) * r, rise * sin(TAU * rise_hz * t) if rise > 0.0 else 0.0, sin(a) * r)
		var vel := Vector3(-sin(a) * r * om, rise * TAU * rise_hz * cos(TAU * rise_hz * t) if rise > 0.0 else 0.0, cos(a) * r * om)
		return [pos, vel]

func _mover(p: Prop, f: Callable) -> void:
	p.gravity_scale = 0.0; p.linear_damp = 0.0; p.angular_damp = 8.0; p.can_sleep = false; p.sleeping = false
	_movers.append({"p": p, "f": f})

func _server() -> void:
	while true:
		await get_tree().create_timer(0.4).timeout
		w = Game.world
		if w == null: continue
		var peer: PlayerInfo = null
		for p: PlayerInfo in Game.players.values():
			if p.ready and p.alive and (p.id > 1 or Config.args.has("host")): peer = p
		if peer == null: continue
		break
	var base := Vector3(w.voxels.size) * 0.5
	var ground := float(w.voxels.height_at(floori(base.x), floori(base.z)))
	var c := Vector3(base.x, ground + 5.0, base.z)
	print("[m] server scene ", scene, " centre ", c)
	match scene:
		"fly":
			_mover(w.props.spawn("proto_box_a", Transform3D(Basis(), c + Vector3(20, 0, 0)), 0, false), _circle(c, 20.0, 20.0, 0.0))
		"lift":
			_pallet = w.props.spawn("proto_pallet_large", Transform3D(Basis(), c + Vector3(10, 0, 0)), 0, false)
			_mover(_pallet, _circle(c, 10.0, 10.0, 0.0, 2.0, 0.1))   # a lift that also drifts: 10 m/s sideways, up to 1.3 m/s up and down
		"car":
			_car = w.props.spawn("vehicle_car_sedan", Transform3D(Basis(), c + Vector3(12, 0, 0)), 0, false)
			_mover(_car, _circle(c, 15.0, 15.0, 0.0))
		"rope":
			var a := w.props.spawn("proto_box_a", Transform3D(Basis(), c + Vector3(15, 0, 0)), 0, false)
			var b := w.props.spawn("proto_box_a", Transform3D(Basis(), c + Vector3(15, -2.5, 0)), 0, false)
			_mover(a, _circle(c, 15.0, 14.0, 0.0))
			w.constraints.add("rope", a.pid, b.pid, {"la": Vector3(0, -0.4, 0), "lb": Vector3(0, 0.4, 0), "len": 1.6})
			if Config.args.has("host"):   # a lamp on shown_parent(): it must sit on the drawn pose too
				var marker := Node3D.new(); a.shown_parent().add_child(marker); marker.position = Vector3(0.3, 0.9, 0); a.set_meta("marker", marker)
			if Config.args.has("host"): w.constraints.add("thruster", a.pid, 0, {"pos": Vector3(0.5, 0, 0), "dir": Vector3(0, 1, 0), "power": 0.0})   # a piece that sits on the body: drawn on its shown pose too
		"weld":
			var a := w.props.spawn("proto_box_a", Transform3D(Basis(), c + Vector3(15, 0, 0)), 0, false)
			var b := w.props.spawn("proto_box_a", Transform3D(Basis(), c + Vector3(15, 0, 1.1)), 0, false)
			_mover(a, _circle(c, 15.0, 14.0, 0.0))
			_mover(b, _circle(c + Vector3(0, 0, 0), 15.0, 14.0, 0.07))   # about 1 m further along the circle: the weld keeps them together
			w.constraints.add("weld", a.pid, b.pid, {})
		"crowd":
			for i in 300:
				var r := 8.0 + float(i % 17) * 3.0
				var f := _circle(c + Vector3(0, float(i % 5) * 1.5 - 2.5, 0), r, 6.0 + float(i % 9), float(i) * 0.7)
				var p := w.props.spawn("proto_box_a", Transform3D(Basis(), (f.call(0.0) as Array)[0]), 0, false)
				if p != null:
					p.collision_layer = 0; p.collision_mask = 0   # the server bodies pass through each other: only their mirrors are of interest
					_mover(p, f)
	print("[m] server props ", w.props.props.size(), " movers ", _movers.size())
	_frames0 = Engine.get_physics_frames()
	set_physics_process(true)
	if Config.args.has("host"): await _host_measure(); return
	if scene == "lift" or scene == "car":
		await get_tree().create_timer(3.0).timeout
		var tgt: Prop = _pallet if scene == "lift" else _car
		for p: PlayerInfo in Game.players.values():
			if p.ready and p.alive and p.id > 1:
				if scene == "lift":
					var top := tgt.global_position + Vector3(0, 0.45, 0)
					w.players.teleport(p, Transform3D(Basis(), top))
					print("[m] server put the player on the pallet at ", top)
				else:
					w.players.teleport(p, Transform3D(Basis(), tgt.global_position + Vector3(2.0, 0, 0)))
					await get_tree().create_timer(0.3).timeout
					print("[m] server seat: ", w.vehicles.enter(p, tgt, 0))
					w.vehicles._sims.erase(tgt.pid)   # the car is a plain moving body for this test: the script drives it, not the driving model

func _physics_process(dt: float) -> void:
	_t += dt
	for m: Dictionary in _movers:
		var p: Prop = m.p
		if p == null or not is_instance_valid(p): continue
		var s: Array = (m.f as Callable).call(_t)
		var pos: Vector3 = s[0]; var vel: Vector3 = s[1]
		p.sleeping = false
		p.linear_velocity = vel + (pos - p.global_position) * 6.0

# --- client ---------------------------------------------------------------------------------------
# --- the listen host: the bodies are real and drawn between physics ticks ---------------------------------------
func _host_measure() -> void:
	l = w.players.local
	Engine.max_fps = fps
	await get_tree().create_timer(3.0).timeout
	var meter := Meter.new(); meter.starter = Starter.new(); add_child(meter.starter); add_child(meter)
	meter.host = true; meter.cons = w.constraints
	for p: Prop in w.props.props.values(): meter.targets.append(p)
	await get_tree().create_timer(0.5).timeout
	meter.running = true
	var t0 := Time.get_ticks_usec()
	await get_tree().create_timer(secs).timeout
	meter.running = false
	var el := (Time.get_ticks_usec() - t0) * 0.000001
	var st: Array = meter.steps.duplicate(); st.sort()
	var res := {"scene": scene, "host": true, "mirror": mode, "fps_cap": fps, "frames": meter.frames, "fps": snappedf(meter.frames / el, 0.1), "moved_share": snappedf(float(meter.changed) / maxf(meter.frames, 1), 0.01)}
	if not st.is_empty(): res["step_ratio_p05"] = snappedf(st[int(st.size() * 0.05)], 0.01); res["step_ratio_p95"] = snappedf(st[int(st.size() * 0.95)], 0.01); res["step_ratio_max"] = snappedf(st.back(), 0.01)
	if not meter.rope_err.is_empty():
		var r: Array = meter.rope_err.duplicate(); r.sort(); res["rope_err_max_cm"] = snappedf(r.back() * 100.0, 0.01); res["rope_err_p95_cm"] = snappedf(r[int(r.size() * 0.95)] * 100.0, 0.01)
	if scene == "fly" and not _movers.is_empty() and meter.trace.size() > 20: res.merge(_trace_error(meter.trace))
	print("[m] RESULT ", JSON.stringify(res))
	get_tree().quit(0)

## Position error of the drawn host body per drawn frame against the path the script drives it on (a circle f(t)). Where the body is at a physics frame is only
## known up to a constant lag of the physics (the speed control pulls it towards f), so the lag is fitted (best constant shift of the clock, in ticks) and reported:
## "lag_ticks" is how far behind the script clock the picture is on average, "err_p95_cm" what is left per drawn frame once that constant is taken out. The
## body trails its path by a steady radial offset of the speed control (about 3 cm at 20 m/s), which is in err_p95_cm in both modes; "spread_cm" (95th minus 5th
## percentile) is the part that changes from frame to frame, the unevenness of the picture.
func _trace_error(trace: Array) -> Dictionary:
	var f: Callable = _movers[0].f
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	var best := {"err_p95_cm": INF}
	var shift := -3.0
	while shift <= 3.0:
		var errs: Array = []
		for e: Array in trace:
			var t := (float(e[0]) - float(_frames0) + shift) * dt
			errs.append(((f.call(t) as Array)[0] as Vector3).distance_to(e[1]))
		errs.sort()
		var p95: float = errs[int(errs.size() * 0.95)]
		if p95 * 100.0 < best.err_p95_cm: best = {"err_p95_cm": snappedf(p95 * 100.0, 0.01), "err_max_cm": snappedf(errs.back() * 100.0, 0.01), "lag_ticks": snappedf(-shift, 0.05), "spread_cm": snappedf((p95 - errs[int(errs.size() * 0.05)]) * 100.0, 0.01)}
		shift += 0.05
	return best

## Stamps the start of every frame (before every other _process): the poses are compared at that moment, so a slow node later in the frame cannot make an error.
class Starter extends Node:
	var t := 0.0
	func _init() -> void: process_priority = -1000
	func _process(_dt: float) -> void: t = Time.get_ticks_usec() * 0.000001

class Meter extends Node:
	var starter: Starter
	var host := false
	var targets: Array = []          ## Props whose drawn pose is compared with the pose of this very moment
	var rider: LocalController
	var ride_of: Prop
	var errs: Array = []             ## per frame: worst distance (m) between a target as drawn and as it should be
	var steps: Array = []            ## per frame: distance a target moved / (speed it should have * frame time)
	var trace: Array = []            ## host: [physics frame + fraction, drawn position] of the first target in every drawn frame
	var changed := 0
	var riding := 0
	var frames := 0
	var rel: Array = []              ## per frame: rider relative to the thing it rides (metres, local space)
	var rope_err: Array = []
	var weld_rel: Array = []
	var cost_us := 0
	var _prev := {}
	var _last_t := 0.0
	var _dts: Array = []
	var cons: ConstraintManager
	var running := false

	func _init() -> void: process_priority = 1000

	func _process(_dt: float) -> void:
		if not running: return
		var now := starter.t
		if _last_t > 0.0: _dts.append(now - _last_t)
		var dt := now - _last_t if _last_t > 0.0 else 0.0
		_last_t = now
		frames += 1
		var worst := 0.0
		if host:
			for p: Prop in targets:
				if not is_instance_valid(p): continue
				var shown := p.shown_xf().origin
				if _prev.has(p.pid) and dt > 0.0:
					var d: float = shown.distance_to(_prev[p.pid])
					if d > 0.0: changed += 1
					var v := p.linear_velocity.length()
					if v > 0.5: steps.append(d / (v * dt))
				_prev[p.pid] = shown
				if p.has_meta("marker"): rope_err.append((p.get_meta("marker") as Node3D).global_position.distance_to(p.shown_xf() * Vector3(0.3, 0.9, 0)))
				if p == targets[0]: trace.append([float(Engine.get_physics_frames()) + Engine.get_physics_interpolation_fraction(), shown])
			if cons != null:   # ropes and thrusters against the pose that is drawn (shown_xf), not the tick
				for c: Variant in cons.cons.values():
					if c.vis == null or not is_instance_valid(c.vis): continue
					var pa: Prop = Game.world.props.get_prop(c.a)
					if pa == null: continue
					if c.kind == "rope":
						var pb: Prop = Game.world.props.get_prop(c.b)
						if pb == null: continue
						var xf: Transform3D = c.vis.global_transform
						var wa: Vector3 = pa.shown_xf() * (c.params.la as Vector3); var wb: Vector3 = pb.shown_xf() * (c.params.lb as Vector3)
						rope_err.append(maxf((xf.origin - xf.basis.y * 0.5).distance_to(wa), (xf.origin + xf.basis.y * 0.5).distance_to(wb)))
					elif c.kind == "thruster":
						rope_err.append(c.vis.global_position.distance_to(pa.shown_xf() * (c.params.pos as Vector3)))
			return
		for p: Prop in targets:
			if not is_instance_valid(p): continue
			var drawn := p.global_transform
			var keep_t := p._posed_t; var keep_us := Prop.mirror_us; var keep_n := Prop.mirror_poses
			var snap := p.snap_xf
			p.mirror_pose(now)                       # the pose the snapshots give for this very moment
			var ideal := p.global_transform
			p._posed_t = keep_t; Prop.mirror_us = keep_us; Prop.mirror_poses = keep_n
			p.global_transform = drawn; p.snap_xf = snap
			worst = maxf(worst, drawn.origin.distance_to(ideal.origin))
			if _prev.has(p.pid) and dt > 0.0:
				var d: float = drawn.origin.distance_to(_prev[p.pid])
				if d > 0.0: changed += 1
				var v: float = ideal.origin.distance_to(_prev_ideal.get(p.pid, ideal.origin)) / dt if _prev_ideal.has(p.pid) else 0.0
				if v > 0.5: steps.append(d / (v * dt))
			_prev[p.pid] = drawn.origin; _prev_ideal[p.pid] = ideal.origin
		errs.append(worst)
		if worst > 0.2 and Config.args.has("outliers"):
			var q: Prop = targets[0]
			print("[m] outlier frame %d err %.1f cm dt %.1f ms posed %.2f ms after frame start, samples %d seg %.3f..%.3f rt %.3f" % [frames, worst * 100.0, dt * 1000.0, (q._posed_t - now) * 1000.0, q._samples.size(), q._seg_t0, q._seg_t1, now - Prop.INTERP])
		if rider != null and ride_of != null and frames % 72 == 1 and Config.args.has("debug"):
			print("[m] dbg t=%.1f player=%s floor=%s ride=%s pallet=%s vel=%s seat=%s" % [now, rider.global_position.snappedf(0.01), rider.is_on_floor(), rider.ride.prop != null, ride_of.global_position.snappedf(0.01), rider.velocity.snappedf(0.1), rider.seat != null])
		if rider != null and ride_of != null and is_instance_valid(ride_of) and (rider.seat != null or rider.ride.prop == ride_of):
			riding += 1
			var feet := rider.avatar.global_position if rider.avatar.visible else rider.cam.global_position - Vector3.UP * rider._eye_h
			rel.append(ride_of.global_transform.affine_inverse() * feet)
		if cons != null:
			for c: Variant in cons.cons.values():
				if c.kind == "rope" and c.vis != null and is_instance_valid(c.vis):
					var pa: Prop = Game.world.props.get_prop(c.a); var pb: Prop = Game.world.props.get_prop(c.b)
					if pa == null or pb == null: continue
					var wa: Vector3 = pa.to_global(c.params.la); var wb: Vector3 = pb.to_global(c.params.lb)
					var xf: Transform3D = c.vis.global_transform
					var e1 := (xf.origin - xf.basis.y * 0.5).distance_to(wa); var e2 := (xf.origin + xf.basis.y * 0.5).distance_to(wb)
					rope_err.append(maxf(e1, e2))
				elif c.kind == "weld":
					var pa2: Prop = Game.world.props.get_prop(c.a); var pb2: Prop = Game.world.props.get_prop(c.b)
					if pa2 != null and pb2 != null: weld_rel.append(pa2.global_transform.affine_inverse() * pb2.global_position)
	var _prev_ideal := {}

func _client() -> void:
	w = Game.world
	while w.players.local == null: await get_tree().process_frame
	l = w.players.local
	Prop.render_rate_mirrors = mode == "new"
	if lag_ms > 0 or loss > 0.0: _impair()
	if Config.args.has("debug"):
		for i in 28:
			await get_tree().create_timer(0.25).timeout
			var pal: Prop = null
			for pp: Prop in w.props.props.values(): pal = pp
			var cols := []
			for k in l.get_slide_collision_count(): cols.append("%s n=%s" % [l.get_slide_collision(k).get_collider(), l.get_slide_collision(k).get_normal().snappedf(0.01)])
			print("[m] early t=%.2f player=%s floor=%s ride=%s pallet=%s corr=%d cols=%s" % [i * 0.25, l.global_position.snappedf(0.01), l.is_on_floor(), l.ride.prop != null, pal.global_position.snappedf(0.01) if pal != null else "-", l.corr_echo, cols])
	await get_tree().create_timer(3.5).timeout
	var meter := Meter.new(); meter.starter = Starter.new(); add_child(meter.starter); add_child(meter)
	var mine: Array = []
	for p: Prop in w.props.props.values(): mine.append(p)
	if scene == "lift": await get_tree().create_timer(4.0).timeout
	match scene:
		"fly", "lift", "car": meter.targets = mine.slice(0, 1)
		"rope", "weld": meter.targets = mine; meter.cons = w.constraints
		"crowd": meter.targets = []
	if scene == "lift" or scene == "car":
		meter.rider = l
		for p: Prop in mine: if p.def_id == ("proto_pallet_large" if scene == "lift" else "vehicle_car_sedan"): meter.ride_of = p
		meter.targets = [meter.ride_of] if meter.ride_of != null else []
		if scene == "car":
			# the camera is the seat: first person or third, the seat's position is what must not trail
			pass
	print("[m] client scene %s mirror=%s fps=%d props=%d targets=%d rider=%s ride=%s player_seat=%s ground=%s" % [scene, mode, fps, w.props.props.size(), meter.targets.size(), meter.rider != null, meter.ride_of != null, l.seat != null, l.ride.prop != null])
	Engine.max_fps = fps
	await get_tree().create_timer(1.0).timeout
	Prop.mirror_us = 0; Prop.mirror_poses = 0; Prop.mirror_loop_us = 0
	var corr0 := l.corr_echo
	var t0 := Time.get_ticks_usec(); var p0 := Performance.get_monitor(Performance.TIME_PROCESS)
	meter.running = true
	var clk0: int = w.props._clock_n; var wall0 := Time.get_ticks_usec()
	var proc_sum := 0.0; var proc_n := 0
	var end := Time.get_ticks_msec() + int(secs * 1000.0)
	while Time.get_ticks_msec() < end:
		await get_tree().process_frame
		proc_sum += Performance.get_monitor(Performance.TIME_PROCESS) + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS); proc_n += 1
	meter.running = false
	var el := (Time.get_ticks_usec() - t0) * 0.000001
	var server_clock := float(w.props._clock_n - clk0) / PropNet.SNAP_HZ / ((Time.get_ticks_usec() - wall0) * 0.000001)   # seconds of server snapshot clock per second of ours: 1.0 is a server that keeps up
	var res := {"server_clock_rate": snappedf(server_clock, 0.001), "scene": scene, "mirror": mode, "fps_cap": fps, "lag_ms": lag_ms, "loss_pct": loss * 100.0, "frames": meter.frames, "fps": snappedf(meter.frames / el, 0.1),
		"mirror_us_per_frame": snappedf(float(Prop.mirror_us) / maxf(meter.frames, 1), 0.1), "poses_per_frame": snappedf(float(Prop.mirror_poses) / maxf(meter.frames, 1), 0.01), "loop_us_per_frame": snappedf(float(Prop.mirror_loop_us) / maxf(meter.frames, 1), 0.1),
		"script_ms_per_frame": snappedf(proc_sum / maxf(proc_n, 1) * 1000.0, 0.001), "corrections": l.corr_echo - corr0,
		"mover_frames": meter.errs.size()}
	if not meter.targets.is_empty():
		var e: Array = meter.errs.duplicate(); e.sort()
		var mean := 0.0
		for v: float in e: mean += v / maxf(e.size(), 1)
		res["err_mean_cm"] = snappedf(mean * 100.0, 0.01); res["err_p95_cm"] = snappedf(e[int(e.size() * 0.95)] * 100.0, 0.01) if not e.is_empty() else 0.0
		res["err_max_cm"] = snappedf(e.back() * 100.0, 0.01) if not e.is_empty() else 0.0
		res["moved_share"] = snappedf(float(meter.changed) / maxf(meter.frames, 1), 0.01)
		var st: Array = meter.steps.duplicate(); st.sort()
		if not st.is_empty(): res["step_ratio_p05"] = snappedf(st[int(st.size() * 0.05)], 0.01); res["step_ratio_p95"] = snappedf(st[int(st.size() * 0.95)], 0.01); res["step_ratio_max"] = snappedf(st.back(), 0.01)
	if not meter.rel.is_empty():
		var m := Vector3.ZERO
		for v: Vector3 in meter.rel: m += v / meter.rel.size()
		var dev: Array = []
		for v: Vector3 in meter.rel: dev.append(v.distance_to(m))
		dev.sort()
		res["rider_dev_p95_cm"] = snappedf(dev[int(dev.size() * 0.95)] * 100.0, 0.01); res["rider_dev_max_cm"] = snappedf(dev.back() * 100.0, 0.01)
		var jit: Array = []   # frame to frame: how far a frame's offset is from the mean of its neighbours (a steady drift cancels, a sawtooth does not)
		for i in range(1, meter.rel.size() - 1): jit.append((meter.rel[i] as Vector3).distance_to(((meter.rel[i - 1] as Vector3) + (meter.rel[i + 1] as Vector3)) * 0.5))
		jit.sort()
		if not jit.is_empty(): res["rider_jitter_p95_cm"] = snappedf(jit[int(jit.size() * 0.95)] * 100.0, 0.01); res["rider_jitter_max_cm"] = snappedf(jit.back() * 100.0, 0.01)
		res["rider_share"] = snappedf(float(meter.riding) / maxf(meter.frames, 1), 0.01); res["rider_rel_mean"] = str(m.snappedf(0.01)); res["rider_on_ground"] = l.ride.prop != null; res["rider_seated"] = l.seat != null
	if not meter.rope_err.is_empty():
		var r: Array = meter.rope_err.duplicate(); r.sort(); res["rope_err_max_cm"] = snappedf(r.back() * 100.0, 0.01); res["rope_err_p95_cm"] = snappedf(r[int(r.size() * 0.95)] * 100.0, 0.01)
	if not meter.weld_rel.is_empty():
		var m := Vector3.ZERO
		for v: Vector3 in meter.weld_rel: m += v / meter.weld_rel.size()
		var dev: Array = []
		for v: Vector3 in meter.weld_rel: dev.append(v.distance_to(m))
		dev.sort(); res["weld_dev_p95_cm"] = snappedf(dev[int(dev.size() * 0.95)] * 100.0, 0.01); res["weld_dev_max_cm"] = snappedf(dev.back() * 100.0, 0.01)
	print("[m] RESULT ", JSON.stringify(res))
	get_tree().quit(0)

## 100 ms (and a little jitter) of delay on every snapshot and a share of them lost: what the snapshot handlers see on a bad line. Delivery stays in
## order (ENet's ordered channel drops a late older packet; it never hands it over after a newer one).
var _last_due := {}
func _impair() -> void:
	for msg: int in [PropNet.SNAP, PropNet.POSE]:
		var orig: Callable = Net._client_h[msg]
		var lossy := msg == PropNet.SNAP
		Net._client_h[msg] = func(d: Array) -> void:
			if lossy and randf() < loss: return
			var now := Time.get_ticks_usec() * 0.000001
			var due := maxf(now + (lag_ms + randf_range(-10.0, 10.0)) * 0.001, float(_last_due.get(msg, 0.0)) + 0.001)
			_last_due[msg] = due
			if due > now: await get_tree().create_timer(due - now).timeout
			if orig.is_valid(): orig.call(d)

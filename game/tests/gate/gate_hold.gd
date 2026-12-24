extends "res://tests/b_hold.gd"
## POLISH gate, HELD PROP (items 20, 21, 22, 27): the physgun test of tests/b_hold.gd (a scripted mouse path drives a held prop of 5, 60
## and 500 kg), with a sweep of 90 degrees per second, and its numbers written as gate values. b_hold.gd is not changed; this file only
## overrides the path, adds samples per drawn frame and writes <out>/values.hold.<role>.lag<ms>.json.
##   host (lag 0):  ./gd run -- --host --map=void --port=P --no-ui --no-save --out=<dir> --test=res://tests/gate/gate_hold.gd
##   server:        ./gd run -- --server --map=void --port=P --no-save --lag=100 --test=res://tests/gate/gate_hold.gd
##   client:        ./gd run -- --no-ui --no-save --connect=127.0.0.1:P --name=Hold --lag=100 --out=<dir> --test=res://tests/gate/gate_hold.gd
## Values (cm unless said): hold.<role>.lag<ms>.<kg>.ray_max_cm = the furthest the grab point was from the aim ray during the 90 deg/s
## sweep (item 20); .step_max_cm = the longest move of the grab point between two drawn frames while resting and sweeping (item 21; the
## flick and the throw are fast on purpose and are listed as .step_flick_cm); .corr_max_cm = the largest sudden change of the gap
## between prop and aim between two frames (a jump the aim did not make); .settle_s = time to come within 5 cm after a 3 m step of the
## aim (item 22); .release_keep = the prop's speed in the first drawn frame after it stopped being held divided by its speed in the frame before, host only (item 27).
var _gv := {}
var _ray := []          ## per drawn frame while recording: [t, distance of the grab point from the aim ray]
var _was_held := false
var _prev_sp := 0.0
var _vals_dir := ""
var _kg := 0

func _ready() -> void:
	_vals_dir = str(Config.args.get("out", ""))
	if _vals_dir != "": Config.args["out"] = _vals_dir.path_join("hold_curves")   # the csv curves of b_hold stay out of the values folder
	super._ready()

func _ms() -> int: return int(lag * 1000.0 + 0.5)
func _tag() -> String: return "hold.%s.lag%d.%d." % [role, _ms(), _kg]

func _run() -> void:
	await super._run()
	if _vals_dir != "" and not _gv.is_empty():
		DirAccess.make_dir_recursive_absolute(_vals_dir)
		# item 22: the settle time must grow with the mass: the smaller of the two steps (5 to 60 kg, 60 to 500 kg), in ms
		var k := "hold.%s.lag%d." % [role, _ms()]
		if _gv.has(k + "5.settle_s") and _gv.has(k + "60.settle_s") and _gv.has(k + "500.settle_s"):
			_gv[k + "settle_rise_ms_min"] = snappedf(minf(float(_gv[k + "60.settle_s"]) - float(_gv[k + "5.settle_s"]), float(_gv[k + "500.settle_s"]) - float(_gv[k + "60.settle_s"])) * 1000.0, 1.0)
		var f := FileAccess.open(_vals_dir.path_join("values.hold.%s.lag%d.json" % [role, _ms()]), FileAccess.WRITE)
		f.store_string(JSON.stringify(_gv, " "))

## 90 degrees per second at the fastest (the item names that sweep) instead of the 118 of b_hold.
func _yaw_deg(t: float) -> float:
	var y := 0.0
	if t > T_REST1: y += 22.9 * sin(TAU * 0.625 * minf(t - T_REST1, T_SWEEP - T_REST1))
	if t > T_REST2: y += 40.0 * smoothstep(0.0, 0.15, t - T_REST2)
	if t > T_THROW: y += 70.0 * smoothstep(0.0, 0.25, t - T_THROW)
	return y

func _process(delta: float) -> void:
	var was := _recording
	super._process(delta)
	if not was or _ctx.is_empty() or _rec.is_empty(): return
	var l: LocalController = _ctx.l
	if not is_instance_valid(l): return
	var row: Array = _rec[_rec.size() - 1]
	var eye := l.eye_pos()
	var d: Vector3 = ((row[2] as Vector3) - eye).normalized()
	_ray.append([row[0], (((row[1] as Vector3) - eye).cross(d)).length()])
	# item 27 (host): the prop's speed in the frame it stops being held against the frame before
	if Net.is_server():
		var pr := _ctx.prop as Prop
		var sp := pr.linear_velocity.length()
		var held := pr.held_by != 0
		if _was_held and not held and _prev_sp > 1.0 and not _gv.has(_tag() + "release_keep"):
			_gv[_tag() + "speed_before"] = snappedf(_prev_sp, 0.01); _gv[_tag() + "speed_after"] = snappedf(sp, 0.01)
			_gv[_tag() + "release_keep"] = snappedf(sp / _prev_sp, 0.001)
		_was_held = held; _prev_sp = sp

func _one(kg: int, l: LocalController) -> void:
	_kg = kg; _ray = []; _was_held = false; _prev_sp = 0.0
	await super._one(kg, l)

func _resample() -> void:
	# the raw rows are one per drawn frame: the jumps are looked for here, before they are resampled to a fixed grid
	var tag := _tag()
	var worst_step := 0.0; var worst_flick := 0.0; var worst_corr := 0.0
	for i in range(1, _rec.size()):
		var a: Array = _rec[i - 1]; var b: Array = _rec[i]
		var step: float = ((b[1] as Vector3) - (a[1] as Vector3)).length()
		var corr: float = (((b[1] as Vector3) - (b[2] as Vector3)) - ((a[1] as Vector3) - (a[2] as Vector3))).length()
		if float(b[0]) < T_REST2 - 0.05:
			worst_step = maxf(worst_step, step); worst_corr = maxf(worst_corr, corr)
		else: worst_flick = maxf(worst_flick, step)
	_gv[tag + "step_max_cm"] = snappedf(worst_step * 100.0, 0.1)
	_gv[tag + "step_flick_cm"] = snappedf(worst_flick * 100.0, 0.1)
	_gv[tag + "corr_max_cm"] = snappedf(worst_corr * 100.0, 0.1)
	var ray_max := 0.0
	for r: Array in _ray:
		if r[0] >= T_REST1 + 0.3 and r[0] < T_SWEEP: ray_max = maxf(ray_max, r[1])
	_gv[tag + "ray_max_cm"] = snappedf(ray_max * 100.0, 0.1)
	super._resample()

func _report(kg: int, vel_after: Vector3) -> void:
	var tag := _tag()
	# item 22: seconds from the start of a 3 m step of the aim until the grab point stays within 5 cm of it (b_hold's own "settle")
	var t_end_step: Vector3 = _slice(T_STEP - 0.05, T_STEP)[0][2]
	var settle := T_STEP - T_REST2
	for r in _slice(T_REST2, T_STEP):
		if ((r[1] as Vector3) - t_end_step).length() > 0.05: settle = r[0] - T_REST2
	_gv[tag + "settle_s"] = snappedf(settle, 0.001)
	_gv[tag + "release_speed"] = snappedf(_release_speed, 0.01)
	super._report(kg, vel_after)

extends Node
## Physgun handling measurement: a fixed mouse path (degrees per second) drives a held prop of 5, 60 and 500 kg.
## Records the grab point every physics frame and prints position error, overshoot, jitter (high-frequency
## acceleration), visible delay, floor behaviour and the throw speed. Curves go to <out>/<label>_<role>_<kg>.csv.
##   ./gd run -- --host --map=void --port=P --no-ui --no-save --label=after --test=res://tests/b_hold.gd            (host)
##   server:  ./gd run -- --server --map=void --port=P --no-save --lag=60 --test=res://tests/b_hold.gd
##   client:  ./gd run -- --no-ui --connect=127.0.0.1:P --name=Hold --label=after --lag=60 --test=res://tests/b_hold.gd
## --lag=<ms> adds that much round trip time by delaying server-bound aim and tool messages and client-bound prop
## messages by half of it each. --only=<kg> measures one prop. Observers: --observe=1 records what a second client
## sees of the prop that --name=Hold moves (the holder publishes its path through chat-free test messages).
const DEFS := {5: "dungeon_keyring_hanging", 60: "proto_pallet_small", 500: "dungeon_wall_shelves"}
const MSG_OBS := 78
const DT := 1.0 / 120.0   ## analysis grid; frames are recorded as they are rendered and resampled to this
const T_REST1 := 1.0
const T_SWEEP := 4.2
const T_REST2 := 5.0
const T_STEP := 7.0
const T_FLOOR := 9.0
const T_THROW := 9.6   ## flick (300 deg/s) then release
const T_END := 10.4
var role := ""
var label := "run"
var lag := 0.0
var out_dir := ""
var w: World
var ok := true
var _rec: Array = []      ## per physics frame: [t, prop grab point, target, view yaw]
var _t := 0.0
var _recording := false
var _bot := {"move": Vector2.ZERO, "yaw": 0.0, "pitch": 0.0}
var _yaw0 := 0.0
var _pitch0 := 0.0
var _release_speed := 0.0
var _release_cap := 0.0
var _ctx := {}
var _group := 0           ## --group=N: N extra props welded to the held one; the report adds the stretch between them (offsets in the held prop's frame)
var _members: Array = []
var _mrec: Array = []     ## per frame: [t, offset of each member from the held prop]

func _ready() -> void:
	label = str(Config.args.get("label", "run"))
	lag = float(Config.args.get("lag", 0.0)) * 0.001
	out_dir = str(Config.args.get("out", ProjectSettings.globalize_path("res://").path_join("../deliver/curves")))
	DirAccess.make_dir_recursive_absolute(out_dir)
	if Config.is_dedicated():
		role = "server"
		w = Game.world
		_floor()
		if lag > 0.0: _delay_server()
		return
	role = "host" if Net.is_server() or Config.args.has("host") else "client"
	get_tree().create_timer(150.0).timeout.connect(func(): print("[hold] FAIL timeout"); get_tree().quit(1))
	if role == "host":
		await get_tree().process_frame
		w = Game.world
		_floor()
		await _wait(1.0)
		await _run()
	else:
		Game.session_ready.connect(_client_ready, CONNECT_ONE_SHOT)

func _floor() -> void:
	var f := StaticBody3D.new()
	f.collision_layer = Layers.WORLD; f.collision_mask = 0
	f.set_meta("kind", "decor")
	var cs := CollisionShape3D.new(); var s := BoxShape3D.new(); s.size = Vector3(300, 2, 300); cs.shape = s
	cs.position = Vector3(0, -1, 0)
	f.add_child(cs)
	w.add_child(f)

func _delay_server() -> void:
	for msg in [PropNet.TOOL_AIM, PropNet.TOOL_REQ]:
		var h: Array = Net._server_h[msg]
		var orig: Callable = h[0]
		h[0] = func(peer: int, d: Array) -> void:
			await get_tree().create_timer(lag * 0.5).timeout
			if orig.is_valid(): orig.call(peer, d)

func _delay_client() -> void:
	for msg: int in Net._client_h.keys():
		if msg < 40 or msg > 79: continue
		var orig: Callable = Net._client_h[msg]
		Net._client_h[msg] = func(d: Array) -> void:
			await get_tree().create_timer(lag * 0.5).timeout
			if orig.is_valid(): orig.call(d)

func _client_ready() -> void:
	w = Game.world
	_floor()
	await _wait(1.5)
	if lag > 0.0: _delay_client()
	await _run()

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _run() -> void:
	var l := w.players.local
	if l == null:
		print("[hold] FAIL no local player"); get_tree().quit(1); return
	Game.set_slot(0, "tool:physgun"); Game.select(0)
	for i in 50:
		if l.is_on_floor(): break
		await _wait(0.1)
	await _wait(1.0)
	_group = int(Config.args.get("group", 0))
	var only := int(Config.args.get("only", 0))
	if _group > 0 and only == 0: only = 60
	for kg: int in DEFS.keys():
		if only != 0 and kg != only: continue
		await _one(kg, l)
	print("[hold] DONE ", label, " ", role)
	get_tree().quit(0 if ok else 1)

func _one(kg: int, l: LocalController) -> void:
	_bot = {"move": Vector2.ZERO, "yaw": l.yaw, "pitch": 0.0}
	l.bot = _bot
	await _wait(0.5)
	_yaw0 = l.yaw; _pitch0 = 0.0
	var eye := l.eye_pos()
	var dir := Basis.from_euler(Vector3(0, _yaw0, 0)) * Vector3.FORWARD
	var pos := eye + dir * 6.0
	pos.y = eye.y
	for p: Prop in w.props.props.values(): if p.owner_peer == Net.my_id() and not p.user_frozen: w.props.remove(p.pid) if Net.is_server() else w.props.request_cleanup()
	await _wait(0.3)
	var mine := _count_mine()
	w.props.request_spawn(DEFS[kg], pos, 0.0, true)
	var prop: Prop = null
	for i in 40:
		await _wait(0.1)
		prop = _find(DEFS[kg])
		if prop != null: break
	if prop == null: print("[hold] FAIL ", kg, " kg: prop did not spawn"); ok = false; return
	await _wait(0.4)
	_members = []
	if _group > 0: await _make_group(prop, l, dir)
	# aim at the prop centre
	var to := (prop.global_position - l.eye_pos()).normalized()
	_bot.pitch = asin(to.y); _pitch0 = _bot.pitch
	await _wait(0.4)
	_bot.primary = true
	await _wait(1.2)
	var hnd := w.handler_for("tool:physgun") as ToolHandler
	if prop.held_by != Net.my_id() and w.tools.local_hold != prop.pid:
			print("[hold] FAIL ", kg, " kg: not holding (held_by ", prop.held_by, ", handler holding ", hnd.holding, ", ray ", hnd.ray().get("kind", "none"), " ", hnd.ray().get("ref", 0), " vs ", prop.pid, ", frozen ", prop.user_frozen, ", item ", Game.item(), ")"); ok = false; _bot.primary = false; return
	var dist := hnd.dist
	# record: one row per rendered frame, timed with the engine's own frame time
	_rec = []; _mrec = []; _t = 0.0
	_ctx = {"l": l, "prop": prop, "dist": dist, "released": false, "last_p": Vector3.ZERO}
	Engine.max_fps = 60
	_recording = true
	while _recording: await get_tree().process_frame
	_resample()
	var vel_after := prop.linear_velocity if Net.is_server() else Vector3.ZERO
	_report(kg, vel_after)
	_bot.primary = false
	await _wait(1.0)
	w.props.request_cleanup()
	if Net.is_server(): for p: Prop in w.props.props.values(): w.props.remove(p.pid)
	await _wait(0.6)

func _process(delta: float) -> void:
	if not _recording: return
	var l: LocalController = _ctx.l; var prop: Prop = _ctx.prop
	_t += delta
	var yaw := _yaw0 + _yaw_deg(_t) * PI / 180.0
	var pitch := _pitch0 + _pitch_deg(_t) * PI / 180.0
	_bot.yaw = yaw; _bot.pitch = pitch
	if _t >= T_THROW + 0.2 and not _ctx.released:
		_ctx.released = true
		_release_speed = prop.linear_velocity.length() if Net.is_server() else ((_grab(prop) - _ctx.last_p) / maxf(delta, 0.001)).length()
		_bot.primary = false
	var tgt: Vector3 = l.eye_pos() + Basis.from_euler(Vector3(pitch, yaw, 0)) * Vector3.FORWARD * float(_ctx.dist)
	var gp := _grab(prop)
	_ctx.last_p = gp
	_rec.append([_t, gp, tgt, yaw])
	if not _members.is_empty():
		var row: Array = [_t]
		var hx := prop.shown_xf()
		for m: Prop in _members: row.append(hx.basis.inverse() * (m.shown_xf().origin - hx.origin))   # in the held prop's frame: a rigid group keeps it constant
		_mrec.append(row)
	if _t >= T_END: _recording = false

func _resample() -> void:
	var out: Array = []
	var t := 0.0; var i := 0
	var n := _rec.size()
	while t < _rec[n - 1][0] and i < n - 1:
		while i < n - 2 and _rec[i + 1][0] <= t: i += 1
		var a: Array = _rec[i]; var b: Array = _rec[i + 1]
		var f := clampf((t - a[0]) / maxf(b[0] - a[0], 0.0001), 0.0, 1.0)
		out.append([t, (a[1] as Vector3).lerp(b[1], f), (a[2] as Vector3).lerp(b[2], f), lerpf(a[3], b[3], f)])
		t += DT
	_rec = out

## Spawns `_group` more props beside the held one (to its right) and welds them in a chain.
func _make_group(prop: Prop, l: LocalController, dir: Vector3) -> void:
	var right := dir.cross(Vector3.UP).normalized()
	var last := prop
	for i in _group:
		w.props.request_spawn(prop.def_id, prop.global_position + right * 1.5 * (i + 1), 0.0, false)
		await _wait(0.25)
		var m: Prop = null
		for p: Prop in w.props.props.values():
			if p.def_id == prop.def_id and p != prop and not _members.has(p) and absf(p.global_position.x - prop.global_position.x - right.x * 1.5 * (i + 1)) < 1.0 and absf(p.global_position.z - prop.global_position.z - right.z * 1.5 * (i + 1)) < 1.0: m = p
		if m == null: print("[hold] FAIL group member did not spawn"); ok = false; return
		var mid := (last.global_position + m.global_position) * 0.5
		Net.to_server(PropNet.TOOL_REQ, ["weld", "primary", last.pid, last.global_position, Vector3.UP, 1.0]); await _wait(0.2)
		Net.to_server(PropNet.TOOL_REQ, ["weld", "primary", m.pid, m.global_position, Vector3.UP, 1.0]); await _wait(0.3)
		_members.append(m); last = m
	await _wait(0.5)
	print("[hold] group welded: ", w.constraints.connected_props(prop.pid).size(), " props")

## Largest and rms change of each member's offset from the held prop (mm) against its resting offset: the stretch of the weld group.
func _stretch(a: float, b: float) -> String:
	if _mrec.is_empty(): return ""
	var base := _mrec.filter(func(r: Array) -> bool: return r[0] >= 0.5 and r[0] < T_REST1)
	var worst := 0.0; var sum := 0.0; var n := 0
	for k in _members.size():
		var b0 := Vector3.ZERO
		for r in base: b0 += r[k + 1]
		b0 /= maxf(base.size(), 1)
		for r in _mrec:
			if r[0] < a or r[0] >= b: continue
			var d: float = ((r[k + 1] as Vector3) - b0).length() * 1000.0
			worst = maxf(worst, d); sum += d * d; n += 1
	return "stretch max %.0f rms %.0f mm" % [worst, sqrt(sum / maxf(n, 1))]

func _count_mine() -> int:
	var n := 0
	for p: Prop in w.props.props.values(): if p.owner_peer == Net.my_id(): n += 1
	return n

func _find(def: String) -> Prop:
	for p: Prop in w.props.props.values(): if p.def_id == def: return p
	return null

func _grab(p: Prop) -> Vector3: return (p.shown_xf() if p.has_method("shown_xf") else p.global_transform) * p.grab_local

## mouse path in degrees relative to the start: sine sweep 120 deg/s peak, a 40 degree flick in 0.15 s, then a dip to the floor
func _yaw_deg(t: float) -> float:
	var y := 0.0
	if t > T_REST1: y += 30.0 * sin(TAU * 0.625 * minf(t - T_REST1, T_SWEEP - T_REST1))
	if t > T_REST2: y += 40.0 * smoothstep(0.0, 0.15, t - T_REST2)
	if t > T_THROW: y += 70.0 * smoothstep(0.0, 0.25, t - T_THROW)
	return y

func _pitch_deg(t: float) -> float:
	var p := 0.0
	if t > T_REST1: p += 6.0 * sin(TAU * 0.3125 * minf(t - T_REST1, T_SWEEP - T_REST1))
	if t > T_STEP: p -= 35.0 * smoothstep(0.0, 0.5, t - T_STEP)
	if t > T_FLOOR: p += 35.0 * smoothstep(0.0, 0.3, t - T_FLOOR)
	return p

# --- analysis --------------------------------------------------------------------------------------------
func _slice(a: float, b: float) -> Array:
	return _rec.filter(func(r: Array) -> bool: return r[0] >= a and r[0] < b)

## Roughness: rms (mm) of the part of the path above ~10 Hz (zero-phase smoothing subtracted), i.e. visible jitter and judder.
func _hp_accel_rms(rows: Array, col := 1) -> float:
	var n := rows.size()
	if n < 40: return 0.0
	var alpha := DT / (0.016 + DT)
	var fwd := PackedVector3Array(); fwd.resize(n)
	var cur: Vector3 = rows[0][col]
	for i in n:
		cur = cur.lerp(rows[i][col], alpha); fwd[i] = cur
	var lp := PackedVector3Array(); lp.resize(n)
	cur = fwd[n - 1]
	for i in range(n - 1, -1, -1):
		cur = cur.lerp(fwd[i], alpha); lp[i] = cur
	var sum := 0.0; var cnt := 0
	for i in range(14, n - 14):
		sum += ((rows[i][col] as Vector3) - lp[i]).length_squared(); cnt += 1
	return sqrt(sum / maxf(cnt, 1)) * 1000.0

func _err_rms(rows: Array) -> float:
	var s := 0.0
	for r in rows: s += ((r[1] as Vector3) - (r[2] as Vector3)).length_squared()
	return sqrt(s / maxf(rows.size(), 1))

## shift of the target path that best explains the prop path (ms)
func _delay_ms() -> float:
	var rows := _slice(T_REST1 + 0.3, T_SWEEP + 0.4)
	var best := 0.0; var best_e := INF
	for ms in range(0, 500, 4):
		var e := 0.0; var n := 0
		for r in rows:
			var t: float = r[0] - ms * 0.001
			var tg := _target_at(t)
			e += ((r[1] as Vector3) - tg).length_squared(); n += 1
		if e < best_e: best_e = e; best = ms
	return best

func _target_at(t: float) -> Vector3:
	var i := clampi(int(t / DT) - 1, 0, _rec.size() - 2)
	var f := clampf((t - _rec[i][0]) / DT, 0.0, 1.0)
	return (_rec[i][2] as Vector3).lerp(_rec[i + 1][2], f)

func _report(kg: int, vel_after: Vector3) -> void:
	var rest1 := _slice(0.5, T_REST1)
	var rest2 := _slice(T_REST2 - 0.3, T_REST2)
	var sweep := _slice(T_REST1 + 0.2, T_SWEEP)
	var step := _slice(T_REST2, T_STEP)
	var floor_rows := _slice(T_STEP + 0.8, T_FLOOR)
	var tf: Vector3 = _rec[_rec.size() - 1][2]
	var t_end_step: Vector3 = _slice(T_STEP - 0.05, T_STEP)[0][2]
	var t_start_step: Vector3 = _slice(T_REST2 - 0.05, T_REST2)[0][2]
	var u := (t_end_step - t_start_step); u.y = 0.0
	u = u.normalized()
	var over := -1e9; var settle := T_STEP - T_REST2
	for r in step:
		over = maxf(over, ((r[1] as Vector3) - t_end_step).dot(u))
	for r in step:
		if ((r[1] as Vector3) - t_end_step).length() > 0.05: settle = r[0] - T_REST2
	var step_dist := (t_end_step - t_start_step).length()
	var floor_min := 1e9; var floor_hp := _hp_accel_rms(floor_rows)
	for r in floor_rows: floor_min = minf(floor_min, (r[1] as Vector3).y)
	var rest_err := (_err_rms(rest1) + _err_rms(rest2)) * 0.5
	var line := "[hold] %s %s %3d kg | track_rms %.3f m | rest_err %.3f m | overshoot %.3f m (step %.2f m) settle %.2f s | rough rest %.1f / move %.1f mm (ideal path %.1f) | delay %3.0f ms | floor min y %.2f rough %.1f mm | release v %.1f m/s" % [
		label, role, kg, _err_rms(sweep), rest_err, maxf(over, 0.0), step_dist, settle, (_hp_accel_rms(rest1) + _hp_accel_rms(rest2)) * 0.5,
		_hp_accel_rms(sweep), _hp_accel_rms(sweep, 2), _delay_ms(), floor_min, floor_hp, _release_speed]
	if not _members.is_empty():
		line += " | group x%d: sweep %s, flick %s" % [_members.size(), _stretch(T_REST1, T_SWEEP), _stretch(T_REST2, T_STEP)]
	print(line)
	var f := FileAccess.open(out_dir.path_join("%s_%s_%d.csv" % [label, role, kg]), FileAccess.WRITE)
	f.store_line("t,px,py,pz,tx,ty,tz,yaw")
	for r in _rec:
		var p: Vector3 = r[1]; var t: Vector3 = r[2]
		f.store_line("%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f" % [r[0], p.x, p.y, p.z, t.x, t.y, t.z, r[3]])
	f.close()
	if not _mrec.is_empty():
		var g := FileAccess.open(out_dir.path_join("%s_%s_%d_group.csv" % [label, role, kg]), FileAccess.WRITE)
		g.store_line("t,m1x,m1y,m1z,m2x,m2y,m2z")
		for r in _mrec: g.store_line("%.4f,%s" % [r[0], ",".join((r.slice(1) as Array).map(func(v: Vector3) -> String: return "%.4f,%.4f,%.4f" % [v.x, v.y, v.z]))])
		g.close()

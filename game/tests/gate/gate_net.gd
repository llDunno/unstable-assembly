extends Node
## POLISH gate, THE NETWORK (items 82, 84, 85, 86, 88): a dedicated server, a walker and a late joiner, three processes, no window.
##   server: ./gd run -- --server --map=flatgrass --port=P --no-save --lag=150 --loss=2 --test=res://tests/gate/gate_net.gd
##   walker: ./gd run -- --no-ui --no-save --connect=127.0.0.1:P --name=Walk --role=walker --lag=150 --loss=2 --out=<dir> --test=...
##   late:   (about 22 s after the walker) the same with --name=Late --role=late
## --lag=<ms> pretends that much round trip (every handler waits half of it, as in the response test), --loss=<percent> drops that share of
## the unreliable snapshots and inputs (player states, aim, prop and player snapshots); the reliable messages are never dropped.
## The walker: stands still (a block is placed and a forbidden one is tried: 82), is moved 2 m by a correction of the server (85), spawns a
## frozen and a free prop, holds the free one with the physgun and walks a square for 30 s (84), and sees the server go quiet for 3.5 s (86).
## The late joiner arrives half way and looks at what is going on (88) and at how the walker and the held prop move (84).
## Values: net.* in <out>/values.net.<role>.json. The run is flaky by nature (a loss pattern is chance): tools/polish_gate_steps.sh runs it several times with the
## same --out and every run MERGES into the file of the one before: a number where bigger is worse keeps the biggest, a flag that must be 1 keeps the smallest, and
## net.runs / net.walk.held_jump_runs_over say how many runs there were and in how many the held prop jumped over 100 cm. One bad run in three is a fail.
const STALL_AT := 44.0       ## seconds after the walker is in: the server stops answering for STALL_FOR
const STALL_FOR := 3.5
const CORRECT_AT := 7.0
const WALK_AT := 12.0
const WALK_END := 36.0        ## the walker stops here and waits for the quiet (the server's clock started about 2 s before ours)
const END_AT := 53.0
var role := ""
var lag := 0.0
var loss := 0.0
var out := ""
var w: World
var l: LocalController
var cam: Camera3D
var values := {}
var _t0 := 0.0                ## msec the client was in the game
var _frames: Array = []       ## [t, camera position, held or watched prop position, remote body position]
var _recording := false
var _corr: Array = []         ## [t msec of arrival, camera position before]
var _banner: LinkBanner
var _banner_real := false      ## the banner is the one UiRoot built (not one this test made)
var _banner_first := -1.0
var _max_silence := 0.0
var _unannounced := 0
var _banner_cleared := false
var _watch_peer := 0
var _watch_pid := 0

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _ready() -> void:
	lag = float(Config.args.get("lag", 0)) * 0.001
	loss = float(Config.args.get("loss", 0)) * 0.01
	out = str(Config.args.get("out", ""))
	if str(Config.args.get("part", "")) == "selftest": _selftest(); return   # no network: the arithmetic of the verdict itself (a jump of kilometres counts, runs merge to the worst)
	role = "server" if Config.is_dedicated() else str(Config.args.get("role", "walker"))
	if role == "server": _server(); return
	get_tree().create_timer(110.0).timeout.connect(func() -> void: printerr("[gate_net] timeout"); _write(); get_tree().quit(2))
	Game.session_ready.connect(_go, CONNECT_ONE_SHOT)

# --- server ---------------------------------------------------------------------------------------------------
func _server() -> void:
	var unreliable := [PMsg.STATE, PropNet.TOOL_AIM]
	for msg: int in Net._server_h.keys():
		var orig: Callable = Net._server_h[msg][0]
		var drop := unreliable.has(msg)
		Net._server_h[msg][0] = func(peer: int, d: Array) -> void:
			if drop and randf() < loss: return
			if lag > 0.0: await get_tree().create_timer(lag * 0.5).timeout
			if orig.is_valid(): orig.call(peer, d)
	var t0 := -1.0; var did_correct := false; var did_stall := false
	while true:
		await get_tree().create_timer(0.1).timeout
		var now := Time.get_ticks_msec() / 1000.0
		var walker := 0
		for p: PlayerInfo in Game.players.values():
			if p.id > 1 and p.ready and p.alive and p.name == "Walk": walker = p.id
		if walker == 0: continue
		if t0 < 0.0: t0 = now; print("[gate_net] server: the walker is in")
		if not did_correct and now - t0 >= CORRECT_AT:
			did_correct = true
			var p: PlayerInfo = Game.players[walker]
			var sp: ServerPlayer = Game.world.players._sp[walker]
			p.position += Vector3(2.0, 0.0, 0.0)
			Game.world.players._correct(p, sp, "gate: a correction of 2 m")
			print("[gate_net] server: correction of 2 m sent")
		if not did_stall and now - t0 >= STALL_AT:
			did_stall = true
			print("[gate_net] server: quiet for %.1f s" % STALL_FOR)
			OS.delay_msec(int(STALL_FOR * 1000.0))
		if now - t0 > 75.0: get_tree().quit(0); return

# --- clients ----------------------------------------------------------------------------------------------------
func _wrap_client() -> void:
	var snaps := [PMsg.SNAP, PropNet.SNAP]
	for msg: int in Net._client_h.keys():
		var orig: Callable = Net._client_h[msg]
		var drop := snaps.has(msg)
		var is_corr := msg == PMsg.CORRECT
		Net._client_h[msg] = func(d: Array) -> void:
			if drop and randf() < loss: return
			if lag > 0.0: await get_tree().create_timer(lag * 0.5).timeout
			if is_corr and cam != null: _corr.append([Time.get_ticks_msec(), cam.global_position])
			if orig.is_valid(): orig.call(d)

func _go() -> void:
	await _wait(2.0)
	w = Game.world; l = w.players.local; cam = w.players.camera()
	_wrap_client()
	# the banner of the real interface when the client has one (the walker does: it runs without --no-ui); else the class on its own, and the value says so
	var ui: Node = get_tree().get_first_node_in_group("ui_root")
	if ui != null and ui.get("link") != null: _banner = ui.link; _banner_real = true
	else: _banner = LinkBanner.new(); add_child(_banner)
	Engine.max_fps = 60
	_t0 = Time.get_ticks_msec()
	_recording = true
	if role == "late": await _late()
	else: await _walker()
	_recording = false
	_analyse()
	_write()
	print("[gate_net] ", role, " RESULT DONE")
	get_tree().quit(0)

func _secs() -> float: return (Time.get_ticks_msec() - _t0) / 1000.0

func _process(_dt: float) -> void:
	if not _recording or cam == null or not is_instance_valid(cam): return
	var prop_pos := Vector3.INF      # INF = no such prop (yet); a position that is NaN or absurd is a real fault and counts (see _jump)
	var prop_dbg: Array = []         # what the drawn pose is made of, to say where a jump comes from: [snapshot position, pred?, samples, blend, scale of the snapshot's basis, predicted grab point x, its velocity v, correction, target tp, tv, dist, mass, lag, samples]
	if _watch_pid != 0:
		var p: Prop = w.props.get_prop(_watch_pid)
		if p != null:
			prop_pos = p.shown_xf().origin
			prop_dbg = [p.snap_xf.origin, p.pred != null, p._samples.size(), p._blend_t, p.snap_xf.basis.get_scale()]
			if p.pred != null: prop_dbg.append_array([p.pred.x, p.pred.v, p.pred.corr, p.pred.ctrl.tp, p.pred.ctrl.tv, p.pred.ctrl.dist, p.pred.ctrl.mass, p.pred.lag, p.pred.local])
	var body_pos := Vector3.INF
	if _watch_peer != 0:
		var n := w.players.node_of(_watch_peer)
		if n != null: body_pos = n.global_position
	var si := Net.silence()
	_frames.append([Time.get_ticks_msec(), cam.global_position, prop_pos, body_pos, si, _banner != null and _banner.shown, l.global_position, prop_dbg])
	_max_silence = maxf(_max_silence, si)
	if _banner != null:
		if si >= 2.0 and not _banner.shown: _unannounced += 1
		if _banner.shown and _banner_first < 0.0: _banner_first = _secs()
		elif not _banner.shown and _banner_first >= 0.0: _banner_cleared = true

# --- the walker ---------------------------------------------------------------------------------------------------------
func _walker() -> void:
	l.yaw = 0.0; l.pitch = 0.0
	Game.set_slot(0, "tool:physgun"); Game.select(0)
	for i in 50:
		if l.is_on_floor(): break
		await _wait(0.1)
	# item 82: a block is placed and a forbidden edit is tried; the world answers from its own copy at once
	var stone := Registry.block_id("stone")
	var cx := floori(l.global_position.x) - 4; var cz := floori(l.global_position.z) - 2   # off the line to the props the walker spawns later
	var cell := Vector3i(cx, w.voxels.height_at(cx, cz), cz)    # the first free cell above the ground, in reach
	await _wait(1.0)
	var f0 := Engine.get_process_frames()
	var before := w.voxels.get_block(cell)
	w.voxels.request_block(cell, stone)
	var local_frames := -1
	for i in 6:
		if w.voxels.get_block(cell) == stone: local_frames = i; break
		await get_tree().process_frame
	values["net.pred.block_before"] = before
	values["net.pred.block_local_frames"] = local_frames if local_frames >= 0 else 999
	await _wait(0.8 + lag * 2.0)
	values["net.pred.block_kept"] = 1 if w.voxels.get_block(cell) == stone else 0
	w.voxels.request_block(cell, 0)    # taken away again: the walker walks a square later and a block of a metre is a step up
	# a block inside the own body is refused by the server ("A player is in the way"): the client puts it back when the answer comes
	var feet := Vector3i(floori(l.global_position.x), floori(l.global_position.y + 0.2), floori(l.global_position.z))
	var t_req := Time.get_ticks_msec()
	var put_at := -1; var back_at := -1
	w.voxels.request_block(feet, stone)
	for i in 600:
		await get_tree().process_frame
		var bb := w.voxels.get_block(feet)
		if put_at < 0 and bb == stone: put_at = Time.get_ticks_msec()
		if put_at >= 0 and bb != stone: back_at = Time.get_ticks_msec(); break
	values["net.pred.deny_predicted"] = 1 if put_at >= 0 else 0
	values["net.pred.deny_revert_ms"] = back_at - t_req if back_at >= 0 else 9999
	# item 85: the server moves the body 2 m (at CORRECT_AT after it saw us); wait for the message and watch the camera
	while _secs() < WALK_AT - 1.0: await get_tree().process_frame
	# item 84: two props, one frozen; hold the free one and walk a square
	w.props.request_spawn("proto_pallet_small", l.eye_pos() + Vector3(-3, -0.8, -5), 0.0, true)
	w.props.request_spawn("proto_box_a", l.eye_pos() + Vector3(0, -0.8, -5), 0.0, false)
	await _wait(1.0 + lag * 2.0)
	var held: Prop = null
	for p: Prop in w.props.props.values(): if p.def_id == "proto_box_a": held = p
	if held == null: print("[gate_net] the prop did not spawn"); return
	_watch_pid = held.pid
	for attempt in 4:
		var d := (held.global_position - l.eye_pos()).normalized()
		l.bot = {"move": Vector2.ZERO, "yaw": atan2(-d.x, -d.z), "pitch": asin(d.y), "primary": false}
		await _wait(0.6 + lag * 2.0)
		l.bot.primary = true
		await _wait(1.0 + lag * 2.0)
		if held.held_by == Net.my_id(): break
		print("[gate_net] grab attempt ", attempt, " failed (held_by ", held.held_by, "), aiming again")
	print("[gate_net] walker holds prop ", held.pid, " held_by ", held.held_by, " me ", Net.my_id())
	var yaw0: float = l.bot.yaw
	var leg := 0
	while _secs() < WALK_END:
		l.bot = {"move": Vector2(0, -1), "yaw": yaw0 + leg * PI * 0.5, "pitch": l.bot.pitch, "primary": true}
		leg += 1
		await _wait(2.0)
	l.bot = {"move": Vector2.ZERO, "yaw": l.bot.yaw, "pitch": l.bot.pitch, "primary": true}
	# item 86: the server goes quiet; the banner of the interface must show within 2 s
	while _secs() < END_AT: await get_tree().process_frame
	l.bot = {}

# --- the late joiner --------------------------------------------------------------------------------------------------
func _late() -> void:
	var walker := 0
	for i in 80:
		for p: PlayerInfo in Game.players.values(): if p.name == "Walk": walker = p.id
		if walker != 0: break
		await _wait(0.25)
	_watch_peer = walker
	await _wait(3.0 + lag * 2.0)
	var frozen := 0; var held := 0; var beam := 0
	var info := ""
	for p: Prop in w.props.props.values():
		if p.def_id == "proto_pallet_small": frozen = 1 if (p.user_frozen or p.freeze) else 0; info += "pallet freeze=%s user_frozen=%s; " % [p.freeze, p.user_frozen]
		if p.def_id == "proto_box_a":
			held = 1 if p.held_by == walker and walker != 0 else 0
			beam = 1 if w.tools.beams != null and w.tools.beams._beams.has(p.pid) else 0
			_watch_pid = p.pid
			info += "box held_by=%d beam=%s; " % [p.held_by, beam]
	values["net.late.sees_frozen"] = frozen; values["net.late.sees_held"] = held; values["net.late.sees_beam"] = beam
	print("[gate_net] late joiner sees: ", info, " walker peer ", walker)
	while _secs() < 24.0: await get_tree().process_frame

# --- numbers ----------------------------------------------------------------------------------------------------------------
## A move between two drawn frames that no speed up to `vmax` m/s explains (a frame that took long may move far legitimately: 4 m/s for 0.25 s is a metre).
## There is no upper limit on the distance: a prop drawn kilometres away for a frame is the worst jump there is (it was filtered out as "absurd" before).
func _jump(a: Array, b: Array, col: int, vmax: float) -> float:
	var p: Vector3 = a[col]; var q: Vector3 = b[col]
	if p == Vector3.INF or q == Vector3.INF: return 0.0    # not there yet (the marker)
	if not p.is_finite() or not q.is_finite(): return 1.0e5  # a body or prop drawn at NaN is a fault (100 km)
	return maxf(0.0, p.distance_to(q) - vmax * (float(b[0] - a[0]) * 0.001))

func _analyse() -> void:
	if _frames.size() < 10: return
	var t_end := float(_frames[_frames.size() - 1][0])
	if role == "walker":
		var own := 0.0; var prop := 0.0
		var t_walk := _t0 + (WALK_AT + 3.0) * 1000.0
		var t_stall := _t0 + WALK_END * 1000.0
		for i in range(1, _frames.size()):
			var a: Array = _frames[i - 1]; var b: Array = _frames[i]
			if b[0] < t_walk or b[0] > t_stall: continue
			own = maxf(own, _jump(a, b, 1, 12.0)); prop = maxf(prop, _jump(a, b, 2, 18.0))
		values["net.walk.own_jump_max_cm"] = snappedf(own * 100.0, 0.1)
		var top := 0.0; var top_i := 0
		for i in range(1, _frames.size()):
			var j := _jump(_frames[i - 1], _frames[i], 1, 12.0)
			if _frames[i][0] >= t_walk and _frames[i][0] <= t_stall and j > top: top = j; top_i = i
		if top_i > 0: print("[gate_net] largest own jump %.0f cm at %.1f s, frame gap %d ms, step %.0f cm" % [top * 100.0, (_frames[top_i][0] - _t0) / 1000.0, _frames[top_i][0] - _frames[top_i - 1][0], (_frames[top_i][1] as Vector3).distance_to(_frames[top_i - 1][1]) * 100.0])
		if top_i > 0: print("[gate_net]   camera step ", (_frames[top_i][1] as Vector3) - (_frames[top_i - 1][1] as Vector3), " body step ", (_frames[top_i][6] as Vector3) - (_frames[top_i - 1][6] as Vector3))
		values["net.walk.held_jump_max_cm"] = snappedf(prop * 100.0, 0.1)
		var top2 := 0.0; var top2_i := 0
		for i in range(1, _frames.size()):
			var j2 := _jump(_frames[i - 1], _frames[i], 2, 18.0)
			if _frames[i][0] >= t_walk and _frames[i][0] <= t_stall and j2 > top2: top2 = j2; top2_i = i
		if top2_i > 0: print("[gate_net] largest held-prop jump %.0f cm at %.1f s, frame gap %d ms, from %s to %s" % [top2 * 100.0, (_frames[top2_i][0] - _t0) / 1000.0, _frames[top2_i][0] - _frames[top2_i - 1][0], str(_frames[top2_i - 1][2]), str(_frames[top2_i][2])])
		if top2_i > 0: print("[gate_net]   the prop in the frame before: ", _frames[top2_i - 1][7], " | in the frame of the jump: ", _frames[top2_i][7])
		# the first frame in which the drawn prop is more than 50 m from the snapshot it is made from, and the three frames before it (names: snap, pred?, samples, blend, x, v, corr, tp, tv, dist, mass, lag, local)
		for i in range(1, _frames.size()):
			var d: Array = _frames[i][7]
			if d.size() > 0 and _frames[i][2] != Vector3.INF and (not (_frames[i][2] as Vector3).is_finite() or (_frames[i][2] as Vector3).distance_to(d[0]) > 50.0):
				print("[gate_net] FIRST FRAME OF A FAR PROP at %.2f s (drawn %s):" % [(_frames[i][0] - _t0) / 1000.0, str(_frames[i][2])])
				for k in range(maxi(i - 3, 0), i + 1): print("[gate_net]   frame ", k - i, " drawn ", _frames[k][2], " ", _frames[k][7])
				break
		var in_walk := _corr.filter(func(c: Array) -> bool: return c[0] >= t_walk)
		values["net.walk.corrections"] = in_walk.size()
		values["net.corr.messages"] = _corr.size()
		# the first correction: how the camera moves after it arrives
		if not _corr.is_empty():
			var c: Array = _corr[0]
			var t_a: float = c[0]; var from: Vector3 = c[1]
			var rows := _frames.filter(func(f: Array) -> bool: return f[0] >= t_a - 50 and f[0] <= t_a + 1500)
			var tail: Vector3 = rows[rows.size() - 1][1]
			var total := from.distance_to(tail)
			values["net.corr.distance_cm"] = snappedf(total * 100.0, 1.0)
			var first_share := 0.0; var t_move := -1.0; var t_done := -1.0
			for r: Array in rows:
				var moved := (r[1] as Vector3).distance_to(from) / maxf(total, 0.001)
				if t_move < 0.0 and moved > 0.02: t_move = r[0]; first_share = moved
				if t_done < 0.0 and moved >= 0.95: t_done = r[0]
			values["net.corr.first_frame_share"] = snappedf(first_share, 0.01)
			values["net.corr.ease_ms"] = int(t_done - t_move) if t_move >= 0.0 and t_done >= 0.0 else 999
			print("[gate_net] correction of %.0f cm: first visible frame moves %.0f %%, done after %d ms" % [total * 100.0, first_share * 100.0, values["net.corr.ease_ms"]])
		values["net.link.banner_shown"] = 1 if _banner_first >= 0.0 else 0
		values["net.link.max_silence_s"] = snappedf(_max_silence, 0.01)
		values["net.link.frames_over_2s_without_banner"] = _unannounced
		values["net.link.cleared_after"] = 1 if _banner_cleared else 0
		values["net.link.banner_is_real"] = 1 if _banner_real else 0   # 1 = the banner of the interface the client runs, 0 = the class built by this test
	else:
		var body := 0.0; var prop := 0.0; var quiet_until := 0.0
		for i in range(1, _frames.size()):
			var a: Array = _frames[i - 1]; var b: Array = _frames[i]
			if b[0] < _t0 + 5000.0: continue   # the first seconds: bodies and props are still arriving
			if float(b[4]) > 0.25: quiet_until = b[0] + 2000.0   # the server stopped answering (item 86): what comes after the quiet is not a lossy line
			if b[0] < quiet_until: continue
			body = maxf(body, _jump(a, b, 3, 12.0)); prop = maxf(prop, _jump(a, b, 2, 18.0))
		values["net.late.remote_jump_max_cm"] = snappedf(body * 100.0, 0.1)
		values["net.late.prop_jump_max_cm"] = snappedf(prop * 100.0, 0.1)

const WORSE_LOW := ["block_kept", "deny_predicted", "banner_shown", "cleared_after", "sees_frozen", "sees_held", "sees_beam", "max_silence_s"]   ## flags and a quiet that must happen: the smallest of the runs counts
const WORSE_HIGH := ["_max_cm", "block_local_frames", "deny_revert_ms", "first_frame_share", "frames_over_2s_without_banner", "corrections"]            ## the biggest of the runs counts

## Several runs make one file: the worse value of every key is kept (see the header). `out/values.net.<role>.json` of the run before is read back.
func _merge(old: Dictionary) -> void:
	var runs := int(old.get("net.runs", 0)) + 1
	var over := int(old.get("net.walk.held_jump_runs_over", 0)) + (1 if float(values.get("net.walk.held_jump_max_cm", 0.0)) > 100.0 else 0)
	var each: String = str(old.get("net.walk.held_jump_each_cm", ""))
	if values.has("net.walk.held_jump_max_cm"): each += ("" if each == "" else ", ") + str(values["net.walk.held_jump_max_cm"])
	for k: String in old:
		if not values.has(k) or k.begins_with("net.runs"): values[k] = old[k]; continue
		if k == "net.corr.ease_ms":   # a window (90 to 400): the one farthest from its middle is the worse
			if absf(float(old[k]) - 245.0) > absf(float(values[k]) - 245.0): values[k] = old[k]
			continue
		if k.ends_with("banner_is_real"): values[k] = maxf(float(old[k]), float(values[k])); continue   # 1 when ANY run had the interface's own banner
		var low := WORSE_LOW.any(func(n: String) -> bool: return k.ends_with(n))
		var high := WORSE_HIGH.any(func(n: String) -> bool: return k.ends_with(n))
		if (low or high) and typeof(old[k]) in [TYPE_INT, TYPE_FLOAT] and typeof(values[k]) in [TYPE_INT, TYPE_FLOAT]:
			values[k] = minf(float(old[k]), float(values[k])) if low else maxf(float(old[k]), float(values[k]))
	if role == "walker":
		values["net.runs"] = runs; values["net.walk.held_jump_runs_over"] = over; values["net.walk.held_jump_each_cm"] = each

## ./gd run -- --no-ui --no-save --part=selftest --test=res://tests/gate/gate_net.gd: what the finding of the review needs to be true.
func _selftest() -> void:
	var ok := true
	var fr := func(t: int, p: Vector3) -> Array: return [t, Vector3.ZERO, p]
	# the held prop drawn 4.7 km away for one frame (seen in 3 of 6 real runs) is a jump of thousands of metres, not zero
	var far := _jump(fr.call(0, Vector3(-591, -349, -370)), fr.call(16, Vector3(3792, 585, -1626)), 2, 18.0)
	print("[gate_net] selftest: a prop drawn 4.8 km away counts %.0f m (must be over 1000)" % far); ok = ok and far > 1000.0
	var far2 := _jump(fr.call(0, Vector3(1, 1, 1)), fr.call(16, Vector3(1.0e6, 0, 0)), 2, 18.0)
	print("[gate_net] selftest: 1000 km counts %.0f m" % far2); ok = ok and far2 > 1.0e5 - 1.0
	var nan := _jump(fr.call(0, Vector3(1, 1, 1)), fr.call(16, Vector3(NAN, 0, 0)), 2, 18.0)
	print("[gate_net] selftest: NaN counts %.0f m (must be over 1000)" % nan); ok = ok and nan > 1000.0
	var absent := _jump(fr.call(0, Vector3.INF), fr.call(16, Vector3(1, 1, 1)), 2, 18.0)
	print("[gate_net] selftest: a prop that is not there yet counts %.1f m (must be 0)" % absent); ok = ok and absent == 0.0
	var calm := _jump(fr.call(0, Vector3(1, 1, 1)), fr.call(16, Vector3(1.1, 1, 1)), 2, 18.0)
	print("[gate_net] selftest: 10 cm in 16 ms counts %.2f m (must be 0)" % calm); ok = ok and calm == 0.0
	# runs merge to the worst: a bad run among good ones stays
	role = "walker"
	values = {"net.walk.held_jump_max_cm": 14.0, "net.link.banner_shown": 1.0, "net.link.max_silence_s": 3.5}
	_merge({"net.runs": 2, "net.walk.held_jump_runs_over": 1, "net.walk.held_jump_each_cm": "465542.5, 30.0", "net.walk.held_jump_max_cm": 465542.5, "net.link.banner_shown": 0.0, "net.link.max_silence_s": 3.0})
	print("[gate_net] selftest: merged ", JSON.stringify(values))
	ok = ok and values["net.walk.held_jump_max_cm"] == 465542.5 and values["net.link.banner_shown"] == 0.0 and values["net.link.max_silence_s"] == 3.0 and values["net.runs"] == 3 and values["net.walk.held_jump_runs_over"] == 1
	print("[gate_net] selftest ", "PASS" if ok else "FAIL")
	get_tree().quit(0 if ok else 1)

func _write() -> void:
	values["net.lag_ms"] = int(lag * 1000.0 + 0.5); values["net.loss_pct"] = snappedf(loss * 100.0, 0.1)
	print("[gate_net] ", role, " values of this run: ", JSON.stringify(values))
	if out == "": return
	var path := out.path_join("values.net.%s.json" % role)
	if FileAccess.file_exists(path):
		var old: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if old is Dictionary: _merge(old)
	elif role == "walker": _merge({})
	if role == "walker": print("[gate_net] after %d run(s): held-prop jump of each run (cm) %s, worst kept: %s" % [values.get("net.runs", 1), values.get("net.walk.held_jump_each_cm", ""), values.get("net.walk.held_jump_max_cm", "")])
	DirAccess.make_dir_recursive_absolute(out)
	FileAccess.open(path, FileAccess.WRITE).store_string(JSON.stringify(values, " "))

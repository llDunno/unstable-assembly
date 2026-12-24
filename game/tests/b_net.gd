extends Node
## Multi-process replication test. Run through tests/b_net.sh: one dedicated server (this script as server)
## and two clients (Bot1 builds, Bot2 joins late). Coordination uses messages 78 / 79.
const T := preload("res://tests/b_util.gd")
const IDS := ["proto_box_c", "proto_box_b", "proto_barrel_a", "proto_can_a", "proto_pallet_small", "proto_box_a", "proto_pillar_a", "proto_can_b"]
var w: World
var role := ""
# server state
var _peers := {}          # name -> peer id
var _results := {}
var _phase := "wait"
var _t := 0.0
var _last_stats := {}
var _settle := {"bytes": 0, "peak": 0, "seconds": 0.0}
var _asleep_since := -1.0
var _idle_base := -1
var _idle_t := 0.0
var _dump_sent := false
var _left_t := -1.0

func _ready() -> void:
	role = "server" if Config.is_dedicated() else str(Config.args.get("name", "Bot"))
	get_tree().create_timer(75.0).timeout.connect(func(): T.ok(false, role + " timeout in phase " + _phase); _end())
	if role == "server":
		Net.on_server(PropNet.TEST_B, _sv_msg, [Proto.S, Proto.S], 20.0, false)
		w = Game.world
		T.add_floor(w)
	else:
		Net.on_client(PropNet.TEST_A, _cl_msg)
		Game.session_ready.connect(func(): w = Game.world; Net.to_server(PropNet.TEST_B, ["ready", role]))
		Game.session_ended.connect(func(r): print("[b] ", role, " session ended: ", r); get_tree().quit(0 if role == "Bot1" else 1))

func _end() -> void:
	T.finish(get_tree(), role)

# ============================= server =============================
func _process(dt: float) -> void:
	if role != "server": return
	_t += dt
	for p: PlayerInfo in Game.players.values():
		p.alive = true; p.position = Vector3.ZERO
	if _phase == "settle": _measure(dt)
	if _left_t >= 0.0:
		_left_t += dt
		if _left_t > 5.0: _left_t = -1.0; _check_cleanup()

func _sv_msg(peer: int, d: Array) -> void:
	match d[0]:
		"ready":
			_peers[d[1]] = peer
			print("[b] server: ", d[1], " ready (peer ", peer, ")")
			if d[1] == "Bot1": Net.send(peer, PropNet.TEST_A, ["go"])
		"done1":
			print("[b] server: Bot1 built its contraptions: props=", w.props.props.size(), " cons=", w.constraints.cons.size())
			T.ok(w.props.count_for(_peers.Bot1) == 34, "per-player limit enforced across the network (%d props owned)" % w.props.count_for(_peers.Bot1))
			for p: Prop in w.props.props.values():
				if not p.user_frozen: p.apply_central_impulse(Vector3(randf() - 0.5, 2.0 + randf() * 2.0, randf() - 0.5) * p.mass * 3.0)
			_phase = "settle"; _last_stats = w.props.stats.duplicate(); _t = 0.0
			print("[b] server: shook every prop")
		"mid":
			print("[b] phase2-ready")
		"verdict":
			var parts: PackedStringArray = d[1].split("|")
			T.ok(parts[1] == "1", "%s: %s" % [parts[0], parts[2]])
			_results[parts[0]] = true
			if _results.has("Bot1") and _results.has("Bot2") and _left_t < 0.0 and _phase != "cleanup":
				_phase = "cleanup"
				print("[b] server: telling Bot1 to disconnect")
				Net.send(_peers.Bot1, PropNet.TEST_A, ["leave"])
				_left_t = 0.0
		"count":
			var parts: PackedStringArray = d[1].split("|")
			T.ok(parts[0] == "0" and parts[1] == "0", "Bot2 sees no props or constraints after cleanup (props %s, cons %s)" % [parts[0], parts[1]])
			_end()

func _measure(dt: float) -> void:
	var s: Dictionary = w.props.stats
	_settle.seconds += dt
	var n := w.props.props.size()
	var asleep := T.sleeping_count(w)
	if _t >= 1.0:
		var per: int = s.snap_tx_bytes - _last_stats.snap_tx_bytes
		_last_stats = s.duplicate(); _t = 0.0
		var peers := maxi(1, Net.peers().size())
		print("[b] snapshot bytes last second: ", per, " (", per / peers, " per client), packets so far ", s.snap_tx_packets, ", asleep ", asleep, "/", n)
		if _asleep_since < 0.0:
			_settle.bytes += per; _settle.peak = maxi(_settle.peak, per / peers)
	if asleep == n and n > 0:
		if _asleep_since < 0.0:
			_asleep_since = _settle.seconds
			print("[b] server: all %d props asleep after %.1f s" % [n, _settle.seconds])
		elif _idle_base < 0 and _settle.seconds - _asleep_since > 1.0 and _peers.has("Bot2"):
			_idle_base = s.snap_tx_bytes; _idle_t = _settle.seconds
		elif _idle_base >= 0 and _settle.seconds - _idle_t > 3.0 and not _dump_sent:
			_dump_sent = true
			var idle: int = s.snap_tx_bytes - _idle_base
			print("[b] BANDWIDTH settling: total ", _settle.bytes, " B over ", "%.1f" % _asleep_since, " s, peak ", _settle.peak, " B/s per client; all asleep: ", idle, " B in 3 s")
			T.ok(idle <= 30, "snapshot bytes drop to ~0 once everything sleeps (%d B in 3 s)" % idle)
			T.ok(_settle.peak < 20000, "settling bandwidth is sane (peak %d B/s per client)" % _settle.peak)
			_send_dump()
	else:
		_asleep_since = -1.0; _idle_base = -1

func _send_dump() -> void:
	var props := {}
	for p: Prop in w.props.props.values():
		props[p.pid] = [p.def_id, p.global_position, p.user_frozen, p.tint]
	var cons := {}
	for c: ConstraintManager.Con in w.constraints.cons.values(): cons[c.id] = [c.kind, c.a, c.b]
	T.ok(cons.size() >= 6, "server has %d constraints" % cons.size())
	_phase = "verify"
	for name_ in _peers: Net.send(_peers[name_], PropNet.TEST_A, ["dump", props, cons])

func _check_cleanup() -> void:
	var left := w.props.props.size()
	T.ok(left == 0, "disconnect cleanup removed all of Bot1's props (left %d)" % left)
	T.ok(w.constraints.cons.is_empty() and w.constraints.get_child_count() == 0, "disconnect cleanup left no constraints or joints")
	Net.send(_peers.Bot2, PropNet.TEST_A, ["count"])

# ============================= clients ============================
func _cl_msg(d: Array) -> void:
	match d[0]:
		"go": _build()
		"dump": _verify(d[1], d[2])
		"leave": Game.leave("test over")
		"count": Net.to_server(PropNet.TEST_B, ["count", "%d|%d" % [w.props.props.size(), w.constraints.cons.size()]])

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func req(tool: String, action: String, prop: Prop, pos := Vector3.ZERO, normal := Vector3.UP, f := 1.0) -> void:
	Net.to_server(PropNet.TOOL_REQ, [tool, action, prop.pid if prop else 0, pos if prop == null or pos != Vector3.ZERO else prop.global_position, normal, f])
	await wait(0.12)

func _build() -> void:
	var me := Game.me().id
	for i in 30:
		var a := i * 0.7
		var r := 3.5 + (i % 3) * 1.4
		w.props.request_spawn(IDS[i % IDS.size()], Vector3(cos(a) * r, 0.5 + (i / 10) * 0.8, sin(a) * r), a, false)
		await wait(0.27)
	var tries := 0
	while w.props.props.size() < 30 and tries < 40: await wait(0.1); tries += 1
	print("[b] ", role, " mirrors: ", w.props.props.size())
	T.ok(w.props.props.size() == 30, "client sees its 30 spawned props (%d)" % w.props.props.size())
	var ids := w.props.props.keys(); ids.sort()
	var P := func(i: int) -> Prop: return w.props.get_prop(ids[i])
	await wait(1.0)
	# welds, ropes, axis, thruster
	await req("weld", "primary", P.call(0)); await req("weld", "primary", P.call(1))
	await req("weld", "primary", P.call(2)); await req("weld", "primary", P.call(3))
	await req("weld", "primary", P.call(3)); await req("weld", "primary", P.call(4))
	await req("rope", "primary", P.call(5)); await req("rope", "primary", P.call(6))
	await req("rope", "primary", P.call(7)); await req("rope", "primary", null, Vector3(0, 6, -7))
	await req("axis", "primary", P.call(8), Vector3.ZERO, Vector3.UP); await req("axis", "primary", P.call(9))
	await req("thruster", "primary", P.call(10), Vector3.ZERO, Vector3.UP)
	T.ok(w.constraints.cons.size() == 7, "client sees 7 constraints (%d)" % w.constraints.cons.size())
	Net.to_server(PropNet.TEST_B, ["mid", ""])
	# physgun moves one prop, freezes another
	var g: Prop = P.call(12)
	await req("physgun", "primary", g)
	for i in 36:
		Net.to_server(PropNet.TOOL_AIM, [Vector3(0.3, 0.1, -1).normalized(), 5.0], Proto.CH_INPUT)
		await wait(0.033)
	T.ok(g.held_by == me, "client sees its prop held (held_by %d)" % g.held_by)
	await req("physgun", "secondary", null)
	await wait(0.4)
	T.ok(g.user_frozen, "client sees the frozen flag")
	var g2: Prop = P.call(13)
	await req("physgun", "primary", g2)
	await wait(0.5)
	Net.to_server(PropNet.TOOL_REQ, ["physgun", "release", 0, Vector3.ZERO, Vector3.UP, 1.0])
	await req("paint", "primary", P.call(14), Vector3.ZERO, Vector3.UP, 7.0)
	w.props.request_undo(); await wait(0.3)   # undoes the paint
	T.ok(P.call(14).tint == 0, "undo reverted the paint on the client")
	# spawn rate limit: 12 requests in one frame
	var before := w.props.props.size()
	for i in 12: w.props.request_spawn("proto_can_a", Vector3(-3 + i * 0.3, 0.4, 3), 0.0, false)
	await wait(0.6)
	var got := w.props.props.size() - before
	T.ok(got >= 1 and got <= 4, "spawn rate limit: 12 requests in a frame produced %d props" % got)
	await wait(1.2)
	for i in 12:
		w.props.request_spawn("proto_can_a", Vector3(-3 + i * 0.3, 0.4, 4), 0.0, false)
	await wait(0.8)
	var mine := 0
	for p: Prop in w.props.props.values(): if p.owner_peer == me: mine += 1
	T.ok(mine == 34, "per-player limit 34 reached exactly (%d)" % mine)
	print("[b] ", role, " build done")
	Net.to_server(PropNet.TEST_B, ["done1", ""])

func _verify(props: Dictionary, cons: Dictionary) -> void:
	var detail := ""
	var okk := false
	for attempt in 40:
		detail = ""
		if w.props.props.size() != props.size(): detail = "prop count %d != %d" % [w.props.props.size(), props.size()]
		else:
			var worst := 0.0
			for pid: int in props:
				var p: Prop = w.props.get_prop(pid)
				if p == null: detail = "missing prop %d" % pid; break
				var e: Array = props[pid]
				if p.def_id != e[0]: detail = "def mismatch %d" % pid; break
				if p.user_frozen != e[2] or p.tint != e[3]: detail = "state mismatch %d" % pid; break
				worst = maxf(worst, p.global_position.distance_to(e[1]))
			if detail == "" and worst > 0.05: detail = "worst pose error %.3f m" % worst
			elif detail == "": detail = "ok, %d props, worst pose error %.4f m" % [props.size(), worst]
		if detail.begins_with("ok"):
			var have := {}
			for c: ConstraintManager.Con in w.constraints.cons.values(): have[c.id] = [c.kind, c.a, c.b]
			if have.hash() != cons.hash(): detail = "constraints differ (%d vs %d)" % [have.size(), cons.size()]
			else: okk = true; detail += ", %d constraints equal" % cons.size()
		if okk: break
		await wait(0.25)
	print("[b] ", role, " verify: ", detail)
	Net.to_server(PropNet.TEST_B, ["verdict", "%s|%d|%s" % [role, 1 if okk else 0, detail]])

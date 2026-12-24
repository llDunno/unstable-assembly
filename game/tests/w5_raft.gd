extends Node
## Wave 5: a raft in the Flood sea sits on the water as it is drawn, rides the rising sea without tipping and carries a person who does
## not slide. Two pallets welded make the raft; the person stands near an edge (the case that used to tip it: the server's body of the
## player shoved the deck while the sea lifted it).
## ./gd run -- --host --map=tidewater --mode=flood --port=34260 --no-ui --no-save --rule-scale=0.2 --test=res://tests/w5_raft.gd
const T := preload("res://tests/b_util.gd")
var w: World
var m: FloodMode
var me: PlayerInfo

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _ready() -> void:
	get_tree().create_timer(58.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "w5_raft"))
	await get_tree().process_frame
	w = Game.world; m = w.mode as FloodMode; me = Game.players[1]
	m.solo = true
	m.force_phase(GameMode.Phase.PLAY)
	await wait(0.3)
	m.round_stage_t = 1e9
	for pr: Prop in w.props.props.values(): pr.freeze = true
	var pad := m.pads[m.crew_of(me)]
	m.sea.snap(12)
	var a := w.props.spawn("proto_pallet_large", Transform3D(Basis(), Vector3(pad.x, 13.0, pad.z)), 1)
	var b := w.props.spawn("proto_pallet_large", Transform3D(Basis(), Vector3(pad.x + 3.0, 13.0, pad.z)), 1)
	w.constraints.add("weld", a.pid, b.pid, {"pos": (a.global_position + b.global_position) * 0.5}, 1)
	await wait(3.5)
	# on the water: the deck is above the drawn surface, the hull below it
	var surf := m.sea.surface_y()
	var top := a.global_position.y + a.size.y * 0.5
	var bottom := a.global_position.y - a.size.y * 0.5
	T.ok(top > surf + 0.05 and top < surf + 0.4 and bottom < surf - 0.1, "the deck rides %.2f m above the drawn water and the hull dips %.2f m in" % [top - surf, surf - bottom])
	var lc: LocalController = w.players.local
	var sp: ServerPlayer = w.players.server_player(1)
	lc.place(Vector3(a.global_position.x + 1.1, top + 0.05, a.global_position.z + 1.1), 0.0, lc.corr_echo)
	me.position = lc.global_position; sp.reset_motion(me.position)
	lc.bot = {"yaw": 0.0, "pitch": 0.0}
	await wait(0.8)
	T.ok(lc.is_on_floor() and lc.ride.prop != null, "the person stands on the deck")
	T.ok(w.matter.water.riders.riding.get(1, 0) in [a.pid, b.pid], "the server knows the person rides a floating deck")
	var loc0 := a.to_local(lc.global_position)
	var y0 := a.global_position.y
	var worst_tilt := 0.0
	var worst_drift := 0.0
	var worst_av := 0.0
	m.sea.rise_to(14, 1.0)
	for i in 70:
		await wait(0.1)
		worst_tilt = maxf(worst_tilt, 1.0 - a.global_basis.y.y)
		worst_av = maxf(worst_av, a.angular_velocity.length())
		worst_drift = maxf(worst_drift, a.to_local(lc.global_position).distance_to(loc0))
	T.ok(a.global_position.y > y0 + 1.6, "the sea lifts the raft (%.1f m)" % (a.global_position.y - y0))
	T.ok(worst_tilt < 0.01 and worst_av < 0.1, "the raft does not tip while the sea rises (tilt %.4f, spin %.3f rad/s)" % [worst_tilt, worst_av])
	T.ok(worst_drift < 0.05 and lc.is_on_floor(), "the person does not slide on the deck (drift %.3f m)" % worst_drift)
	# walking across the deck keeps the person on it
	var before := lc.global_position
	lc.bot = {"yaw": 0.0, "pitch": 0.0, "move": Vector2(0, -1)}
	await wait(0.6)
	lc.bot = {"yaw": 0.0, "pitch": 0.0}
	await wait(0.6)
	T.ok(lc.global_position.distance_to(before) > 1.0 and lc.is_on_floor() and lc.global_position.distance_to(a.global_position) < 6.0 and 1.0 - a.global_basis.y.y < 0.01, "walking about does not tip the raft (walked %.1f m)" % lc.global_position.distance_to(before))
	# stepping off: the body shoves props again
	var idle := w.props.spawn("proto_barrel_a", Transform3D(Basis(), lc.global_position + Vector3(4.0, 0.5, 0)), 1)
	lc.place(Vector3(lc.global_position.x + 20.0, 8.0, lc.global_position.z), 0.0, lc.corr_echo)
	me.position = lc.global_position; sp.reset_motion(me.position)
	await wait(0.6)
	T.ok(not w.matter.water.riders.riding.has(1), "the person who left the deck is no longer a rider")
	w.props.remove(idle.pid)
	# a peer that leaves while standing on a raft takes his entries with him (they used to stay for the rest of the session)
	var rr: RaftRiders = w.matter.water.riders
	rr.riding[999] = a.pid; rr._exc[999] = [a.pid]
	for i in 4: rr.step(0.11)
	T.ok(not rr.riding.has(999) and not rr._exc.has(999), "a rider who left the session leaves no entry behind (riding %s, exceptions %s)" % [rr.riding.has(999), rr._exc.has(999)])
	T.finish(get_tree(), "w5_raft")

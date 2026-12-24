extends Node
## Rolling Fortress over the network: a dedicated server, a rider and an observer (real clients) and a late client on the Flatgrass. The rider is put on the
## deck and stands there while the truck drives: it must ride (its own client carries it, the server does not correct it), the observer must see it
## stay on the deck, a crate that was welded to the deck rides too, and a late joiner sees truck, crate and Beacon where they are.
## Role by --role=server | rider | watcher | late. Run through tests/v4_truck_net.sh.
var role := "server"
var _done := false
var _t := 0.0
var _stage := 0
var _stage_t := 0.0
var _rep_t := 0.0
var _crate_rel := Vector3.ZERO
var _corr0 := -1
var _rider_peer := 0
var _tuned := false

func _ready() -> void:
	role = str(Config.args.get("role", "server"))
	get_tree().create_timer(float(Config.args.get("limit", 95))).timeout.connect(func(): _finish(false, "timeout (stage %d)" % _stage))
	if role != "server": Game.session_ended.connect(func(r: String): _finish(false, "session ended: " + r))

func _say(msg: String) -> void: print("[v4_truckn:", role, "] ", msg)

func _finish(ok: bool, why: String) -> void:
	if _done: return
	_done = true
	_say(("PASS " if ok else "FAIL ") + why)
	get_tree().quit(0 if ok else 1)

func _truck(w: World) -> Prop:
	for p: Prop in w.props.props.values(): if p.def_id == V4Truck.DEF: return p
	return null

func _crate(w: World) -> Prop:
	for p: Prop in w.props.props.values(): if p.def_id == "proto_box_a" and p.owner_peer > 0: return p
	return null

func _physics_process(dt: float) -> void:
	_t += dt; _stage_t += dt; _rep_t += dt
	var w := Game.world
	if w == null or w.mode == null: return
	if role == "server": _server(w.mode, w)
	else: _client(w.mode, w)

func _server(m: Node, w: World) -> void:
	var ready := 0
	var late := false
	var rider: PlayerInfo = null
	for p: PlayerInfo in Game.players.values():
		if p.ready: ready += 1
		if p.name == "Rider": rider = p
		if p.name == "Late" and p.ready: late = true
	var t: V4Truck = m.truck
	if t == null: return
	if not _tuned:
		_tuned = true
		m.tune.set_key("setup_s", 6); m.tune.set_key("count_base", 2); m.tune.set_key("count_per_wave", 0); m.tune.set_key("gate_ring_radius", 100)   # the zombies of the first wave start far away: they come after the test
	match _stage:
		0:
			if ready >= 2 and m.phase == GameMode.Phase.BUILD and rider != null and rider.ready:
				var pr := w.props.spawn("proto_box_a", Transform3D(Basis(), t.prop.global_transform * Vector3(0.6, -V4Truck.CENTER_Y + V4Truck.DECK_TOP + 0.3, -3.5)), rider.id, true)
				t.weld_props()
				_rider_peer = rider.id
				rider.health = 5000   # the first wave has a few zombies; this rider does not mind them
				w.players.teleport(rider, Transform3D(Basis(), t.prop.global_transform * Vector3(-0.8, -V4Truck.CENTER_Y + V4Truck.DECK_TOP + 0.1, -2.0)))
				_say("rider put on the deck, crate welded %s" % str(pr != null and t.welded.has(pr.pid)))
				_stage = 1; _stage_t = 0.0
		1:
			if m.sub == "wave":
				var sp: ServerPlayer = w.players.server_player(rider.id)
				_corr0 = sp.corr_id
				_stage = 2; _stage_t = 0.0
				_say("wave on, the truck drives")
		2:
			if _rep_t > 2.0:
				_rep_t = 0.0
				var sp2: ServerPlayer = w.players.server_player(rider.id)
				var rel: Vector3 = t.prop.global_transform.affine_inverse() * rider.position
				_say("RIDER_AT %s corrections %d truck_travelled %.1f speed %.2f" % [str(rel), sp2.corr_id - _corr0, t.travelled, t.speed])
				var cr := _crate(w)
				if cr != null: _say("CRATE_AT %s" % str(t.prop.global_transform.affine_inverse() * cr.global_position))
			if late and _stage_t > 6.0: _stage = 3; _stage_t = 0.0
			if _stage_t > 40.0: _finish(false, "the late joiner never came")
		3:
			if _rep_t > 2.0:
				_rep_t = 0.0
				var cr2 := _crate(w)
				_say("TRUCK_BEACON %s CRATE_AT %s" % [str(snappedf(t.travelled, 0.1)), str(t.prop.global_transform.affine_inverse() * cr2.global_position) if cr2 != null else "none"])
			if _stage_t > 16.0: _finish(true, "server done")

func _client(m: Node, w: World) -> void:
	if _rep_t < float(Config.args.get("period", 2.0)): return
	_rep_t = 0.0
	var truck := _truck(w)
	if truck == null: return
	var crate := _crate(w)
	var crate_rel := (truck.global_transform.affine_inverse() * crate.global_position) if crate != null else Vector3(99, 99, 99)
	match role:
		"rider":
			var lc := w.players.local
			var rel: Vector3 = truck.global_transform.affine_inverse() * lc.global_position
			_say("RIDE rel %s on_floor %s ride_is_truck %s travelled_state %s crate %s vel %s ridevel %s" % [str(rel), str(lc.is_on_floor()), str(lc.ride.prop == truck), str((Game.mode_state.get("bar", {}) as Dictionary).get("truck", {}).get("travelled", "?")), str(crate_rel), str(lc.velocity), str(lc.ride.vel)])
		"watcher":
			var rider_id := 0
			for p: PlayerInfo in Game.players.values(): if p.name == "Rider": rider_id = p.id
			var node := w.players.node_of(rider_id)
			var rel2: Vector3 = truck.global_transform.affine_inverse() * node.global_position if node != null else Vector3(99, 99, 99)
			_say("SEE rider_rel %s crate %s truck_at %s" % [str(rel2), str(crate_rel), str(truck.global_position)])
		"late":
			_say("LATE truck %s crate %s beacon_bar %s" % [str(truck.global_position), str(crate_rel), str(((Game.mode_state.get("bar", {}) as Dictionary).get("beacon", [0])[0]))])
	if _t > float(Config.args.get("report_at", 40)): _finish(true, "client done")

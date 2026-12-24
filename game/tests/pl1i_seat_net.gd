extends Node
## Review fix: another player's driver (and passengers) trailed the moving car by about 7 m on a client (his own client reports the position of its mirror of the car,
## drawn 0.1 s late, then 20 Hz snapshots, then the 0.1 s delay of RemotePlayer). A seated body is now put in the seat of the car as it is drawn here.
##   server (dedicated): builds a car, seats "DriverA" in it and holds the throttle; client "DriverA": sits and does nothing;
##   client "ObsB": for every frame with the car over 8 m/s measures how far DriverA's drawn body is from the driver seat of the drawn car.
## tests/pl1i_seat_net.sh [port]   (about 40 s). Passes when the 95th percentile is under 0.5 m over at least 60 frames.
var role := ""
var _t := 0.0
var _car: Prop
var _entered := false
var _d: Array[float] = []
var _done := false

func _ready() -> void:
	role = str(Config.args.get("role", "server"))
	get_tree().create_timer(float(Config.args.get("limit", 60))).timeout.connect(func(): _finish(false, "timeout (%d frames measured)" % _d.size()))

func _finish(ok: bool, what: String) -> void:
	if _done: return
	_done = true
	print("[pl1i] ", role, " ", "PASS " if ok else "FAIL ", what)
	get_tree().quit(0 if ok else 1)

func _named(n: String) -> PlayerInfo:
	for q: PlayerInfo in Game.players.values(): if q.name == n and q.ready: return q
	return null

func _physics_process(dt: float) -> void:
	if role != "server" or Game.world == null: return
	var w := Game.world
	var a := _named("DriverA")
	if a == null or (not _entered and _named("ObsB") == null): return
	if _car == null:
		_car = w.props.spawn("vehicle_car_sedan", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(12.0, 18.0, 64.0)), 0, false)
		return
	if not _entered:
		a.position = _car.global_position + Vector3(0, 1, 0)
		_entered = w.vehicles.enter(a, _car, 0)
		print("[pl1i] server: DriverA sits: ", _entered)
		return
	_t += dt
	w.vehicles._sv_input(a.id, [1.0, 0.0, 0])
	if _t > 11.0: _finish(true, "server done, car at %s, speed %.1f" % [str(_car.global_position), _car.linear_velocity.length()])

func _process(_dt: float) -> void:
	if role != "observer" or Game.world == null or Game.me() == null: return
	var w := Game.world
	var a := _named("DriverA")
	if a == null: return
	var node: Node3D = w.players.node_of(a.id)
	var pid := int(w.players.seat_of.get(a.id, 0))
	if node == null or pid == 0: return
	var car := w.props.get_prop(pid)
	if car == null or not is_instance_valid(car): return
	var v: Dictionary = w.vehicles._views.get(pid, {})
	if absf(float(v.get("speed", 0.0))) < 8.0:
		if _d.size() >= 60: _check()   # it has driven and has stopped again
		return
	_d.append(node.global_position.distance_to(w.vehicles.seat_transform(car, 0).origin))
	if _d.size() >= 400: _check()

func _check() -> void:
	var s := _d.duplicate(); s.sort()
	var p95: float = s[int(s.size() * 0.95)]
	_finish(s.size() >= 60 and p95 < 0.5, "%d frames over 8 m/s: distance of the driver from his seat p50 %.2f p95 %.2f max %.2f m" % [s.size(), s[s.size() / 2], p95, s[s.size() - 1]])

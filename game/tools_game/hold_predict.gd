class_name HoldPredict
extends RefCounted
## OWNER B. Client side prediction of the prop this client holds with the physgun or gravity gun. The server's spring
## (HoldCtrl) is run locally against the local aim, every rendered frame, so the prop answers the mouse without the
## round trip. Snapshots only correct it: the difference between a snapshot and where the prediction was one
## round trip ago (estimated from the data itself) is blended in, which keeps walls and collisions honest.
const DEADZONE := 0.03
const SNAP_DIST := 4.0
const HIST_SECONDS := 1.0
var prop: Prop
var world: World
var kind := "physgun"
var ctrl := HoldCtrl.new()
var local := Vector3.ZERO
var x := Vector3.ZERO     ## predicted grab point
var v := Vector3.ZERO
var corr := Vector3.ZERO  ## correction from the server
var lag := 0.08           ## seconds between the local aim and its effect in the snapshots
var _hist: Array = []     ## [t, x]
var _age := 0.0
var _mass_t := 0.0
var _group: Array = []
var _dist_goal := 5.0

func start(p: Prop, w: World, k: String, start_xf: Transform3D) -> void:
	prop = p; world = w; kind = k
	local = p.grab_local
	ctrl.soft = k == "gravgun"
	x = start_xf * local
	v = Vector3.ZERO
	var l := w.players.local
	var eye := l.eye_pos() if l else x
	ctrl.begin(x, eye.distance_to(x))
	_refresh_mass()

func _refresh_mass() -> void:
	_mass_t = 0.0
	var now_group: Array = []
	var m := 0.0
	for pid: int in world.constraints.connected_props(prop.pid):
		var o := world.props.get_prop(pid)
		if o != null and not o.user_frozen:
			m += o.mass
			if o != prop: now_group.append(pid)
	for pid: int in _group:   # no longer welded: let it slide back to its snapshots
		if not now_group.has(pid):
			var o := world.props.get_prop(pid)
			if o != null: o.end_follow()
	_group = now_group
	if m <= 0.0: m = prop.mass
	ctrl.mass = m

## Called every rendered frame instead of the snapshot pose; returns the pose to show.
func step(dt: float, snap: Transform3D) -> Transform3D:
	var l := world.players.local
	var handler := world.handler_for("tool:" + kind) as ToolHandler
	if l == null or handler == null: return snap
	_age += dt; _mass_t += dt
	if _mass_t > 0.5: _refresh_mass()
	var eye := l.eye_pos()
	var dir := l.look_dir()
	var goal := ToolServer.GRAV_DIST if kind == "gravgun" else handler.dist
	var bob := Vector3(sin(_age * 5.1) * 0.015, sin(_age * 7.3) * 0.04, 0.0) * minf(1.0, _age * 2.0) if kind == "gravgun" else Vector3.ZERO
	var rest := dt
	while rest > 0.0:
		var h := minf(rest, HoldCtrl.MAX_STEP); rest -= h
		ctrl.feed(eye, dir, goal, h, bob)
		var target := HoldCtrl.clip(world, eye, ctrl.tp, prop.radius())
		var clipped := target.distance_to(ctrl.tp) > 0.01
		v += HoldCtrl.accel(x, v, target, Vector3.ZERO if clipped else ctrl.tv, ctrl.mass, h) * h
		x += v * h
	var now := Time.get_ticks_usec() * 0.000001
	_hist.append([now, x])
	while _hist.size() > 2 and now - _hist[0][0] > HIST_SECONDS: _hist.pop_front()
	var basis := snap.basis
	var pose := Transform3D(basis, x + corr - basis * local)
	# the props welded to it are drawn from snapshots that are a round trip old: move them by the same displacement
	var off := pose.origin - snap.origin
	for pid: int in _group:
		var o := world.props.get_prop(pid)
		if o != null: o.follow_held(off)
	return pose

## The hold ended: the group members slide back like the held prop does.
func finish() -> void:
	for pid: int in _group:
		var o := world.props.get_prop(pid)
		if o != null: o.end_follow()
	_group = []

func _at(t: float) -> Vector3:
	var n := _hist.size()
	if n == 0: return x
	if t >= _hist[n - 1][0]: return _hist[n - 1][1]
	if t <= _hist[0][0]: return _hist[0][1]
	for i in range(n - 1, 0, -1):
		if _hist[i - 1][0] <= t:
			var a: Array = _hist[i - 1]; var b: Array = _hist[i]
			return (a[1] as Vector3).lerp(b[1], (t - a[0]) / maxf(b[0] - a[0], 0.0001))
	return _hist[0][1]

## A snapshot of the prop arrived (t on the local clock).
func on_sample(t: float, pos: Vector3, q: Quaternion) -> void:
	if _hist.size() < 3: return
	var s := pos + Basis(q) * local
	if v.length() > 1.5:
		var best := lag; var best_e := INF
		for c in range(0, 21):
			var cand := c * 0.015
			var e := s.distance_squared_to(_at(t - cand))
			if e < best_e: best_e = e; best = cand
		lag = lerpf(lag, best, 0.15)
	var err := s - _at(t - lag)
	if not err.is_finite(): return
	if err.length() > SNAP_DIST:
		x += err; corr = Vector3.ZERO; v = Vector3.ZERO
		# the past moves along: otherwise every snapshot of the next `lag` seconds finds the same old error and adds it again, and the prop runs away
		for h: Array in _hist: h[1] += err
		return
	var dz := maxf(err.length() - DEADZONE, 0.0)
	var target := err.normalized() * dz if err.length() > 0.0001 else Vector3.ZERO
	corr = corr.lerp(target, 0.3)

extends TrailerShot
## B1 (8.0-10.5 s): BUILD ANYTHING. A wall goes up in real time. One player lays a row of planks (placed the way the game places a dragged row: one
## block every 0.1 s, each one the real server request), then a second row on top; a second player adds glass beside it. 30 planks and 8 glass blocks in the shot.
## Three-quarter view from the south-west at chest height, dollying right along the wall as it grows. The ghost outline of the placement cursor
## is a first-person view feature and is not in this film.
const G1 = preload("res://trailer/takes/g1_common.gd")
const Z := 62
const X0 := 46
const X1 := 57
const DRIP := 0.1
var mason: TrailerPuppet
var glazier: TrailerPuppet
var _queue_a: Array = []      ## [time, cell, key]
var _queue_b: Array = []
var _last_act_a := -9.0
var _last_act_b := -9.0

func setup() -> void:
	print("[b1] signs hidden ", G1.hide_signs(rig))
	rig.park_local(Vector3(108, 16, 112))
	rig.sun(36.0, -52.0)
	mason = rig.puppet(1, Vector3(49.0, 16.0, Z + 2.3), 0.0, 0)
	glazier = rig.puppet(2, Vector3(59.0, 16.0, Z + 2.3), 0.0, 5)
	mason.face(Vector3(49.0, 17.0, Z - 4.0)); glazier.face(Vector3(59.0, 17.0, Z - 4.0))
	var t := -0.35
	for y in [16, 17, 18]:
		for x in range(X0, X1 + 1):
			if y == 18 and x > X0 + 6: break           # the third row is only started
			_queue_a.append([t, Vector3i(x, y, Z), "planks"]); t += DRIP
	t = 0.15
	for x in range(X1 + 1, X1 + 5):
		for y in [16, 17]:
			_queue_b.append([t, Vector3i(x, y, Z), "glass"]); t += DRIP
	await rig.wait(0.5)

func camera() -> void:
	cam = rig.path().dolly(Vector3(43.0, 17.35, 67.5), Vector3(51.5, 17.5, 67.0)).look_path(Vector3(50.5, 17.2, 61.5), Vector3(58.0, 17.4, 61.5)).lens(54.0, 52.0).easing(CamPath.SMOOTH)
	rig.dof(16.0, 18.0, 0.06)

func _drip(q: Array, pp: TrailerPuppet, t: float, last_key: String) -> void:
	while not q.is_empty() and float(q[0][0]) <= t:
		var e: Array = q.pop_front()
		G1.place_block(rig, pp, e[1], e[2])
		var la: float = _last_act_a if last_key == "a" else _last_act_b
		if t - la > 0.45:
			pp.avatar.act(HumanMotion.ACT_INTERACT)
			if last_key == "a": _last_act_a = t
			else: _last_act_b = t

func frame(t: float, _dt: float) -> void:
	if not rig.recording: return
	_drip(_queue_a, mason, t, "a")
	_drip(_queue_b, glazier, t, "b")

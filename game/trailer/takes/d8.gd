extends TrailerShot
## D8 (1.5 s): Sky Stack. A tall, greedy tower of crates and boxes on a pad in the sky. A player at the pad edge holds one more piece (a couch) over the top in the
## physgun beam and lets go; the tower, which had been held frozen by script until the camera rolls, starts to lean and goes, towards the camera. Low camera at the
## foot of the tower looking up against the sky. Real props, real physics; a crate thrown into the base at the cue picks the direction of the fall.
const PAD := Vector3(74.0, 13.0, 54.0)
const LIST := ["city_box_a", "kitchen_crate", "city_box_b", "kitchen_crate", "city_box_a", "proto_pallet_small", "city_box_b", "kitchen_crate", "city_box_a", "kitchen_crate", "city_box_b", "kitchen_crate", "city_box_a"]
var tower: Array[Prop] = []
var top_y := 0.0
var topper: Prop
var player: TrailerPuppet
var base_pos := Vector3.ZERO
var _dir0 := Vector3.ZERO
var _dist := 8.0
var _thawed := false
var _dropped := false
var _hit := false

func setup() -> void:
	rig.park_local(Vector3(10, 5, 120))
	rig.sun(52.0, 205.0)
	base_pos = PAD + Vector3(3.0, 0.02, 3.0)
	var y := base_pos.y
	var i := 0
	for id: String in LIST:
		var s := Registry.prop_size(id)
		var p := rig.w.props.spawn(id, Transform3D(Basis(Vector3.UP, 0.05 * sin(float(i) * 1.7)), Vector3(base_pos.x, y + s.y * 0.5, base_pos.z - 0.025 * i)), 0, true)
		if p != null: tower.append(p)
		y += s.y + 0.01; i += 1
	top_y = y
	player = rig.puppet(1, Vector3(74.6, 13.0, 55.2), -PI * 0.5, 5)
	var hold_at := Vector3(base_pos.x - 0.3, top_y + 1.6, base_pos.z - 0.5)
	_dir0 = (hold_at - player.eye()).normalized(); _dist = player.eye().distance_to(hold_at)
	topper = rig.w.props.spawn("furniture_couch", Transform3D(Basis(Vector3.UP, 0.0), hold_at), 0, false)
	await rig.wait(0.5)
	topper.global_transform = Transform3D(Basis(Vector3.UP, PI * 0.5), hold_at); topper.linear_velocity = Vector3.ZERO; topper.angular_velocity = Vector3.ZERO
	player.grab(topper, _dir0, _dist)
	await rig.wait(1.5)
	print("[d8] tower ", tower.size(), " top y ", top_y, " held ", player.is_holding(), " couch ", topper.global_position)

func camera() -> void:
	cam = rig.path().dolly(Vector3(79.2, 13.5, 52.4), Vector3(78.9, 13.6, 52.9)).look_path(Vector3(76.4, 18.5, 57.0), Vector3(76.4, 19.4, 56.4)).lens(82.0, 78.0).roll(0.0, 5.0)
	rig.dof(40.0, 40.0, 0.04)

func frame(t: float, _dt: float) -> void:
	if not rig.recording: return
	if not _thawed:
		_thawed = true
		for p in tower: p.set_frozen_state(false)
	if not _dropped:
		topper.angular_velocity = Vector3(0, 0.0, 0)
		if t >= 0.1:
			_dropped = true
			player.release(Vector3(0.0, -0.5, 0.0))
	if not _hit and t >= 0.5:
		_hit = true
		var c := rig.w.props.spawn("city_box_a", Transform3D(Basis(), Vector3(base_pos.x, 14.3, base_pos.z + 4.5)), 0, false)
		if c != null: c.linear_velocity = Vector3(0.0, 1.5, -16.0); c.impact_grace = 0.0
	if int(round(t * 60.0)) % 12 == 0:
		print("[d8] t %.2f top piece %s couch %s" % [t, tower[tower.size() - 1].global_position, topper.global_position])

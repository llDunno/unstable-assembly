extends TrailerShot
## B5 (2.5 s): three carts take the banked bend of the Gravel Ring together. Real vehicles (vehicle_cart, the real vehicle sim), each with a scripted
## driver whose steering and throttle go in through the same call a client sends; a simple pure-pursuit follower of the track ribbon steers them.
var track: RaceTrack
var carts: Array[Prop] = []
var drivers: Array[TrailerPuppet] = []
var lanes := [-2.6, 0.0, 2.6]          ## lateral line of each driver
var idx_hint := [0, 0, 0]
var lead_i := 0

func nearest(p: Vector3, hint: int) -> int:
	var n := track.samples.size()
	var best := hint; var bd := 1.0e9
	for k in range(-6, 14):
		var i := posmod(hint + k, n)
		var d := track.samples[i].pos.distance_to(p)
		if d < bd: bd = d; best = i
	return best

func control(k: int, t_boost := 0.62) -> void:
	var c := carts[k]
	var n := track.samples.size()
	var i := nearest(c.global_position, idx_hint[k]); idx_hint[k] = i
	var speed := c.linear_velocity.length()
	var look := 3 + int(speed * 0.35)
	var tgt: RaceRibbon.Sample = track.samples[posmod(i + look, n)]
	var aim := tgt.pos + tgt.right.normalized() * float(lanes[k])
	var f := c.global_transform.basis.z; var f2 := Vector2(f.x, f.z).normalized()
	var d := aim - c.global_position; var d2 := Vector2(d.x, d.z).normalized()
	var ang := f2.angle_to(d2)
	var steer := clampf(-ang * 1.6, -1.0, 1.0)
	G2Drive.input(drivers[k], t_boost, steer)
	G2Drive.follow(drivers[k])

func setup() -> void:
	rig.park_local(Vector3(60, 12, 60))
	rig.sun(45.0, 30.0)
	track = rig.w.map.track()
	for x in range(96, 128): for z in range(106, 128): for y in range(8, 30): rig.w.voxels.set_block(Vector3i(x, y, z), 0, 0)      # the camera's corner: trees cleared
	var start_i := 0
	for i in track.samples.size():
		if track.samples[i].pos.distance_to(Vector3(48, 8, 104)) < 1.5: start_i = i; break
	print("[b5] samples ", track.samples.size(), " start ", start_i, " at ", track.samples[start_i].pos)
	for k in 3:
		var sm: RaceRibbon.Sample = track.samples[posmod(start_i - k * 2, track.samples.size())]
		var pos: Vector3 = sm.pos + sm.right.normalized() * float(lanes[k]) + Vector3.UP * 0.9
		var basis := Basis.looking_at(-sm.tan, Vector3.UP)
		var cart := rig.w.props.spawn("vehicle_cart", Transform3D(basis, pos), 1, false)
		carts.append(cart)
		idx_hint[k] = posmod(start_i - k * 2, track.samples.size())
	await rig.wait(1.0)
	for k in 3:
		var pp := rig.puppet(1 + k, carts[k].global_position, 0.0, [0, 5, 3][k])
		pp.info.position = carts[k].global_position
		print("[b5] board ", G2Drive.board(pp, carts[k], 0))
		drivers.append(pp)
	var n := 0
	while n < 900:
		for k in 3: control(k)
		await rig.get_tree().process_frame; n += 1
		if n % 30 == 0: print("[b5] t ", n / 60.0, " ", carts.map(func(c: Prop) -> String: return "%s v%.1f" % [c.global_position, c.linear_velocity.length()]))
		if carts[0].global_position.x >= 78.0: break
	print("[b5] staged after ", n / 60.0, " s")

func frame(t: float, _dt: float) -> void:
	if drivers.size() < 3: return
	for k in 3: control(k)
	if rig.recording and absf(t * 2.0 - roundf(t * 2.0)) < 0.01: print("[b5] shot t ", snappedf(t, 0.01), " ", carts.map(func(c: Prop) -> String: return "%s v%.1f" % [c.global_position, c.linear_velocity.length()]))

func camera() -> void:
	cam = rig.path().at(Vector3(108, 11.6, 117)).look_at(Callable(self, "pack_pt")).lens(44.0, 36.0)

func pack_pt() -> Vector3:
	var p := Vector3.ZERO
	for c in carts: p += c.global_position
	return p / 3.0 + Vector3(0, 0.6, 0)

extends MapDef
## Team V5. Echo Works: eight concrete test chambers in two rows of four, built for Time Loop Co-op (party/tl_rooms.gd). Each chamber is
## open to the sky; the players are moved from one to the next, so the map has no way between them. A bedrock floor, black walls with an
## amber rim, plates and doors in the colours of their pairs.
func title() -> String: return "Echo Works"
func description() -> String: return "Eight test chambers where every door needs more hands than you have. Play beside your own recordings."
func modes() -> Array: return ["timeloop"]
func sky() -> Dictionary:
	return LightLook.of("clear_day", {"sun_deg": Vector3(-52, 30, 0), "style": "sand", "far_y": 4.0, "hills": 2.0, "far_a": Color(0.5, 0.46, 0.4), "far_b": Color(0.38, 0.35, 0.31)})

func surface_y(_x: float, _z: float) -> float: return float(TlRooms.FLOOR_Y + 1)

func spawns(_team: int) -> Array:
	var at := TlRooms.start_pos(0, 0)
	return [MapUtil.face(at, at + Vector3(0, 0, 10))]

## Free floor between and around the chambers: nothing in this mode uses them, the map keeps the common promise of docs/DESIGN.md.
func points(tag: String) -> Array:
	var out := []
	match tag:
		"pickups": for i in 8: out.append(Vector3(10.0 + i * 15.0, float(TlRooms.FLOOR_Y) + 1.5, 49.0))
		"drone_spawns": for i in 4: out.append(Vector3(20.0 + i * 30.0, 30.0, 49.0))
		"vehicles": for i in 2: out.append(Vector3(30.0 + i * 60.0, float(TlRooms.FLOOR_Y) + 1.0, 112.0))
	return out

func build_decor(parent: Node3D) -> void:
	MapDress.place(parent, dress())

func generate(v: VoxelWorld, _seed: int) -> void:
	MapUtil.fill(v, 0, 0, 0, 127, 0, 127, "bedrock")
	MapUtil.fill(v, 0, 1, 0, 127, TlRooms.FLOOR_Y, 127, "stone")
	for i in TlRooms.count(): TlRooms.build(v, i)
	if MapDress.enabled():
		MapDress.hall(v, TlRooms.FLOOR_Y, 10)
		for i in TlRooms.count(): _wall_art(v, i)

## Flush wall art: hazard base stripe, seams, a steel band and the room number over the exit (same block positions as before, other block kinds).
func _wall_art(v: VoxelWorld, i: int) -> void:
	var o := TlRooms.origin(i)
	var f := TlRooms.FLOOR_Y
	for t in TlRooms.W:   # the two long walls (along x) and the two short ones (along z)
		for z in [0, TlRooms.D - 1]:
			var x := o.x + t
			v.gen_set(Vector3i(x, f + 1, o.z + z), MapUtil.b("yellow") if (t >> 1) % 2 == 0 else MapUtil.b("black"))
			v.gen_set(Vector3i(x, f + 4, o.z + z), MapUtil.b("metal"))
			if t % 7 == 3: v.gen_fill(Vector3i(x, f + 2, o.z + z), Vector3i(x, f + 7, o.z + z), MapUtil.b("metal"))
	for t in TlRooms.D:
		for x in [0, TlRooms.W - 1]:
			var z := o.z + t
			v.gen_set(Vector3i(o.x + x, f + 1, z), MapUtil.b("yellow") if (t >> 1) % 2 == 0 else MapUtil.b("black"))
			v.gen_set(Vector3i(o.x + x, f + 4, z), MapUtil.b("metal"))
			if t % 8 == 4: v.gen_fill(Vector3i(o.x + x, f + 2, z), Vector3i(o.x + x, f + 7, z), MapUtil.b("metal"))
	MapDress.digit_x(v, i + 1, o.x + 11, f + 1, o.z + TlRooms.D - 1, "white")

func dress() -> Array:
	var out := []
	var f := float(TlRooms.FLOOR_Y + 1)
	for i in TlRooms.count():
		var o := TlRooms.origin(i)
		var far_z := float(o.z + TlRooms.D - 1)   # inner face of the far wall (the exit side), blocks fill [D-1, D]
		var near_z := float(o.z + 1)
		# wall mounts above head height, clear of the plates and doors: vents and fans on the far and near walls
		for x: float in [5.5, 21.5]:
			out.append(["vent_big", Vector3(o.x + x + 0.5, f + 4.6, far_z), 0.0, 1.0, {"pitch": -PI * 0.5, "air": true}])
			out.append(["vent_big", Vector3(o.x + x + 0.5, f + 4.6, near_z), 0.0, 1.0, {"pitch": PI * 0.5, "air": true}])
		for x: float in [8.5, 18.5]: out.append(["fan_small", Vector3(o.x + x + 0.5, f + 5.4, far_z), 0.0, 1.0, {"pitch": -PI * 0.5, "air": true}])
	# lattice towers in the lanes between the rows: a skyline over the walls
	for x in [34.0, 64.0, 94.0]:
		out.append(["post_steel", Vector3(x, f, 47.5), 0.0, Vector3(2.6, 3.6, 2.6)])
		for k in 2: out.append(["lamp_floor", Vector3(x, f + 11.0 + k * 0.45, 47.5), PI * k, 1.0, {"pitch": PI * 0.5, "air": true}])
	out.append_array(MapDress.floor_rect(5.0, 42.0, 122.0, 54.0, f + 0.02, "line_straight"))
	return out

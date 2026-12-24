extends RaceMapBase
## Team P2. Switchback Run: a one-way downhill from the plateau at the top (the pit bays, y 40) down five switchbacks to the
## finish at the foot of the hill. A hairpin chain, a jump over a ravine, a barrel slalom and a narrow bridge without barriers.
## The road drops 5% along its length whatever the hillside does, so it is cut into the slope and filled out of it.
## Made for the downhill dash; also drivable in the sandbox.
const XZ := [
	[120, 16], [104, 16], [88, 16], [72, 17], [50, 20], [30, 24], [14, 33], [22, 46], [44, 52], [70, 52], [96, 52], [112, 58],
	[114, 72], [96, 80], [76, 80], [62, 80], [46, 81], [30, 84], [18, 94], [30, 106], [54, 108], [78, 106], [96, 106], [110, 112]]
const WIDTH := [12, 12, 12, 12, 12, 12, 12, 12, 12, 12, 12, 12, 12, 12, 12, 12, 12, 12, 12, 12, 7, 7, 12, 14]
const BANK := [0, 0, 0, 0, 0, 4, -8, -8, -2, 0, 0, 8, 8, 4, 0, 0, 0, -6, -8, -6, 0, 0, 0, 0]
const FLAGS := {15: "gap", 20: "open", 21: "open"}
const GATES := [3, 7, 10, 13, 17, 19, 21, 23]
const DROP := 0.052                ## metres of descent per metre of road
const TOP := 40.0

static func terrain_h(x: int, z: int) -> int:
	var t := clampf((float(z) - 12.0) / 106.0, 0.0, 1.0)
	var h := lerpf(TOP, 9.0, t)
	var side := smoothstep(34.0, 8.0, minf(float(x), 127.0 - float(x))) * 6.0 * smoothstep(8.0, 40.0, float(z))
	return clampi(roundi(h + side + sin(float(x) * 0.13 + float(z) * 0.07) * 0.8 * smoothstep(12.0, 30.0, float(z))), 4, 46)

func title() -> String: return "Switchback Run"
func description() -> String: return "A one-way downhill from the plateau: hairpins, a jump over a ravine, a barrel slalom and a narrow bridge."
func modes() -> Array: return ["racedownhill", "sandbox"]
func sky() -> Dictionary:
	return LightLook.of("clear_day", {"sun_deg": Vector3(-52, 200, 0), "mist": 0.003, "style": "grass", "scatter": "trees", "far_y": 4.0, "hills": 30.0,
		"far_a": Color(0.4, 0.45, 0.4), "far_b": Color(0.3, 0.34, 0.34)})

func terrain(x: int, z: int) -> int: return terrain_h(x, z) if z > 12 else int(TOP)

func make_track() -> RaceTrack:
	var t := RaceTrack.new()
	t.title = "Switchback Run"; t.closed = false; t.gate_ctrl = GATES; t.par_lap = 42.0; t.kill_y = 6.0; t.grid_rows = 5; t.grid_gap = 8.0
	t.accent = Color(0.35, 0.9, 0.55)
	t.palette["wall_b"] = Color(0.95, 0.85, 0.2); t.palette["kerb_b"] = Color(0.95, 0.85, 0.2)
	var dist := 0.0
	var ctrl := []
	for i in XZ.size():
		if i > 0: dist += Vector2(XZ[i][0] - XZ[i - 1][0], XZ[i][1] - XZ[i - 1][1]).length()
		var y := TOP - 0.5 - DROP * dist
		if i == 15: y += 1.3     # the lip of the jump is a little above the road
		if i == 16: y += 0.5
		ctrl.append([XZ[i][0], y, XZ[i][1], WIDTH[i], BANK[i], FLAGS.get(i, "")])
	t.ctrl = ctrl
	for i in 12: t.pits.append(Vector3(10 + 10 * i, TOP, 5))
	return t

func board_spot() -> Vector3: return Vector3(64, TOP, 12)
func stand() -> float: return 4.6   # the road starts 5 m behind the pads (z 10 and on): nearer than the usual 6.5

func _scenery(v: VoxelWorld, rng: RandomNumberGenerator, hs: PackedInt32Array) -> void:
	var t := track()
	for i in t.pits.size(): pit_pad(v, t.pits[i], ["red", "orange", "yellow", "green", "blue", "purple"][i % 6])
	var placed := 0
	var tries := 0
	while placed < 110 and tries < 3000:
		tries += 1
		var x := rng.randi_range(2, 125); var z := rng.randi_range(14, 125)
		if off_track(x, z) < 8.0 or z < 24: continue   # nothing on the plateau beside the pit bays: the builders stand there
		var h: int = hs[z * 128 + x]
		if v.get_block(Vector3i(x, h - 1, z)) != MapUtil.b("grass") and v.get_block(Vector3i(x, h - 1, z)) != MapUtil.b("snow"): continue
		placed += 1
		MapUtil.tree(v, rng, x, h, z)

func initial_props() -> Array:
	var out := []
	var t := track()
	# a slalom of barrels on the long traverse after the second hairpin
	for k in 7:
		var s := 252.0 + 11.0 * float(k)
		var sm := _at_s(t, s)
		var side := Vector3(sm.right.x, 0, sm.right.z).normalized() * (-3.0 if k % 2 == 0 else 3.0)
		var p := sm.pos + side
		for j in 2: out.append({"id": "proto_barrel_a", "xf": MapUtil.prop_xf("proto_barrel_a", Vector3(p.x, p.y + 0.0, p.z) + Vector3(0, j * 0.76, 0)), "frozen": false})
	return out

func _at_s(t: RaceTrack, s: float) -> RaceRibbon.Sample:
	for sm: RaceRibbon.Sample in t.samples: if sm.s >= s: return sm
	return t.samples[t.samples.size() - 1]

func _decor(parent: Node3D) -> void:
	var t := track()
	var rng := MapUtil.rng(5)
	for i in range(0, t.samples.size(), 11):
		var sm := t.samples[i]
		var side := 1.0 if (i / 11) % 2 == 0 else -1.0
		var p := sm.pos + Vector3(sm.right.x, 0, sm.right.z).normalized() * (sm.width * 0.5 + 3.0) * side
		if sm.gap or p.x < 3 or p.x > 124 or p.z < 3 or p.z > 124: continue
		MapUtil.add_decor(parent, "city_streetlight" if (i / 11) % 3 == 0 else "proto_barrel_a", Vector3(p.x, p.y - 0.8, p.z), rng.randf() * TAU)
	for pit: Vector3 in t.pits: MapUtil.add_decor(parent, "city_bench", pit + Vector3(-5.0, 0, 2.5), PI * 0.5)   # in the gap between two pads, not where the builder stands (RaceMapBase.stand)

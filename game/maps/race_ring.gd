extends RaceMapBase
## Team P2. Gravel Ring: a closed circuit of 12 m asphalt with banked bends, two S-curves, a hill and a jump on the north straight.
## The infield holds twelve pit bays where the build phase happens; the grid is behind the line on the south straight.
## Made for the circuit race (three laps, checkpoints, splits) and the relay.
const Y := 8.0
const CTRL := [
	[24, 8.0, 104, 12, 0], [52, 8.0, 104, 12, 0], [78, 8.0, 104, 12, 0], [102, 8.0, 104, 12, 0],
	[114, 8.0, 96, 12, -6], [116, 8.0, 80, 12, -6], [106, 8.0, 68, 12, 0], [96, 8.0, 56, 12, 4],
	[104, 8.0, 42, 12, 4], [116, 8.0, 30, 12, -6], [104, 8.0, 18, 12, -8], [90, 8.5, 13, 12, 0],
	[80, 10.0, 14, 12, 0, "gap"], [66, 8.8, 15, 12, 0], [50, 8.0, 16, 12, 0], [34, 8.0, 17, 12, -6],
	[18, 8.0, 22, 12, -8], [12, 8.0, 40, 12, -4], [22, 8.0, 56, 12, 4], [14, 8.0, 72, 12, 0], [12, 8.0, 88, 12, -6]]
const GATES := [2, 5, 8, 10, 14, 16, 18, 20, 1]

func title() -> String: return "Gravel Ring"
func description() -> String: return "A banked circuit with two S-curves, a hill and a jump. Twelve pit bays in the infield for the build phase."
func modes() -> Array: return ["racecircuit", "racerelay", "sandbox"]
func sky() -> Dictionary:
	return LightLook.of("clear_day", {"sun_deg": Vector3(-52, 30, 0), "mist": 0.002, "style": "grass", "scatter": "trees", "far_y": 12.0, "hills": 26.0,
		"far_a": Color(0.32, 0.42, 0.26), "far_b": Color(0.22, 0.3, 0.2)})

func terrain(_x: int, _z: int) -> int: return int(Y)

func make_track() -> RaceTrack:
	var t := RaceTrack.new()
	t.title = "Gravel Ring"; t.closed = true; t.ctrl = CTRL; t.gate_ctrl = GATES; t.par_lap = 50.0; t.kill_y = 5.5
	t.accent = Color(1.0, 0.72, 0.15)
	for r in 3: for c in 4: t.pits.append(Vector3(38 + 14 * c, Y, 50 + 14 * r))
	return t

func board_spot() -> Vector3: return Vector3(60, Y, 38)

func _near_bay(xz: Vector2, r: float) -> bool:
	for p: Vector3 in track().pits: if Vector2(p.x, p.z).distance_to(xz) < r: return true
	return false

func _scenery(v: VoxelWorld, rng: RandomNumberGenerator, _hs: PackedInt32Array) -> void:
	var t := track()
	for i in t.pits.size(): pit_pad(v, t.pits[i], ["red", "orange", "yellow", "green", "blue", "purple"][i % 6])
	var placed := 0
	var tries := 0
	while placed < 90 and tries < 2000:
		tries += 1
		var x := rng.randi_range(2, 125); var z := rng.randi_range(2, 125)
		if off_track(x, z) < 11.0 or _near_bay(Vector2(x, z), 11.0): continue   # no tree beside a pit bay: the builder stands there
		var inside := x > 30 and x < 92 and z > 30 and z < 96
		if inside and rng.randf() < 0.9: continue
		placed += 1
		MapUtil.tree(v, rng, x, int(Y), z)

func _decor(parent: Node3D) -> void:
	MapDress.place(parent, dress())
	var t := track()
	var rng := MapUtil.rng(3)
	for i in range(0, t.samples.size(), 9):   # lamp posts and tyre-wall barrels along the outside of the track
		var sm := t.samples[i]
		var out := Vector3(sm.right.x, 0, sm.right.z).normalized() * (sm.width * 0.5 + 3.0)
		var side := 1.0 if (i / 9) % 2 == 0 else -1.0
		var p := sm.pos + out * side
		if sm.gap or p.x < 3 or p.x > 124 or p.z < 3 or p.z > 124: continue
		MapUtil.add_decor(parent, "city_streetlight" if (i / 9) % 3 == 0 else "proto_barrel_a", Vector3(p.x, Y, p.z), rng.randf() * TAU)
	for pit: Vector3 in t.pits:
		MapUtil.add_decor(parent, "city_bench", pit + Vector3(5.5, 0, 0), PI * 0.5)

## Calm dressing (maps/map_dress.gd): a white start and finish line across the track at gate 0, rocks, shrubs and pebbles well off the track.
func dress() -> Array:
	var out := []
	var t := track()
	var rng := MapUtil.rng(909)
	var g: Dictionary = t.gates[0]
	var gd: Vector3 = g.dir
	var half := Vector3(-gd.z, 0.0, gd.x) * (float(g.half) - 1.2)
	var at: Vector3 = g.pos + gd * 0.8 + Vector3(0.0, 0.03, 0.0)
	out.append_array(MapDress.tile("line_white", at - half, at + half, 4.0, {}, false, 5.0))
	var placed := 0
	var tries := 0
	while placed < 30 and tries < 6000:
		tries += 1
		var x := rng.randi_range(3, 124); var z := rng.randi_range(3, 124)
		var d := off_track(x, z)
		if d < 6.5 or d > 8.8: continue   # between the track's edge and the trees (which start at 11)
		placed += 1
		if placed % 3 == 0: out.append(["rock_" + "abc"[placed % 3], Vector3(x, Y, z), rng.randf() * TAU, rng.randf_range(0.9, 1.5), {"solid": true, "box": 0.6}])
		else: out.append(["shrub_" + "abc"[placed % 3], Vector3(x, Y, z), rng.randf() * TAU, rng.randf_range(1.0, 1.6)])
		for k in 3:
			var pp := Vector3(x + rng.randf_range(-2.5, 2.5), Y, z + rng.randf_range(-2.5, 2.5))
			var yaw := rng.randf() * TAU; var sc := rng.randf_range(1.0, 1.8)
			var po := off_track(pp.x, pp.z)
			if po >= 6.0 and po <= 8.8: out.append(["pebble_" + "abc"[k], pp, yaw, sc])   # the jitter can carry a pebble under the canopy of a tree (the ground check meets the leaves 2 m above it)
	var spots := []   # nothing but the start line within 9 m of a spawn: a shrub right at the first view fills the screen
	for team in 3: for xf: Transform3D in spawns(team): spots.append(xf.origin)
	return MapDress.clear_of(out, spots, 9.0, ["line_white"])

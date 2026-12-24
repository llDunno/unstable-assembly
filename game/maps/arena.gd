extends MapDef
## OWNER A. Fort Wars arena, mirror-symmetric about x = 64: team 1 (red) owns x < 64, team 2 (blue) the rest.
## Bedrock rim, a hazard-striped midline, two team pads with a 2x2x2 core each, concrete cover in between.

const GROUND := 16
const CORE_1 := Vector3i(14, 16, 63)
const CORE_2 := Vector3i(112, 16, 63)
const LAYOUT_SEED := 90210

func title() -> String: return "Arena"
func description() -> String: return "Two bases, one midline. Build a fort, protect your core, break theirs."
func modes() -> Array: return ["fortwars", "brawl", "sandbox"]
func sky() -> Dictionary:
	return LightLook.of("clear_day", {"sun_deg": Vector3(-52, 70, 0), "style": "sand", "scatter": "rocks", "sea": -1000.0, "far_y": 13.0, "hills": 34.0,
		"far_a": Color(0.62, 0.52, 0.36), "far_b": Color(0.46, 0.38, 0.28)})

func _ground(_x: int, _z: int) -> int: return GROUND

func spawns(team: int) -> Array:
	var out := []
	match team:
		1: for z in range(48, 81, 4): out.append(MapUtil.face(Vector3(24, GROUND, z), Vector3(64, GROUND, z)))
		2: for z in range(48, 81, 4): out.append(MapUtil.face(Vector3(103, GROUND, z), Vector3(64, GROUND, z)))
		_: for z in range(40, 90, 7): out.append(MapUtil.face(Vector3(64, GROUND, z), Vector3(64, GROUND, 64)))
	return out

func points(tag: String) -> Array:
	var out := []
	match tag:
		"core_1": out.append(Vector3(CORE_1))
		"core_2": out.append(Vector3(CORE_2))
		"pickups":
			for p: Vector2 in [Vector2(28, 20), Vector2(28, 108), Vector2(50, 61), Vector2(18, 38), Vector2(18, 90)]:
				out.append(Vector3(p.x, GROUND + 0.5, p.y)); out.append(Vector3(127.0 - p.x, GROUND + 0.5, p.y))
		"drone_spawns":
			for p: Vector2 in [Vector2(40, 30), Vector2(40, 98), Vector2(64, 64)]:
				out.append(Vector3(p.x, GROUND + 14.0, p.y))
				if p.x != 64.0: out.append(Vector3(127.0 - p.x, GROUND + 14.0, p.y))
		"vehicles":
			for p: Vector2 in [Vector2(36, 64), Vector2(36, 40), Vector2(36, 88)]:
				out.append(Vector3(p.x, GROUND + 1.0, p.y)); out.append(Vector3(127.0 - p.x, GROUND + 1.0, p.y))
	return out

func generate(v: VoxelWorld, _seed: int) -> void:
	# left half (x 0..63), then mirrored
	MapUtil.fill(v, 0, 0, 0, 63, 0, 127, "bedrock")
	MapUtil.fill(v, 0, 1, 0, 63, 13, 127, "stone")
	MapUtil.fill(v, 0, 14, 0, 63, 14, 127, "dirt")
	MapUtil.fill(v, 0, 15, 0, 63, 15, 127, "concrete")
	for z in 128:  # checkerboard of darker slabs
		for x in range(0, 64):
			if ((x >> 3) + (z >> 3)) % 2 == 0: v.gen_set(Vector3i(x, 15, z), MapUtil.b("stone"))
	MapUtil.fill(v, 8, 15, 57, 21, 15, 70, "red")           # team pad
	MapUtil.fill(v, 12, 16, 61, 17, 16, 66, "obsidian")     # core pedestal
	var rng := MapUtil.rng(LAYOUT_SEED)
	var placed: Array[Rect2i] = []
	var tries := 0
	while placed.size() < 14 and tries < 400:
		tries += 1
		var horizontal := rng.randf() < 0.5
		var size := Vector2i(rng.randi_range(5, 8), 1) if horizontal else Vector2i(1, rng.randi_range(5, 8))
		var pos := Vector2i(rng.randi_range(26, 58), rng.randi_range(8, 119))
		var r := Rect2i(pos - Vector2i(2, 2), size + Vector2i(4, 4))
		if Rect2i(0, 42, 30, 44).intersects(r) or Rect2i(58, 0, 6, 128).intersects(r): continue
		var clash := false
		for o in placed: if o.intersects(r): clash = true
		if clash: continue
		placed.append(r)
		var key := "concrete" if placed.size() % 3 else "brick"
		MapUtil.fill(v, pos.x, 16, pos.y, pos.x + size.x - 1, 18, pos.y + size.y - 1, key)
		MapUtil.fill(v, pos.x, 19, pos.y, pos.x + size.x - 1, 19, pos.y + size.y - 1, "stone")
	for c: Vector2i in [Vector2i(34, 36), Vector2i(34, 91), Vector2i(48, 20), Vector2i(48, 107), Vector2i(52, 64)]:  # pillars
		MapUtil.fill(v, c.x, 16, c.y, c.x + 1, 22, c.y + 1, "metal")
		MapUtil.fill(v, c.x, 23, c.y, c.x + 1, 23, c.y + 1, "lamp")
	for i in 5:  # stepped mound towards the midline
		MapUtil.fill(v, 40 + i, 16, 58 + i, 47 - i, 16 + i, 69 - i, "cobble")
	MapUtil.fill(v, 0, 16, 0, 1, 19, 127, "bedrock")      # rim, left and top and bottom
	MapUtil.fill(v, 0, 16, 0, 63, 19, 1, "bedrock")
	MapUtil.fill(v, 0, 16, 126, 63, 19, 127, "bedrock")
	MapUtil.fill(v, 2, 16, 2, 2, 16, 125, "red")          # trim along the rim
	_mirror(v)
	for z in 128:  # hazard striped midline
		for x in range(62, 66): v.gen_set(Vector3i(x, 15, z), MapUtil.b("yellow") if (z >> 1) % 2 == 0 else MapUtil.b("black"))
	for z in 128:
		for x in range(62, 66): v.gen_set(Vector3i(x, 16, z), 0)
	_core(v, CORE_1, "core_red"); _core(v, CORE_2, "core_blue")
	if MapDress.enabled(): MapDress.hall(v, GROUND + 3, 7)   # a stand wall on top of the bedrock rim: panels, window band, amber line; the rim stays as it is

func _core(v: VoxelWorld, base: Vector3i, key: String) -> void:
	v.gen_fill(base, base + Vector3i(1, 1, 1), MapUtil.b(key))

func _mirror(v: VoxelWorld) -> void:
	var swap := {MapUtil.b("red"): MapUtil.b("blue"), MapUtil.b("core_red"): MapUtil.b("core_blue")}
	for y in range(0, 28):
		for z in 128:
			for x in 64:
				var id := v.get_block(Vector3i(x, y, z))
				if id != 0: v.gen_set(Vector3i(127 - x, y, z), swap.get(id, id))

func build_decor(parent: Node3D) -> void:
	MapDress.place(parent, dress())
	for p: Vector3 in [Vector3(30, GROUND, 14), Vector3(30, GROUND, 114), Vector3(20, GROUND, 50), Vector3(20, GROUND, 78)]:
		MapUtil.add_decor(parent, "city_streetlight", p, PI)
		MapUtil.add_decor(parent, "city_streetlight", Vector3(127.0 - p.x, p.y, p.z), 0.0)

## Calm dressing (maps/map_dress.gd): team-coloured floor marks round the spawn rows and the bases, floodlight masts outside the rim (corners
## and middles), manholes and drains, rocks and shrubs beyond the rim. Flat or outside: no cover, route or sight line changes.
func dress() -> Array:
	var out := []
	var y := float(GROUND)
	var red := Color(1.0, 0.38, 0.32); var blue := Color(0.4, 0.58, 1.0)
	for team in 2:
		var tint := red if team == 0 else blue
		for r: Array in [[21.0, 45.5, 27.0, 82.5], [6.0, 55.0, 23.0, 72.0]]:
			var x0: float = r[0]; var x1: float = r[2]
			if team == 1:
				var mirrored := 127.0 - x0
				x0 = 127.0 - x1; x1 = mirrored
			out.append_array(MapDress.floor_rect(x0, r[1], x1, r[3], y + 0.02, "line_white", {"tint": tint}))
	# floodlight masts outside the rim, taller than the stand wall: a steel mast and a lamp bar, four corners and the middle of the long sides
	for p: Vector2 in [Vector2(-2.5, -2.5), Vector2(130.5, -2.5), Vector2(-2.5, 130.5), Vector2(130.5, 130.5), Vector2(-2.5, 64.0), Vector2(130.5, 64.0)]:
		out.append(["post_steel", Vector3(p.x, y, p.y), 0.0, Vector3(2.4, 5.2, 2.4)])
		var yaw := atan2(-(64.0 - p.x), -(64.0 - p.y)) + PI
		for k in 3: out.append(["lamp_floor", Vector3(p.x, y + 15.4 + k * 0.45, p.y), yaw, 1.0, {"pitch": PI * 0.55, "air": true}])
	for p: Vector2 in [Vector2(32, 40), Vector2(32, 88), Vector2(95, 40), Vector2(95, 88), Vector2(64, 20), Vector2(64, 108)]:
		out.append(["manhole", Vector3(p.x, y + 0.01, p.y), 0.0, 1.0])
	for z in [24, 104]: for x in [40, 87]: out.append(["drain", Vector3(x, y + 0.01, z), 0.0, 1.3])
	return out

extends MapDef
## OWNER A. Default map: rolling hills of grass, block trees, a pond of real water with a sand shore and a few
## KayKit decor clusters. Terrain and decor are pure functions of constants, so clients can place the decor
## without having the blocks.

const CLEARING := Vector2(64, 64)
const POND := Vector2(94, 90)
const POND_LEVEL := 17
const FIXED_SEED := 20240601

static var _noise: FastNoiseLite
static var _shore: FastNoiseLite
static var _plan_cache := {}

## Surface height: the cells below it are solid, you stand at this y.
static func ground(x: int, z: int) -> int:
	if _noise == null:
		_noise = FastNoiseLite.new()
		_noise.seed = 7; _noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_noise.frequency = 0.012; _noise.fractal_type = FastNoiseLite.FRACTAL_FBM; _noise.fractal_octaves = 3
	var h := 17.0 + _noise.get_noise_2d(x, z) * 17.0
	h = lerpf(h, 18.0, smoothstep(22.0, 9.0, Vector2(x, z).distance_to(CLEARING)))
	h = lerpf(h, float(POND_LEVEL), smoothstep(20.0, 12.0, Vector2(x, z).distance_to(POND)))
	return clampi(roundi(h), 6, 44)

func title() -> String: return "Meadow"
func description() -> String: return "Rolling green hills, a pond to swim in and plenty of room to build."
func modes() -> Array: return ["sandbox", "brawl"]
func sky() -> Dictionary:
	return LightLook.of("clear_day", {"sun_deg": Vector3(-52, 50, 0), "mist": 0.004, "style": "grass", "scatter": "trees", "sea": 9.0, "far_y": 15.0, "hills": 40.0,
		"far_a": Color(0.3, 0.4, 0.2), "far_b": Color(0.2, 0.29, 0.17), "shore": Color(0.5, 0.46, 0.32)})

func _ground(x: int, z: int) -> int: return ground(x, z)
func surface_y(x: float, z: float) -> float: return float(ground(int(x), int(z)))

func spawns(_team: int) -> Array:
	return MapUtil.ring(Vector3(CLEARING.x, 0, CLEARING.y), 6.0, 12, _ground)

func points(tag: String) -> Array:
	var out := []
	match tag:
		"pickups":
			for p: Vector2 in [Vector2(40, 40), Vector2(88, 36), Vector2(36, 88), Vector2(100, 60), Vector2(63, 28), Vector2(64, 100), Vector2(20, 64), Vector2(72, 70), Vector2(52, 78), Vector2(110, 108)]:
				out.append(Vector3(p.x, ground(int(p.x), int(p.y)) + 0.5, p.y))
		"drone_spawns":
			for p: Vector2 in [Vector2(40, 40), Vector2(88, 40), Vector2(40, 88), Vector2(88, 88), Vector2(64, 64)]:
				out.append(Vector3(p.x, ground(int(p.x), int(p.y)) + 14.0, p.y))
		"vehicles":
			for p: Vector2 in [Vector2(52, 52), Vector2(76, 52), Vector2(52, 76), Vector2(76, 76)]:
				out.append(Vector3(p.x, ground(int(p.x), int(p.y)) + 1.0, p.y))
	return out

func initial_props() -> Array:
	var out := []
	var c := Vector3(CLEARING.x + 9, ground(int(CLEARING.x) + 9, int(CLEARING.y)), CLEARING.y)
	for i in 3:
		for j in 2: out.append({"id": "kitchen_crate", "xf": MapUtil.prop_xf("kitchen_crate", c + Vector3(i * 1.3, j * 0.5, 0)), "frozen": false})
	for i in 4: out.append({"id": "proto_barrel_a", "xf": MapUtil.prop_xf("proto_barrel_a", c + Vector3(i * 1.0 - 1.0, 0, 3.5)), "frozen": false})
	out.append({"id": "proto_primitive_slope", "xf": MapUtil.prop_xf("proto_primitive_slope", c + Vector3(-1.5, 0, -6.0), PI), "frozen": true})
	out.append({"id": "proto_primitive_cube_small", "xf": MapUtil.prop_xf("proto_primitive_cube_small", c + Vector3(-4.5, 0, -6.0)), "frozen": false})
	return out

func generate(v: VoxelWorld, seed_value: int) -> void:
	var stone := MapUtil.b("stone"); var dirt := MapUtil.b("dirt"); var grass := MapUtil.b("grass")
	var sand := MapUtil.b("sand"); var water := MapUtil.b("water"); var bedrock := MapUtil.b("bedrock")
	if _shore == null:
		_shore = FastNoiseLite.new(); _shore.seed = 11; _shore.frequency = 0.11
	for z in VoxelWorld.SIZE.z:
		for x in VoxelWorld.SIZE.x:
			var h := ground(x, z)
			var d := Vector2(x, z).distance_to(POND)
			v.gen_set(Vector3i(x, 0, z), bedrock)
			v.gen_fill(Vector3i(x, 1, z), Vector3i(x, h - 4, z), stone)
			var top := grass
			if d < 11.0: top = sand
			v.gen_fill(Vector3i(x, h - 3, z), Vector3i(x, h - 2, z), sand if d < 11.0 else dirt)
			v.gen_set(Vector3i(x, h - 1, z), top)
			var bank := d + _shore.get_noise_2d(x, z) * 1.8   # an uneven shoreline
			if bank < 9.0:  # pond: water up to the bank, sand floor stepping down to 3 m in the middle
				var floor_y := h - 4 if bank < 4.5 else (h - 3 if bank < 6.5 else h - 2)
				v.gen_set(Vector3i(x, floor_y, z), sand)
				v.gen_fill(Vector3i(x, floor_y + 1, z), Vector3i(x, h - 1, z), water)
	var rng := MapUtil.rng(seed_value)
	for t: Vector3i in _plan().trees: MapUtil.tree(v, rng, t.x, t.y, t.z)
	for bl: Array in _plan().boulders: _boulder(v, rng, bl[0], bl[1])

func _boulder(v: VoxelWorld, rng: RandomNumberGenerator, at: Vector3i, r: float) -> void:
	var stone := MapUtil.b("stone"); var cobble := MapUtil.b("cobble")
	var rx := r; var ry := r * 0.75; var rz := r * rng.randf_range(0.8, 1.2)
	for dy in range(-1, ceili(ry) + 1):
		for dz in range(-ceili(rz), ceili(rz) + 1):
			for dx in range(-ceili(rx), ceili(rx) + 1):
				if (dx * dx) / (rx * rx) + (dy * dy) / (ry * ry) + (dz * dz) / (rz * rz) <= 1.0:
					v.gen_set(at + Vector3i(dx, dy, dz), cobble if rng.randf() < 0.4 else stone)

## Deterministic layout of trees and decor.
func _plan() -> Dictionary:
	if not _plan_cache.is_empty(): return _plan_cache
	var rng := MapUtil.rng(FIXED_SEED)
	var trees: Array[Vector3i] = []
	var decor := []
	var taken: Array[Vector2] = []
	var tries := 0
	while trees.size() < 64 and tries < 3000:
		tries += 1
		var p := Vector2(rng.randi_range(5, 122), rng.randi_range(5, 122))
		if p.distance_to(CLEARING) < 15.0 or p.distance_to(POND) < 15.0: continue
		if not _flat(int(p.x), int(p.y), 1) or _near(taken, p, 5.5): continue
		taken.append(p)
		trees.append(Vector3i(int(p.x), ground(int(p.x), int(p.y)), int(p.y)))
	for pine: Array in [["halloween_tree_pine_yellow_large", 7], ["halloween_tree_pine_orange_medium", 7], ["halloween_tree_pine_yellow_small", 6]]:
		_scatter(rng, decor, taken, pine[0], pine[1], 3, 1.7, true)
	var boulders := []
	var tries2 := 0
	while boulders.size() < 9 and tries2 < 800:
		tries2 += 1
		var p := Vector2(rng.randi_range(8, 119), rng.randi_range(8, 119))
		if p.distance_to(CLEARING) < 14.0 or p.distance_to(POND) < 16.0 or not _flat(int(p.x), int(p.y), 1) or _near(taken, p, 6.0): continue
		taken.append(p)
		boulders.append([Vector3i(int(p.x), ground(int(p.x), int(p.y)), int(p.y)), rng.randf_range(1.5, 2.8)])
	_scatter(rng, decor, taken, "city_bush", 18, 1, 1.0, true)
	_scatter(rng, decor, taken, "dungeon_barrel_large", 3, 1, 1.4, true)
	# pumpkin patch
	var patch := Vector2(30, 96)
	for i in 10:
		var p := patch + Vector2(rng.randf_range(-5, 5), rng.randf_range(-4, 4))
		if _flat(int(p.x), int(p.y), 0) and not _near(taken, p, 1.6):
			taken.append(p)
			decor.append([["halloween_pumpkin_orange", "halloween_pumpkin_yellow", "halloween_pumpkin_orange_small"][i % 3], p, rng.randf() * TAU])
	# benches and lanterns around the pond
	for i in 5:
		var a := TAU * i / 5.0 + 0.4
		var p := POND + Vector2(cos(a), sin(a)) * 14.0
		taken.append(p)
		decor.append(["city_bench" if i % 2 == 0 else "halloween_lantern_standing", p, -a - PI / 2.0])
	# camp at the edge of the clearing
	var camp := Vector2(36, 54)
	decor.append(["dungeon_crates_stacked", camp, 0.4])
	decor.append(["dungeon_table_small", camp + Vector2(3, 2), 0.0])
	decor.append(["dungeon_barrel_small_stack", camp + Vector2(-2.5, 2.5), 1.0])
	decor.append(["halloween_lantern_standing", camp + Vector2(3, 3.6), 0.0])
	_plan_cache = {"trees": trees, "decor": decor, "boulders": boulders}
	return _plan_cache

func _flat(x: int, z: int, slack: int) -> bool:
	var h := ground(x, z)
	for o: Vector2i in [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2)]:
		if absi(ground(clampi(x + o.x, 0, 127), clampi(z + o.y, 0, 127)) - h) > slack: return false
	return true

func _near(taken: Array[Vector2], p: Vector2, r: float) -> bool:
	for t in taken: if t.distance_to(p) < r: return true
	return false

func _scatter(rng: RandomNumberGenerator, decor: Array, taken: Array[Vector2], id: String, n: int, slack: int, gap: float, avoid_centre: bool) -> void:
	var placed := 0; var tries := 0
	while placed < n and tries < 800:
		tries += 1
		var p := Vector2(rng.randi_range(4, 123), rng.randi_range(4, 123))
		if avoid_centre and p.distance_to(CLEARING) < 12.0: continue
		if p.distance_to(POND) < 13.0 or p.distance_to(CLEARING) < 8.0 or not _flat(int(p.x), int(p.y), slack) or _near(taken, p, gap + 2.0): continue
		taken.append(p); placed += 1
		decor.append([id, p, rng.randf() * TAU])

func build_decor(parent: Node3D) -> void:
	for d: Array in _plan().decor:
		var p: Vector2 = d[1]
		var half := Registry.prop_size(d[0]) * 0.5
		var y := 999
		for o: Vector2 in [Vector2(0, 0), Vector2(half.x, 0), Vector2(-half.x, 0), Vector2(0, half.z), Vector2(0, -half.z)]:
			y = mini(y, ground(clampi(int(p.x + o.x), 0, 127), clampi(int(p.y + o.y), 0, 127)))
		MapUtil.add_decor(parent, d[0], Vector3(p.x, y, p.y), d[2])

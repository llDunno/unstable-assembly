extends MapDef
## OWNER Y. "Wasteland": a dusty valley split by a canyon, with six points of interest (gas station, farm, small town
## street, warehouse, crashed cargo, radio tower on a hill), two bridges, hills and rock cover. It serves Deadlands
## and Last Zone and works as a Sandbox map. Everything is a pure function of constants (clients need no blocks).
## Point tags: spawns (via spawns()), pickups, drone_spawns, vehicles, doors, loot:<kind>, zombies, crates, camp,
## poi (name, position, tier in poi_info()), radio, truck, exit, glide (drop-in start points).
const BASE := 19
const SEED := 4417
const CAMP := Vector2(44, 76)
const FLAT := [   ## centre x, z, radius, height
	[Vector2(30, 24), 16.0, 20], [Vector2(26, 98), 24.0, 18], [Vector2(100, 64), 28.0, 19],
	[Vector2(98, 106), 20.0, 18], [Vector2(44, 76), 9.0, 19], [Vector2(34.5, 58.5), 7.0, 26]]
const TOWER := Vector2(26, 58)
const CRASH := Vector2(102, 24)
const ROAD_Z := Vector2i(62, 67)         ## town street, z range
const BRIDGES := [64, 98]                ## bridge centre z
const EXIT := Vector3(125, 19, 64.5)     ## road end where the repaired truck leaves
const POIS := [   ## name, centre, loot tier (1 poor .. 3 rich)
	["Gas Station", Vector2(30, 24), 2], ["Farm", Vector2(26, 100), 2], ["Main Street", Vector2(100, 64), 2],
	["Warehouse", Vector2(98, 106), 3], ["Crash Site", Vector2(102, 24), 3], ["Radio Tower", Vector2(26, 58), 3]]

static var _noise: FastNoiseLite
static var _plan_cache := {}

static func ground(x: int, z: int) -> int:
	if _noise == null:
		_noise = FastNoiseLite.new()
		_noise.seed = SEED; _noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_noise.frequency = 0.016; _noise.fractal_type = FastNoiseLite.FRACTAL_FBM; _noise.fractal_octaves = 3
	var p := Vector2(x, z)
	var h := BASE + _noise.get_noise_2d(x, z) * 8.0
	for f: Array in FLAT: h = lerpf(h, float(f[2]), smoothstep(f[1] + 9.0, f[1], p.distance_to(f[0])))
	h += 10.0 * smoothstep(24.0, 4.0, p.distance_to(TOWER))
	h -= 5.5 * smoothstep(12.0, 3.0, p.distance_to(CRASH))
	var cx := 62.0 + 7.0 * sin(z * 0.045)
	var dx := absf(x - cx)
	var wall := 10.0 + maxf(dx - 4.0, 0.0) * 1.6
	var w := smoothstep(0.0, 16.0, float(z)) * smoothstep(127.0, 111.0, float(z))
	if wall < h: h = lerpf(h, wall, w)
	return clampi(roundi(h), 6, 44)

func title() -> String: return "Wasteland"
func description() -> String: return "A dusty valley split by a canyon: gas station, farm, main street, warehouse, crash site and a radio tower."
func modes() -> Array: return ["sandbox", "deadlands", "lastzone"]
func sky() -> Dictionary:
	return LightLook.of("clear_day", {"sun_deg": Vector3(-52, 215, 0), "fog_begin": 140.0, "mist": 0.004, "style": "grass", "scatter": "rocks", "sea": -1000.0, "far_y": 17.0, "hills": 34.0,
		"far_a": Color(0.58, 0.46, 0.31), "far_b": Color(0.42, 0.33, 0.24)})

func _g(x: int, z: int) -> int: return ground(x, z)
func surface_y(x: float, z: float) -> float: return float(ground(int(x), int(z)))
func spawns(_team: int) -> Array: return MapUtil.ring(Vector3(CAMP.x, 0, CAMP.y), 5.0, 14, _g)
func poi_info() -> Array: return POIS

# --- plan: buildings and points ---------------------------------------------------------------------------------
## Building spec: [id, loot kind, x0, z0, x1, z1, floors, wall, roof, door side, door pos, door width, glass sides]
func _plan() -> Dictionary:
	if not _plan_cache.is_empty(): return _plan_cache
	var b := [
		["store", "store", 78, 49, 90, 58, 1, "brick", "stone", "s", 84, 3, "s"],
		["clinic", "medical", 94, 49, 106, 58, 2, "white", "concrete", "s", 100, 3, ""],
		["diner", "store", 110, 49, 122, 58, 1, "orange", "black", "s", 116, 3, "s"],
		["garage", "garage", 78, 71, 94, 80, 1, "metal", "stone", "n", 86, 5, ""],
		["house_a", "house", 98, 71, 108, 80, 1, "planks", "brick", "n", 103, 2, ""],
		["house_b", "house", 112, 71, 122, 80, 2, "concrete", "red", "n", 117, 2, ""],
		["gas_store", "gas", 22, 18, 33, 26, 1, "concrete", "metal", "s", 27, 3, "s"],
		["farmhouse", "farm", 34, 90, 44, 98, 1, "planks", "brick", "w", 94, 2, ""],
		["barn", "farm", 14, 106, 31, 116, 1, "red", "planks", "n", 22, 5, ""],
		["warehouse", "industrial", 84, 98, 112, 114, 1, "metal", "stone", "n", 98, 5, ""],
		["radio_shack", "tower", 31, 55, 38, 62, 1, "concrete", "metal", "w", 58, 2, ""]]
	var doors := []
	var loot := {}
	var rng := MapUtil.rng(SEED + 9)
	var boulders := []
	var brng := MapUtil.rng(SEED + 5)
	for i in 40:
		var q := Vector2i(brng.randi_range(6, 121), brng.randi_range(6, 121))
		var r := brng.randf_range(1.6, 3.2)
		if boulders.size() >= 16 or _near_poi(Vector2(q)) or absf(q.x - (62.0 + 7.0 * sin(q.y * 0.045))) < 12.0: continue
		boulders.append([Vector3i(q.x, ground(q.x, q.y), q.y), r])
	for s: Array in b:
		var gy := ground((s[2] + s[4]) / 2, (s[3] + s[5]) / 2)
		if s[11] <= 3: doors.append_array(_door_cells(s, gy, 2))
		var n := int((s[4] - s[2]) * (s[5] - s[3]) / 18)
		for f in s[6]:
			for i in n:
				var x := rng.randi_range(s[2] + 1, s[4] - 1); var z := rng.randi_range(s[3] + 1, s[5] - 1)
				if s[6] > 1 and x <= s[2] + 3 and z <= s[3] + 11: x = s[4] - 1   # keep clear of the stairs
				if s[0] == "warehouse" and (z == s[3] + 7 or z == s[3] + 6 or z == s[3] + 5): z = s[3] + 9
				if s[0] == "warehouse" and x <= s[2] + 4: x = s[2] + 8
				if not loot.has(s[1]): loot[s[1]] = []
				loot[s[1]].append(Vector3(x + 0.5, gy + f * (_wall_h(s) + 1), z + 0.5))
	# outdoor and wild loot
	loot["crash"] = []; loot["street"] = []; loot["wild"] = []; loot["camp"] = []
	for i in 14:
		var a := TAU * i / 14.0 + rng.randf() * 0.4
		var r := 4.0 + rng.randf() * 7.0
		loot.crash.append(Vector3(CRASH.x + cos(a) * r, 0, CRASH.y + sin(a) * r))
	for i in 12:
		loot.street.append(Vector3(76 + i * 4.2 + rng.randf() * 2.0, 0, 60.0 if i % 2 == 0 else 69.0))
	for i in 5: loot.tower.append(Vector3(TOWER.x - 2.0 + i, mini(ground(int(TOWER.x), int(TOWER.y)) + 16, 44) + 2, TOWER.y + 2.0))
	for i in 24:
		var p := Vector2(rng.randi_range(8, 119), rng.randi_range(8, 119))
		if _near_poi(p) or absf(p.x - (62.0 + 7.0 * sin(p.y * 0.045))) < 10.0 or _blocked(p, boulders): continue
		loot.wild.append(Vector3(p.x, 0, p.y))
	for i in 6: loot.camp.append(Vector3(CAMP.x - 5.0 + i * 2.0, 0, CAMP.y + 7.0))
	var zombies := []
	for i in 60:
		var p := Vector2(rng.randi_range(6, 121), rng.randi_range(6, 121))
		if p.distance_to(CAMP) < 20.0 or _blocked(p, boulders) or _in_building_plan(p, b): continue
		zombies.append(Vector3(p.x, 0, p.y))
	_plan_cache = {"b": b, "doors": doors, "loot": loot, "zombies": zombies, "boulders": boulders}
	return _plan_cache

func _wall_h(s: Array) -> int:
	if s[0] in ["warehouse", "barn"]: return 6
	return 4 if s[0] == "garage" else 3

func _blocked(p: Vector2, boulders: Array) -> bool:
	for b: Array in boulders: if p.distance_to(Vector2((b[0] as Vector3i).x, (b[0] as Vector3i).z)) < float(b[1]) + 3.0: return true
	for t: Vector2 in [Vector2(52, 40), Vector2(76, 28), Vector2(10, 60), Vector2(118, 100), Vector2(60, 108), Vector2(8, 14), Vector2(120, 14)]: if p.distance_to(t) < 4.0: return true
	return false

func _in_building_plan(p: Vector2, b: Array) -> bool:
	for s: Array in b: if p.x > s[2] - 3 and p.x < s[4] + 3 and p.y > s[3] - 3 and p.y < s[5] + 3: return true
	return false

func _near_poi(p: Vector2) -> bool:
	for q: Array in POIS: if p.distance_to(q[1]) < 17.0: return true
	return p.distance_to(CAMP) < 12.0

## Cells (lower cell of each 2-high door, one per column) of a building's door opening.
func _door_cells(s: Array, gy: int, _dh: int) -> Array:
	var out := []
	var side: String = s[9]; var p: int = s[10]; var w: int = s[11]
	for i in w:
		var o := p - w / 2 + i
		match side:
			"n": out.append(Vector3(o, gy, s[3]))
			"s": out.append(Vector3(o, gy, s[5]))
			"w": out.append(Vector3(s[2], gy, o))
			_: out.append(Vector3(s[4], gy, o))
	return out

func points(tag: String) -> Array:
	var pl := _plan()
	if tag.begins_with("loot:"): return (pl.loot.get(tag.get_slice(":", 1), []) as Array).map(func(p: Vector3) -> Vector3: return _snap(p))
	match tag:
		"doors": return pl.doors
		"zombies": return pl.zombies.map(func(p: Vector3) -> Vector3: return _snap(p))
		"camp": return [Vector3(CAMP.x, ground(int(CAMP.x), int(CAMP.y)), CAMP.y)]
		"poi": return POIS.map(func(q: Array) -> Vector3: return _snap(Vector3(q[1].x, 0, q[1].y)))
		"radio": return [Vector3(34.5, ground(34, 58), 58.5)]
		"truck": return [Vector3(82.5, ground(82, 75) + 0.1, 75.5)]
		"exit": return [EXIT]
		"pickups":
			var out := []
			for p: Vector2 in [Vector2(44, 70), Vector2(40, 82), Vector2(84, 62), Vector2(96, 62), Vector2(110, 62), Vector2(30, 40), Vector2(26, 90), Vector2(90, 100), Vector2(100, 36), Vector2(64, 30)]:
				out.append(_snap(Vector3(p.x, 0, p.y)))
			return out
		"drone_spawns":
			var out := []
			for p: Vector2 in [Vector2(30, 30), Vector2(100, 30), Vector2(30, 100), Vector2(100, 100)]: out.append(Vector3(p.x, 40, p.y))
			return out
		"vehicles":
			var out := []
			for p: Vector2 in [Vector2(40, 30), Vector2(88, 64.5), Vector2(106, 66), Vector2(40, 82), Vector2(92, 92), Vector2(80, 36), Vector2(50, 68), Vector2(116, 90)]:
				out.append(_snap(Vector3(p.x, 0, p.y)) + Vector3(0, 1.0, 0))
			return out
		"crates":
			var out := []
			for q: Array in [[Vector2(30, 24), 2], [Vector2(26, 100), 2], [Vector2(100, 64), 2], [Vector2(98, 106), 3], [Vector2(102, 24), 3], [Vector2(26, 58), 3], [Vector2(64, 40), 1], [Vector2(70, 90), 1],
					[Vector2(50, 100), 1], [Vector2(112, 40), 1], [Vector2(14, 70), 1], [Vector2(90, 20), 1], [Vector2(60, 118), 1], [Vector2(8, 40), 1]]:
				out.append([_snap(Vector3(q[0].x, 0, q[0].y)), q[1]])
			return out
		"glide":
			var out := []
			for i in 16:
				var a := TAU * i / 16.0
				out.append(Vector3(64 + cos(a) * 58.0, 44.0, 64 + sin(a) * 58.0))
			return out
	return []

## Standing height for a loot or spawn point (y == 0 means "find the ground").
func _snap(p: Vector3) -> Vector3:
	if p.y > 0.0: return p
	return Vector3(p.x, ground(int(p.x), int(p.z)), p.z)

# --- generation ----------------------------------------------------------------------------------------------------
func generate(v: VoxelWorld, seed_value: int) -> void:
	var stone := MapUtil.b("stone"); var dirt := MapUtil.b("dirt"); var sand := MapUtil.b("sand"); var bedrock := MapUtil.b("bedrock")
	var cobble := MapUtil.b("cobble"); var grass := MapUtil.b("grass")
	var rng := MapUtil.rng(seed_value)
	for z in 128:
		for x in 128:
			var h := ground(x, z)
			var cx := 62.0 + 7.0 * sin(z * 0.045)
			var canyon := h < 17 and absf(x - cx) < 18.0
			var top := dirt
			var r := _noise.get_noise_2d(x * 2.3, z * 2.3)
			if canyon: top = sand if r > -0.2 else cobble
			elif r > 0.35: top = sand
			elif r < -0.45: top = cobble
			elif r < -0.1 and h > 22: top = grass
			v.gen_set(Vector3i(x, 0, z), bedrock)
			v.gen_fill(Vector3i(x, 1, z), Vector3i(x, h - 4, z), stone)
			v.gen_fill(Vector3i(x, h - 3, z), Vector3i(x, h - 2, z), dirt if not canyon else sand)
			v.gen_set(Vector3i(x, h - 1, z), top)
	_street(v)
	for s: Array in _plan().b: _building(v, s)
	_gas(v); _farm(v); _crash(v); _tower(v); _bridges(v); _camp(v)
	for b: Array in _plan().boulders: _boulder(v, rng, b[0], b[1])
	for p: Vector2i in [Vector2i(52, 40), Vector2i(76, 28), Vector2i(10, 60), Vector2i(118, 100), Vector2i(60, 108), Vector2i(8, 14), Vector2i(120, 14)]:
		MapUtil.tree(v, rng, p.x, ground(p.x, p.y), p.y, 3)

func _street(v: VoxelWorld) -> void:
	var black := MapUtil.b("black"); var concrete := MapUtil.b("concrete"); var white := MapUtil.b("white"); var yellow := MapUtil.b("yellow")
	var gy := ground(100, 64)
	for x in range(72, 128):
		for z in range(ROAD_Z.x - 2, ROAD_Z.y + 3):
			var id := black if z >= ROAD_Z.x and z <= ROAD_Z.y else concrete
			if id == black and z == 64 and x % 6 < 3: id = yellow
			v.gen_set(Vector3i(x, gy - 1, z), id)
	for x in range(76, 124):   # cross walks and aprons in front of the shops
		for z in range(59, 61): v.gen_set(Vector3i(x, gy - 1, z), concrete)
	for z in range(60, 70): v.gen_set(Vector3i(100, gy - 1, z), white)
	# road west across the first bridge, down to the camp
	for x in range(46, 72):
		for z in range(62, 68): v.gen_set(Vector3i(x, ground(x, z) - 1, z), black if x >= 49 and x <= 75 else MapUtil.b("dirt"))
	for z in range(66, 80):
		for x in range(43, 46): v.gen_set(Vector3i(x, ground(x, z) - 1, z), MapUtil.b("dirt"))

func _building(v: VoxelWorld, s: Array) -> void:
	var x0: int = s[2]; var z0: int = s[3]; var x1: int = s[4]; var z1: int = s[5]; var floors: int = s[6]
	var gy := ground((x0 + x1) / 2, (z0 + z1) / 2)
	var h := _wall_h(s)
	var wall: String = s[7]; var roof: String = s[8]
	var fl_key := "concrete" if s[0] in ["warehouse", "garage", "clinic", "gas_store", "radio_shack"] else "planks"
	for x in range(x0, x1 + 1):   # foundation down to the terrain
		for z in range(z0, z1 + 1):
			var g := ground(x, z)
			if g < gy: MapUtil.fill(v, x, g - 1, z, x, gy - 2, z, "stone")
	MapUtil.fill(v, x0, gy - 1, z0, x1, gy - 1, z1, fl_key)
	for f in floors:
		var base := gy + f * (h + 1)
		MapUtil.fill(v, x0 + 1, base, z0 + 1, x1 - 1, base + h - 1, z1 - 1, "air")
		MapUtil.shell(v, x0, base, z0, x1, base + h - 1, z1, wall)
		if f > 0: MapUtil.fill(v, x0, base - 1, z0, x1, base - 1, z1, "planks")
		# windows
		for x in range(x0 + 2, x1 - 1, 4):
			if h >= 3:
				MapUtil.fill(v, x, base + 1, z0, x + 1, base + 2, z0, "glass"); MapUtil.fill(v, x, base + 1, z1, x + 1, base + 2, z1, "glass")
		for z in range(z0 + 2, z1 - 1, 4):
			if h >= 3:
				MapUtil.fill(v, x0, base + 1, z, x0, base + 2, z + 1, "glass"); MapUtil.fill(v, x1, base + 1, z, x1, base + 2, z + 1, "glass")
		if str(s[12]).contains(str(s[9])):    # shop front: a long glass band on the door side
			match s[9]:
				"s": MapUtil.fill(v, x0 + 1, base + 1, z1, x1 - 1, base + 2, z1, "glass")
				"n": MapUtil.fill(v, x0 + 1, base + 1, z0, x1 - 1, base + 2, z0, "glass")
		var lx := (x0 + x1) / 2
		MapUtil.fill(v, lx, base + h - 1, (z0 + z1) / 2, lx, base + h - 1, (z0 + z1) / 2, "lamp")
		if x1 - x0 > 14: MapUtil.fill(v, x0 + 3, base + h - 1, (z0 + z1) / 2, x0 + 3, base + h - 1, (z0 + z1) / 2, "lamp"); MapUtil.fill(v, x1 - 3, base + h - 1, (z0 + z1) / 2, x1 - 3, base + h - 1, (z0 + z1) / 2, "lamp")
	var top := gy + floors * (h + 1) - 1
	MapUtil.fill(v, x0, top, z0, x1, top, z1, roof)
	MapUtil.shell(v, x0, top + 1, z0, x1, top + 1, z1, wall)
	if floors > 1:   # stairs along the west wall, a hole in the slab above them
		var slab := gy + h
		MapUtil.fill(v, x0 + 1, slab, z0 + 1, x0 + 2, slab, z0 + 10, "air")
		for j in 10:
			var k := j / 2 + 1
			MapUtil.fill(v, x0 + 1, gy, z0 + 1 + j, x0 + 2, gy + k - 1, z0 + 1 + j, "planks")
	# the door opening: 2 or 3 high, one cell per column
	var dh := 2 if s[11] <= 3 else (5 if s[0] == "warehouse" else 4)
	for c: Vector3 in _door_cells(s, gy, dh):
		var cell := Vector3i(c)
		for y in dh: v.gen_set(cell + Vector3i(0, y, 0), 0)
	if s[0] == "warehouse": _warehouse_inner(v, x0, z0, x1, z1, gy)
	if s[0] == "garage": MapUtil.fill(v, x0 + 2, gy - 1, z0 + 2, x0 + 6, gy - 1, z0 + 7, "black")
	if s[0] == "clinic": MapUtil.fill(v, (x0 + x1) / 2 - 1, gy + 4, z1, (x0 + x1) / 2 + 1, gy + 4, z1, "red"); MapUtil.fill(v, (x0 + x1) / 2, gy + 3, z1, (x0 + x1) / 2, gy + 5, z1, "red")

func _warehouse_inner(v: VoxelWorld, x0: int, z0: int, x1: int, z1: int, gy: int) -> void:
	# a door at the south end too, a catwalk along both long walls and a stair at the west end
	for x in range(97, 100): for y in 5: v.gen_set(Vector3i(x, gy + y, z1), 0)
	MapUtil.fill(v, x0 + 1, gy + 3, z0 + 1, x1 - 1, gy + 3, z0 + 3, "planks")
	MapUtil.fill(v, x0 + 1, gy + 3, z1 - 3, x1 - 1, gy + 3, z1 - 1, "planks")
	MapUtil.fill(v, x0 + 1, gy + 4, z0 + 4, x1 - 1, gy + 4, z0 + 4, "metal")
	MapUtil.fill(v, x0 + 1, gy + 4, z1 - 4, x1 - 1, gy + 4, z1 - 4, "metal")
	MapUtil.fill(v, x0 + 1, gy + 3, z0 + 4, x0 + 1, gy + 3, z1 - 4, "planks")
	for j in 6: MapUtil.fill(v, x0 + 2, gy, z0 + 5 + j, x0 + 3, gy + j / 2, z0 + 5 + j, "planks")
	for x in range(x0 + 4, x1 - 3, 6): MapUtil.fill(v, x, gy, z0 + 7, x, gy + 5, z0 + 7, "metal")
	MapUtil.fill(v, x0 + 5, gy + 6, z0 + 6, x1 - 5, gy + 6, z0 + 6, "glass")

func _gas(v: VoxelWorld) -> void:
	var gy := ground(30, 24)
	MapUtil.fill(v, 35, gy - 1, 15, 51, gy - 1, 27, "concrete")
	for p: Vector2i in [Vector2i(36, 16), Vector2i(50, 16), Vector2i(36, 26), Vector2i(50, 26), Vector2i(43, 16), Vector2i(43, 26)]:
		MapUtil.fill(v, p.x, gy, p.y, p.x, gy + 4, p.y, "concrete")
	MapUtil.fill(v, 35, gy + 5, 15, 51, gy + 5, 27, "metal")
	MapUtil.fill(v, 36, gy + 5, 16, 50, gy + 5, 26, "metal")
	MapUtil.fill(v, 36, gy + 4, 15, 50, gy + 4, 15, "red"); MapUtil.fill(v, 36, gy + 4, 27, 50, gy + 4, 27, "red")
	for px in [39, 43, 47]:
		MapUtil.fill(v, px, gy, 21, px, gy + 1, 21, "red"); MapUtil.fill(v, px, gy + 2, 21, px, gy + 2, 21, "black")
		MapUtil.fill(v, px, gy + 4, 21, px, gy + 4, 21, "lamp")
	for y in range(gy, gy + 9): MapUtil.fill(v, 19, y, 31, 19, y, 31, "metal")
	MapUtil.fill(v, 17, gy + 9, 31, 21, gy + 10, 31, "red"); MapUtil.fill(v, 18, gy + 9, 31, 20, gy + 9, 31, "neon_cyan")

func _farm(v: VoxelWorld) -> void:
	var gy := ground(26, 98)
	for z in range(76, 90):   # fields: rows of dirt and crops
		for x in range(12, 36):
			if z % 3 == 0:
				MapUtil.fill(v, x, gy - 1, z, x, gy - 1, z, "dirt")
				if (x + z) % 5 != 0: MapUtil.fill(v, x, gy, z, x, gy, z, "green")
	for x in range(10, 38):   # fence line
		if x % 2 == 0: MapUtil.fill(v, x, gy, 74, x, gy + 1, 74, "log")
	for z in range(74, 92):
		if z % 2 == 0: MapUtil.fill(v, 10, gy, z, 10, gy + 1, z, "log"); MapUtil.fill(v, 38, gy, z, 38, gy + 1, z, "log")
	# silo: a hollow ring of metal with a door
	var c := Vector2(12, 96)
	for y in 14:
		for a in 40:
			var p := c + Vector2.from_angle(TAU * a / 40.0) * 3.5
			v.gen_set(Vector3i(roundi(p.x), gy + y, roundi(p.y)), MapUtil.b("metal"))
	for dz in range(-3, 4): for dx in range(-3, 4):
		if Vector2(dx, dz).length() < 3.6: v.gen_set(Vector3i(12 + dx, gy + 14, 96 + dz), MapUtil.b("cobble"))
	for y in 3: v.gen_set(Vector3i(16, gy + y, 96), 0)
	for i in 6:   # hay bales
		MapUtil.fill(v, 40 + (i % 3) * 3, gy, 104 + (i / 3) * 2, 41 + (i % 3) * 3, gy, 104 + (i / 3) * 2, "yellow")

func _crash(v: VoxelWorld) -> void:
	var gy := ground(int(CRASH.x), int(CRASH.y))
	for dz in range(-14, 15): for dx in range(-14, 15):
		var d := Vector2(dx, dz).length()
		if d > 11.0 and d < 14.0 and (dx + dz) % 3 != 0: v.gen_set(Vector3i(int(CRASH.x) + dx, ground(int(CRASH.x) + dx, int(CRASH.y) + dz) - 1, int(CRASH.y) + dz), MapUtil.b("obsidian"))
		if d < 5.0: v.gen_set(Vector3i(int(CRASH.x) + dx, gy - 1, int(CRASH.y) + dz), MapUtil.b("obsidian") if (dx * dz) % 3 == 0 else MapUtil.b("black"))
	for p: Vector2i in [Vector2i(-3, 0), Vector2i(4, 3), Vector2i(0, -5)]:
		MapUtil.fill(v, int(CRASH.x) + p.x, gy, int(CRASH.y) + p.y, int(CRASH.x) + p.x, gy, int(CRASH.y) + p.y, "neon_pink")

func _tower(v: VoxelWorld) -> void:
	var gy := ground(int(TOWER.x), int(TOWER.y))
	var cx := int(TOWER.x); var cz := int(TOWER.y)
	var top := mini(gy + 16, 44)
	for p: Vector2i in [Vector2i(-2, -2), Vector2i(2, -2), Vector2i(-2, 2), Vector2i(2, 2)]:
		MapUtil.fill(v, cx + p.x, gy, cz + p.y, cx + p.x, top, cz + p.y, "metal")
	for y in range(gy + 3, top, 4):
		MapUtil.shell(v, cx - 2, y, cz - 2, cx + 2, y, cz + 2, "metal")
		MapUtil.fill(v, cx - 2, y, cz, cx + 2, y, cz, "metal"); MapUtil.fill(v, cx, y, cz - 2, cx, y, cz + 2, "metal")
	MapUtil.fill(v, cx - 3, top + 1, cz - 3, cx + 3, top + 1, cz + 3, "planks")
	MapUtil.shell(v, cx - 3, top + 2, cz - 3, cx + 3, top + 2, cz + 3, "metal")
	MapUtil.fill(v, cx, top + 2, cz, cx, mini(top + 7, 47), cz, "metal")
	MapUtil.fill(v, cx, mini(top + 7, 47), cz, cx, mini(top + 7, 47), cz, "neon_pink")
	# ring stair around the tower: one block up every two cells, 1.3 laps
	var ring: Array[Vector2i] = []
	for i in range(-4, 5): ring.append(Vector2i(i, -4))
	for i in range(-3, 5): ring.append(Vector2i(4, i))
	for i in range(3, -5, -1): ring.append(Vector2i(i, 4))
	for i in range(3, -4, -1): ring.append(Vector2i(-4, i))
	var n := 0
	for lap in 2:
		for r in ring:
			var h := n / 2 + 1
			if h > top + 1 - gy: break
			MapUtil.fill(v, cx + r.x, gy, cz + r.y, cx + r.x, gy + h - 1, cz + r.y, "planks")
			n += 1
	# the stair ends on the platform; a bridge of planks links ring and platform at the top
	for i in range(1, 5): MapUtil.fill(v, cx - 4 + i - 1, top + 1, cz - 4, cx - 4 + i - 1, top + 1, cz - 4, "planks")

func _bridges(v: VoxelWorld) -> void:
	for bz in BRIDGES:
		var gap: bool = bz == 98
		for x in range(47, 78):
			if gap and x > 58 and x < 66: continue
			var gy := ground(x, bz)
			var deck := BASE
			for z in range(bz - 3, bz + 3):
				if ground(x, z) < deck: v.gen_set(Vector3i(x, deck - 1, z), MapUtil.b("metal"))
			if ground(x, bz) < deck:
				MapUtil.fill(v, x, deck, bz - 3, x, deck, bz - 3, "metal"); MapUtil.fill(v, x, deck, bz + 2, x, deck, bz + 2, "metal")
				if x % 6 == 0 and not gap: for z in [bz - 3, bz + 2]: MapUtil.fill(v, x, gy, z, x, deck - 2, z, "metal")
			if gap and (x == 58 or x == 66): MapUtil.fill(v, x, deck, bz - 3, x, deck + 1, bz + 2, "air")
		MapUtil.fill(v, 46, BASE, bz - 3, 46, BASE, bz + 2, "air")

func _camp(v: VoxelWorld) -> void:
	var gy := ground(int(CAMP.x), int(CAMP.y))
	for dx in range(-3, 4): for dz in range(-3, 4):
		if Vector2(dx, dz).length() < 3.2: v.gen_set(Vector3i(int(CAMP.x) + dx, gy - 1, int(CAMP.y) + dz), MapUtil.b("cobble") if (dx + dz) % 2 == 0 else MapUtil.b("dirt"))

func _boulder(v: VoxelWorld, rng: RandomNumberGenerator, at: Vector3i, r: float) -> void:
	var stone := MapUtil.b("stone"); var cobble := MapUtil.b("cobble")
	for dy in range(-1, ceili(r * 0.8) + 1):
		for dz in range(-ceili(r), ceili(r) + 1):
			for dx in range(-ceili(r), ceili(r) + 1):
				if dx * dx + dz * dz + dy * dy * 1.6 <= r * r: v.gen_set(at + Vector3i(dx, dy, dz), cobble if rng.randf() < 0.4 else stone)

# --- decor and loose props ------------------------------------------------------------------------------------------------
func _decor_list() -> Array:
	var rng := MapUtil.rng(SEED + 2)
	var out := []
	for t in range(6, 124, 16):
		for sz in [60.0, 69.0]:
			out.append(["city_streetlight", Vector3(78 + (t - 6) / 16 * 6.0 + 2.0, ground(80, 64), sz), PI / 2 if sz < 64.0 else -PI / 2])
	out.append(["city_watertower", Vector3(114, ground(114, 90), 90), 0.0])
	out.append(["space_windturbine_tall", Vector3(14, ground(14, 40), 40), 0.4])
	out.append(["space_windturbine_low", Vector3(14, ground(14, 85), 86), 0.0])
	out.append(["city_firehydrant", Vector3(92, ground(92, 61), 61), 0.0])
	out.append(["space_lander_a", Vector3(CRASH.x, ground(int(CRASH.x), int(CRASH.y)) - 0.6, CRASH.y), 0.6])
	out.append(["space_cargo_a_stacked", Vector3(CRASH.x + 7.0, ground(int(CRASH.x) + 7, int(CRASH.y) + 2), CRASH.y + 2.0), 0.3])
	out.append(["space_landingpad_small", Vector3(30, ground(30, 36), 36), 0.0])
	out.append(["space_containers_b", Vector3(34.5, ground(34, 58), 58.5), 0.0])
	for i in 22:
		var p := Vector2(rng.randi_range(5, 122), rng.randi_range(5, 122))
		if p.distance_to(CAMP) < 6.0 or absf(p.x - (62.0 + 7.0 * sin(p.y * 0.045))) < 9.0 or _in_building(p): continue
		var id: String = ["halloween_tree_dead_large", "halloween_tree_dead_medium", "halloween_tree_dead_small", "dungeon_rubble_large", "space_rocks_a", "space_rock_a", "halloween_tree_pine_orange_medium"][rng.randi() % 7]
		out.append([id, Vector3(p.x, ground(int(p.x), int(p.y)), p.y), rng.randf() * TAU])
	for i in 4: out.append(["halloween_bench", Vector3(CAMP.x - 4.0 + i * 2.6, ground(int(CAMP.x), int(CAMP.y)), CAMP.y - 3.2), 0.0])
	out.append(["halloween_lantern_standing", Vector3(CAMP.x, ground(int(CAMP.x), int(CAMP.y)), CAMP.y + 2.6), 0.0])
	return out

func _in_building(p: Vector2) -> bool:
	for s: Array in _plan().b: if p.x > s[2] - 3 and p.x < s[4] + 3 and p.y > s[3] - 3 and p.y < s[5] + 3: return true
	return false

func build_decor(parent: Node3D) -> void:
	for d: Array in _decor_list(): MapUtil.add_decor(parent, d[0], d[1], d[2])

func initial_props() -> Array:
	var rng := MapUtil.rng(SEED + 3)
	var out := []
	var pl := _plan()
	for s: Array in pl.b:
		var gy := ground((s[2] + s[4]) / 2, (s[3] + s[5]) / 2)
		var ids: Array = {"store": ["kitchen_crate", "dungeon_shelf_large", "kitchen_crate_carrots", "city_box_b"], "medical": ["furniture_bed_single_a", "furniture_cabinet_small", "furniture_chair_a"],
			"garage": ["proto_barrel_a", "dungeon_barrel_large", "proto_pallet_small", "city_box_a"], "house": ["furniture_couch", "furniture_table_small", "furniture_cabinet_medium", "furniture_chair_b"],
			"gas": ["kitchen_crate", "city_box_b", "proto_barrel_b"], "farm": ["dungeon_barrel_small", "kitchen_crate_potatoes", "proto_pallet_small", "furniture_chair_stool_wood"],
			"industrial": ["space_cargo_a", "space_cargo_b", "proto_pallet_large", "dungeon_crates_stacked", "proto_barrel_c"], "tower": ["space_containers_a", "proto_box_a"]}.get(s[1], ["proto_box_a"])
		var n := 5 if s[1] != "industrial" else 16
		for i in n:
			var x := rng.randf_range(s[2] + 2.5, s[4] - 2.5); var z := rng.randf_range(s[3] + 2.5, s[5] - 2.5)
			if x < s[2] + 4.0 and z < s[3] + 11.0 and s[6] > 1: continue
			var id: String = ids[rng.randi() % ids.size()]
			out.append({"id": id, "xf": MapUtil.prop_xf(id, Vector3(x, gy, z), rng.randf() * TAU), "frozen": false})
	for p: Vector3 in points("pickups"):
		var id: String = ["proto_barrel_a", "kitchen_crate", "dungeon_barrel_small", "city_box_a"][rng.randi() % 4]
		out.append({"id": id, "xf": MapUtil.prop_xf(id, p + Vector3(1.5, 0, 1.0), rng.randf() * TAU), "frozen": false})
	for i in 12:   # car wrecks stay put: wheels free, nothing drives away
		var q := Vector3(CRASH.x + rng.randf_range(-9, 9), 0, CRASH.y + rng.randf_range(-9, 9))
		if Vector2(q.x - CRASH.x, q.z - CRASH.y).length() < 6.0: continue
		var id := "space_cargo_b" if i % 2 == 0 else "space_cargo_a"
		out.append({"id": id, "xf": MapUtil.prop_xf(id, Vector3(q.x, ground(int(q.x), int(q.z)), q.z), rng.randf() * TAU), "frozen": false})
	return out

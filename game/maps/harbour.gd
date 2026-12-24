extends MapDef
## Harbour: a container port on a morning quay. Mirror symmetric about x = 64 like the Arena (team 1 owns x < 64):
## each side has a base apron with the core, two tower cranes with a hanging container, a warehouse on each
## quay, fuel tanks, a harbour master's tower and a maze of stacked containers. The sea lies north and south;
## a rail line marks the midline. Built for Fort Wars, and open enough for Brawl, Gun Game and King of the Hill.

const G := 16
const CORE_1 := Vector3i(14, 16, 63)
const CORE_2 := Vector3i(112, 16, 63)
const SPAWN_Z: Array[int] = [48, 52, 56, 60, 64, 68, 74, 78]
const COLOURS := ["orange", "green", "brick", "white", "purple", "yellow", "orange", "green"]
## Container stacks of the left half: x, z, along_x, tiers, colour index. All are 3 blocks per tier.
const STACKS := [
	[24, 42, true, 2, 0], [24, 45, true, 1, 1], [28, 47, true, 1, 2], [43, 42, true, 2, 3],
	[28, 52, true, 1, 4], [37, 50, false, 2, 5], [46, 53, true, 1, 6], [24, 56, true, 1, 7],
	[24, 70, true, 2, 3], [33, 72, false, 2, 0], [40, 70, true, 1, 5], [24, 80, true, 1, 2],
	[40, 84, true, 2, 1], [28, 86, true, 1, 4], [48, 88, true, 1, 6], [36, 90, true, 1, 7],
	[3, 4, false, 2, 0], [3, 12, false, 2, 1], [3, 20, false, 2, 2], [3, 28, false, 2, 3], [3, 36, false, 2, 4], [3, 44, false, 2, 5],
	[3, 76, false, 2, 6], [3, 84, false, 2, 7], [3, 92, false, 2, 0], [3, 100, false, 2, 1], [3, 108, false, 2, 2], [3, 116, false, 2, 3]]
## Steps up the side of a two-tier stack: first step's x, z, direction, number of steps (the last one touches the stack).
const CLIMBS := [[18, 42, 1, 0, 6], [56, 42, -1, 0, 6], [37, 44, 0, 1, 6], [18, 70, 1, 0, 6], [33, 66, 0, 1, 6], [34, 84, 1, 0, 6]]

func title() -> String: return "Harbour"
func description() -> String: return "A container port in the morning sun: two quays, tower cranes, warehouses and a maze of stacked boxes. Take the cranes' view and break the other core."
func modes() -> Array: return ["fortwars", "brawl", "koth", "gungame", "sandbox"]
func sky() -> Dictionary:
	return LightLook.of("clear_day", {"sun_deg": Vector3(-52, 100, 0), "fog_begin": 120.0, "mist": 0.003, "style": "grass", "scatter": "town", "sea": 11.0, "far_y": 6.0, "hills": 7.0,
		"far_a": Color(0.36, 0.43, 0.34), "far_b": Color(0.25, 0.31, 0.27), "shore": Color(0.6, 0.56, 0.45), "water_deep": Color(0.05, 0.2, 0.32), "water_shallow": Color(0.16, 0.42, 0.5)})

func _ground(_x: int, _z: int) -> int: return G
func surface_y(x: float, z: float) -> float: return 8.0 if z < 1.5 or z > 126.5 else float(G)

func spawns(team: int) -> Array:
	var out := []
	match team:
		1: for z: int in SPAWN_Z: out.append(MapUtil.face(Vector3(23, G, z), Vector3(64, G, z)))
		2: for z: int in SPAWN_Z: out.append(MapUtil.face(Vector3(104, G, z), Vector3(64, G, z)))
		_: return MapUtil.ring(Vector3(64, 0, 64), 6.0, 12, _ground)
	return out

func points(tag: String) -> Array:
	var out := []
	match tag:
		"core_1": out.append(Vector3(CORE_1))
		"core_2": out.append(Vector3(CORE_2))
		"pickups":
			for p: Vector2 in [Vector2(30, 62), Vector2(44, 62), Vector2(52, 58), Vector2(30, 50.5), Vector2(41, 38), Vector2(30, 92), Vector2(44, 80), Vector2(20, 100), Vector2(20, 30)]:
				out.append(Vector3(p.x, G + 0.5, p.y)); out.append(Vector3(127.0 - p.x, G + 0.5, p.y))
		"drone_spawns":
			for p: Vector2 in [Vector2(40, 30), Vector2(40, 98), Vector2(64, 64), Vector2(20, 64)]:
				out.append(Vector3(p.x, G + 16.0, p.y))
				if p.x != 64.0: out.append(Vector3(127.0 - p.x, G + 16.0, p.y))
		"vehicles":
			for p: Vector2 in [Vector2(30, 64), Vector2(30, 50.5), Vector2(30, 76)]:
				out.append(Vector3(p.x, G + 1.0, p.y)); out.append(Vector3(127.0 - p.x, G + 1.0, p.y))
	return out

func generate(v: VoxelWorld, _seed: int) -> void:
	MapKit.f(v, Vector3i(0, 0, 0), Vector3i(63, 0, 127), "bedrock")
	MapKit.f(v, Vector3i(0, 1, 0), Vector3i(63, 14, 127), "stone")
	MapKit.f(v, Vector3i(0, 15, 0), Vector3i(63, 15, 127), "concrete")
	_paint(v)
	# rim: bedrock along the sea edges and behind the team's quay
	MapKit.f(v, Vector3i(0, 16, 0), Vector3i(1, 18, 127), "bedrock")
	MapKit.f(v, Vector3i(0, 16, 0), Vector3i(63, 17, 1), "bedrock")
	MapKit.f(v, Vector3i(0, 16, 126), Vector3i(63, 17, 127), "bedrock")
	for z in range(2, 126, 4): MapKit.put(v, 2, 16, z, "red")
	for x in range(2, 64, 6): MapKit.lamp_post(v, x, 18, 0, 3); MapKit.lamp_post(v, x, 18, 127, 3)
	# the base apron: a red pad, the core on an obsidian pedestal, two containers as starter cover
	MapKit.f(v, Vector3i(8, 15, 56), Vector3i(21, 15, 71), "red")
	MapKit.f(v, Vector3i(12, 16, 61), Vector3i(17, 16, 66), "obsidian")
	for p: Vector2i in [Vector2i(8, 56), Vector2i(21, 56), Vector2i(8, 71), Vector2i(21, 71)]: MapKit.lamp_post(v, p.x, 16, p.y, 5)
	MapKit.container(v, 9, 16, 49, true, "orange"); MapKit.container(v, 9, 16, 76, true, "green")
	for s: Array in STACKS:
		for t in int(s[3]): MapKit.container(v, int(s[0]), G + 3 * t, int(s[1]), bool(s[2]), COLOURS[int(s[4])])
	for c: Array in CLIMBS: MapKit.stairs(v, int(c[0]), G, G, int(c[1]), int(c[2]), int(c[3]), int(c[4]), 3, "concrete")
	MapKit.tower_crane(v, 40, 24, -1, 16)
	MapKit.tower_crane(v, 40, 101, 1, 16)
	_warehouse(v, 8, 92, 113, true)
	_warehouse(v, 8, 14, 35, false)
	for z in [26, 101]: _tank(v, 50, z)
	_master_tower(v, 50, 76)
	_mirror(v)
	for z in 128:  # the rail line along the midline
		for x in range(58, 70): v.gen_set(Vector3i(x, 15, z), MapKit.b("black"))
		for x in [61, 66]: v.gen_set(Vector3i(x, 15, z), MapKit.b("metal"))
		if z % 3 == 0: for x in range(59, 69): if x not in [61, 66]: v.gen_set(Vector3i(x, 15, z), MapKit.b("planks"))
	_core(v, CORE_1, "core_red"); _core(v, CORE_2, "core_blue")

func _core(v: VoxelWorld, base: Vector3i, key: String) -> void: v.gen_fill(base, base + Vector3i(1, 1, 1), MapKit.b(key))

func _mirror(v: VoxelWorld) -> void:
	var swap := {MapKit.b("red"): MapKit.b("blue"), MapKit.b("core_red"): MapKit.b("core_blue")}
	MapKit.mirror_x(v, swap, 50)

## Slab joints, the road from base to midline, hazard line at the quay edge.
func _paint(v: VoxelWorld) -> void:
	for z in 128:
		for x in 64:
			if x % 8 == 7 or z % 8 == 7: v.gen_set(Vector3i(x, 15, z), MapKit.b("stone"))
	MapKit.f(v, Vector3i(22, 15, 60), Vector3i(57, 15, 67), "black")
	for x in range(23, 57, 4): MapKit.f(v, Vector3i(x, 15, 63), Vector3i(x + 1, 15, 64), "yellow")
	for x in range(2, 64): for z in [2, 125]: v.gen_set(Vector3i(x, 15, z), MapKit.b("yellow") if (x >> 1) % 2 == 0 else MapKit.b("black"))
	MapKit.f(v, Vector3i(22, 15, 22), Vector3i(24, 15, 105), "stone")   # service lane edge

## A warehouse of 22 x 22: walls to y = 22, a skylit roof, wide doors on the yard and quay sides, racks inside.
func _warehouse(v: VoxelWorld, x0: int, z0: int, z1: int, door_north: bool) -> void:
	var x1 := x0 + 21
	MapKit.f(v, Vector3i(x0, 16, z0), Vector3i(x1, 22, z1), "metal")
	MapKit.f(v, Vector3i(x0 + 1, 16, z0 + 1), Vector3i(x1 - 1, 22, z1 - 1), "air")
	MapKit.f(v, Vector3i(x0, 23, z0), Vector3i(x1, 23, z1), "stone")
	for x in range(x0 + 2, x1 - 1, 4): MapKit.f(v, Vector3i(x, 23, z0 + 2), Vector3i(x + 1, 23, z1 - 2), "glass")
	MapKit.f(v, Vector3i(x0, 16, z0), Vector3i(x1, 17, z0), "concrete"); MapKit.f(v, Vector3i(x0, 16, z1), Vector3i(x1, 17, z1), "concrete")
	MapKit.f(v, Vector3i(x0, 16, z0), Vector3i(x0, 17, z1), "concrete"); MapKit.f(v, Vector3i(x1, 16, z0), Vector3i(x1, 17, z1), "concrete")
	MapKit.windows(v, x0 + 2, z0, x1 - 2, z0, 20, 21, 3); MapKit.windows(v, x0 + 2, z1, x1 - 2, z1, 20, 21, 3)
	MapKit.windows(v, x1, z0 + 2, x1, z1 - 2, 20, 21, 3)
	var zm := (z0 + z1) / 2
	MapKit.f(v, Vector3i(x1, 16, zm - 3), Vector3i(x1, 20, zm + 2), "air")                              # the yard door
	var quay_z := z0 if door_north else z1
	var yard_z := z1 if door_north else z0
	MapKit.f(v, Vector3i(x0 + 8, 16, quay_z), Vector3i(x0 + 13, 20, quay_z), "air")                      # the quay door
	MapKit.f(v, Vector3i(x0 + 8, 16, yard_z), Vector3i(x0 + 13, 20, yard_z), "air")
	for x in [x0 + 7, x0 + 14]: MapKit.f(v, Vector3i(x, 16, quay_z), Vector3i(x, 20, quay_z), "yellow")
	# racks: two rows of shelves with planks, boxes and a pair of containers
	for r in 2:
		var zr := z0 + 5 + r * 8 if door_north else z0 + 4 + r * 8
		for x in range(x0 + 3, x1 - 3, 7):
			MapKit.f(v, Vector3i(x, 16, zr), Vector3i(x + 4, 16, zr + 1), "planks")
			MapKit.f(v, Vector3i(x, 17, zr), Vector3i(x, 19, zr), "log"); MapKit.f(v, Vector3i(x + 4, 17, zr), Vector3i(x + 4, 19, zr), "log")
			MapKit.f(v, Vector3i(x, 19, zr), Vector3i(x + 4, 19, zr + 1), "planks")
			MapKit.f(v, Vector3i(x + 1, 17, zr), Vector3i(x + 2, 18, zr), "brick")
	MapKit.container(v, x0 + 3, 16, zm - 1 if door_north else zm - 2, true, "white")
	# a mezzanine along the quay wall, reached by steps from the yard end
	var mz0 := z0 + 1 if door_north else z1 - 3
	MapKit.f(v, Vector3i(x0 + 1, 19, mz0), Vector3i(x1 - 1, 19, mz0 + 2), "metal")
	MapKit.f(v, Vector3i(x0 + 1, 20, mz0 + (2 if door_north else 0)), Vector3i(x1 - 1, 20, mz0 + (2 if door_north else 0)), "yellow")
	for x in range(x0 + 2, x1 - 1, 5): MapKit.f(v, Vector3i(x, 16, mz0 + 1), Vector3i(x, 18, mz0 + 1), "metal")
	var sz := mz0 + 3 if door_north else mz0 - 1
	MapKit.stairs(v, x1 - 2, 16, 16, sz, -1, 0, 4, 1, "planks")
	MapKit.f(v, Vector3i(x1 - 1, 16, sz), Vector3i(x1 - 1, 18, sz), "planks")
	for x in [x0 + 5, x1 - 5]: MapKit.put(v, x, 22, zm, "lamp")

func _tank(v: VoxelWorld, cx: int, cz: int) -> void:
	MapKit.disc(v, cx, cz, 5.5, 16, 16, "concrete")
	MapKit.disc(v, cx, cz, 4.6, 17, 25, "white")
	MapKit.disc(v, cx, cz, 4.7, 20, 21, "red")
	MapKit.disc(v, cx, cz, 4.6, 26, 26, "metal")
	MapKit.disc(v, cx, cz, 3.0, 27, 27, "metal")
	MapKit.put(v, cx, 28, cz, "lamp")
	MapKit.f(v, Vector3i(cx + 5, 16, cz), Vector3i(cx + 5, 27, cz), "metal")   # a ladder spine on the east side

func _master_tower(v: VoxelWorld, x: int, z: int) -> void:
	MapKit.f(v, Vector3i(x, 16, z), Vector3i(x + 5, 27, z + 5), "brick")
	MapKit.f(v, Vector3i(x, 16, z), Vector3i(x + 5, 17, z + 5), "concrete")
	for y in [21, 22]:
		for k in [1, 4]:
			MapKit.put(v, x + k, y, z, "glass"); MapKit.put(v, x + k, y, z + 5, "glass"); MapKit.put(v, x + 5, y, z + k, "glass")
	MapKit.f(v, Vector3i(x, 27, z), Vector3i(x + 5, 27, z + 5), "planks")
	MapKit.f(v, Vector3i(x, 28, z), Vector3i(x + 5, 31, z + 5), "white")
	MapKit.f(v, Vector3i(x + 1, 28, z + 1), Vector3i(x + 4, 31, z + 4), "air")
	MapKit.f(v, Vector3i(x, 29, z), Vector3i(x + 5, 30, z + 5), "glass")
	for c: Vector2i in [Vector2i(0, 0), Vector2i(5, 0), Vector2i(0, 5), Vector2i(5, 5)]: MapKit.f(v, Vector3i(x + c.x, 28, z + c.y), Vector3i(x + c.x, 31, z + c.y), "white")
	MapKit.f(v, Vector3i(x, 32, z), Vector3i(x + 5, 32, z + 5), "metal")
	MapKit.f(v, Vector3i(x - 1, 32, z - 1), Vector3i(x + 6, 32, z + 6), "metal")
	MapKit.put(v, x + 2, 33, z + 2, "lamp"); MapKit.f(v, Vector3i(x + 5, 33, z + 5), Vector3i(x + 5, 37, z + 5), "metal"); MapKit.put(v, x + 5, 38, z + 5, "red")
	MapKit.f(v, Vector3i(x, 28, z + 1), Vector3i(x, 30, z + 1), "air")   # the door from the stair, west wall
	MapKit.f(v, Vector3i(x - 2, 16, z - 11), Vector3i(x - 1, 16, z - 11), "stone")
	MapKit.stairs(v, x - 2, 16, 16, z - 11, 0, 1, 12, 2, "concrete")

func build_decor(parent: Node3D) -> void:
	for d: Array in [["space_cargo_a_stacked", 56.0, 38.0, 0.0], ["space_cargo_b_stacked", 57.0, 44.0, 0.4], ["space_cargo_b_stacked", 56.0, 88.0, 0.2], ["space_cargo_a_stacked", 57.0, 94.0, 0.0],
			["space_cargo_a", 20.0, 44.0, 0.3], ["space_cargo_b", 20.5, 46.2, 1.0], ["space_cargo_a", 20.0, 84.0, 0.2], ["space_lights", 26.0, 56.0, 0.0], ["space_lights", 26.0, 69.5, 0.0],
			["city_dumpster", 22.0, 38.0, 1.4], ["city_dumpster", 22.0, 108.0, 1.7], ["city_firehydrant", 23.0, 59.0, 0.0], ["city_firehydrant", 23.0, 68.5, 0.0],
			["proto_pallet_large", 34.0, 70.5, 0.1], ["dungeon_crates_stacked", 34.0, 57.0, 0.3]]:
		MapKit.decor(parent, d[0], d[1], G, d[2], d[3])
		MapKit.decor(parent, d[0], 127.0 - d[1], G, d[2], -d[3])

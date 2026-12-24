extends MapDef
## OWNER A. A small town for Prop Hunt: voxel roads and sidewalks, KayKit city buildings as static
## backdrop, four open block houses and a warehouse around a plaza, and 200+ loose props to hide among.

const GROUND := 16
const ROADS: Array[Vector2i] = [Vector2i(30, 37), Vector2i(90, 97)]   ## road bands (both axes)
const WALK := 2
const HOUSES := [   ## x0, z0, x1, z1, door side, walls, roof, rooms
	[42, 42, 57, 55, "e", "planks", "brick", ["living", "kitchen"]],
	[70, 42, 85, 55, "w", "brick", "black", ["bedroom", "living"]],
	[42, 72, 57, 85, "e", "concrete", "red", ["kitchen", "bedroom"]],
	[70, 72, 85, 85, "w", "white", "blue", ["living", "bedroom"]]]
const WAREHOUSE := Rect2i(44, 106, 40, 16)
const BUILDINGS := ["city_building_a", "city_building_b", "city_building_c", "city_building_d", "city_building_e", "city_building_f", "city_building_g", "city_building_h"]
const FIXED_SEED := 5150

static var _cache := {}

func title() -> String: return "Town"
func description() -> String: return "Streets, open houses and a warehouse full of clutter. Perfect for hiding."
func modes() -> Array: return ["prophunt", "sandbox", "brawl"]
func sky() -> Dictionary:
	return LightLook.of("clear_day", {"sun_deg": Vector3(-52, 225, 0), "scatter": "town", "style": "grass", "sea": -1000.0, "far_y": 14.0, "hills": 26.0,
		"far_a": Color(0.3, 0.41, 0.17), "far_b": Color(0.2, 0.3, 0.13)})

func _ground(_x: int, _z: int) -> int: return GROUND

func spawns(team: int) -> Array:
	match team:
		2: return MapUtil.ring(Vector3(16, 0, 33.5), 3.5, 8, _ground)
		_: return MapUtil.ring(Vector3(64, 0, 64), 8.0, 14, _ground)

func points(tag: String) -> Array:
	var out := []
	match tag:
		"pickups":
			for p: Vector2 in [Vector2(33, 33), Vector2(94, 33), Vector2(33, 94), Vector2(94, 94), Vector2(62.5, 62.5), Vector2(63, 34), Vector2(63, 94), Vector2(34, 64), Vector2(94, 64)]:
				out.append(Vector3(p.x, GROUND + 0.5, p.y))
		"drone_spawns":
			for p: Vector2 in [Vector2(33, 33), Vector2(94, 33), Vector2(33, 94), Vector2(94, 94)]: out.append(Vector3(p.x, GROUND + 16.0, p.y))
		"vehicles":
			for p: Vector2 in [Vector2(20, 33.5), Vector2(108, 33.5), Vector2(20, 93.5), Vector2(108, 93.5)]: out.append(Vector3(p.x, GROUND + 1.0, p.y))
		# Barricade: the middle of the map is the lamp pillar in the pool (4 m up, no way for a walker); the Beacon stands on the open ground north of it
		"beacon": out.append(Vector3(64.5, GROUND, 57.5))
		"gates": for p: Vector2 in [Vector2(33.5, 33.5), Vector2(93.5, 33.5), Vector2(33.5, 93.5), Vector2(93.5, 93.5)]: out.append(Vector3(p.x, GROUND, p.y))   # the four crossroads, 38 to 48 m from the Beacon
	return out

func _on_road(x: int, z: int) -> bool:
	for r in ROADS: if (x >= r.x and x <= r.y) or (z >= r.x and z <= r.y): return true
	return false

func _on_walk(x: int, z: int) -> bool:
	for r in ROADS:
		if (x >= r.x - WALK and x <= r.y + WALK) or (z >= r.x - WALK and z <= r.y + WALK): return true
	return false

func generate(v: VoxelWorld, seed_value: int) -> void:
	MapUtil.fill(v, 0, 0, 0, 127, 0, 127, "bedrock")
	MapUtil.fill(v, 0, 1, 0, 127, 11, 127, "stone")
	MapUtil.fill(v, 0, 12, 0, 127, 14, 127, "dirt")
	var black := MapUtil.b("black"); var concrete := MapUtil.b("concrete"); var white := MapUtil.b("white"); var grass := MapUtil.b("grass")
	for z in 128:
		for x in 128:
			var id := grass
			if _on_road(x, z):
				id = black
				var along_x := z >= ROADS[0].x and z <= ROADS[0].y or z >= ROADS[1].x and z <= ROADS[1].y
				var along_z := x >= ROADS[0].x and x <= ROADS[0].y or x >= ROADS[1].x and x <= ROADS[1].y
				if along_x and not along_z and (z == 33 or z == 34) and x % 8 < 4: id = white
				if along_z and not along_x and (x == 33 or x == 34) and z % 8 < 4: id = white
			elif _on_walk(x, z): id = concrete
			v.gen_set(Vector3i(x, 15, z), id)
	_plaza(v)
	for h: Array in HOUSES: _house(v, h)
	_warehouse(v)
	var rng := MapUtil.rng(seed_value)
	for p: Vector2i in [Vector2i(40, 41), Vector2i(87, 41), Vector2i(40, 87), Vector2i(87, 87), Vector2i(26, 56), Vector2i(101, 70), Vector2i(10, 100), Vector2i(117, 28)]:
		MapUtil.tree(v, rng, p.x, GROUND, p.y, 4)

func _plaza(v: VoxelWorld) -> void:
	MapUtil.fill(v, 58, 15, 40, 69, 15, 87, "cobble")
	MapUtil.fill(v, 58, 15, 62, 69, 15, 65, "stone")
	MapUtil.fill(v, 60, 15, 60, 67, 15, 67, "stone")
	MapUtil.shell(v, 61, 16, 61, 66, 16, 66, "concrete")
	MapUtil.fill(v, 62, 15, 62, 65, 15, 65, "ice")
	MapUtil.fill(v, 63, 16, 63, 64, 18, 64, "concrete")
	MapUtil.fill(v, 63, 19, 63, 64, 19, 64, "lamp")

## Open house: door on the east or west wall, windows on the other walls, a partition with a doorway.
func _house(v: VoxelWorld, h: Array) -> void:
	var x0: int = h[0]; var z0: int = h[1]; var x1: int = h[2]; var z1: int = h[3]
	var wall: String = h[5]; var roof: String = h[6]
	MapUtil.fill(v, x0, 15, z0, x1, 15, z1, "planks")
	MapUtil.shell(v, x0, 16, z0, x1, 19, z1, wall)
	var xm := (x0 + x1) / 2
	MapUtil.fill(v, xm, 16, z0 + 1, xm, 19, z1 - 1, wall)
	var zc := (z0 + z1) / 2
	var door_x: int = x1 if h[4] == "e" else x0
	MapUtil.fill(v, door_x, 16, zc - 1, door_x, 18, zc + 1, "air")     # front door, 3 wide
	MapUtil.fill(v, xm, 16, zc - 1, xm, 18, zc, "air")                 # inner doorway
	for z in range(z0 + 3, z1 - 2, 5):                                 # windows on the long walls and the back
		for x in range(x0 + 3, x1 - 2, 5):
			MapUtil.fill(v, x, 17, z0, x + 1, 18, z0, "glass")
			MapUtil.fill(v, x, 17, z1, x + 1, 18, z1, "glass")
		var back := x0 if h[4] == "e" else x1
		if absi(z - zc) > 2: MapUtil.fill(v, back, 17, z, back, 18, z + 1, "glass")
	for i in 4:                                                         # stepped roof
		MapUtil.fill(v, x0 - 1 + i, 20 + i, z0 - 1 + i, x1 + 1 - i, 20 + i, z1 + 1 - i, roof)
	for p: Vector2i in [Vector2i((x0 + xm) / 2, zc), Vector2i((xm + x1) / 2, zc)]:
		MapUtil.fill(v, p.x, 19, p.y - 3, p.x, 19, p.y - 3, "lamp"); MapUtil.fill(v, p.x, 19, p.y + 3, p.x, 19, p.y + 3, "lamp")

func _warehouse(v: VoxelWorld) -> void:
	var r := WAREHOUSE
	var x0 := r.position.x; var z0 := r.position.y; var x1 := r.end.x - 1; var z1 := r.end.y - 1
	MapUtil.fill(v, x0, 15, z0, x1, 15, z1, "concrete")
	MapUtil.shell(v, x0, 16, z0, x1, 22, z1, "metal")
	MapUtil.fill(v, x0, 23, z0, x1, 23, z1, "stone")
	var xc := (x0 + x1) / 2
	MapUtil.fill(v, xc - 2, 16, z0, xc + 2, 19, z0, "air")
	MapUtil.fill(v, xc - 2, 16, z1, xc + 2, 19, z1, "air")
	for x in range(x0 + 3, x1 - 2, 6):
		MapUtil.fill(v, x, 20, z0, x + 2, 21, z0, "glass"); MapUtil.fill(v, x, 20, z1, x + 2, 21, z1, "glass")
		MapUtil.fill(v, x + 1, 22, z0 + 7, x + 1, 22, z0 + 7, "lamp")

# --- decor and props ---------------------------------------------------------------------------------

func _layout() -> Dictionary:
	if not _cache.is_empty(): return _cache
	var rng := MapUtil.rng(FIXED_SEED)
	var decor := []
	var n := 0
	# KayKit buildings: rows along the map edge facing the street, and the four corners
	for i in 4:
		decor.append([BUILDINGS[n % 8], Vector3(46 + i * 12, GROUND, 14), 0.0]); n += 1
		decor.append([BUILDINGS[n % 8], Vector3(14, GROUND, 46 + i * 12), PI / 2]); n += 1
		decor.append([BUILDINGS[n % 8], Vector3(113, GROUND, 46 + i * 12), -PI / 2]); n += 1
	for c: Array in [[Vector3(8, GROUND, 8), 0.0], [Vector3(21, GROUND, 21), PI], [Vector3(119, GROUND, 8), 0.0], [Vector3(106, GROUND, 21), PI],
			[Vector3(8, GROUND, 119), PI], [Vector3(21, GROUND, 106), 0.0], [Vector3(119, GROUND, 119), PI], [Vector3(106, GROUND, 106), 0.0]]:
		decor.append([BUILDINGS[n % 8], c[0], c[1]]); n += 1
	# street lights on both sides of every road
	for r in ROADS:
		for t in range(8, 124, 16):
			if _on_road(t, r.x) or _on_road(t, r.y): continue
			for side: Array in [[r.x - 1.0, PI / 2], [r.y + 2.0, -PI / 2]]:
				decor.append(["city_streetlight", _lamp_base(Vector3(t, GROUND, side[0]), side[1]), side[1]])
				decor.append(["city_streetlight", _lamp_base(Vector3(side[0], GROUND, t), side[1] + PI / 2), side[1] + PI / 2])
	# traffic lights on the four junction corners
	for rx in ROADS: for rz in ROADS:
		decor.append(["city_trafficlight_b", Vector3(rx.x - 1.0, GROUND, rz.x - 1.0), PI * 0.25])
		decor.append(["city_trafficlight_b", Vector3(rx.y + 2.0, GROUND, rz.y + 2.0), PI * 1.25])
	for i in 10:
		decor.append(["city_bench", Vector3(40.0 + i * 5.3, GROUND, 40.6), 0.0] if i % 2 == 0 else ["city_bush", Vector3(40.0 + i * 5.3, GROUND, 39.4), rng.randf() * TAU])
	for p: Vector3 in [Vector3(28.5, GROUND, 100), Vector3(99, GROUND, 28.5), Vector3(38.5, GROUND, 20), Vector3(97.5, GROUND, 115)]:
		decor.append(["city_firehydrant", p, 0.0])
	for p: Vector3 in [Vector3(120, GROUND, 100), Vector3(5, GROUND, 30), Vector3(100, GROUND, 4)]:
		decor.append(["city_dumpster", p, rng.randf() * TAU])
	decor.append(["city_watertower", Vector3(100, GROUND, 40), 0.0])
	_cache = {"decor": decor, "props": _props()}
	return _cache

## Pole position P, arm pointing along yaw: the model's origin is its bounds centre, the pole 0.52 m behind it.
func _lamp_base(p: Vector3, yaw: float) -> Vector3:
	return p - Basis(Vector3.UP, yaw) * Vector3(0.52, 0, 0)

func build_decor(parent: Node3D) -> void:
	for d: Array in _layout().decor: MapUtil.add_decor(parent, d[0], d[1], d[2])
	MapDress.place(parent, dress())

## Calm dressing (maps/map_dress.gd): flat road details only (manholes and drains), so the hiding places, cover and routes stay exactly as they are.
func dress() -> Array:
	var out := []
	var y := float(GROUND) + 0.01
	for c: float in [33.5, 93.5]:
		for t: float in [33.5, 63.5, 93.5]:
			out.append(["manhole", Vector3(c, y, t), 0.0, 1.0])
			if t != c: out.append(["manhole", Vector3(t, y, c), 0.0, 1.0])
		for t: float in [48.0, 78.0]: out.append(["drain", Vector3(c - 3.0, y, t), 0.0, 1.3]); out.append(["drain", Vector3(t, y, c + 3.0), 0.0, 1.3])
	return out

func initial_props() -> Array:
	var out := []
	for p: Array in _layout().props: out.append({"id": p[0], "xf": MapUtil.prop_xf(p[0], p[1], p[2]), "frozen": false})
	return out

func _props() -> Array:
	var rng := MapUtil.rng(FIXED_SEED + 1)
	var out := []
	for h: Array in HOUSES:
		var x0: int = h[0]; var z0: int = h[1]; var x1: int = h[2]; var z1: int = h[3]
		var xm := (x0 + x1) / 2
		var west_room := Rect2(x0 + 1, z0 + 1, xm - x0 - 1, z1 - z0 - 1)
		var east_room := Rect2(xm + 1, z0 + 1, x1 - xm - 1, z1 - z0 - 1)
		_furnish(out, h[7][0], east_room if h[4] == "e" else west_room)
		_furnish(out, h[7][1], west_room if h[4] == "e" else east_room)
	_stock_warehouse(out)
	# street clutter on sidewalks, the plaza and between buildings
	var ids := ["city_box_a", "city_box_b", "proto_box_a", "proto_box_b", "proto_box_c", "proto_barrel_a", "proto_barrel_b", "proto_barrel_c", "dungeon_barrel_small",
		"kitchen_crate", "city_trash_a", "city_trash_b", "proto_pallet_small", "kitchen_crate_carrots", "furniture_chair_stool", "halloween_pumpkin_orange"]
	var spots := []
	for t in range(6, 122, 4):
		for r in ROADS:
			spots.append(Vector2(t, r.x - 1.0)); spots.append(Vector2(t, r.y + 2.0))
			spots.append(Vector2(r.x - 1.0, t)); spots.append(Vector2(r.y + 2.0, t))
	for z in range(42, 86, 4): spots.append(Vector2(59 + rng.randi() % 10, z))
	for i in 120:
		var s: Vector2 = spots[rng.randi() % spots.size()]
		if _on_road(int(s.x), int(s.y)) and not _on_walk(int(s.x), int(s.y)): continue
		var id: String = ids[rng.randi() % ids.size()]
		out.append([id, Vector3(s.x + rng.randf_range(-0.8, 0.8), GROUND, s.y + rng.randf_range(-0.4, 0.4)), rng.randf() * TAU])
	return out

func _stock_warehouse(out: Array) -> void:
	var r := WAREHOUSE
	var crates := ["kitchen_crate", "city_box_a", "proto_pallet_small", "proto_barrel_a", "dungeon_barrel_large", "proto_box_c"]
	for row in 4:
		for col in 8:
			var x := r.position.x + 5.0 + col * 4.4
			var z := r.position.y + 4.0 + row * 3.0
			if absf(x - (r.position.x + r.size.x / 2.0)) < 3.5: continue
			var id: String = crates[(row * 3 + col) % crates.size()]
			out.append([id, Vector3(x, GROUND, z), 0.3 * row])
			if id == "kitchen_crate": out.append(["kitchen_crate", Vector3(x, GROUND + 0.5, z), 0.0])

## Furniture of one room. `r` is the interior in blocks; items are placed by fraction of the room.
func _furnish(out: Array, kind: String, r: Rect2) -> void:
	var items := []
	match kind:
		"living":
			items = [["furniture_couch", 0.5, 0.88, PI], ["furniture_rug_rectangle_a", 0.5, 0.5, 0.0], ["furniture_table_low", 0.5, 0.52, 0.0, 0.1],
				["furniture_armchair", 0.12, 0.5, PI / 2], ["furniture_armchair_pillows", 0.88, 0.5, -PI / 2], ["furniture_lamp_standing", 0.1, 0.1, 0.0],
				["furniture_cabinet_medium_decorated", 0.5, 0.06, 0.0], ["furniture_cactus_small_a", 0.5, 0.52, 0.0, 0.5], ["furniture_book_set", 0.15, 0.06, 0.0, 0.8]]
		"kitchen":
			items = [["kitchen_kitchencounter_straight_a", 0.2, 0.06, 0.0], ["kitchen_kitchencounter_sink", 0.4, 0.06, 0.0], ["kitchen_kitchencounter_straight_b", 0.6, 0.06, 0.0],
				["kitchen_fridge_a", 0.85, 0.08, 0.0], ["kitchen_kitchentable_a_large", 0.5, 0.55, 0.0], ["kitchen_chair_a", 0.3, 0.55, PI / 2, 0.0],
				["kitchen_chair_b", 0.7, 0.55, -PI / 2, 0.0], ["kitchen_food_burger", 0.45, 0.55, 0.0, 0.6], ["kitchen_bowl", 0.58, 0.55, 0.0, 0.6],
				["kitchen_crate_tomatoes", 0.12, 0.88, 0.0], ["kitchen_crate_lettuce", 0.3, 0.9, 0.0], ["kitchen_dishrack_plates", 0.8, 0.9, 0.0]]
		_:
			items = [["furniture_bed_double_a", 0.5, 0.2, 0.0], ["furniture_cabinet_small", 0.1, 0.12, 0.0], ["furniture_cabinet_small_decorated", 0.9, 0.12, 0.0],
				["furniture_lamp_table", 0.9, 0.12, 0.0, 0.8], ["furniture_rug_oval_a", 0.5, 0.65, 0.0], ["furniture_chair_a_wood", 0.2, 0.75, PI * 0.75],
				["furniture_table_small", 0.8, 0.8, 0.0], ["furniture_pillow_a", 0.4, 0.14, 0.0, 0.7], ["furniture_lamp_standing", 0.9, 0.9, 0.0]]
	for it: Array in items:
		var p := Vector3(r.position.x + r.size.x * it[1], GROUND + (it[4] if it.size() > 4 else 0.0), r.position.y + r.size.y * it[2])
		out.append([it[0], p, it[3]])

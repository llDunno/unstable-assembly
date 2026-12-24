extends MapDef
## Neon Row: a shopping street at night. A main road and a wide avenue cross at a fountain plaza; twelve small shops
## (each with two floors, a stair and a themed interior full of loose props) face the road; behind them a market hall,
## a car park, a cinema and an arcade. Built for Prop Hunt (hide among the shop stock), Turncoat, Hide and Seek,
## Gun Game and Brawl. Lit by lamp and neon blocks under a moon.

const G := 12                          ## you stand at y = 12; the street surface is y = 11
const SHOP_X := [6, 22, 38, 76, 92, 108]
const SHOP_W := 14
const WALLS := ["brick", "white", "purple", "brick", "concrete", "orange", "white", "brick", "green", "concrete", "purple", "white"]
const AWNINGS := ["red", "blue", "green", "orange", "purple", "yellow", "blue", "red", "orange", "green", "yellow", "red"]
const NAMES := ["CAFE LUNA", "BOOKS & BEANS", "HARDWARE", "TOY BOX", "CORNER GROCER", "HOME & LIVING", "RAMEN BAR", "BAKERY", "FLORIST", "CURIOS", "VINYL", "TAILOR"]
const THEMES := ["cafe", "books", "hardware", "curios", "grocer", "furniture", "cafe", "grocer", "florist", "curios", "books", "furniture"]
const FIXED_SEED := 8812
## Furniture: [prop id, fraction across, fraction from the front to the back, yaw, lift].
const STOCK := {
	"cafe": [["kitchen_kitchencounter_straight_a", 0.2, 0.93, 0.0], ["kitchen_kitchencounter_sink", 0.4, 0.93, 0.0], ["kitchen_kitchencounter_straight_b", 0.6, 0.93, 0.0], ["kitchen_fridge_a", 0.85, 0.92, 0.0],
		["kitchen_table_round_a", 0.2, 0.2, 0.0], ["kitchen_table_round_a", 0.5, 0.2, 0.0], ["kitchen_table_round_a", 0.8, 0.2, 0.0], ["kitchen_table_round_b", 0.2, 0.55, 0.0], ["kitchen_table_round_b", 0.5, 0.55, 0.0],
		["kitchen_chair_a", 0.1, 0.2, 1.57], ["kitchen_chair_b", 0.3, 0.2, -1.57], ["kitchen_chair_a", 0.4, 0.2, 1.57], ["kitchen_chair_b", 0.6, 0.2, -1.57], ["kitchen_chair_stool", 0.8, 0.7, 0.0], ["kitchen_chair_stool", 0.9, 0.7, 0.0],
		["kitchen_plate", 0.5, 0.2, 0.0, 0.65], ["kitchen_pot_a", 0.4, 0.93, 0.0, 0.95], ["furniture_cactus_small_a", 0.82, 0.2, 0.0, 0.65], ["kitchen_crate_cheese", 0.1, 0.9, 0.0], ["kitchen_stove_single", 0.08, 0.5, 1.57]],
	"books": [["furniture_shelf_b_large", 0.15, 0.93, 0.0], ["furniture_shelf_b_large_decorated", 0.4, 0.93, 0.0], ["furniture_shelf_a_big", 0.65, 0.93, 0.0], ["furniture_shelf_b_large", 0.9, 0.93, 0.0],
		["furniture_shelf_a_small", 0.08, 0.5, 1.57], ["furniture_shelf_b_small", 0.08, 0.3, 1.57], ["furniture_table_medium", 0.5, 0.45, 0.0], ["furniture_armchair", 0.25, 0.3, 0.8], ["furniture_armchair_pillows", 0.75, 0.3, -0.8],
		["furniture_book_set", 0.5, 0.45, 0.0, 0.75], ["furniture_lamp_table", 0.4, 0.45, 0.0, 0.75], ["furniture_rug_rectangle_stripes_a", 0.5, 0.3, 0.0], ["furniture_book_single", 0.6, 0.45, 0.4, 0.75], ["furniture_lamp_standing", 0.92, 0.12, 0.0],
		["furniture_couch", 0.5, 0.75, 3.14], ["furniture_chair_a_wood", 0.85, 0.6, -1.0]],
	"hardware": [["proto_pallet_large", 0.2, 0.4, 0.0], ["proto_barrel_a", 0.1, 0.9, 0.0], ["proto_barrel_b", 0.2, 0.92, 0.0], ["proto_barrel_c", 0.3, 0.9, 0.0], ["dungeon_barrel_large", 0.45, 0.9, 0.0],
		["proto_table_medium_long", 0.7, 0.4, 0.0], ["proto_box_c", 0.65, 0.4, 0.3, 0.75], ["proto_box_a", 0.75, 0.4, 0.0, 0.75], ["city_box_a", 0.85, 0.85, 0.2], ["city_box_b", 0.92, 0.75, 0.0], ["proto_pallet_small_decorated_b", 0.55, 0.9, 0.0],
		["proto_pallet_small_decorated_a", 0.7, 0.9, 0.5], ["kitchen_crate", 0.1, 0.2, 0.0], ["dungeon_crates_stacked", 0.1, 0.5, 0.0], ["proto_door_a", 0.45, 0.2, 0.0], ["proto_can_a", 0.78, 0.4, 0.0, 0.75]],
	"curios": [["dungeon_chest", 0.15, 0.9, 0.0], ["dungeon_chest_gold", 0.3, 0.9, 0.0], ["dungeon_table_long_tablecloth", 0.5, 0.4, 0.0], ["dungeon_barrel_small", 0.9, 0.9, 0.0], ["dungeon_barrel_large_decorated", 0.8, 0.9, 0.0],
		["dungeon_shelf_small_candles", 0.1, 0.5, 1.57], ["halloween_pumpkin_orange_jackolantern", 0.4, 0.4, 0.0, 0.8], ["halloween_skull_candle", 0.6, 0.4, 0.0, 0.8], ["dungeon_stool", 0.3, 0.7, 0.0], ["dungeon_chair", 0.7, 0.7, 2.0],
		["halloween_pumpkin_yellow", 0.15, 0.25, 0.0], ["halloween_candle_triple", 0.5, 0.4, 0.0, 0.8], ["dungeon_trunk_medium_a", 0.55, 0.9, 0.0], ["dungeon_sword_shield", 0.9, 0.4, 1.0], ["halloween_lantern_standing", 0.9, 0.12, 0.0]],
	"grocer": [["kitchen_crate_carrots", 0.15, 0.3, 0.0], ["kitchen_crate_lettuce", 0.3, 0.3, 0.0], ["kitchen_crate_tomatoes", 0.45, 0.3, 0.0], ["kitchen_crate_potatoes", 0.6, 0.3, 0.0], ["kitchen_crate_onions", 0.75, 0.3, 0.0],
		["kitchen_crate_buns", 0.15, 0.5, 0.0], ["kitchen_crate_cheese", 0.3, 0.5, 0.0], ["kitchen_crate_ham", 0.45, 0.5, 0.0], ["kitchen_crate_steak", 0.6, 0.5, 0.0], ["kitchen_crate", 0.75, 0.5, 0.0],
		["kitchen_shelf_papertowel", 0.2, 0.93, 0.0], ["kitchen_fridge_b", 0.6, 0.92, 0.0], ["kitchen_fridge_a_decorated", 0.8, 0.92, 0.0], ["kitchen_kitchentable_a", 0.5, 0.75, 0.0], ["kitchen_jar_a_large", 0.45, 0.75, 0.0, 0.75],
		["kitchen_bowl", 0.55, 0.75, 0.0, 0.75], ["proto_barrel_a", 0.92, 0.2, 0.0], ["city_trash_a", 0.08, 0.9, 0.0]],
	"furniture": [["furniture_couch_pillows", 0.25, 0.8, 3.14], ["furniture_armchair", 0.6, 0.8, 3.14], ["furniture_table_low", 0.25, 0.5, 0.0], ["furniture_rug_oval_a", 0.25, 0.5, 0.0], ["furniture_bed_double_a", 0.8, 0.3, 1.57],
		["furniture_cabinet_medium_decorated", 0.1, 0.12, 0.0], ["furniture_cabinet_small", 0.3, 0.12, 0.0], ["furniture_lamp_standing", 0.92, 0.9, 0.0], ["furniture_chair_c", 0.5, 0.35, 0.5], ["furniture_table_medium_long", 0.5, 0.12, 0.0],
		["furniture_lamp_table", 0.4, 0.12, 0.0, 0.75], ["furniture_pillow_a", 0.75, 0.3, 0.3, 0.6], ["furniture_cactus_medium_a", 0.92, 0.12, 0.0], ["furniture_pictureframe_standing_a", 0.55, 0.12, 0.0, 0.75]],
	"florist": [["furniture_cactus_medium_a", 0.15, 0.3, 0.0], ["furniture_cactus_medium_b", 0.3, 0.3, 0.0], ["furniture_cactus_small_a", 0.45, 0.3, 0.0], ["furniture_cactus_small_b", 0.6, 0.3, 0.0], ["halloween_pumpkin_orange", 0.75, 0.3, 0.0],
		["halloween_pumpkin_yellow_small", 0.85, 0.3, 0.0], ["furniture_table_medium_long", 0.4, 0.6, 0.0], ["kitchen_jar_c_large", 0.3, 0.6, 0.0, 0.75], ["kitchen_jar_d_medium", 0.5, 0.6, 0.0, 0.75], ["furniture_shelf_a_small", 0.15, 0.93, 0.0],
		["furniture_shelf_b_small_decorated", 0.5, 0.93, 0.0], ["city_bush", 0.9, 0.8, 0.0], ["city_bush", 0.1, 0.7, 0.0], ["furniture_chair_stool", 0.75, 0.6, 0.0]]}
const STREET_CLUTTER := ["city_box_a", "city_box_b", "proto_box_a", "proto_box_b", "proto_barrel_a", "proto_barrel_b", "proto_barrel_c", "dungeon_barrel_small", "kitchen_crate", "city_trash_a",
	"city_trash_b", "proto_pallet_small", "furniture_chair_stool", "halloween_pumpkin_orange", "kitchen_crate_carrots"]

static var _cache := {}

func title() -> String: return "Neon Row"
func description() -> String: return "A shopping street in daylight with neon signs: twelve shops, a market hall, a car park, a cinema and a fountain plaza. Plenty of stock to hide among."
func modes() -> Array: return ["prophunt", "traitor", "hideseek", "gungame", "brawl", "sandbox"]
func sky() -> Dictionary:
	return LightLook.of("clear_day", {"sun_deg": Vector3(-52, 150, 0), "fog_begin": 120.0, "fog_end": 1200.0, "style": "grass", "scatter": "town", "sea": -1000.0, "far_y": 12.0, "hills": 14.0,
		"far_a": Color(0.3, 0.38, 0.24), "far_b": Color(0.21, 0.28, 0.18)})

func _ground(_x: int, _z: int) -> int: return G
func surface_y(_x: float, _z: float) -> float: return float(G)

func spawns(team: int) -> Array:
	match team:
		2: return MapUtil.ring(Vector3(26.5, 0, 18.5), 3.0, 10, _ground)
		1: return MapUtil.ring(Vector3(30, 0, 109), 3.2, 10, _ground)
		_: return MapUtil.ring(Vector3(64, 0, 64), 11.0, 14, _ground)

func board_spot() -> Vector3: return Vector3(58, G, 62)

func points(tag: String) -> Array:
	var out := []
	match tag:
		"pickups": for p: Vector2 in [Vector2(30, 33), Vector2(98, 33), Vector2(30, 95), Vector2(98, 95), Vector2(58, 48), Vector2(70, 48), Vector2(58, 80), Vector2(70, 80), Vector2(64, 20), Vector2(64, 108), Vector2(14, 64), Vector2(114, 64)]:
			out.append(Vector3(p.x, G + 0.5, p.y))
		"drone_spawns": for p: Vector2 in [Vector2(30, 33), Vector2(98, 33), Vector2(30, 95), Vector2(98, 95), Vector2(64, 64)]: out.append(Vector3(p.x, G + 14.0, p.y))
		"vehicles": for p: Vector2 in [Vector2(20, 61), Vector2(108, 66), Vector2(30, 32), Vector2(98, 96)]: out.append(Vector3(p.x, G + 1.0, p.y))
	return out

# --- blocks -----------------------------------------------------------------------------------------
func generate(v: VoxelWorld, _seed: int) -> void:
	MapKit.f(v, Vector3i(0, 0, 0), Vector3i(127, 0, 127), "bedrock")
	MapKit.f(v, Vector3i(0, 1, 0), Vector3i(127, 10, 127), "stone")
	MapKit.f(v, Vector3i(0, 11, 0), Vector3i(127, 11, 127), "concrete")
	_streets(v)
	var n := 0
	for x: int in SHOP_X:
		_shop(v, x, 53, -1, n); n += 1
		_shop(v, x, 74, 1, n); n += 1
	_hall(v); _garage(v); _cinema(v); _arcade(v)
	_plaza(v)
	MapKit.f(v, Vector3i(0, 12, 0), Vector3i(1, 14, 127), "bedrock"); MapKit.f(v, Vector3i(126, 12, 0), Vector3i(127, 14, 127), "bedrock")
	MapKit.f(v, Vector3i(0, 12, 0), Vector3i(127, 14, 1), "bedrock"); MapKit.f(v, Vector3i(0, 12, 126), Vector3i(127, 14, 127), "bedrock")
	var rng := MapUtil.rng(FIXED_SEED)
	for p: Vector2i in [Vector2i(56, 14), Vector2i(71, 14), Vector2i(56, 30), Vector2i(71, 30), Vector2i(56, 98), Vector2i(71, 98), Vector2i(56, 114), Vector2i(71, 114), Vector2i(54, 44), Vector2i(73, 44), Vector2i(54, 83), Vector2i(73, 83)]:
		_planter(v, rng, p.x, p.y)

func _streets(v: VoxelWorld) -> void:
	MapKit.f(v, Vector3i(0, 11, 58), Vector3i(127, 11, 69), "black")                               # main road
	MapKit.f(v, Vector3i(0, 11, 28), Vector3i(127, 11, 37), "black"); MapKit.f(v, Vector3i(0, 11, 90), Vector3i(127, 11, 99), "black")   # back lanes
	for x in range(2, 126, 6):
		MapKit.f(v, Vector3i(x, 11, 63), Vector3i(x + 2, 11, 64), "yellow")
		MapKit.f(v, Vector3i(x, 11, 32), Vector3i(x + 2, 11, 33), "white"); MapKit.f(v, Vector3i(x, 11, 94), Vector3i(x + 2, 11, 95), "white")
	for z in range(54, 74):   # avenue: pale paving with a darker lane marking
		for x in range(52, 76): v.gen_set(Vector3i(x, 11, z), MapKit.b("cobble"))
	for x in range(52, 76): for z in range(0, 128):
		if z < 54 or z > 73: v.gen_set(Vector3i(x, 11, z), MapKit.b("stone") if (x + z) % 4 else MapKit.b("cobble"))
	for k in range(0, 8, 2):   # zebra stripes either side of the plaza
		MapKit.f(v, Vector3i(46, 11, 58 + k), Vector3i(50, 11, 58 + k), "white")
		MapKit.f(v, Vector3i(77, 11, 58 + k), Vector3i(81, 11, 58 + k), "white")

## A shop of 14 x 16: `away` = -1 builds towards z = 0 (front on z = fz), +1 towards z = 127.
func _shop(v: VoxelWorld, x0: int, fz: int, away: int, n: int) -> void:
	var x1 := x0 + SHOP_W - 1
	var bz := fz + away * 15
	var zlo := mini(fz, bz); var zhi := maxi(fz, bz)
	var wall: String = WALLS[n]
	MapKit.f(v, Vector3i(x0, 12, zlo), Vector3i(x1, 21, zhi), wall)
	MapKit.f(v, Vector3i(x0 + 1, 12, zlo + 1), Vector3i(x1 - 1, 16, zhi - 1), "air")
	MapKit.f(v, Vector3i(x0 + 1, 18, zlo + 1), Vector3i(x1 - 1, 21, zhi - 1), "air")
	MapKit.f(v, Vector3i(x0, 11, zlo), Vector3i(x1, 11, zhi), "planks")
	MapKit.f(v, Vector3i(x0, 17, zlo), Vector3i(x1, 17, zhi), "planks")
	MapKit.f(v, Vector3i(x0, 22, zlo), Vector3i(x1, 22, zhi), "black")
	MapKit.f(v, Vector3i(x0 + 1, 12, fz), Vector3i(x1 - 1, 15, fz), "glass")                             # the shop window
	for x in range(x0 + 1, x1, 4): MapKit.f(v, Vector3i(x, 12, fz), Vector3i(x, 16, fz), wall)
	MapKit.f(v, Vector3i(x0, 16, fz), Vector3i(x1, 16, fz), wall)
	var dx := x0 + SHOP_W / 2 - 1
	MapKit.f(v, Vector3i(dx, 12, fz), Vector3i(dx + 2, 15, fz), "air")                                   # the door, 3 wide
	MapKit.f(v, Vector3i(dx - 1, 12, fz), Vector3i(dx - 1, 15, fz), "metal"); MapKit.f(v, Vector3i(dx + 3, 12, fz), Vector3i(dx + 3, 15, fz), "metal")
	MapKit.f(v, Vector3i(dx - 1, 16, fz), Vector3i(dx + 3, 16, fz), "metal")
	MapKit.f(v, Vector3i(x0 + 6, 12, bz), Vector3i(x0 + 7, 14, bz), "air")                                # two back doors to the lane
	MapKit.f(v, Vector3i(x1 - 4, 12, bz), Vector3i(x1 - 3, 14, bz), "air")
	for x in range(x0 + 2, x1 - 1, 4): MapKit.f(v, Vector3i(x, 19, fz), Vector3i(x + 1, 20, fz), "glass")   # first-floor windows
	for x in range(x0 + 2, x1 - 1, 5): MapKit.f(v, Vector3i(x, 19, bz), Vector3i(x + 1, 20, bz), "glass")
	# awning, and the black sign board with neon edges (the lettering is a label, see build_decor)
	var aw: String = AWNINGS[n]
	var out1 := fz - away
	var out2 := fz - away * 2
	MapKit.f(v, Vector3i(x0 + 1, 16, out1), Vector3i(x1 - 1, 16, out1), aw)
	MapKit.f(v, Vector3i(x0 + 1, 15, out2), Vector3i(x1 - 1, 15, out2), aw)
	MapKit.f(v, Vector3i(x0 + 1, 16, out2), Vector3i(x1 - 1, 16, out2), aw)
	MapKit.f(v, Vector3i(x0 + 2, 18, out1), Vector3i(x1 - 2, 20, out1), "black")
	var glow := "neon_pink" if n % 2 == 0 else "neon_cyan"
	MapKit.f(v, Vector3i(x0 + 2, 18, out1), Vector3i(x1 - 2, 18, out1), glow); MapKit.f(v, Vector3i(x0 + 2, 20, out1), Vector3i(x1 - 2, 20, out1), glow)
	MapKit.f(v, Vector3i(x0, 23, zlo), Vector3i(x1, 23, zlo), wall); MapKit.f(v, Vector3i(x0, 23, zhi), Vector3i(x1, 23, zhi), wall)
	# a stair in the back corner by the west wall, climbing towards the front; the first floor is cut open above it
	for i in 6:
		var cz := bz - away * (1 + i)
		MapKit.f(v, Vector3i(x0 + 1, 12, cz), Vector3i(x0 + 2, 12 + i, cz), "planks")
		if i >= 1 and i <= 4: MapKit.f(v, Vector3i(x0 + 1, 17, cz), Vector3i(x0 + 2, 17, cz), "air")
	MapKit.put(v, x0 + 6, 16, zlo + 6, "lamp"); MapKit.put(v, x1 - 6, 16, zhi - 6, "lamp"); MapKit.put(v, x0 + 6, 21, zhi - 5, "lamp")
	MapKit.put(v, dx + 1, 16, out1, "lamp")

## The market hall: x 8..45, z 10..27 (north left). Stalls under a high roof with skylights, wide doors on the lane.
func _hall(v: VoxelWorld) -> void:
	MapKit.f(v, Vector3i(8, 12, 10), Vector3i(45, 19, 27), "brick")
	MapKit.f(v, Vector3i(9, 12, 11), Vector3i(44, 19, 26), "air")
	MapKit.f(v, Vector3i(8, 11, 10), Vector3i(45, 11, 27), "cobble")
	MapKit.f(v, Vector3i(8, 20, 10), Vector3i(45, 20, 27), "metal")
	for x in range(11, 43, 6): MapKit.f(v, Vector3i(x, 20, 13), Vector3i(x + 2, 20, 24), "glass")
	MapKit.f(v, Vector3i(22, 12, 27), Vector3i(31, 17, 27), "air")                                     # wide south doors to the lane
	MapKit.f(v, Vector3i(8, 12, 17), Vector3i(8, 16, 21), "air")                                       # and one on the west end
	MapKit.f(v, Vector3i(45, 12, 17), Vector3i(45, 16, 21), "air")
	for x in range(10, 44, 4): MapKit.f(v, Vector3i(x, 17, 10), Vector3i(x + 1, 18, 10), "glass")
	for x in range(11, 44, 4): for z in [11, 26]: MapKit.f(v, Vector3i(x, 12, z), Vector3i(x, 19, z), "metal")   # roof posts along the walls
	for r in 2:   # stall rows
		for k in 4:
			var sx := 12 + k * 8
			var z0 := 13 + r * 9
			if k == 2 and r == 0: continue
			MapKit.f(v, Vector3i(sx, 12, z0), Vector3i(sx + 4, 12, z0 + 1), "planks")
			MapKit.f(v, Vector3i(sx, 13, z0), Vector3i(sx, 15, z0), "log"); MapKit.f(v, Vector3i(sx + 4, 13, z0), Vector3i(sx + 4, 15, z0), "log")
			MapKit.f(v, Vector3i(sx, 16, z0 - 1), Vector3i(sx + 4, 16, z0 + 2), AWNINGS[(k + r * 4) % 12])
	for x in range(14, 42, 7): MapKit.put(v, x, 19, 18, "lamp")
	MapKit.f(v, Vector3i(9, 12, 12), Vector3i(10, 14, 13), "log")

## The car park: x 8..45, z 100..117, a street-level deck and two open decks above it with columns and parapets, joined by steps.
func _garage(v: VoxelWorld) -> void:
	for x in range(10, 45, 8): for z in [104, 113]: MapKit.f(v, Vector3i(x, 12, z), Vector3i(x + 1, 21, z + 1), "concrete")
	for y in [16, 21]:
		MapKit.f(v, Vector3i(8, y, 100), Vector3i(45, y, 117), "concrete")
		MapKit.f(v, Vector3i(8, y + 1, 100), Vector3i(45, y + 1, 100), "concrete"); MapKit.f(v, Vector3i(8, y + 1, 117), Vector3i(45, y + 1, 117), "concrete")
		MapKit.f(v, Vector3i(8, y + 1, 100), Vector3i(8, y + 1, 117), "concrete"); MapKit.f(v, Vector3i(45, y + 1, 100), Vector3i(45, y + 1, 117), "concrete")
	for y in [11, 16, 21]: for x in range(9, 45, 4): MapKit.f(v, Vector3i(x, y, 108), Vector3i(x, y, 109), "yellow")
	MapKit.stairs(v, 50, 12, 12, 104, -1, 0, 5, 3, "concrete")                         # street -> first deck, outside the east end
	MapKit.f(v, Vector3i(45, 17, 104), Vector3i(45, 17, 106), "air")
	MapKit.stairs(v, 38, 17, 17, 110, 1, 0, 5, 3, "concrete")                           # first deck -> second deck
	MapKit.f(v, Vector3i(38, 21, 110), Vector3i(41, 21, 112), "air")
	for x in [14, 26, 38]: for y in [15, 20]: MapKit.put(v, x, y, 108, "lamp")
	MapKit.put(v, 14, 12, 108, "lamp"); MapKit.put(v, 26, 12, 108, "lamp"); MapKit.put(v, 38, 12, 108, "lamp")

func _cinema(v: VoxelWorld) -> void:
	var x0 := 82; var x1 := 119; var z0 := 100; var z1 := 117
	MapKit.f(v, Vector3i(x0, 12, z0), Vector3i(x1, 21, z1), "purple")
	MapKit.f(v, Vector3i(x0 + 1, 12, z0 + 1), Vector3i(x1 - 1, 21, z1 - 1), "air")
	MapKit.f(v, Vector3i(x0, 11, z0), Vector3i(x1, 11, z1), "black"); MapKit.f(v, Vector3i(x0, 22, z0), Vector3i(x1, 22, z1), "black")
	MapKit.f(v, Vector3i(x0 + 12, 12, z0), Vector3i(x0 + 18, 17, z0), "air")                           # lobby doors on the lane side (north)
	MapKit.f(v, Vector3i(x0 + 10, 12, z0), Vector3i(x0 + 10, 17, z0), "glass"); MapKit.f(v, Vector3i(x0 + 19, 12, z0), Vector3i(x0 + 19, 17, z0), "glass")
	MapKit.f(v, Vector3i(x0 + 11, 18, z0 - 1), Vector3i(x0 + 19, 21, z0 - 1), "black")                    # marquee board
	MapKit.f(v, Vector3i(x0 + 10, 17, z0 - 3), Vector3i(x0 + 20, 17, z0 - 1), "neon_pink")
	MapKit.f(v, Vector3i(x0 + 10, 21, z0 - 3), Vector3i(x0 + 20, 21, z0 - 1), "neon_cyan")
	# lobby wall, then the hall: raked seats facing the screen at the south end
	MapKit.f(v, Vector3i(x0 + 1, 12, z0 + 7), Vector3i(x1 - 1, 21, z0 + 7), "purple")
	MapKit.f(v, Vector3i(x0 + 15, 12, z0 + 7), Vector3i(x0 + 17, 15, z0 + 7), "air")
	MapKit.f(v, Vector3i(x0 + 1, 12, z1 - 1), Vector3i(x1 - 1, 18, z1 - 1), "black")                      # screen wall
	MapKit.f(v, Vector3i(x0 + 6, 13, z1 - 1), Vector3i(x1 - 6, 17, z1 - 1), "white")
	for r in 4:
		var z := z0 + 10 + r * 2
		MapKit.f(v, Vector3i(x0 + 2, 12, z), Vector3i(x1 - 2, 12 + r, z + 1), "red")
		for x in range(x0 + 4, x1 - 3, 3): MapKit.f(v, Vector3i(x, 13 + r, z), Vector3i(x + 1, 13 + r, z), "black")
	for x in [x0 + 4, x1 - 4]: MapKit.put(v, x, 20, z0 + 4, "lamp")
	MapKit.f(v, Vector3i(x0, 12, z0 + 3), Vector3i(x0, 14, z0 + 4), "air")
	for x in range(x0 + 3, x1 - 2, 6): MapKit.put(v, x, 21, z0 + 12, "lamp")

func _arcade(v: VoxelWorld) -> void:
	var x0 := 82; var x1 := 119; var z0 := 10; var z1 := 27
	MapKit.f(v, Vector3i(x0, 12, z0), Vector3i(x1, 19, z1), "black")
	MapKit.f(v, Vector3i(x0 + 1, 12, z0 + 1), Vector3i(x1 - 1, 19, z1 - 1), "air")
	MapKit.f(v, Vector3i(x0, 11, z0), Vector3i(x1, 11, z1), "black"); MapKit.f(v, Vector3i(x0, 20, z0), Vector3i(x1, 20, z1), "black")
	for x in range(x0 + 2, x1 - 1, 4): MapKit.f(v, Vector3i(x, 14, z1), Vector3i(x, 18, z1), "neon_pink" if (x / 4) % 2 == 0 else "neon_cyan")
	MapKit.f(v, Vector3i(x0 + 12, 12, z1), Vector3i(x0 + 24, 16, z1), "air")
	MapKit.f(v, Vector3i(x0, 12, 17), Vector3i(x0, 16, 20), "air"); MapKit.f(v, Vector3i(x1, 12, 17), Vector3i(x1, 16, 20), "air")
	for x in range(x0 + 4, x1 - 3, 6):    # cabinets in two rows, each with a glowing screen
		for z in [z0 + 3, z0 + 12]:
			MapKit.f(v, Vector3i(x, 12, z), Vector3i(x + 2, 14, z), "metal")
			MapKit.f(v, Vector3i(x + 1, 14, z), Vector3i(x + 1, 14, z), "neon_cyan" if (x + z) % 3 else "neon_pink")
			MapKit.f(v, Vector3i(x, 15, z), Vector3i(x + 2, 15, z), "purple")
	MapKit.f(v, Vector3i(x0 + 15, 12, z0 + 7), Vector3i(x0 + 21, 12, z0 + 9), "red")                       # a carpeted prize counter
	MapKit.f(v, Vector3i(x0 + 15, 13, z0 + 9), Vector3i(x0 + 21, 14, z0 + 9), "glass")

func _plaza(v: VoxelWorld) -> void:
	MapKit.disc(v, 64, 64, 6.5, 11, 12, "stone")
	MapKit.disc(v, 64, 64, 5.4, 12, 12, "air")
	MapKit.disc(v, 64, 64, 5.4, 11, 11, "ice")
	MapKit.disc(v, 64, 64, 1.5, 12, 13, "stone")
	MapKit.f(v, Vector3i(64, 14, 64), Vector3i(64, 18, 64), "metal"); MapKit.f(v, Vector3i(63, 19, 63), Vector3i(65, 21, 65), "neon_cyan")
	MapKit.put(v, 64, 22, 64, "neon_pink")
	for p: Vector2i in [Vector2i(53, 55), Vector2i(74, 55), Vector2i(53, 72), Vector2i(74, 72)]: MapKit.lamp_post(v, p.x, 12, p.y, 6)
	for x in [52, 75]: for z in [54, 73]: MapKit.f(v, Vector3i(x, 12, z), Vector3i(x, 14, z), "metal")
	for x in range(46, 82, 5): if x < 52 or x > 75: MapKit.lamp_post(v, x, 12, 56, 5); MapKit.lamp_post(v, x, 12, 71, 5)

func _planter(v: VoxelWorld, rng: RandomNumberGenerator, x: int, z: int) -> void:
	MapKit.f(v, Vector3i(x, 12, z), Vector3i(x + 2, 12, z + 2), "brick")
	MapKit.f(v, Vector3i(x + 1, 12, z + 1), Vector3i(x + 1, 12, z + 1), "dirt")
	MapUtil.tree(v, rng, x + 1, 13, z + 1, 4)

# --- loose props and decor ----------------------------------------------------------------------------
func _layout() -> Dictionary:
	if not _cache.is_empty(): return _cache
	var rng := MapUtil.rng(FIXED_SEED + 1)
	var props := []
	var n := 0
	for x: int in SHOP_X:
		_stock(props, x, 53, -1, n); n += 1
		_stock(props, x, 74, 1, n); n += 1
	# the market hall: produce on the stalls and crates between
	for r in 2: for k in 4:
		if k == 2 and r == 0: continue
		var sx := 12.0 + k * 8 + 2.0
		var z0 := 13.5 + r * 9
		for i in 2: props.append([["kitchen_crate_carrots", "kitchen_crate_lettuce", "kitchen_crate_tomatoes", "kitchen_crate_potatoes", "kitchen_crate_onions"][(k + i + r) % 5],
			Vector3(sx - 0.7 + i * 1.4, 13.0, z0 + 0.5), rng.randf() * 0.4])
	for i in 8: props.append([["proto_barrel_a", "dungeon_barrel_small", "kitchen_crate", "city_box_a", "proto_pallet_small"][i % 5], Vector3(11.0 + rng.randf() * 32.0, G, 15.0 + rng.randf() * 10.0), rng.randf() * TAU])
	# the cinema lobby and the arcade
	for i in 5: props.append([["furniture_armchair", "furniture_couch", "furniture_lamp_standing", "furniture_cactus_medium_a"][i % 4], Vector3(86.0 + i * 5.2, G, 104.0 + (i % 2) * 1.5), rng.randf() * TAU])
	for i in 5: props.append([["proto_target_stand_a", "proto_barrel_b", "furniture_chair_stool", "proto_box_c"][i % 4], Vector3(86.0 + i * 6.0, G, 23.0 - (i % 2) * 2.0), rng.randf() * TAU])
	# the car park: stray boxes and barrels on the lowest deck
	for i in 5: props.append([["city_box_a", "proto_barrel_c", "proto_pallet_small", "kitchen_crate"][i % 4], Vector3(12.0 + i * 6.6, G, 102.0 + (i % 3) * 7.0), rng.randf() * TAU])
	# street clutter on the sidewalks, the avenue and the lanes
	var spots := []
	for x in range(6, 123, 6): spots.append(Vector2(x, 55.5)); spots.append(Vector2(x, 72.5)); spots.append(Vector2(x, 31.0)); spots.append(Vector2(x, 96.0))
	for z in range(6, 123, 7): spots.append(Vector2(57.0 + (z % 14) * 0.9, z)); spots.append(Vector2(70.0 - (z % 14) * 0.9, z))
	for i in 26:
		var s: Vector2 = spots[rng.randi() % spots.size()]
		if absf(s.x - 64.0) < 12.0 and absf(s.y - 64.0) < 12.0: continue
		props.append([STREET_CLUTTER[rng.randi() % STREET_CLUTTER.size()], Vector3(s.x + rng.randf_range(-1.2, 1.2), G, s.y + rng.randf_range(-0.8, 0.8)), rng.randf() * TAU])
	var decor := []
	for i in 12:   # a skyline of full-size buildings behind the north and south rows
		decor.append([BUILDINGS[i % 8], Vector3(6.0 + i * 10.4, G, 4.0), 0.0])
		decor.append([BUILDINGS[(i + 3) % 8], Vector3(6.0 + i * 10.4, G, 123.0), PI])
	for t in range(10, 120, 12):
		if t > 40 and t < 90: continue
		decor.append(["city_streetlight", Vector3(t, G, 57.0), PI / 2]); decor.append(["city_streetlight", Vector3(t, G, 70.0), -PI / 2])
		decor.append(["city_streetlight", Vector3(t, G, 29.0), PI / 2]); decor.append(["city_streetlight", Vector3(t, G, 98.0), -PI / 2])
	for z in range(10, 120, 16): decor.append(["city_streetlight", Vector3(53.0, G, z), 0.0]); decor.append(["city_streetlight", Vector3(75.0, G, z), PI])
	for p: Vector3 in [Vector3(57, G, 46), Vector3(70, G, 46), Vector3(57, G, 82), Vector3(70, G, 82), Vector3(56, G, 22), Vector3(71, G, 22), Vector3(56, G, 106), Vector3(71, G, 106)]:
		decor.append(["city_bench", p, 0.0])
	for p: Vector3 in [Vector3(50, G, 56), Vector3(78, G, 71)]: decor.append(["city_trafficlight_b", p, PI / 4])
	for p: Vector3 in [Vector3(20, G, 34), Vector3(104, G, 92), Vector3(46, G, 31), Vector3(80, G, 95)]: decor.append(["city_dumpster", p, 0.5])
	decor.append(["city_watertower", Vector3(30, G, 36.0), 0.0])
	for p: Vector3 in [Vector3(58, G, 58.0), Vector3(69, G, 69.0)]: decor.append(["city_firehydrant", p, 0.0])
	_cache = {"props": props, "decor": decor}
	return _cache

const BUILDINGS := ["city_building_a", "city_building_b", "city_building_c", "city_building_d", "city_building_e", "city_building_f", "city_building_g", "city_building_h"]

func _stock(out: Array, x0: int, fz: int, away: int, n: int) -> void:
	var rng := MapUtil.rng(FIXED_SEED + 40 + n)
	var ef := float(fz + 1) if away > 0 else float(fz)    # the inside face of the front wall
	var theme: String = THEMES[n]
	for it: Array in STOCK[theme].slice(0, 12):
		var x: float = x0 + 1.6 + 10.8 * float(it[1])
		var z: float = ef + away * (0.6 + 12.8 * float(it[2]))
		var lift: float = float(it[4]) if it.size() > 4 else 0.0
		out.append([it[0], Vector3(x, G + lift, z), float(it[3]) + (rng.randf() - 0.5) * 0.12])
	for i in 2:   # the first floor: a couple of boxes so it is not bare
		out.append([["city_box_a", "kitchen_crate", "proto_barrel_a", "furniture_chair_stool"][(n + i) % 4], Vector3(x0 + 5.0 + i * 3.0, 18.0, ef + away * (6.0 + i * 2.0)), rng.randf() * TAU])

func build_decor(parent: Node3D) -> void:
	for d: Array in _layout().decor: MapUtil.add_decor(parent, d[0], d[1], d[2])
	if Net.is_dedicated(): return
	var n := 0
	for x: int in SHOP_X:
		_sign(parent, NAMES[n], Vector3(x + 7.0, 19.5, 55.06), 0.0, n); n += 1
		_sign(parent, NAMES[n], Vector3(x + 7.0, 19.5, 72.94), PI, n); n += 1
	for s: Array in [["MARKET HALL", Vector3(27, 15.0, 27.6), 0.0, 3], ["NEON CINEMA", Vector3(100.5, 19.5, 98.6), PI, 5], ["ARCADE", Vector3(100.5, 17.5, 28.6), 0.0, 8]]:
		_sign(parent, s[0], s[1], s[2], s[3])

## A neon sign in front of a shop's board: the board itself is black blocks, the letters are a glowing label.
func _sign(parent: Node3D, text: String, pos: Vector3, yaw: float, n: int) -> void:
	var l := Label3D.new()
	l.text = text; l.font_size = 64; l.pixel_size = minf(0.019, 8.4 / (text.length() * 32.0))
	l.modulate = [Color(1.0, 0.4, 0.75), Color(0.45, 0.95, 1.0), Color(1.0, 0.85, 0.35), Color(0.6, 1.0, 0.6)][n % 4]
	l.outline_size = 6; l.outline_modulate = Color(0.05, 0.02, 0.1); l.shaded = false; l.double_sided = false
	l.position = pos; l.rotation.y = yaw
	parent.add_child(l)

func initial_props() -> Array:
	var out := []
	for p: Array in _layout().props: out.append({"id": p[0], "xf": MapUtil.prop_xf(p[0], p[1], p[2]), "frozen": false})
	return out

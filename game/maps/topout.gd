extends MapDef
## Topout: the open top floor of a skyscraper that is still being built, twenty metres above a city street at golden
## hour. Twelve 8x8 pads sit on the bare concrete deck between steel columns, with open air above every one of them;
## a lift core stands in the middle, a tower crane on each side, and the glass facade is half finished on the west.
## Built for Sky Stack (the pads), and calm enough to just stand on in Sandbox.

const STREET := 4                     ## you stand at y = 4 on the street
const DECK := 24                      ## and at y = 24 on the deck (its top block is y = 23)
const X0 := 12
const X1 := 115
const COLORS := ["orange", "yellow", "green", "purple", "white", "brick", "neon_cyan", "orange", "yellow", "green", "purple", "white"]
const PAD_X := [15, 45, 75, 104]   ## 8 blocks wide each; the last ends at 111, one block short of the column at 113
const PAD_Z := [18, 56, 94]
const COLUMNS: Array[Vector2i] = [Vector2i(31, 37), Vector2i(61, 37), Vector2i(91, 37), Vector2i(31, 75), Vector2i(61, 75), Vector2i(91, 75)]

func title() -> String: return "Topout"
func description() -> String: return "The top floor of a skyscraper under construction. Twelve pads, open sky, and a long way down."
func modes() -> Array: return ["skystack", "sandbox"]
func sky() -> Dictionary:
	return LightLook.of("clear_day", {"sun_deg": Vector3(-52, 250, 0), "fog_begin": 90.0, "mist": 0.002, "style": "grass", "scatter": "town", "sea": -1000.0, "far_y": 3.0, "hills": 12.0,
		"far_a": Color(0.36, 0.34, 0.34), "far_b": Color(0.26, 0.25, 0.28)})

func _ground(_x: int, _z: int) -> int: return DECK
func surface_y(_x: float, _z: float) -> float: return float(STREET)

func spawns(_team: int) -> Array: return MapUtil.ring(Vector3(64, 0, 64), 9.0, 12, _ground)

func points(tag: String) -> Array:
	var out := []
	match tag:
		"pads": for z: int in PAD_Z: for x: int in PAD_X: out.append(Vector3(x, DECK, z))
		"pickups":
			for p: Vector2 in [Vector2(30, 30), Vector2(98, 30), Vector2(30, 48), Vector2(98, 48), Vector2(38, 86), Vector2(98, 86), Vector2(30, 108), Vector2(98, 108), Vector2(64, 46), Vector2(64, 82)]:
				out.append(Vector3(p.x, DECK + 0.5, p.y))
		"drone_spawns": for p: Vector2 in [Vector2(40, 40), Vector2(88, 40), Vector2(40, 88), Vector2(88, 88)]: out.append(Vector3(p.x, DECK + 12.0, p.y))
		"vehicles": for p: Vector2 in [Vector2(30, 118), Vector2(40, 118), Vector2(88, 118)]: out.append(Vector3(p.x, STREET + 1.0, p.y))
	return out

func generate(v: VoxelWorld, _seed: int) -> void:
	MapKit.f(v, Vector3i(0, 0, 0), Vector3i(127, 0, 127), "bedrock")
	MapKit.f(v, Vector3i(0, 1, 0), Vector3i(127, 2, 127), "stone")
	MapKit.f(v, Vector3i(0, 3, 0), Vector3i(127, 3, 127), "concrete")
	_street(v)
	_deck(v)
	for c: Vector2i in COLUMNS: _column(v, c.x, c.y)
	for x in [12, 113]: for z in [12, 62, 113]: _column(v, x, z)
	for x in range(13, 113, 25): for z in [12, 113]: if x > 14: _column(v, x, z)
	_beams(v)
	_core(v)
	_facade(v)
	MapKit.tower_crane(v, 99, 40, -1, DECK)   # x 99..101, its jib at 100: clear of the pad at 104
	MapKit.tower_crane(v, 29, 86, 1, DECK)   # the container it carries hangs over x 26..32: clear of the pad at 15..22
	_stairs(v)

func _street(v: VoxelWorld) -> void:
	for z in 128:
		for x in 128:
			if x % 8 == 7 or z % 8 == 7: v.gen_set(Vector3i(x, 3, z), MapKit.b("stone"))
	MapKit.f(v, Vector3i(0, 3, 116), Vector3i(127, 3, 127), "black")      # the road along the south side
	for x in range(2, 127, 6): MapKit.f(v, Vector3i(x, 3, 121), Vector3i(x + 2, 3, 122), "yellow")
	MapKit.f(v, Vector3i(0, 3, 114), Vector3i(127, 3, 115), "concrete")
	# a construction yard under the deck: stacked material, a hut and sand
	MapKit.f(v, Vector3i(40, 4, 100), Vector3i(47, 5, 103), "planks")
	MapKit.f(v, Vector3i(52, 4, 100), Vector3i(59, 6, 102), "metal")
	MapKit.f(v, Vector3i(84, 4, 104), Vector3i(92, 4, 109), "sand"); MapKit.f(v, Vector3i(86, 5, 105), Vector3i(90, 5, 108), "sand"); MapKit.f(v, Vector3i(87, 6, 106), Vector3i(89, 6, 107), "sand")
	MapKit.f(v, Vector3i(20, 4, 100), Vector3i(25, 7, 104), "white")
	MapKit.f(v, Vector3i(20, 7, 100), Vector3i(25, 7, 104), "metal")
	MapKit.f(v, Vector3i(20, 5, 100), Vector3i(21, 6, 100), "glass")
	for x in range(0, 128, 9): MapKit.lamp_post(v, x, 4, 113, 5)

func _deck(v: VoxelWorld) -> void:
	MapKit.f(v, Vector3i(X0, 21, X0), Vector3i(X1, 21, X1), "concrete")
	MapKit.f(v, Vector3i(X0, 22, X0), Vector3i(X1, 22, X1), "concrete")
	MapKit.f(v, Vector3i(X0, 23, X0), Vector3i(X1, 23, X1), "stone")
	for z in range(X0, X1 + 1):
		for x in range(X0, X1 + 1):
			if (x - X0) % 8 != 7 and (z - X0) % 8 != 7: v.gen_set(Vector3i(x, 23, z), MapKit.b("concrete"))
	for n in 12:    # the pads: coloured, with a dark frame and corner lamps
		var x: int = PAD_X[n % 4]; var z: int = PAD_Z[n / 4]
		var e := SkyStack.PAD_CELLS - 1
		MapKit.f(v, Vector3i(x, 23, z), Vector3i(x + e, 23, z + e), COLORS[n])
		for k in e + 1:
			for p: Vector2i in [Vector2i(k, 0), Vector2i(k, e), Vector2i(0, k), Vector2i(e, k)]: MapKit.put(v, x + p.x, 23, z + p.y, "black")
		for c: Vector2i in [Vector2i(0, 0), Vector2i(e, 0), Vector2i(0, e), Vector2i(e, e)]: MapKit.put(v, x + c.x, 23, z + c.y, "lamp")
	MapKit.f(v, Vector3i(X0, 24, X0), Vector3i(X1, 24, X0), "metal"); MapKit.f(v, Vector3i(X0, 24, X1), Vector3i(X1, 24, X1), "metal")   # the edge rail
	MapKit.f(v, Vector3i(X0, 24, X0), Vector3i(X0, 24, X1), "metal"); MapKit.f(v, Vector3i(X1, 24, X0), Vector3i(X1, 24, X1), "metal")
	MapKit.f(v, Vector3i(X0, 25, X0), Vector3i(X1, 25, X0), "yellow"); MapKit.f(v, Vector3i(X0, 25, X1), Vector3i(X1, 25, X1), "yellow")
	MapKit.f(v, Vector3i(X0, 25, X0), Vector3i(X0, 25, X1), "yellow"); MapKit.f(v, Vector3i(X1, 25, X0), Vector3i(X1, 25, X1), "yellow")
	for z in range(X0 + 4, X1, 8): MapKit.put(v, X0, 26, z, "lamp"); MapKit.put(v, X1, 26, z, "lamp")
	for x in range(X0 + 4, X1, 8): MapKit.put(v, x, 26, X0, "lamp"); MapKit.put(v, x, 26, X1, "lamp")
	MapKit.f(v, Vector3i(116, 22, 79), Vector3i(118, 23, 83), "metal")    # the bridge from the stair

func _column(v: VoxelWorld, x: int, z: int) -> void:
	MapKit.f(v, Vector3i(x, 4, z), Vector3i(x + 1, 46, z + 1), "metal")
	for y in range(5, 47, 6): MapKit.f(v, Vector3i(x, y, z), Vector3i(x + 1, y, z + 1), "yellow")
	MapKit.f(v, Vector3i(x - 1, 4, z - 1), Vector3i(x + 2, 4, z + 2), "concrete")

## Steel beams between the columns, high above the pads' lines only.
func _beams(v: VoxelWorld) -> void:
	for z in [37, 75]: MapKit.f(v, Vector3i(31, 38, z), Vector3i(92, 39, z + 1), "metal"); MapKit.f(v, Vector3i(31, 40, z), Vector3i(92, 40, z + 1), "yellow")
	for x in [31, 61, 91]: MapKit.f(v, Vector3i(x, 38, 37), Vector3i(x + 1, 39, 76), "metal"); MapKit.f(v, Vector3i(x, 40, 37), Vector3i(x + 1, 40, 76), "yellow")
	for x in [12, 113]: MapKit.f(v, Vector3i(x, 38, 12), Vector3i(x + 1, 39, 114), "metal")
	for z in [12, 113]: MapKit.f(v, Vector3i(12, 38, z), Vector3i(114, 39, z + 1), "metal")
	for x in range(13, 112, 7): MapKit.put(v, x, 36, 12, "yellow"); MapKit.put(v, x, 36, 113, "yellow")   # hanging safety tags

func _core(v: VoxelWorld) -> void:
	MapKit.f(v, Vector3i(58, 24, 58), Vector3i(69, 35, 69), "concrete")
	MapKit.f(v, Vector3i(59, 24, 59), Vector3i(68, 35, 68), "air")
	MapKit.f(v, Vector3i(63, 24, 58), Vector3i(64, 27, 58), "air")        # a door south and north
	MapKit.f(v, Vector3i(63, 24, 69), Vector3i(64, 27, 69), "air")
	for y in [29, 30]:
		for k in [60, 63, 66]: MapKit.put(v, k, y, 58, "glass"); MapKit.put(v, k, y, 69, "glass"); MapKit.put(v, 58, y, k, "glass"); MapKit.put(v, 69, y, k, "glass")
	MapKit.f(v, Vector3i(58, 36, 58), Vector3i(69, 36, 69), "metal")
	MapKit.f(v, Vector3i(60, 37, 60), Vector3i(67, 37, 67), "yellow")
	MapKit.f(v, Vector3i(59, 24, 59), Vector3i(68, 24, 68), "stone")
	for p: Vector2i in [Vector2i(59, 59), Vector2i(68, 59), Vector2i(59, 68), Vector2i(68, 68)]: MapKit.put(v, p.x, 35, p.y, "lamp")
	MapKit.f(v, Vector3i(57, 24, 57), Vector3i(57, 33, 57), "yellow"); MapKit.f(v, Vector3i(70, 24, 70), Vector3i(70, 33, 70), "yellow")
	MapKit.f(v, Vector3i(70, 24, 57), Vector3i(70, 33, 57), "yellow"); MapKit.f(v, Vector3i(57, 24, 70), Vector3i(57, 33, 70), "yellow")
	for y in [28, 32]: MapKit.f(v, Vector3i(57, y, 57), Vector3i(70, y, 57), "metal"); MapKit.f(v, Vector3i(57, y, 70), Vector3i(70, y, 70), "metal")

## Glass and mullions: the west wall done to y = 36, the north wall half done, the rest open.
func _facade(v: VoxelWorld) -> void:
	for z in range(X0 + 1, X1):
		for y in range(26, 37):
			MapKit.put(v, X0, y, z, "glass" if (z % 4 != 0 and y != 31) else "metal")
	for x in range(X0 + 1, 70):
		for y in range(26, 31):
			MapKit.put(v, x, y, X0, "glass" if (x % 4 != 0 and y != 28) else "metal")
	MapKit.f(v, Vector3i(X0, 37, X0), Vector3i(X0, 37, X1), "metal")
	for x in range(X0, 71, 6): MapKit.f(v, Vector3i(x, 26, X0), Vector3i(x, 31, X0), "yellow")

## A stair up from the street along the east side, so nobody is stuck below.
func _stairs(v: VoxelWorld) -> void:
	MapKit.stairs(v, 119, STREET, STREET, 100, 0, -1, 20, 3, "concrete")
	MapKit.f(v, Vector3i(116, 22, 79), Vector3i(118, 23, 83), "metal")
	MapKit.f(v, Vector3i(116, 24, 79), Vector3i(118, 24, 79), "yellow"); MapKit.f(v, Vector3i(116, 24, 83), Vector3i(118, 24, 83), "yellow")

func build_decor(parent: Node3D) -> void:
	for d: Array in [["city_dumpster", 30.0, 4.0, 108.0, 0.4], ["city_dumpster", 98.0, 4.0, 110.0, 2.9], ["city_streetlight", 30.0, 4.0, 118.0, 0.0], ["city_streetlight", 70.0, 4.0, 118.0, 0.0],
			["city_streetlight", 100.0, 4.0, 118.0, 0.0], ["space_cargo_a_stacked", 70.0, 4.0, 100.0, 0.3], ["space_cargo_b_stacked", 75.0, 4.0, 102.0, 0.0], ["space_containers_a", 66.0, 4.0, 104.0, 0.5],
			["city_firehydrant", 50.0, 4.0, 112.0, 0.0], ["city_bench", 44.0, 4.0, 112.5, 0.0], ["proto_pallet_large", 100.0, 4.0, 96.0, 0.2],
			["space_cargo_a_stacked", 22.0, 24.0, 30.0, 0.5], ["space_cargo_b_stacked", 100.0, 24.0, 104.0, 2.0], ["space_cargo_a", 24.0, 24.0, 108.0, 0.2], ["space_cargo_b", 26.5, 24.0, 108.4, 0.9],
			["proto_pallet_small_decorated_a", 100.0, 24.0, 28.0, 0.4], ["dungeon_crates_stacked", 44.0, 24.0, 88.0, 0.5], ["proto_barrel_a", 82.0, 24.0, 45.0, 0.0], ["proto_barrel_b", 83.0, 24.0, 45.8, 0.0],
			["proto_barrel_c", 82.4, 24.0, 46.8, 0.0], ["city_trash_a", 52.0, 24.0, 104.0, 0.0], ["space_lights", 22.0, 24.0, 64.0, 0.0], ["space_lights", 105.0, 24.0, 64.0, 0.0]]:
		MapKit.decor(parent, d[0], d[1], d[2], d[3], d[4])

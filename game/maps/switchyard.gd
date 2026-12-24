extends MapDef
## Switchyard: a railway marshalling yard on a grey, misty afternoon. Eight tracks run east to west with parked
## locomotives, boxcars, tank cars and flatcars (you can walk through the open boxcars and along their roofs), a wide
## service avenue in the middle with a signal box, a water tower and a platform shelter, a signal gantry that carries a
## catwalk over every track, and an engine shed with inspection pits. Built for King of the Hill, Gun Game, Brawl,
## Barricade (the Beacon stands under the gantry) and Turncoat.

const G := 14
const LANES: Array[int] = [18, 26, 34, 42, 86, 94, 102, 110]
## Rolling stock per lane: kind, start x. Cars are 14 long (a locomotive 16) with one block between them.
const STOCK := {
	18: [["loco_e", 3], ["box", 20], ["box", 35], ["flat", 50], ["box", 78], ["box", 93], ["tank", 108]],
	26: [["tank", 5], ["tank", 20], ["tank", 35], ["tank", 50], ["flat", 100], ["flat", 115]],
	34: [["flat", 3], ["flat", 18], ["box", 40], ["tank", 80], ["tank", 95], ["loco_w", 109]],
	42: [["box", 6], ["box", 21], ["flat", 36], ["box", 84], ["box", 99], ["box", 114]],
	86: [["tank", 4], ["box", 19], ["box", 34], ["flat", 49], ["loco_w", 104]],
	94: [["flat", 5], ["tank", 20], ["box", 60], ["box", 75], ["loco_w", 108]],
	102: [["box", 5], ["box", 20], ["flat", 35], ["tank", 50], ["loco_e", 78], ["box", 96], ["box", 111]],
	110: [["tank", 8], ["flat", 23], ["box", 38], ["box", 53], ["flat", 100], ["tank", 115]]}
const LEGS: Array[int] = [23, 31, 39, 47, 51, 77, 83, 91, 99, 107]
const SHED := Rect2i(96, 83, 30, 17)

func title() -> String: return "Switchyard"
func description() -> String: return "A railway yard in the mist: parked trains you can climb over and walk through, a signal gantry over every track and an engine shed with pits."
func modes() -> Array: return ["koth", "gungame", "brawl", "barricade", "traitor", "sandbox"]
func sky() -> Dictionary:
	return LightLook.of("overcast", {"sun_deg": Vector3(-56, 200, 0), "fog_begin": 50.0, "fog_end": 520.0, "mist": 0.008, "style": "grass", "scatter": "town", "sea": -1000.0, "far_y": 14.0, "hills": 12.0,
		"far_a": Color(0.3, 0.32, 0.3), "far_b": Color(0.22, 0.24, 0.24)})

func _ground(_x: int, _z: int) -> int: return G
func surface_y(_x: float, _z: float) -> float: return float(G)

func spawns(team: int) -> Array:
	match team:
		1: return MapUtil.ring(Vector3(20, 0, 64), 4.0, 8, _ground)
		2: return MapUtil.ring(Vector3(108, 0, 64), 4.0, 8, _ground)
		_: return MapUtil.ring(Vector3(64, 0, 64), 8.0, 14, _ground)

func points(tag: String) -> Array:
	var out := []
	match tag:
		"pickups": for p: Vector2 in [Vector2(40, 58), Vector2(48, 72), Vector2(80, 56), Vector2(92, 72), Vector2(20, 52), Vector2(110, 76), Vector2(64, 52), Vector2(64, 76), Vector2(10, 64), Vector2(118, 64)]:
			out.append(Vector3(p.x, G + 0.5, p.y))
		"drone_spawns": for p: Vector2 in [Vector2(30, 64), Vector2(98, 64), Vector2(64, 30), Vector2(64, 98)]: out.append(Vector3(p.x, G + 14.0, p.y))
		"vehicles": for p: Vector2 in [Vector2(40, 66), Vector2(88, 62), Vector2(52, 60), Vector2(76, 68)]: out.append(Vector3(p.x, G + 1.0, p.y))
		"beacon": out.append(Vector3(64, G, 66))
		"gates": for p: Vector2 in [Vector2(8, 62), Vector2(120, 66), Vector2(44, 14), Vector2(84, 114)]: out.append(Vector3(p.x, G, p.y))
	return out

func generate(v: VoxelWorld, seed_value: int) -> void:
	MapKit.f(v, Vector3i(0, 0, 0), Vector3i(127, 0, 127), "bedrock")
	MapKit.f(v, Vector3i(0, 1, 0), Vector3i(127, 11, 127), "stone")
	MapKit.f(v, Vector3i(0, 12, 0), Vector3i(127, 12, 127), "dirt")
	var rng := MapUtil.rng(seed_value % 1000 + 5)
	for z in 128:   # gravel yard: cobble, stone and dirt scattered
		for x in 128:
			var r := rng.randf()
			v.gen_set(Vector3i(x, 13, z), MapKit.b("cobble") if r < 0.55 else (MapKit.b("stone") if r < 0.85 else MapKit.b("dirt")))
	_avenue(v)
	for z0: int in LANES: _track(v, z0)
	for z0: int in LANES:
		for c: Array in STOCK[z0]: _car(v, str(c[0]), int(c[1]), z0)
	_shed(v)
	_gantry(v)
	_signal_box(v, 28, 50)
	_water_tower(v, 100, 64)
	_shelter(v)
	MapKit.f(v, Vector3i(0, 14, 0), Vector3i(1, 16, 127), "bedrock"); MapKit.f(v, Vector3i(126, 14, 0), Vector3i(127, 16, 127), "bedrock")
	MapKit.f(v, Vector3i(0, 14, 0), Vector3i(127, 16, 1), "bedrock"); MapKit.f(v, Vector3i(0, 14, 126), Vector3i(127, 16, 127), "bedrock")
	for x in range(6, 124, 14): MapKit.lamp_post(v, x, 14, 4, 6); MapKit.lamp_post(v, x, 14, 123, 6)
	for z: int in LANES: MapKit.f(v, Vector3i(2, 14, z), Vector3i(2, 15, z + 3), "red")     # buffer stops at the west ends
	for z: int in LANES: if not (z in [86, 94]): MapKit.f(v, Vector3i(125, 14, z), Vector3i(125, 15, z + 3), "red")

## The central service avenue: concrete slabs with joints and a painted lane.
func _avenue(v: VoxelWorld) -> void:
	for z in range(48, 80):
		for x in range(2, 126):
			v.gen_set(Vector3i(x, 13, z), MapKit.b("stone") if (x % 8 == 7 or z % 8 == 7) else MapKit.b("concrete"))
	for x in range(2, 126, 6): MapKit.f(v, Vector3i(x, 13, 63), Vector3i(x + 2, 13, 64), "yellow")
	MapKit.f(v, Vector3i(2, 13, 48), Vector3i(125, 13, 48), "yellow"); MapKit.f(v, Vector3i(2, 13, 79), Vector3i(125, 13, 79), "yellow")

func _track(v: VoxelWorld, z0: int) -> void:
	for x in range(3, 125):
		MapKit.f(v, Vector3i(x, 13, z0 - 1), Vector3i(x, 13, z0 + 4), "cobble")
		MapKit.put(v, x, 13, z0, "metal"); MapKit.put(v, x, 13, z0 + 3, "metal")
		if x % 2 == 0: MapKit.f(v, Vector3i(x, 13, z0 + 1), Vector3i(x, 13, z0 + 2), "planks"); MapKit.put(v, x, 13, z0 - 1, "planks"); MapKit.put(v, x, 13, z0 + 4, "planks")

func _car(v: VoxelWorld, kind: String, x0: int, z0: int) -> void:
	var l := 16 if kind.begins_with("loco") else 14
	var x1 := x0 + l - 1
	MapKit.f(v, Vector3i(x0, 14, z0 + 1), Vector3i(x1, 14, z0 + 2), "black")
	for bx: int in [x0 + 1, x1 - 3]: MapKit.f(v, Vector3i(bx, 14, z0), Vector3i(bx + 2, 14, z0), "metal"); MapKit.f(v, Vector3i(bx, 14, z0 + 3), Vector3i(bx + 2, 14, z0 + 3), "metal")
	match kind:
		"box":
			var wall: String = ["brick", "brick", "orange", "green", "brick"][(x0 + z0) % 5]
			MapKit.f(v, Vector3i(x0, 15, z0), Vector3i(x1, 18, z0 + 3), wall)
			MapKit.f(v, Vector3i(x0 + 1, 16, z0 + 1), Vector3i(x1 - 1, 18, z0 + 2), "air")
			MapKit.f(v, Vector3i(x0, 15, z0), Vector3i(x1, 15, z0 + 3), "planks")
			MapKit.f(v, Vector3i(x0, 19, z0), Vector3i(x1, 19, z0 + 3), "metal")
			for side: int in [z0, z0 + 3]:
				MapKit.f(v, Vector3i(x0 + 5, 16, side), Vector3i(x0 + 8, 18, side), "air")
				MapKit.f(v, Vector3i(x0 + 4, 16, side), Vector3i(x0 + 4, 18, side), "planks"); MapKit.f(v, Vector3i(x0 + 9, 16, side), Vector3i(x0 + 9, 18, side), "planks")
			if (x0 + z0) % 3 == 0: MapKit.put(v, x0 + 6, 18, z0 + 1, "lamp")
		"tank":
			for x in range(x0, x1 + 1):
				var r := 2.0 if (x > x0 and x < x1) else 1.4
				for y in range(15, 20):
					for z in range(z0, z0 + 4):
						var dy := y + 0.5 - 17.0; var dz := z + 0.5 - (z0 + 2.0)
						if dy * dy + dz * dz <= r * r: v.gen_set(Vector3i(x, y, z), MapKit.b("black" if (x - x0) % 7 != 0 else "metal"))
			MapKit.f(v, Vector3i(x0 + 2, 19, z0 + 1), Vector3i(x1 - 2, 19, z0 + 2), "white")
			MapKit.f(v, Vector3i(x0 + l / 2 - 1, 20, z0 + 1), Vector3i(x0 + l / 2, 20, z0 + 2), "metal")
		"flat":
			MapKit.f(v, Vector3i(x0, 15, z0), Vector3i(x1, 15, z0 + 3), "planks")
			MapKit.f(v, Vector3i(x0, 15, z0), Vector3i(x1, 15, z0), "metal"); MapKit.f(v, Vector3i(x0, 15, z0 + 3), Vector3i(x1, 15, z0 + 3), "metal")
			if (x0 + z0) % 2 == 0: MapKit.container(v, x0 + 1, 16, z0, true, ["orange", "green", "purple", "white"][(x0 / 7) % 4])
			else:
				MapKit.f(v, Vector3i(x0 + 1, 16, z0), Vector3i(x1 - 1, 17, z0 + 3), "log")
				MapKit.f(v, Vector3i(x0 + 1, 18, z0 + 1), Vector3i(x1 - 1, 18, z0 + 2), "log")
				for bx in range(x0 + 2, x1 - 1, 4): MapKit.f(v, Vector3i(bx, 16, z0), Vector3i(bx, 19, z0), "metal"); MapKit.f(v, Vector3i(bx, 16, z0 + 3), Vector3i(bx, 19, z0 + 3), "metal")
		"loco_e", "loco_w":
			var east := kind == "loco_e"
			var cab0 := x0 if east else x1 - 5
			var hood0 := x0 + 6 if east else x0
			var hood1 := x1 if east else x1 - 6
			MapKit.f(v, Vector3i(x0, 15, z0), Vector3i(x1, 17, z0 + 3), "orange")
			MapKit.f(v, Vector3i(x0, 16, z0), Vector3i(x1, 16, z0 + 3), "yellow")
			MapKit.f(v, Vector3i(hood0, 18, z0), Vector3i(hood1, 18, z0 + 3), "black")
			MapKit.f(v, Vector3i(cab0, 18, z0), Vector3i(cab0 + 5, 20, z0 + 3), "orange")
			MapKit.f(v, Vector3i(cab0 + 1, 18, z0 + 1), Vector3i(cab0 + 4, 20, z0 + 2), "air")
			MapKit.f(v, Vector3i(cab0, 19, z0), Vector3i(cab0 + 5, 19, z0 + 3), "glass")
			MapKit.f(v, Vector3i(cab0 + 2, 19, z0), Vector3i(cab0 + 3, 19, z0), "orange"); MapKit.f(v, Vector3i(cab0 + 2, 19, z0 + 3), Vector3i(cab0 + 3, 19, z0 + 3), "orange")
			MapKit.f(v, Vector3i(cab0, 21, z0), Vector3i(cab0 + 5, 21, z0 + 3), "black")
			var mid := (hood0 + hood1) / 2
			MapKit.f(v, Vector3i(mid, 19, z0 + 1), Vector3i(mid + 1, 21, z0 + 2), "metal")
			var front := x1 if east else x0
			MapKit.f(v, Vector3i(front, 17, z0 + 1), Vector3i(front, 17, z0 + 2), "lamp")
			MapKit.f(v, Vector3i(front, 15, z0), Vector3i(front, 15, z0 + 3), "yellow")
	if x0 > 3: MapKit.f(v, Vector3i(x0 - 1, 14, z0 + 1), Vector3i(x0 - 1, 14, z0 + 2), "metal")   # the coupling to the car before

## Engine shed over the two southern tracks at the east end, with an inspection pit under each.
func _shed(v: VoxelWorld) -> void:
	var x0 := SHED.position.x; var x1 := SHED.end.x - 1; var z0 := SHED.position.y; var z1 := SHED.end.y - 1
	MapKit.f(v, Vector3i(x0, 14, z0), Vector3i(x1, 20, z1), "brick")
	MapKit.f(v, Vector3i(x0 + 1, 14, z0 + 1), Vector3i(x1 - 1, 20, z1 - 1), "air")
	for z0t: int in [86, 94]:
		MapKit.f(v, Vector3i(x0, 14, z0t - 1), Vector3i(x0, 18, z0t + 4), "air")
		MapKit.f(v, Vector3i(x0 + 2, 11, z0t + 1), Vector3i(x1 - 3, 12, z0t + 2), "air")           # the pit, 2 wide, 2 deep
		MapKit.f(v, Vector3i(x0 + 2, 13, z0t + 1), Vector3i(x1 - 3, 13, z0t + 2), "air")
		MapKit.f(v, Vector3i(x0 + 2, 10, z0t + 1), Vector3i(x1 - 3, 10, z0t + 2), "stone")
	for k in 8:   # a gabled roof of metal sheets: stepped, with a row of roof lights
		var a := z0 - 1 + k; var b := z1 + 1 - k
		if a > b: break
		MapKit.f(v, Vector3i(x0 - 1, 21 + k, a), Vector3i(x1 + 1, 21 + k, b), "metal")
		if k == 5: for x in range(x0 + 3, x1 - 2, 6): MapKit.f(v, Vector3i(x, 21 + k, a), Vector3i(x + 2, 21 + k, b), "glass")
	MapKit.f(v, Vector3i(x0 - 1, 21, z0 - 1), Vector3i(x0 - 1, 28, z1 + 1), "brick"); MapKit.f(v, Vector3i(x1 + 1, 21, z0 - 1), Vector3i(x1 + 1, 28, z1 + 1), "brick")
	MapKit.windows(v, x0 + 3, z0, x1 - 3, z0, 17, 18, 4); MapKit.windows(v, x0 + 3, z1, x1 - 3, z1, 17, 18, 4)
	MapKit.f(v, Vector3i(x1, 15, 88), Vector3i(x1, 17, 95), "glass")
	for x in range(x0 + 6, x1 - 3, 8): MapKit.put(v, x, 20, 91, "lamp"); MapKit.f(v, Vector3i(x, 19, z0 + 1), Vector3i(x, 20, z0 + 1), "metal")
	MapKit.f(v, Vector3i(x0 + 2, 19, 85), Vector3i(x1 - 2, 19, 85), "yellow"); MapKit.f(v, Vector3i(x0 + 2, 19, 98), Vector3i(x1 - 2, 19, 98), "yellow")   # the crane rails
	MapKit.f(v, Vector3i(x0 + 3, 14, z0 + 1), Vector3i(x0 + 6, 15, z0 + 2), "planks"); MapKit.f(v, Vector3i(x0 + 3, 14, z1 - 2), Vector3i(x0 + 6, 15, z1 - 1), "planks")

## The signal gantry along x = 64..65: a catwalk 9 blocks above the yard on legs between the tracks, with stairs at both ends.
func _gantry(v: VoxelWorld) -> void:
	MapKit.f(v, Vector3i(63, 23, 14), Vector3i(66, 23, 113), "metal")
	MapKit.f(v, Vector3i(63, 24, 14), Vector3i(63, 24, 113), "yellow"); MapKit.f(v, Vector3i(66, 24, 14), Vector3i(66, 24, 113), "yellow")
	for z: int in LEGS: MapKit.f(v, Vector3i(64, 14, z), Vector3i(65, 22, z), "metal"); MapKit.f(v, Vector3i(63, 22, z), Vector3i(66, 22, z), "metal")
	for z0: int in LANES:
		MapKit.f(v, Vector3i(64, 20, z0 + 1), Vector3i(65, 22, z0 + 2), "black")
		MapKit.put(v, 64, 22, z0 + 1, "red"); MapKit.put(v, 65, 22, z0 + 1, "green")
	MapKit.stairs(v, 63, 14, 14, 4, 0, 1, 10, 4, "metal")
	MapKit.stairs(v, 63, 14, 14, 123, 0, -1, 10, 4, "metal")
	for z in [14, 40, 64, 90, 113]: MapKit.put(v, 63, 25, z, "lamp"); MapKit.put(v, 66, 25, z, "lamp")

func _signal_box(v: VoxelWorld, x0: int, z0: int) -> void:
	MapKit.f(v, Vector3i(x0, 14, z0), Vector3i(x0 + 6, 21, z0 + 5), "brick")
	MapKit.f(v, Vector3i(x0 + 1, 14, z0 + 1), Vector3i(x0 + 5, 21, z0 + 4), "air")
	MapKit.f(v, Vector3i(x0 + 1, 17, z0 + 1), Vector3i(x0 + 5, 17, z0 + 4), "planks")
	MapKit.f(v, Vector3i(x0 + 3, 14, z0 + 5), Vector3i(x0 + 4, 16, z0 + 5), "air")
	MapKit.f(v, Vector3i(x0 + 1, 18, z0 + 5), Vector3i(x0 + 5, 20, z0 + 5), "glass"); MapKit.f(v, Vector3i(x0 + 1, 18, z0), Vector3i(x0 + 5, 20, z0), "glass")
	MapKit.f(v, Vector3i(x0, 18, z0 + 1), Vector3i(x0, 20, z0 + 4), "glass"); MapKit.f(v, Vector3i(x0 + 6, 18, z0 + 1), Vector3i(x0 + 6, 20, z0 + 4), "glass")
	MapKit.f(v, Vector3i(x0 - 1, 22, z0 - 1), Vector3i(x0 + 7, 22, z0 + 6), "black")
	MapKit.f(v, Vector3i(x0 + 1, 18, z0 + 1), Vector3i(x0 + 5, 18, z0 + 1), "metal")         # the lever frame
	for k in range(1, 6): MapKit.put(v, x0 + k, 19, z0 + 1, "red" if k % 2 else "yellow")
	MapKit.put(v, x0 + 3, 21, z0 + 3, "lamp"); MapKit.put(v, x0 + 3, 16, z0 + 3, "lamp")
	# a stair up the east side to a doorway in the first floor
	MapKit.stairs(v, x0 + 7, 14, 14, z0 + 8, 0, -1, 4, 2, "planks")
	MapKit.f(v, Vector3i(x0 + 7, 14, z0 + 3), Vector3i(x0 + 8, 17, z0 + 4), "planks")
	MapKit.f(v, Vector3i(x0 + 6, 18, z0 + 3), Vector3i(x0 + 6, 19, z0 + 4), "air")

func _water_tower(v: VoxelWorld, cx: int, cz: int) -> void:
	for p: Vector2i in [Vector2i(-3, -3), Vector2i(3, -3), Vector2i(-3, 3), Vector2i(3, 3)]: MapKit.f(v, Vector3i(cx + p.x, 14, cz + p.y), Vector3i(cx + p.x, 29, cz + p.y), "metal")
	for y in [19, 24]: MapKit.f(v, Vector3i(cx - 3, y, cz - 3), Vector3i(cx + 3, y, cz - 3), "metal"); MapKit.f(v, Vector3i(cx - 3, y, cz + 3), Vector3i(cx + 3, y, cz + 3), "metal")
	MapKit.disc(v, cx, cz, 4.6, 30, 30, "metal")
	MapKit.disc(v, cx, cz, 4.4, 31, 36, "brick")
	MapKit.disc(v, cx, cz, 4.5, 33, 33, "white")
	MapKit.disc(v, cx, cz, 4.2, 37, 37, "metal"); MapKit.disc(v, cx, cz, 3.0, 38, 38, "metal"); MapKit.disc(v, cx, cz, 1.6, 39, 39, "metal")
	MapKit.put(v, cx, 40, cz, "lamp")
	MapKit.f(v, Vector3i(cx + 5, 14, cz), Vector3i(cx + 5, 31, cz), "yellow")     # a ladder spine

## A long platform shelter on the south side of the avenue.
func _shelter(v: VoxelWorld) -> void:
	MapKit.f(v, Vector3i(34, 14, 80), Vector3i(92, 14, 82), "concrete")
	MapKit.f(v, Vector3i(34, 14, 80), Vector3i(92, 14, 80), "yellow")
	for x in range(36, 92, 8): MapKit.f(v, Vector3i(x, 15, 82), Vector3i(x, 19, 82), "metal")
	MapKit.f(v, Vector3i(34, 20, 80), Vector3i(92, 20, 83), "planks")
	MapKit.f(v, Vector3i(34, 21, 80), Vector3i(92, 21, 83), "black")
	for x in range(40, 92, 12): MapKit.put(v, x, 19, 81, "lamp")

func build_decor(parent: Node3D) -> void:
	for d: Array in [["space_lights", 12.0, 50.0, 0.0], ["space_lights", 116.0, 50.0, PI], ["space_lights", 12.0, 78.0, 0.0], ["space_lights", 116.0, 78.0, PI],
			["city_dumpster", 40.0, 78.0, 0.3], ["dungeon_crates_stacked", 56.0, 54.0, 0.2], ["dungeon_crates_stacked", 72.0, 74.0, 1.2], ["proto_pallet_large", 80.0, 53.0, 0.1], ["proto_pallet_large", 46.0, 74.0, 0.0],
			["city_trafficlight_b", 55.0, 50.0, PI], ["city_trafficlight_b", 73.0, 77.0, 0.0], ["city_firehydrant", 30.0, 77.0, 0.0], ["city_firehydrant", 96.0, 50.0, 0.0], ["city_streetlight", 20.0, 49.0, 0.0],
			["city_streetlight", 108.0, 78.0, PI], ["proto_barrel_a", 50.0, 56.0, 0.0], ["proto_barrel_b", 51.0, 56.6, 0.0], ["proto_barrel_c", 50.4, 57.6, 0.0], ["dungeon_barrel_large", 84.0, 74.0, 0.0]]:
		MapKit.decor(parent, d[0], d[1], G, d[2], d[3])

func initial_props() -> Array:
	var out := []
	for i in 6: out.append({"id": "kitchen_crate", "xf": MapUtil.prop_xf("kitchen_crate", Vector3(60.0 + (i % 3) * 1.3, G + (i / 3) * 0.48, 70.0), 0.1 * i), "frozen": false})
	for i in 4: out.append({"id": "proto_barrel_a", "xf": MapUtil.prop_xf("proto_barrel_a", Vector3(70.0 + i * 0.9, G, 56.0), 0.0), "frozen": false})
	out.append({"id": "proto_pallet_small_decorated_b", "xf": MapUtil.prop_xf("proto_pallet_small_decorated_b", Vector3(88.0, G, 70.0), 0.4), "frozen": false})
	return out

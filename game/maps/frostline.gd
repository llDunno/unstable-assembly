extends MapDef
## Frostline: a mountain lodge in the snow. A bowl of fresh snow ringed by cliffs, a big log lodge on a flat terrace with
## a courtyard in front of it, four cabins, a frozen lake and a ski lift on the west side, with pines everywhere.
## Built for Hide and Seek, Barricade (the Beacon stands in the courtyard; the gates are the four valley mouths),
## King of the Hill, Turncoat and Brawl. The terrain is a pure function of constants so clients can rebuild decor.

const PLAT := Rect2i(38, 28, 52, 70)    ## the terrace under the lodge and its courtyard: flat at y = 20
const FLAT := 20
const LAKE := Vector2(98, 100)
const LAKE_Y := 16
const LODGE := Rect2i(49, 32, 30, 18)   ## x 49..78, z 32..49; the front (south) wall is z = 49
const CABINS: Array[Vector2i] = [Vector2i(28, 52), Vector2i(28, 94), Vector2i(100, 26), Vector2i(104, 40)]
const LIFT_X := 18
const LIFT_Z: Array[int] = [106, 94, 82, 70, 58, 46]
const FIXED_SEED := 3141

static var _n1: FastNoiseLite
static var _n2: FastNoiseLite

static func _noise() -> void:
	if _n1 != null: return
	_n1 = FastNoiseLite.new(); _n1.seed = 21; _n1.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n1.frequency = 0.022; _n1.fractal_type = FastNoiseLite.FRACTAL_FBM; _n1.fractal_octaves = 3
	_n2 = FastNoiseLite.new(); _n2.seed = 55; _n2.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH; _n2.frequency = 0.05

## The standing height at a column: the valley, the flat terrace, the lake basin and the cliff rim.
static func ground(x: int, z: int) -> int:
	_noise()
	var h := 20.0 + _n1.get_noise_2d(x, z) * 8.0
	var dx := maxf(maxf(PLAT.position.x - x, x - (PLAT.end.x - 1)), 0.0)
	var dz := maxf(maxf(PLAT.position.y - z, z - (PLAT.end.y - 1)), 0.0)
	h = lerpf(float(FLAT), h, smoothstep(0.0, 12.0, Vector2(dx, dz).length()))
	h = lerpf(float(LAKE_Y), h, smoothstep(13.0, 22.0, Vector2(x, z).distance_to(LAKE)))
	var d := minf(minf(x, z), minf(127 - x, 127 - z)) + _n2.get_noise_2d(x, z) * 5.0
	if d < 9.0: h = 38.0 + _n2.get_noise_2d(x * 2.0, z * 2.0) * 2.0
	return roundi(h)

func title() -> String: return "Frostline"
func cold() -> bool: return true
func description() -> String: return "A log lodge, four cabins, a frozen lake and a ski lift in a bowl of snow. Hide, hold the hill or defend the courtyard."
func modes() -> Array: return ["hideseek", "barricade", "koth", "traitor", "brawl", "sandbox"]
func sky() -> Dictionary:
	return LightLook.of("clear_day", {"sun_deg": Vector3(-52, 40, 0), "fog_begin": 80.0, "mist": 0.003, "style": "grass", "scatter": "trees", "sea": -1000.0, "far_y": 26.0, "hills": 46.0,
		"far_a": Color(0.9, 0.93, 0.97), "far_b": Color(0.7, 0.78, 0.88)})

func _ground(x: int, z: int) -> int: return ground(x, z)
func surface_y(x: float, z: float) -> float: return float(ground(clampi(int(x), 0, 127), clampi(int(z), 0, 127)))

func spawns(team: int) -> Array:
	match team:
		1: return MapUtil.ring(Vector3(64, 0, 62), 5.0, 10, _ground)
		2: return MapUtil.ring(Vector3(64, 0, 86), 5.0, 10, _ground)
		_: return MapUtil.ring(Vector3(64, 0, 74), 8.0, 14, _ground)

func points(tag: String) -> Array:
	var out := []
	match tag:
		"pickups":
			for p: Vector2 in [Vector2(46, 60), Vector2(82, 60), Vector2(46, 88), Vector2(82, 88), Vector2(64, 56), Vector2(64, 94), Vector2(98, 80), Vector2(28, 62), Vector2(98, 60), Vector2(40, 104)]:
				out.append(Vector3(p.x, ground(int(p.x), int(p.y)) + 0.5, p.y))
		"drone_spawns": for p: Vector2 in [Vector2(40, 40), Vector2(88, 40), Vector2(40, 90), Vector2(88, 90), Vector2(64, 64)]: out.append(Vector3(p.x, ground(int(p.x), int(p.y)) + 14.0, p.y))
		"vehicles": for p: Vector2 in [Vector2(52, 72), Vector2(76, 72), Vector2(52, 84), Vector2(76, 84)]: out.append(Vector3(p.x, FLAT + 1.0, p.y))
		"beacon": out.append(Vector3(64, FLAT, 74))
		"gates": for p: Vector2 in [Vector2(20, 64), Vector2(108, 54), Vector2(66, 20), Vector2(70, 110)]: out.append(Vector3(p.x, ground(int(p.x), int(p.y)), p.y))
	return out

# --- blocks -----------------------------------------------------------------------------------------
func generate(v: VoxelWorld, _seed: int) -> void:
	var snow := MapKit.b("snow"); var dirt := MapKit.b("dirt"); var stone := MapKit.b("stone"); var ice := MapKit.b("ice"); var blue := MapKit.b("blue")
	for z in 128:
		for x in 128:
			var h := ground(x, z)
			var hmin := h
			for o: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
				var nx := x + o.x; var nz := z + o.y
				if nx >= 0 and nx < 128 and nz >= 0 and nz < 128: hmin = mini(hmin, ground(nx, nz))
			v.gen_set(Vector3i(x, 0, z), MapKit.b("bedrock"))
			v.gen_fill(Vector3i(x, 1, z), Vector3i(x, h - 4, z), stone)
			for y in range(h - 3, h):
				var id := snow if y == h - 1 else (stone if y > hmin else (snow if y == h - 2 else dirt))
				v.gen_set(Vector3i(x, y, z), id)
			if h == LAKE_Y and Vector2(x, z).distance_to(LAKE) < 13.0:
				v.gen_set(Vector3i(x, h - 1, z), ice); v.gen_set(Vector3i(x, h - 2, z), blue); v.gen_set(Vector3i(x, h - 3, z), blue)
	_path(v, Vector2i(64, 52), Vector2i(64, 100)); _path(v, Vector2i(64, 76), Vector2i(32, 59)); _path(v, Vector2i(64, 76), Vector2i(32, 101))
	_path(v, Vector2i(64, 76), Vector2i(104, 33)); _path(v, Vector2i(64, 76), Vector2i(108, 47)); _path(v, Vector2i(64, 82), Vector2i(98, 90))
	_lodge(v)
	for c: Vector2i in CABINS: _cabin(v, c.x, c.y)
	_lift(v)
	_courtyard(v)
	_forest(v)

func _path(v: VoxelWorld, a: Vector2i, b: Vector2i) -> void:
	var n := maxi(absi(b.x - a.x), absi(b.y - a.y))
	for i in n + 1:
		var p := Vector2(a).lerp(Vector2(b), float(i) / n)
		for o: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)]:
			var x := int(p.x) + o.x; var z := int(p.y) + o.y
			var h := ground(x, z)
			if h <= LAKE_Y and Vector2(x, z).distance_to(LAKE) < 14.0: continue
			v.gen_set(Vector3i(x, h - 1, z), MapKit.b("dirt"))

## The lodge: a hall in the middle with a kitchen wing on the west and a bunk room on the east, a covered porch on the south.
func _lodge(v: VoxelWorld) -> void:
	var x0 := LODGE.position.x; var x1 := LODGE.end.x - 1; var z0 := LODGE.position.y; var z1 := LODGE.end.y - 1
	MapKit.f(v, Vector3i(x0, 19, z0), Vector3i(x1, 19, z1 + 4), "planks")                                  # floor and porch
	MapKit.f(v, Vector3i(x0, 20, z0), Vector3i(x1, 25, z1), "log")
	MapKit.f(v, Vector3i(x0 + 1, 20, z0 + 1), Vector3i(x1 - 1, 25, z1 - 1), "air")
	MapKit.f(v, Vector3i(x0, 20, z0), Vector3i(x1, 20, z1), "cobble")
	MapKit.f(v, Vector3i(x0 + 1, 20, z0 + 1), Vector3i(x1 - 1, 20, z1 - 1), "air")
	MapKit.f(v, Vector3i(x0, 26, z0), Vector3i(x1, 26, z1), "planks")                                       # ceiling
	for x in range(x0 + 2, x1, 4): MapKit.f(v, Vector3i(x, 25, z0 + 1), Vector3i(x, 25, z1 - 1), "log")   # beams
	for x in range(x0 + 2, x1 - 3, 5):                                                                      # tall windows on the south wall
		if x < 60 or x > 66: MapKit.f(v, Vector3i(x, 21, z1), Vector3i(x + 2, 24, z1), "glass")
	for x in range(x0 + 3, x1 - 3, 6): MapKit.f(v, Vector3i(x, 22, z0), Vector3i(x + 1, 24, z0), "glass")
	MapKit.f(v, Vector3i(61, 20, z1), Vector3i(65, 24, z1), "air")                                          # the double door
	MapKit.f(v, Vector3i(60, 20, z1), Vector3i(60, 25, z1), "planks"); MapKit.f(v, Vector3i(66, 20, z1), Vector3i(66, 25, z1), "planks"); MapKit.f(v, Vector3i(60, 25, z1), Vector3i(66, 25, z1), "planks")
	MapKit.f(v, Vector3i(x0, 20, 40), Vector3i(x0, 23, 42), "air"); MapKit.f(v, Vector3i(x1, 20, 40), Vector3i(x1, 23, 42), "air")   # side doors
	# partitions: west wing x 50..56, east wing x 71..77, each with a doorway into the hall
	for px in [57, 70]:
		MapKit.f(v, Vector3i(px, 20, z0 + 1), Vector3i(px, 25, z1 - 1), "log")
		MapKit.f(v, Vector3i(px, 20, 38), Vector3i(px, 23, 41), "air")
	MapKit.f(v, Vector3i(50, 20, 41), Vector3i(56, 25, 41), "planks"); MapKit.f(v, Vector3i(51, 20, 41), Vector3i(52, 23, 41), "air")   # a cross wall: kitchen and pantry
	MapKit.f(v, Vector3i(71, 20, 41), Vector3i(77, 25, 41), "planks"); MapKit.f(v, Vector3i(75, 20, 41), Vector3i(76, 23, 41), "air")
	# the big fireplace on the north wall of the hall
	MapKit.f(v, Vector3i(61, 20, z0 + 1), Vector3i(66, 26, z0 + 2), "cobble")
	MapKit.f(v, Vector3i(62, 20, z0 + 1), Vector3i(65, 23, z0 + 2), "air")
	MapKit.f(v, Vector3i(63, 20, z0 + 1), Vector3i(64, 20, z0 + 1), "lamp")
	MapKit.f(v, Vector3i(62, 24, z0 + 1), Vector3i(65, 24, z0 + 2), "cobble")
	for px: int in [54, 74]: MapKit.put(v, px, 25, 44, "lamp")
	for px: int in [60, 68]: MapKit.put(v, px, 25, 38, "lamp"); MapKit.put(v, px, 25, 46, "lamp")
	# the porch: posts, a roof and steps down to the courtyard
	for x in range(x0 + 1, x1, 7): MapKit.f(v, Vector3i(x, 20, z1 + 4), Vector3i(x, 24, z1 + 4), "log")
	MapKit.f(v, Vector3i(x0, 25, z1 + 1), Vector3i(x1, 25, z1 + 4), "planks")
	MapKit.f(v, Vector3i(x0, 26, z1 + 1), Vector3i(x1, 26, z1 + 4), "snow")
	for x in range(x0 + 1, x1, 7): MapKit.put(v, x, 24, z1 + 3, "lamp")
	MapKit.f(v, Vector3i(60, 19, z1 + 5), Vector3i(66, 19, z1 + 5), "planks")
	# the roof: a stepped gable, snow on the slopes and a log edge on every step
	var zlo := z0 - 1; var zhi := z1 + 1
	for k in 9:
		var a := zlo + k; var b := zhi - k
		if a > b: break
		var trim := "log" if k % 2 == 1 else "snow"
		MapKit.f(v, Vector3i(x0 - 1, 27 + k, a), Vector3i(x1 + 1, 27 + k, b), "snow")
		MapKit.f(v, Vector3i(x0 - 1, 27 + k, a), Vector3i(x1 + 1, 27 + k, a), trim); MapKit.f(v, Vector3i(x0 - 1, 27 + k, b), Vector3i(x1 + 1, 27 + k, b), trim)
	MapKit.f(v, Vector3i(x0 - 1, 27, zlo), Vector3i(x0 - 1, 35, zhi), "planks"); MapKit.f(v, Vector3i(x1 + 1, 27, zlo), Vector3i(x1 + 1, 35, zhi), "planks")
	MapKit.f(v, Vector3i(62, 27, z0 + 1), Vector3i(65, 38, z0 + 3), "cobble")                                  # the chimney stands through the roof
	MapKit.f(v, Vector3i(63, 39, z0 + 2), Vector3i(64, 39, z0 + 2), "lamp")

## Four cabins of 9 x 7: foundation to the highest ground under them, log walls, a snow roof, a stone chimney.
func _cabin(v: VoxelWorld, x0: int, z0: int) -> void:
	var x1 := x0 + 8; var z1 := z0 + 6
	var fy := 0
	for z in range(z0, z1 + 1): for x in range(x0, x1 + 1): fy = maxi(fy, ground(x, z))
	for z in range(z0 - 1, z1 + 2): for x in range(x0 - 1, x1 + 2):
		var h := ground(x, z)
		if h < fy: MapKit.f(v, Vector3i(x, h - 1, z), Vector3i(x, fy - 1, z), "cobble")
		MapKit.f(v, Vector3i(x, fy, z), Vector3i(x, fy + 8, z), "air")
	MapKit.f(v, Vector3i(x0, fy - 1, z0), Vector3i(x1, fy - 1, z1), "planks")
	MapKit.f(v, Vector3i(x0, fy, z0), Vector3i(x1, fy + 3, z1), "log")
	MapKit.f(v, Vector3i(x0 + 1, fy, z0 + 1), Vector3i(x1 - 1, fy + 3, z1 - 1), "air")
	MapKit.f(v, Vector3i(x0, fy, z0), Vector3i(x1, fy, z1), "cobble")
	MapKit.f(v, Vector3i(x0 + 1, fy, z0 + 1), Vector3i(x1 - 1, fy, z1 - 1), "air")
	MapKit.f(v, Vector3i(x0 + 4, fy, z1), Vector3i(x0 + 5, fy + 2, z1), "air")                              # the door, south
	MapKit.f(v, Vector3i(x0 + 1, fy + 1, z1), Vector3i(x0 + 2, fy + 2, z1), "glass"); MapKit.f(v, Vector3i(x1 - 2, fy + 1, z1), Vector3i(x1 - 1, fy + 2, z1), "glass")
	MapKit.f(v, Vector3i(x0, fy + 1, z0 + 2), Vector3i(x0, fy + 2, z0 + 3), "glass"); MapKit.f(v, Vector3i(x1, fy + 1, z0 + 2), Vector3i(x1, fy + 2, z0 + 3), "glass")
	MapKit.f(v, Vector3i(x0 + 3, fy + 1, z0), Vector3i(x0 + 5, fy + 2, z0), "glass")
	for k in 5:
		var a := z0 - 1 + k; var b := z1 + 1 - k
		if a > b: break
		var trim := "log" if k % 2 == 1 else "snow"
		MapKit.f(v, Vector3i(x0 - 1, fy + 4 + k, a), Vector3i(x1 + 1, fy + 4 + k, b), "snow")
		MapKit.f(v, Vector3i(x0 - 1, fy + 4 + k, a), Vector3i(x1 + 1, fy + 4 + k, a), trim); MapKit.f(v, Vector3i(x0 - 1, fy + 4 + k, b), Vector3i(x1 + 1, fy + 4 + k, b), trim)
	MapKit.f(v, Vector3i(x0 - 1, fy + 4, z0 - 1), Vector3i(x0 - 1, fy + 8, z1 + 1), "planks"); MapKit.f(v, Vector3i(x1 + 1, fy + 4, z0 - 1), Vector3i(x1 + 1, fy + 8, z1 + 1), "planks")
	MapKit.f(v, Vector3i(x1 - 2, fy, z0 + 1), Vector3i(x1 - 1, fy + 8, z0 + 2), "cobble")                  # chimney in the north-east corner
	MapKit.f(v, Vector3i(x1 - 2, fy, z0 + 1), Vector3i(x1 - 2, fy, z0 + 1), "lamp")
	MapKit.f(v, Vector3i(x0 + 3, fy + 2, z1 + 1), Vector3i(x0 + 3, fy + 2, z1 + 1), "lamp"); MapKit.f(v, Vector3i(x0 + 6, fy + 2, z1 + 1), Vector3i(x0 + 6, fy + 2, z1 + 1), "lamp")
	MapKit.put(v, x0 + 4, fy + 3, z0 + 3, "lamp")

## The ski lift: pylons and a cable along the west valley, a station at each end, a few red chairs.
func _lift(v: VoxelWorld) -> void:
	var cy := 0
	for z: int in LIFT_Z: cy = maxi(cy, ground(LIFT_X, z))
	cy += 12
	for z: int in LIFT_Z:
		var h := ground(LIFT_X, z)
		MapKit.f(v, Vector3i(LIFT_X, h, z), Vector3i(LIFT_X, cy - 1, z), "metal")
		MapKit.f(v, Vector3i(LIFT_X - 2, cy - 1, z), Vector3i(LIFT_X + 2, cy - 1, z), "metal")
		MapKit.put(v, LIFT_X - 2, cy, z, "yellow"); MapKit.put(v, LIFT_X + 2, cy, z, "yellow")
	var z_lo: int = LIFT_Z[LIFT_Z.size() - 1]; var z_hi: int = LIFT_Z[0]
	MapKit.f(v, Vector3i(LIFT_X - 2, cy, z_lo), Vector3i(LIFT_X - 2, cy, z_hi), "black")
	MapKit.f(v, Vector3i(LIFT_X + 2, cy, z_lo), Vector3i(LIFT_X + 2, cy, z_hi), "black")
	for z in range(z_lo + 5, z_hi, 9):    # chairs hang from the cable on the up side, a few blocks apart
		MapKit.f(v, Vector3i(LIFT_X - 2, cy - 3, z), Vector3i(LIFT_X - 2, cy - 1, z), "black")
		MapKit.f(v, Vector3i(LIFT_X - 2, cy - 4, z), Vector3i(LIFT_X - 2, cy - 4, z + 1), "red")
		MapKit.put(v, LIFT_X - 2, cy - 3, z + 1, "red")
	for z: int in [110, 40]:   # a station at each end
		var h := ground(LIFT_X, z)
		MapKit.f(v, Vector3i(LIFT_X - 3, h, z), Vector3i(LIFT_X + 3, h + 3, z + 4), "log")
		MapKit.f(v, Vector3i(LIFT_X - 2, h, z + 1), Vector3i(LIFT_X + 2, h + 2, z + 3), "air")
		MapKit.f(v, Vector3i(LIFT_X - 4, h + 4, z - 1), Vector3i(LIFT_X + 4, h + 4, z + 5), "snow")
		MapKit.f(v, Vector3i(LIFT_X, h, z), Vector3i(LIFT_X, h + 3, z), "air")
		MapKit.f(v, Vector3i(LIFT_X - 3, h + 1, z + 2), Vector3i(LIFT_X - 3, h + 2, z + 2), "air")

func _courtyard(v: VoxelWorld) -> void:
	MapKit.disc(v, 64, 70, 3.0, 19, 19, "cobble")                       # the fire pit: a ring of stones around embers
	MapKit.disc(v, 64, 70, 1.6, 19, 19, "obsidian")
	MapKit.put(v, 64, 19, 70, "lamp")
	for p: Vector2i in [Vector2i(60, 66), Vector2i(68, 66), Vector2i(60, 74), Vector2i(68, 74)]: MapKit.f(v, Vector3i(p.x, 20, p.y), Vector3i(p.x + 1, 20, p.y), "log")
	for k in 12:   # a low snow wall and posts along the front of the courtyard
		var x := 42 + k * 4
		if x < 56 or x > 72: MapKit.f(v, Vector3i(x, 20, 94), Vector3i(x + 2, 20, 94), "stone"); MapKit.f(v, Vector3i(x, 21, 94), Vector3i(x + 2, 21, 94), "snow")
	MapKit.lamp_post(v, 58, 20, 54, 4); MapKit.lamp_post(v, 70, 20, 54, 4); MapKit.lamp_post(v, 56, 20, 92, 4); MapKit.lamp_post(v, 72, 20, 92, 4)

func _forest(v: VoxelWorld) -> void:
	var rng := MapUtil.rng(FIXED_SEED)
	var placed: Array[Vector2i] = []
	var keep: Array[Vector2i] = []                     # no tree on a pickup, a vehicle spot or a gate
	for tag: String in ["pickups", "vehicles", "gates"]: for p: Vector3 in points(tag): keep.append(Vector2i(int(p.x), int(p.z)))
	var tries := 0
	while placed.size() < 120 and tries < 2400:
		tries += 1
		var x := rng.randi_range(3, 124); var z := rng.randi_range(3, 124)
		var h := ground(x, z)
		var on_rim := h > 33
		if not on_rim and (_reserved(x, z) or _near(keep, x, z) or absi(ground(x + 2, z) - h) > 2 or absi(ground(x, z + 2) - h) > 2): continue
		if h <= LAKE_Y + 1: continue
		var clash := false
		for o: Vector2i in placed: if absi(o.x - x) < 5 and absi(o.y - z) < 5: clash = true; break
		if clash: continue
		placed.append(Vector2i(x, z))
		_pine(v, rng, x, h, z, rng.randi_range(8, 12))

func _near(list: Array[Vector2i], x: int, z: int) -> bool:
	for o: Vector2i in list: if absi(o.x - x) < 4 and absi(o.y - z) < 4: return true
	return false

func _reserved(x: int, z: int) -> bool:
	if Rect2i(PLAT.position.x + 2, PLAT.position.y + 2, PLAT.size.x - 4, PLAT.size.y - 4).has_point(Vector2i(x, z)): return true
	if Vector2(x, z).distance_to(LAKE) < 16.0: return true
	for c: Vector2i in CABINS: if Rect2i(c.x - 4, c.y - 4, 17, 15).has_point(Vector2i(x, z)): return true
	if absi(x - LIFT_X) < 8 and z > 36 and z < 116: return true
	return false

func _pine(v: VoxelWorld, rng: RandomNumberGenerator, x: int, y: int, z: int, h: int) -> void:
	MapKit.f(v, Vector3i(x, y, z), Vector3i(x, y + h - 1, z), "log")
	var base := y + 3
	for dy in range(0, h - 2):
		var r := clampi(int(ceil(float(h - 2 - dy) / float(h - 2) * 3.4)), 1, 3)
		if dy % 2 == 1 and r > 1: r -= 1
		var yy := base + dy
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) + absi(dz) > r + (1 if r == 3 else 0): continue
				if dx == 0 and dz == 0: continue
				var snowy := (absi(dx) == r or absi(dz) == r) and dy % 3 == 0
				v.gen_set(Vector3i(x + dx, yy, z + dz), MapKit.b("snow") if snowy and rng.randf() < 0.6 else MapKit.b("leaves"))
	MapKit.put(v, x, y + h, z, "snow")

# --- loose props and decor -----------------------------------------------------------------------------
static var _cache := {}

func _layout() -> Dictionary:
	if not _cache.is_empty(): return _cache
	var rng := MapUtil.rng(FIXED_SEED + 1)
	var props := []
	# the hall: long tables with benches, armchairs round the fire, barrels and a rug
	for i in 3:
		var z := 40.5 + i * 3.0
		props.append(["dungeon_table_long_tablecloth" if i != 1 else "dungeon_table_long", Vector3(66.0, FLAT, z), PI / 2])
		props.append(["halloween_bench", Vector3(63.2, FLAT, z), PI / 2]); props.append(["halloween_bench", Vector3(68.8, FLAT, z), -PI / 2])
	props.append(["dungeon_table_long_decorated_a", Vector3(60.0, FLAT, 45.0), 0.0])
	for p: Array in [["furniture_armchair", Vector3(61.5, FLAT, 36.2), 0.0], ["furniture_armchair_pillows", Vector3(66.5, FLAT, 36.2), 0.0], ["furniture_rug_rectangle_a", Vector3(64.0, FLAT, 37.0), 0.0],
			["furniture_couch", Vector3(64.0, FLAT, 39.0), PI], ["furniture_table_low", Vector3(64.0, FLAT, 37.4), 0.0], ["dungeon_barrel_large", Vector3(59.0, FLAT, 34.0), 0.0], ["dungeon_barrel_large_decorated", Vector3(69.0, FLAT, 34.0), 0.0],
			["furniture_lamp_standing", Vector3(59.5, FLAT, 38.5), 0.0], ["halloween_candle_triple", Vector3(64.0, FLAT + 0.45, 37.4), 0.0]]:
		props.append(p)
	# the kitchen wing
	for p: Array in [["kitchen_kitchencounter_straight_a", Vector3(52.0, FLAT, 33.6), 0.0], ["kitchen_kitchencounter_sink", Vector3(54.0, FLAT, 33.6), 0.0], ["kitchen_stove_multi", Vector3(50.8, FLAT, 36.0), PI / 2],
			["kitchen_fridge_a", Vector3(55.5, FLAT, 34.0), 0.0], ["kitchen_kitchentable_a_large", Vector3(53.0, FLAT, 38.0), 0.0], ["kitchen_chair_a", Vector3(51.5, FLAT, 38.0), PI / 2], ["kitchen_chair_b", Vector3(54.5, FLAT, 38.0), -PI / 2],
			["kitchen_pot_a_stew", Vector3(53.0, FLAT + 0.9, 38.0), 0.0], ["kitchen_crate_potatoes", Vector3(51.0, FLAT, 44.0), 0.0], ["kitchen_crate_carrots", Vector3(52.5, FLAT, 44.0), 0.0],
			["kitchen_crate_onions", Vector3(54.0, FLAT, 44.0), 0.0], ["kitchen_shelf_papertowel", Vector3(55.8, FLAT, 46.0), 0.0], ["dungeon_keg", Vector3(51.0, FLAT, 47.0), 0.0], ["dungeon_keg_decorated", Vector3(52.5, FLAT, 47.2), 0.0]]:
		props.append(p)
	# the bunk room
	for i in 3:
		props.append(["furniture_bed_single_a" if i % 2 == 0 else "furniture_bed_single_b", Vector3(73.0, FLAT, 33.8 + i * 2.6), PI / 2])
		props.append(["furniture_cabinet_small", Vector3(76.4, FLAT, 33.6 + i * 2.6), -PI / 2])
	for p: Array in [["furniture_bed_double_a", Vector3(74.5, FLAT, 43.0), 0.0], ["furniture_cabinet_medium", Vector3(76.0, FLAT, 47.0), PI], ["furniture_lamp_table", Vector3(72.5, FLAT, 47.0), 0.0], ["furniture_rug_oval_a", Vector3(74.0, FLAT, 45.5), 0.0],
			["dungeon_trunk_medium_a", Vector3(72.0, FLAT, 41.8), 0.0], ["furniture_chair_a_wood", Vector3(75.5, FLAT, 45.5), 0.5]]:
		props.append(p)
	# the courtyard: stacked wood and crates, barrels, a sled, lanterns at the fire
	for i in 5: props.append(["proto_pallet_small_decorated_a" if i % 2 == 0 else "dungeon_crates_stacked", Vector3(44.0 + i * 1.8, FLAT, 90.0 + (i % 2) * 1.0), rng.randf() * TAU])
	for i in 6: props.append([["dungeon_barrel_small", "proto_barrel_a", "kitchen_crate", "dungeon_barrel_large", "city_box_a", "halloween_pumpkin_orange_small"][i], Vector3(80.0 + (i % 3) * 1.5, FLAT, 56.0 + (i / 3) * 1.6), rng.randf() * TAU])
	for i in 4: props.append(["halloween_lantern_standing", Vector3(64.0 + cos(i * PI / 2) * 3.4, FLAT, 70.0 + sin(i * PI / 2) * 3.4), 0.0])
	for p: Vector2 in [Vector2(60, 61), Vector2(68, 61), Vector2(52, 66), Vector2(76, 66), Vector2(58, 80), Vector2(70, 80)]:
		props.append(["city_bench" if int(p.x) % 2 == 0 else "halloween_bench", Vector3(p.x, FLAT, p.y), PI / 2 if p.x < 64 else -PI / 2])
	# the cabins
	for c: Vector2i in CABINS:
		var fy := 0
		for z in range(c.y, c.y + 7): for x in range(c.x, c.x + 9): fy = maxi(fy, ground(x, z))
		for p: Array in [["furniture_bed_single_a", Vector3(c.x + 1.8, fy, c.y + 1.8), 0.0], ["furniture_bed_single_b", Vector3(c.x + 3.6, fy, c.y + 1.8), 0.0], ["kitchen_stove_single", Vector3(c.x + 6.0, fy, c.y + 1.3), 0.0],
				["kitchen_table_round_a_small", Vector3(c.x + 3.0, fy, c.y + 4.3), 0.0], ["kitchen_chair_stool", Vector3(c.x + 1.8, fy, c.y + 4.3), 0.0], ["kitchen_chair_stool", Vector3(c.x + 4.3, fy, c.y + 4.5), 0.0],
				["furniture_lamp_table", Vector3(c.x + 5.0, fy, c.y + 1.2), 0.0], ["dungeon_barrel_small", Vector3(c.x + 7.2, fy, c.y + 4.6), 0.0], ["furniture_cabinet_small_decorated", Vector3(c.x + 7.3, fy, c.y + 2.8), -PI / 2],
				["dungeon_crates_stacked", Vector3(c.x + 7.0, fy, c.y + 5.4), 0.4], ["kitchen_crate", Vector3(c.x + 10.5, ground(c.x + 10, c.y + 5), c.y + 5.5), 0.3], ["proto_barrel_b", Vector3(c.x - 1.5, ground(c.x - 2, c.y + 5), c.y + 6.0), 0.0]]:
			props.append(p)
	# a few things on the ice and by the shore
	for p: Vector2 in [Vector2(96, 100), Vector2(101, 96), Vector2(92, 94), Vector2(104, 104)]: props.append([["proto_barrel_a", "kitchen_crate", "halloween_pumpkin_orange", "city_box_b"][int(p.x) % 4], Vector3(p.x, LAKE_Y, p.y), rng.randf() * TAU])
	var decor := []
	decor.append(["city_bench", Vector3(92, ground(92, 86), 86), PI]); decor.append(["city_bench", Vector3(108, ground(108, 88), 88), PI])
	for p: Vector2 in [Vector2(58, 54), Vector2(70, 54)]: decor.append(["halloween_lantern_standing", Vector3(p.x, FLAT + 0.0, p.y), 0.0])
	for k in 8: decor.append(["halloween_fence", Vector3(40.0 + k * 3.0, FLAT, 96.5), 0.0] if (40.0 + k * 3.0) < 58.0 or (40.0 + k * 3.0) > 70.0 else ["halloween_fence_gate", Vector3(64.0, FLAT, 96.5), 0.0])
	_cache = {"props": props, "decor": decor}
	return _cache

func build_decor(parent: Node3D) -> void:
	for d: Array in _layout().decor: MapUtil.add_decor(parent, d[0], d[1], d[2])

func initial_props() -> Array:
	var out := []
	for p: Array in _layout().props: out.append({"id": p[0], "xf": MapUtil.prop_xf(p[0], p[1], p[2]), "frozen": false})
	return out

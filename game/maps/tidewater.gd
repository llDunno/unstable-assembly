extends MapDef
## Team P2. Tidewater: a drowned valley made for the flood mode. Four stone boatyards (orange, blue, green, purple) stand on a
## dry basin floor around a rocky island with a lighthouse. Cliffs rise on every side, so when the sea climbs (flood/sea_level.gd)
## the rafts built on the boatyards lift off, cross the ruined village and meet around the island. The valley floor is at y 7,
## the boatyards at y 8, the cliffs reach y 40, the lighthouse y 47. The map has no water of its own.
const C := Vector2(63.5, 63.5)
const PAD_R := 27.0                 ## distance of a boatyard centre from the middle
const PAD_HALF := 6                 ## a boatyard is 13 x 13 blocks
const FLOOR := 7
const PAD_Y := 8
const ISLAND_R := 17.0
const RIM_FROM := 37.0
const COLORS := ["orange", "blue", "green", "purple"]
static var _noise: FastNoiseLite

static func pad_center(i: int) -> Vector2:
	var a := TAU * float(i) / 4.0
	return C + Vector2(cos(a), sin(a)) * PAD_R

static func _n(x: float, z: float) -> float:
	if _noise == null:
		_noise = FastNoiseLite.new(); _noise.seed = 31; _noise.frequency = 0.045
		_noise.fractal_type = FastNoiseLite.FRACTAL_FBM; _noise.fractal_octaves = 3
	return _noise.get_noise_2d(x, z)

## Height of the top solid block + 1 (you stand at this y).
static func ground(x: int, z: int) -> int:
	var p := Vector2(x, z)
	var d := p.distance_to(C)
	var h := float(FLOOR) + _n(x, z) * 2.2
	# the island: a cone with a flat shoulder, then the summit
	h = maxf(h, lerpf(30.0, float(FLOOR), smoothstep(5.0, ISLAND_R, d)) + _n(x * 2.3, z * 2.3) * 1.5)
	# the cliffs: steep, terraced, noisy
	var rim := smoothstep(RIM_FROM, RIM_FROM + 22.0, d + _n(x * 1.7, z * 1.7) * 5.0)
	h = lerpf(h, 41.0, rim)
	for i in 4:   # the boatyards are level
		var q := pad_center(i)
		var dd := maxf(absf(p.x - q.x), absf(p.y - q.y))
		h = lerpf(h, float(PAD_Y), smoothstep(PAD_HALF + 5.0, PAD_HALF + 1.0, dd))
	return clampi(roundi(h), 3, 44)

func title() -> String: return "Tidewater"
func description() -> String: return "A dry valley with four boatyards around a lighthouse island. Build a raft, then ride the rising sea and sink the others."
func modes() -> Array: return ["flood", "sandbox"]
func sky() -> Dictionary:
	return LightLook.of("clear_day", {"sun_deg": Vector3(-52, 140, 0), "fog_begin": 90.0, "mist": 0.003, "style": "grass", "scatter": "trees", "far_y": 30.0, "hills": 22.0,
		"far_a": Color(0.3, 0.38, 0.3), "far_b": Color(0.2, 0.27, 0.25)})

func _ground(x: int, z: int) -> int: return ground(x, z)
func surface_y(x: float, z: float) -> float: return float(ground(int(x), int(z)))

func spawns(_team: int) -> Array:
	var out := []
	for i in 4:
		var q := pad_center(i)
		out.append(MapUtil.face(Vector3(q.x, PAD_Y, q.y), Vector3(C.x, PAD_Y, C.y)))
	return out

func points(tag: String) -> Array:
	var out := []
	match tag:
		"rafts": for i in 4: out.append(Vector3(pad_center(i).x, PAD_Y, pad_center(i).y))
		"drone_spawns":
			for i in 4:
				var a := TAU * (float(i) + 0.5) / 4.0
				out.append(Vector3(C.x + cos(a) * 44.0, 38.0, C.y + sin(a) * 44.0))
		"pickups":
			for i in 4:
				var q := pad_center(i); var o := (q - C).normalized(); var sd := Vector2(-o.y, o.x)
				for k: float in [-4.0, 4.0]: out.append(Vector3(q.x + sd.x * k - o.x * 2.0, PAD_Y + 0.5, q.y + sd.y * k - o.y * 2.0))
		"vehicles":
			for i in 4:
				var q := pad_center(i); out.append(Vector3(q.x, PAD_Y + 1.0, q.y))
		"lighthouse": out.append(Vector3(C.x, 30.0, C.y))
	return out

func board_spot() -> Vector3:
	return Vector3(C.x + 6.5, float(ground(int(C.x) + 6, int(C.y))), C.y)   # on the island: dry to the last stage, but the storm strikes dry ground from stage 5 (flood_mode.gd)

func generate(v: VoxelWorld, seed_value: int) -> void:
	var stone := MapUtil.b("stone"); var cobble := MapUtil.b("cobble"); var grass := MapUtil.b("grass"); var dirt := MapUtil.b("dirt")
	var sand := MapUtil.b("sand"); var gravel := MapUtil.b("gravel"); var bedrock := MapUtil.b("bedrock")
	for z in 128:
		for x in 128:
			var h := ground(x, z)
			var d := Vector2(x, z).distance_to(C)
			v.gen_set(Vector3i(x, 0, z), bedrock)
			v.gen_fill(Vector3i(x, 1, z), Vector3i(x, h - 4, z), stone)
			var wall := h > 12 and d > 22.0
			for y in range(maxi(1, h - 3), h):
				var top := y == h - 1
				var id := stone
				var k := _n(x * 3.1 + y * 1.7, z * 3.1 - y * 1.3)
				if h <= FLOOR + 1: id = gravel if k > 0.1 else sand
				elif wall:
					id = cobble if (y % 6 == 0 or k > 0.3) else (dirt if k < -0.3 else stone)
					if top and _cliff_slope(x, z) <= 1 and h < 41: id = grass
					elif top and k < 0.0: id = dirt
				elif top: id = grass
				else: id = dirt
				v.gen_set(Vector3i(x, y, z), id)
	var rng := MapUtil.rng(seed_value + 5)
	for i in 4: _boatyard(v, i)
	_lighthouse(v)
	_ruins(v, rng)
	for k in 70:   # trees along the cliff tops
		var a := rng.randf() * TAU
		var r := rng.randf_range(56.0, 64.0)
		var x := int(C.x + cos(a) * r); var z := int(C.y + sin(a) * r)
		if x < 3 or z < 3 or x > 124 or z > 124: continue
		var h := ground(x, z)
		if h >= 38: MapUtil.tree(v, rng, x, h, z)

func _cliff_slope(x: int, z: int) -> int:
	return absi(ground(x + 1, z) - ground(x - 1, z)) + absi(ground(x, z + 1) - ground(x, z - 1)) - 2

func _boatyard(v: VoxelWorld, i: int) -> void:
	var q := Vector2i(int(roundf(pad_center(i).x)), int(roundf(pad_center(i).y)))
	var col: String = COLORS[i]
	MapKit.f(v, Vector3i(q.x - PAD_HALF, PAD_Y - 3, q.y - PAD_HALF), Vector3i(q.x + PAD_HALF, PAD_Y - 1, q.y + PAD_HALF), "concrete")
	MapKit.f(v, Vector3i(q.x - PAD_HALF, PAD_Y - 1, q.y - PAD_HALF), Vector3i(q.x + PAD_HALF, PAD_Y - 1, q.y + PAD_HALF), "stone")
	for k in range(-PAD_HALF, PAD_HALF + 1):   # a coloured border and planks inside
		for e: Vector2i in [Vector2i(k, -PAD_HALF), Vector2i(k, PAD_HALF), Vector2i(-PAD_HALF, k), Vector2i(PAD_HALF, k)]: MapKit.put(v, q.x + e.x, PAD_Y - 1, q.y + e.y, col)
	for x in range(-PAD_HALF + 1, PAD_HALF): for z in range(-PAD_HALF + 1, PAD_HALF): if (x + z) % 2 == 0: MapKit.put(v, q.x + x, PAD_Y - 1, q.y + z, "planks")
	for c: Vector2i in [Vector2i(-PAD_HALF, -PAD_HALF), Vector2i(PAD_HALF, -PAD_HALF), Vector2i(-PAD_HALF, PAD_HALF), Vector2i(PAD_HALF, PAD_HALF)]:
		MapKit.f(v, Vector3i(q.x + c.x, PAD_Y, q.y + c.y), Vector3i(q.x + c.x, PAD_Y + 3, q.y + c.y), "log"); MapKit.put(v, q.x + c.x, PAD_Y + 4, q.y + c.y, "lamp")
	# a back wall of the boathouse towards the cliffs, with the crew's colour on top
	var out := Vector2(q) - C
	var back := Vector2i(signi(roundi(out.x / 8.0)), signi(roundi(out.y / 8.0)))
	if back.x != 0: MapKit.f(v, Vector3i(q.x + back.x * (PAD_HALF + 1), PAD_Y, q.y - PAD_HALF), Vector3i(q.x + back.x * (PAD_HALF + 1), PAD_Y + 4, q.y + PAD_HALF), "planks")
	if back.y != 0: MapKit.f(v, Vector3i(q.x - PAD_HALF, PAD_Y, q.y + back.y * (PAD_HALF + 1)), Vector3i(q.x + PAD_HALF, PAD_Y + 4, q.y + back.y * (PAD_HALF + 1)), "planks")
	if back.x != 0: MapKit.f(v, Vector3i(q.x + back.x * (PAD_HALF + 1), PAD_Y + 5, q.y - PAD_HALF), Vector3i(q.x + back.x * (PAD_HALF + 1), PAD_Y + 5, q.y + PAD_HALF), col)
	if back.y != 0: MapKit.f(v, Vector3i(q.x - PAD_HALF, PAD_Y + 5, q.y + back.y * (PAD_HALF + 1)), Vector3i(q.x + PAD_HALF, PAD_Y + 5, q.y + back.y * (PAD_HALF + 1)), col)

func _lighthouse(v: VoxelWorld) -> void:
	var cx := int(C.x); var cz := int(C.y)
	var top := 31
	MapKit.disc(v, cx, cz, 6.5, top - 4, top - 1, "cobble")
	MapKit.disc(v, cx, cz, 5.5, top, top, "stone")
	for y in range(top, top + 17):
		var band := ((y - top) / 4) % 2 == 0
		MapKit.disc(v, cx, cz, 3.6, y, y, "white" if band else "red")
		MapKit.disc(v, cx, cz, 2.4, y, y, "air")
	for y in range(top, top + 16): MapKit.put(v, cx + 1, y, cz, "ladder")
	MapKit.f(v, Vector3i(cx + 3, top + 1, cz), Vector3i(cx + 4, top + 2, cz), "air")   # the door on the east side
	MapKit.disc(v, cx, cz, 5.0, top + 17, top + 17, "metal")      # the gallery
	MapKit.ring(v, cx, cz, 5.0, top + 18, top + 18, "metal")
	MapKit.disc(v, cx, cz, 3.6, top + 18, top + 20, "glass")
	MapKit.disc(v, cx, cz, 2.6, top + 18, top + 20, "air")
	MapKit.put(v, cx, top + 19, cz, "lamp")
	MapKit.disc(v, cx, cz, 4.0, top + 21, top + 21, "red")
	MapKit.disc(v, cx, cz, 2.2, top + 22, top + 22, "red")
	MapKit.put(v, cx, top + 23, cz, "metal")
	# steps up the island from the south-west
	for i in 12: MapKit.f(v, Vector3i(cx - 14 + i, FLOOR, cz + 3), Vector3i(cx - 14 + i, FLOOR + i, cz + 4), "cobble")

## Broken walls and arches of a drowned village between the boatyards and the island.
func _ruins(v: VoxelWorld, rng: RandomNumberGenerator) -> void:
	for k in 22:
		var a := rng.randf() * TAU
		var r := rng.randf_range(20.0, 33.0)
		var x := int(C.x + cos(a) * r); var z := int(C.y + sin(a) * r)
		var near_pad := false
		for i in 4: if Vector2(x, z).distance_to(pad_center(i)) < 12.0: near_pad = true
		if near_pad: continue
		var along_x := rng.randf() < 0.5
		var len := rng.randi_range(4, 8)
		var hgt := rng.randi_range(2, 5)
		for s in len:
			var cx := x + (s if along_x else 0); var cz := z + (0 if along_x else s)
			var hh := hgt - (1 if rng.randf() < 0.3 else 0) - (s * 2 / len)
			if hh > 0: MapKit.f(v, Vector3i(cx, ground(cx, cz), cz), Vector3i(cx, ground(cx, cz) + hh - 1, cz), "brick" if rng.randf() < 0.7 else "cobble")
		if hgt >= 4 and len >= 6:   # an arch
			for s in [1, len - 2]: for yy in 3: MapKit.put(v, x + (s if along_x else 0), ground(x, z) + yy, z + (0 if along_x else s), "air")

func build_decor(parent: Node3D) -> void:
	MapDress.place(parent, dress())
	var rng := MapUtil.rng(7)
	for i in 4:
		var q := pad_center(i)
		var out := (q - C).normalized()
		var side := Vector2(-out.y, out.x)
		for d: Array in [["dungeon_barrel_large", 3.5, 4.5, 0.2], ["dungeon_crates_stacked", 4.5, -4.5, 0.5], ["halloween_lantern_standing", 1.0, 5.6, 0.0]]:
			var p: Vector2 = q + out * float(d[1]) + side * float(d[2])
			MapUtil.add_decor(parent, d[0], Vector3(p.x, PAD_Y, p.y), float(d[3]))
	for k in 16:   # rocks along the foot of the cliffs and on the island
		var a := rng.randf() * TAU
		var r := rng.randf_range(34.0, 40.0) if k < 11 else rng.randf_range(8.0, 15.0)
		var p := C + Vector2(cos(a), sin(a)) * r
		MapUtil.add_decor(parent, "space_rock_a" if k % 2 == 0 else "space_rock_b", Vector3(p.x, ground(int(p.x), int(p.y)) - 0.2, p.y), rng.randf() * TAU)

## The free starter materials of every boatyard: a pile of pallets, crates and barrels at the back of the yard.
func initial_props() -> Array:
	var out := []
	for i in 4:
		var q := pad_center(i)
		var out_dir := (q - C).normalized()
		var side := Vector2(-out_dir.y, out_dir.x)
		var base := q + out_dir * 2.5
		var n := 0
		for def: Array in [["proto_pallet_small", 5], ["kitchen_crate", 4], ["proto_barrel_a", 4], ["proto_primitive_beam", 2]]:
			for j in int(def[1]):
				var p := base + side * (float(n % 5) * 1.6 - 3.2) - out_dir * float(n / 5) * 1.7
				out.append({"id": def[0], "xf": MapUtil.prop_xf(def[0], Vector3(p.x, PAD_Y, p.y), float(i) * 0.3), "frozen": false})
				n += 1
	return out

## Calm dressing (maps/map_dress.gd): stepping stones from every boatyard towards the island, bollards at the landing side of the yards, shrubs and
## rocks at the foot of the cliffs. Heights come from ground(); nothing stands on a yard, on the island's steps or on the starter materials.
func dress() -> Array:
	var out := []
	var rng := MapUtil.rng(808)
	for i in 4:
		var q := pad_center(i)
		var inward := (C - q).normalized()
		var side := Vector2(-inward.y, inward.x)
		for k in 5:   # a path of flat stones, not on the yard (13 wide) and short of the island's foot
			var p := q + inward * (PAD_HALF + 3.5 + k * 2.4) + side * ((k % 2) * 1.2 - 0.6)
			out.append(["stone_path", Vector3(p.x, float(ground(int(p.x), int(p.y))), p.y), rng.randf() * TAU, 1.0])
		for s2: float in [-3.0, 3.0]:   # bollards at the landing side
			var p := q + inward * (PAD_HALF + 1.6) + side * s2
			if not _flat(p, 1.5): continue
			out.append(["bollard", Vector3(p.x, float(ground(int(p.x), int(p.y))), p.y), 0.0, 1.0, {"solid": true}])
		var out_dir := -inward
		for k in 3:   # shrubs and a rock behind the yard, towards the cliff
			var p := q + out_dir * (PAD_HALF + 5.0 + k * 1.5) + side * rng.randf_range(-9.0, 9.0)
			out.append(["shrub_" + "abc"[k], Vector3(p.x, float(ground(int(p.x), int(p.y))), p.y), rng.randf() * TAU, rng.randf_range(1.0, 1.5)])
	for k in 14:   # at the foot of the cliffs
		var a := rng.randf() * TAU
		var r := rng.randf_range(36.0, 42.0)
		var p := C + Vector2(cos(a), sin(a)) * r
		var near_pad := false
		for i in 4: if p.distance_to(pad_center(i)) < 12.0: near_pad = true
		if near_pad: continue
		if not _flat(p, 2.5): continue
		var gy := float(ground(int(p.x), int(p.y)))
		out.append(["rock_" + "abc"[k % 3], Vector3(p.x, gy - 0.15, p.y), rng.randf() * TAU, rng.randf_range(0.8, 1.6), {"solid": true, "box": 0.6}])
		out.append(["shrub_" + "abc"[(k + 1) % 3], Vector3(p.x + 2.0, float(ground(int(p.x) + 2, int(p.y))), p.y), rng.randf() * TAU, rng.randf_range(0.9, 1.3)])
	return out

## True when the ground within `r` of `p` is level (rocks and bollards stand there, so their boxes neither float nor sink).
func _flat(p: Vector2, r: float) -> bool:
	var h := ground(int(p.x), int(p.y))
	for d: Vector2 in [Vector2(r, 0), Vector2(-r, 0), Vector2(0, r), Vector2(0, -r), Vector2(r, r), Vector2(-r, -r)]:
		if ground(int(p.x + d.x), int(p.y + d.y)) != h: return false
	return true

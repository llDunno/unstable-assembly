extends MapDef
## OWNER FB. Millrace Valley: the map of the Millrace mode (docs/FACTORY.md). A flat green clearing with the unfinished Lighthouse on its west side,
## the orders board and the first depot beside the spawn, a starter vein of iron and coal at the east edge of the clearing, a river with a mill pond
## to the south and a lake to the north-east for farming. Veins come from VeinGen (a pure function of the seed: a few per 48 m region, richer far
## from spawn, three or four deep ones that never run out). Tags: lighthouse, board, depot, starter_vein.

const CLEARING := Vector2(60, 64)
const LH := Vector2i(42, 60)             ## Lighthouse centre (x, z)
const BOARD_CELL := Vector2i(52, 70)
const DEPOT_CELL := Vector2i(54, 70)
const STARTER := Vector2i(80, 62)
const WATER_Y := 18                      ## the top water cell of rivers and lakes
const LAKE := Vector2(100, 34)
const RING_Y := [3, 6, 9, 12]            ## heights above the base of the four window rings that light up phase by phase
const LAMP_Y := 14                       ## the lamp room
const FIXED_SEED := 4711

static var _noise: FastNoiseLite

static func ground(x: int, z: int) -> int:
	if _noise == null:
		_noise = FastNoiseLite.new()
		_noise.seed = 21; _noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_noise.frequency = 0.012; _noise.fractal_type = FastNoiseLite.FRACTAL_FBM; _noise.fractal_octaves = 3
	var h := 21.0 + _noise.get_noise_2d(x, z) * 9.0
	h = lerpf(h, 21.0, smoothstep(30.0, 14.0, Vector2(x, z).distance_to(CLEARING)))
	h = lerpf(h, 21.0, smoothstep(22.0, 13.0, Vector2(x, z).distance_to(Vector2(STARTER) + Vector2(2, 4))))   # level ground round the starter veins
	var riv := 104.0 + 7.0 * sin(float(x) * 0.06)
	h = lerpf(h, 16.0, smoothstep(7.0, 2.5, absf(float(z) - riv)))
	h = lerpf(h, 16.0, smoothstep(14.0, 8.0, Vector2(x, z).distance_to(LAKE)))
	return clampi(roundi(h), 8, 40)

func title() -> String: return "Millrace Valley"
func description() -> String: return "An unfinished Lighthouse, a starter vein of iron and coal, a river for the mill. Build the factory that lights it."
func modes() -> Array: return ["millrace", "sandbox"]
func sky() -> Dictionary:
	return LightLook.of("clear_day", {"sun_deg": Vector3(-52, 40, 0), "mist": 0.003, "style": "grass", "scatter": "trees", "sea": float(WATER_Y) + 0.9, "far_y": 15.0, "hills": 30.0,
		"far_a": Color(0.3, 0.4, 0.2), "far_b": Color(0.2, 0.29, 0.17), "shore": Color(0.5, 0.46, 0.32)})

func _ground(x: int, z: int) -> int: return ground(x, z)
func surface_y(x: float, z: float) -> float: return float(ground(int(x), int(z)))

## A ring round the clearing, everybody looking at the Lighthouse (the goal), with the orders board and the depot to the left of it: the first
## picture says what the mode is about (before, each spawn looked at the middle of the ring, mostly at grass).
func spawns(_team: int) -> Array:
	var out := []
	for xf: Transform3D in MapUtil.ring(Vector3(CLEARING.x, 0, CLEARING.y), 6.0, 12, _ground):
		out.append(MapUtil.face(xf.origin, Vector3(LH.x + 0.5, 0.0, LH.y + 0.5)))
	return out

func points(tag: String) -> Array:
	var out := []
	match tag:
		"lighthouse": out.append(Vector3(LH.x + 0.5, ground(LH.x, LH.y), LH.y + 0.5))
		"board": out.append(Vector3(BOARD_CELL.x + 0.5, ground(BOARD_CELL.x, BOARD_CELL.y), BOARD_CELL.y + 0.5))
		"depot": out.append(Vector3(DEPOT_CELL.x + 0.5, ground(DEPOT_CELL.x, DEPOT_CELL.y), DEPOT_CELL.y + 0.5))
		"starter_vein": out.append(Vector3(STARTER.x + 0.5, ground(STARTER.x, STARTER.y), STARTER.y + 0.5))
		"pickups":
			for p: Vector2 in [Vector2(30, 30), Vector2(98, 62), Vector2(30, 90), Vector2(60, 40), Vector2(60, 90), Vector2(24, 64), Vector2(100, 90), Vector2(70, 20)]:
				out.append(Vector3(p.x, ground(int(p.x), int(p.y)) + 0.5, p.y))
		"drone_spawns":
			for p: Vector2 in [Vector2(40, 40), Vector2(88, 40), Vector2(40, 88), Vector2(88, 88)]: out.append(Vector3(p.x, ground(int(p.x), int(p.y)) + 14.0, p.y))
		"vehicles":
			for p: Vector2 in [Vector2(64, 46), Vector2(72, 46), Vector2(64, 82), Vector2(72, 82)]: out.append(Vector3(p.x, ground(int(p.x), int(p.y)) + 1.0, p.y))
	return out

## The four window cells (north, east, south, west) of ring k (0..3) and the cells of the lamp room: what lights up as the phases are done.
static func ring_cells(k: int) -> Array[Vector3i]:
	var base := ground(LH.x, LH.y)
	var r := 4 if RING_Y[k] < 8 else 3
	var y: int = base + RING_Y[k]
	return [Vector3i(LH.x, y, LH.y - r), Vector3i(LH.x + r, y, LH.y), Vector3i(LH.x, y, LH.y + r), Vector3i(LH.x - r, y, LH.y)]

static func lamp_cells() -> Array[Vector3i]:
	var base := ground(LH.x, LH.y)
	var out: Array[Vector3i] = []
	for dy in [LAMP_Y, LAMP_Y + 1]: out.append(Vector3i(LH.x, base + dy, LH.y))
	return out

## Where the beam starts (world position of the lamp room).
static func lamp_pos() -> Vector3:
	return Vector3(LH.x + 0.5, ground(LH.x, LH.y) + LAMP_Y + 1.0, LH.y + 0.5)

## The veins of this world: the generated ones plus the guaranteed starter veins by the spawn.
static func veins(seed_value: int) -> Array:
	var spawn := CLEARING
	var list := VeinGen.blobs_in(seed_value, Rect2i(0, 0, VoxelWorld.SIZE.x, VoxelWorld.SIZE.z), VoxelWorld.SIZE, func(x: int, z: int) -> int: return ground(x, z), spawn)
	list = list.filter(func(b: Dictionary) -> bool: return Vector2((b.c as Vector3i).x, (b.c as Vector3i).z).distance_to(Vector2(STARTER)) > 14.0 or b.deep)
	var g := ground(STARTER.x, STARTER.y)
	list.append({"kind": "iron_ore", "c": Vector3i(STARTER.x, g - 2, STARTER.y), "r": Vector3(4.6, 3.4, 4.2), "deep": false, "id": 800001})
	list.append({"kind": "coal_ore", "c": Vector3i(STARTER.x + 1, g - 2, STARTER.y + 9), "r": Vector3(3.6, 3.0, 3.4), "deep": false, "id": 800002})
	list.append({"kind": "clay", "c": Vector3i(STARTER.x - 12, g - 2, STARTER.y + 22), "r": Vector3(4.0, 2.4, 3.6), "deep": false, "id": 800003})
	return list

func generate(v: VoxelWorld, sd: int) -> void:
	seed_value = sd
	var stone := MapUtil.b("stone"); var dirt := MapUtil.b("dirt"); var grass := MapUtil.b("grass")
	var sand := MapUtil.b("sand"); var water := MapUtil.b("water"); var bedrock := MapUtil.b("bedrock")
	for z in VoxelWorld.SIZE.z:
		for x in VoxelWorld.SIZE.x:
			var h := ground(x, z)
			v.gen_set(Vector3i(x, 0, z), bedrock)
			v.gen_fill(Vector3i(x, 1, z), Vector3i(x, h - 4, z), stone)
			var wet := h <= WATER_Y + 1
			v.gen_fill(Vector3i(x, h - 3, z), Vector3i(x, h - 2, z), sand if wet else dirt)
			v.gen_set(Vector3i(x, h - 1, z), sand if wet else grass)
			if h <= WATER_Y: v.gen_fill(Vector3i(x, h, z), Vector3i(x, WATER_Y, z), water)
	var blobs := veins(sd)
	VeinGen.stamp(v, blobs)
	var rng := MapUtil.rng(FIXED_SEED + sd)
	var tries := 0
	var placed := 0
	while placed < 46 and tries < 1200:
		tries += 1
		var p := Vector2i(rng.randi_range(4, 123), rng.randi_range(4, 123))
		var h := ground(p.x, p.y)
		if Vector2(p).distance_to(CLEARING) < 24.0 or Vector2(p).distance_to(Vector2(STARTER)) < 14.0 or h <= WATER_Y + 2: continue
		if v.get_block(Vector3i(p.x, h - 1, p.y)) != grass: continue
		MapUtil.tree(v, rng, p.x, h, p.y); placed += 1
	_lighthouse(v)

## The tower: a brick base, a tapering shaft with four rings of dark windows (they light up one ring per phase), a gallery, a glass lamp room and a roof.
func _lighthouse(v: VoxelWorld) -> void:
	var base := ground(LH.x, LH.y)
	var brick := MapUtil.b("brick"); var white := MapUtil.b("white"); var red := MapUtil.b("red"); var metal := MapUtil.b("metal")
	var glass := MapUtil.b("glass"); var black := MapUtil.b("black"); var stone := MapUtil.b("stone")
	for dz in range(-6, 7):
		for dx in range(-6, 7):
			var d2 := dx * dx + dz * dz
			if d2 <= 36: for y in range(base - 4, base): v.gen_set(Vector3i(LH.x + dx, y, LH.y + dz), stone)
	for dy in 14:
		var r := 4 if dy < 7 else 3
		var col := brick if dy < 3 else (white if (dy / 3) % 2 == 1 else red)
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if dx * dx + dz * dz <= r * r + 1: v.gen_set(Vector3i(LH.x + dx, base + dy, LH.y + dz), col)
	for k in 4:
		for c in ring_cells(k): v.gen_set(c, black)
	for dz in range(-4, 5):
		for dx in range(-4, 5):
			if dx * dx + dz * dz <= 17: v.gen_set(Vector3i(LH.x + dx, base + 12 + 1, LH.y + dz), metal)
	for dy in [LAMP_Y, LAMP_Y + 1]:
		for dz in range(-2, 3):
			for dx in range(-2, 3):
				if dx * dx + dz * dz <= 5 and not (dx == 0 and dz == 0): v.gen_set(Vector3i(LH.x + dx, base + dy, LH.y + dz), glass)
		v.gen_set(Vector3i(LH.x, base + dy, LH.y), black)
	for dz in range(-3, 4):
		for dx in range(-3, 4):
			if dx * dx + dz * dz <= 10: v.gen_set(Vector3i(LH.x + dx, base + LAMP_Y + 2, LH.y + dz), metal)
	for dz in range(-1, 2):
		for dx in range(-1, 2): v.gen_set(Vector3i(LH.x + dx, base + LAMP_Y + 3, LH.y + dz), metal)
	v.gen_set(Vector3i(LH.x, base + LAMP_Y + 4, LH.y), metal)

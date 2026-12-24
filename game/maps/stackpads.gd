extends MapDef
## OWNER A. Sky Stack: twelve 8x8 pads on pillars above a solid floor (no void, no water), reached by stairs.

const GROUND := 4
const PAD_Y := 13
const COLORS := ["red", "orange", "yellow", "green", "blue", "purple", "white", "black", "neon_pink", "neon_cyan", "brick", "planks"]
const PADS: Array[Vector2i] = [
	Vector2i(14, 14), Vector2i(44, 14), Vector2i(74, 14), Vector2i(104, 14),
	Vector2i(14, 54), Vector2i(44, 54), Vector2i(74, 54), Vector2i(104, 54),
	Vector2i(14, 94), Vector2i(44, 94), Vector2i(74, 94), Vector2i(104, 94)]

func title() -> String: return "Stack Pads"
func description() -> String: return "Twelve pads in the sky. Stack higher than everyone else."
func modes() -> Array: return ["skystack", "sandbox"]
func sky() -> Dictionary:
	return LightLook.of("clear_day", {"sun_deg": Vector3(-56, 20, 0), "cloud": 0.5, "fog_begin": 60.0, "fog_end": 600.0, "style": "clouds", "cloud_y": -18.0})

func surface_y(_x: float, _z: float) -> float: return 4.0
func _ground(_x: int, _z: int) -> int: return GROUND

func spawns(_team: int) -> Array:
	return MapUtil.ring(Vector3(62, 0, 76), 7.0, 12, _ground)

func points(tag: String) -> Array:
	var out := []
	match tag:
		"pads":
			for p in PADS: out.append(Vector3(p.x, PAD_Y, p.y))
		"pickups":
			for p: Vector2 in [Vector2(30, 40), Vector2(62, 40), Vector2(92, 40), Vector2(30, 80), Vector2(62, 80), Vector2(92, 80), Vector2(8, 64), Vector2(120, 64)]:
				out.append(Vector3(p.x, GROUND + 0.5, p.y))
		"drone_spawns":
			for p in PADS: out.append(Vector3(p.x + 4, PAD_Y + 12, p.y + 4))
		"vehicles":
			for p: Vector2 in [Vector2(56, 70), Vector2(68, 70), Vector2(56, 82), Vector2(68, 82)]: out.append(Vector3(p.x, GROUND + 1.0, p.y))
	return out

func generate(v: VoxelWorld, _seed: int) -> void:
	MapUtil.fill(v, 0, 0, 0, 127, 0, 127, "bedrock")
	MapUtil.fill(v, 0, 1, 0, 127, 2, 127, "stone")
	MapUtil.fill(v, 0, 3, 0, 127, 3, 127, "grass")
	for n in PADS.size():
		var x := PADS[n].x; var z := PADS[n].y
		var e := SkyStack.PAD_CELLS - 1      # the far edge, in blocks from the min corner
		var m := e / 2                       # the two middle blocks m and m + 1 carry the pillar and the stairs
		MapUtil.fill(v, x, PAD_Y - 1, z, x + e, PAD_Y - 1, z + e, COLORS[n])
		MapUtil.shell(v, x, PAD_Y - 1, z, x + e, PAD_Y - 1, z + e, "concrete")
		MapUtil.fill(v, x + m, GROUND, z + m, x + m + 1, PAD_Y - 2, z + m + 1, "metal")
		MapUtil.fill(v, x + m, GROUND - 1, z - 9, x + m + 1, GROUND - 1, z - 1, "concrete")
		for i in 8:  # stairs down the south side
			MapUtil.fill(v, x + m, GROUND, z - 1 - i, x + m + 1, PAD_Y - 2 - i, z - 1 - i, "concrete")
		for c: Vector2i in [Vector2i(0, 0), Vector2i(e, 0), Vector2i(0, e), Vector2i(e, e)]:
			v.gen_set(Vector3i(x + c.x, PAD_Y - 1, z + c.y), MapUtil.b("lamp"))

func build_decor(parent: Node3D) -> void:
	for d: Array in [["space_rocks_b", 6, 6, 0.3], ["space_rocks_b", 120, 8, 2.0], ["space_rocks_b", 8, 121, 4.0], ["space_rocks_b", 121, 120, 5.0],
			["space_windturbine_tall", 64, 4, 0.0], ["space_windturbine_tall", 64, 123, PI], ["space_windturbine_low", 4, 64, PI / 2], ["space_windturbine_low", 123, 64, -PI / 2],
			["space_solarpanel", 30, 30, 0.0], ["space_solarpanel", 100, 30, 0.3], ["space_solarpanel", 30, 110, 3.1], ["space_solarpanel", 100, 110, 2.9],
			["city_streetlight", 60, 72, PI / 2], ["city_streetlight", 66, 72, -PI / 2], ["city_streetlight", 60, 84, PI / 2], ["city_streetlight", 66, 84, -PI / 2]]:
		MapUtil.add_decor(parent, d[0], Vector3(d[1], GROUND, d[2]), d[3])

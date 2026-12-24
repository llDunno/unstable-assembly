extends MapDef
## OWNER A. Classic gm_flatgrass: a huge flat grass build plate with a concrete pad in the middle.

const GROUND := 16
const PAD := Rect2i(48, 48, 32, 32)

func title() -> String: return "Flatgrass"
func description() -> String: return "A huge flat plate to build on. Nothing in the way."
func modes() -> Array: return ["sandbox", "brawl"]
func sky() -> Dictionary:
	return LightLook.of("clear_day", {"sun_deg": Vector3(-56, 30, 0), "style": "grass", "scatter": "trees", "sea": -1000.0, "far_y": 15.0, "hills": 22.0,
		"far_a": Color(0.31, 0.42, 0.2), "far_b": Color(0.22, 0.31, 0.17)})

func _ground(_x: int, _z: int) -> int: return GROUND

func spawns(_team: int) -> Array:
	return MapUtil.ring(Vector3(64, 0, 64), 9.0, 16, _ground)

func points(tag: String) -> Array:
	var out := []
	match tag:
		"pickups":
			for p: Vector2 in [Vector2(30, 30), Vector2(98, 30), Vector2(30, 98), Vector2(98, 98), Vector2(64, 24), Vector2(64, 104), Vector2(24, 64), Vector2(104, 64)]:
				out.append(Vector3(p.x, GROUND + 0.5, p.y))
		"drone_spawns":
			for p: Vector2 in [Vector2(40, 40), Vector2(88, 40), Vector2(40, 88), Vector2(88, 88)]: out.append(Vector3(p.x, GROUND + 14.0, p.y))
		"vehicles":
			for p: Vector2 in [Vector2(54, 40), Vector2(74, 40), Vector2(54, 88), Vector2(74, 88)]: out.append(Vector3(p.x, GROUND + 1.0, p.y))
	return out

func generate(v: VoxelWorld, _seed: int) -> void:
	MapUtil.fill(v, 0, 0, 0, 127, 0, 127, "bedrock")
	MapUtil.fill(v, 0, 1, 0, 127, 11, 127, "stone")
	MapUtil.fill(v, 0, 12, 0, 127, 14, 127, "dirt")
	MapUtil.fill(v, 0, 15, 0, 127, 15, 127, "grass")
	var concrete := MapUtil.b("concrete"); var metal := MapUtil.b("metal"); var white := MapUtil.b("white")
	for z in range(PAD.position.y, PAD.end.y):
		for x in range(PAD.position.x, PAD.end.x):
			var edge := x == PAD.position.x or z == PAD.position.y or x == PAD.end.x - 1 or z == PAD.end.y - 1
			var line := (x == 63 or x == 64 or z == 63 or z == 64) and not edge
			v.gen_set(Vector3i(x, 15, z), metal if edge else (white if line else concrete))

extends MapDef
## The Farmstead: a brick farmhouse compound at dusk in a walled orchard field, the second Last Stand map. Where the Bunker is
## a hall with rooms on both sides along a corridor, here a long yard passage runs north to south between a west wing
## (kitchen, parlour, cellar) and an east wing (barn, workshop, silo with the generator). You start in the kitchen, the
## passage opens with the first door, and the silo at the far end holds the power switch. Same layout() contract as the Bunker
## (rooms, 12 windows, 7 priced doors, wall weapons, 4 boost machines, a crate, a switch), so modes/last_stand.gd reads both.
const G := 10
const X0 := 40
const X1 := 81
const Z0 := 44
const Z1 := 85
const ROOMS := {
	"kitchen": {"name": "Kitchen", "rect": Rect2i(42, 72, 14, 12), "floor": "planks"},
	"parlour": {"name": "Parlour", "rect": Rect2i(42, 59, 14, 12), "floor": "planks"},
	"cellar": {"name": "Cellar", "rect": Rect2i(42, 46, 14, 12), "floor": "cobble"},
	"hall": {"name": "Yard passage", "rect": Rect2i(57, 46, 8, 38), "floor": "stone"},
	"barn": {"name": "Barn", "rect": Rect2i(66, 72, 14, 12), "floor": "dirt"},
	"workshop": {"name": "Workshop", "rect": Rect2i(66, 59, 14, 12), "floor": "metal"},
	"silo": {"name": "Silo and generator", "rect": Rect2i(66, 46, 14, 12), "floor": "concrete"}}
const WINDOWS := [
	["kitchen", "s", 46], ["kitchen", "w", 78], ["parlour", "w", 65], ["cellar", "w", 52], ["cellar", "n", 48], ["barn", "s", 72],
	["barn", "e", 78], ["workshop", "e", 65], ["silo", "e", 52], ["silo", "n", 72], ["hall", "s", 60], ["hall", "n", 61]]
const DOORS := [
	["d_hall", "Passage door", "door", 500, "kitchen", "hall", Vector3i(56, 10, 77), Vector3i(56, 12, 79)],
	["d_parlour", "Parlour door", "door", 750, "kitchen", "parlour", Vector3i(47, 10, 71), Vector3i(49, 12, 71)],
	["d_barn", "Barn door", "door", 750, "hall", "barn", Vector3i(65, 10, 77), Vector3i(65, 12, 79)],
	["d_cellar", "Cellar door", "door", 1000, "parlour", "cellar", Vector3i(47, 10, 58), Vector3i(49, 12, 58)],
	["r_silo", "Silo rubble", "debris", 1000, "hall", "silo", Vector3i(65, 10, 50), Vector3i(65, 12, 52)],
	["r_workshop", "Workshop rubble", "debris", 1250, "hall", "workshop", Vector3i(65, 10, 63), Vector3i(65, 12, 65)]]
const WALL_WEAPONS := [
	["kitchen", "repeater", 500, Vector3i(56, 11, 74), "w"], ["hall", "shotgun", 750, Vector3i(56, 11, 52), "e"],
	["parlour", "axe", 400, Vector3i(41, 11, 62), "e"], ["workshop", "smg", 1000, Vector3i(80, 11, 61), "w"],
	["workshop", "rifle", 1250, Vector3i(65, 11, 68), "e"], ["silo", "marksman", 1750, Vector3i(70, 11, 45), "s"],
	["barn", "shotgun", 750, Vector3i(80, 11, 74), "w"]]
const MACHINES := [
	["tonic", "Ironhide Tonic", 2000, "red", Vector3i(43, 10, 48), "cellar"],
	["rig", "Quickload Rig", 1500, "neon_cyan", Vector3i(77, 10, 81), "barn"],
	["coil", "Overcharge Coil", 2500, "neon_pink", Vector3i(77, 10, 47), "silo"],
	["kit", "Lifeline Kit", 1500, "green", Vector3i(43, 10, 68), "parlour"]]
const CRATE := Vector3i(60, 10, 64)
const SWITCH := Vector3(74.5, 11.3, 46.12)

func title() -> String: return "Farmstead"
func description() -> String: return "A brick farmhouse at dusk: a long yard passage between the house and the barn wing, and the power switch in the silo."
func modes() -> Array: return ["laststand"]
func sky() -> Dictionary:
	return LightLook.of("dusk", {"sun_deg": Vector3(-12, 235, 0), "style": "grass", "sea": -1000.0, "far_y": 10.0, "hills": 22.0, "far_a": Color(0.36, 0.34, 0.3), "far_b": Color(0.26, 0.24, 0.24)})

func surface_y(_x: float, _z: float) -> float: return float(G)

func spawns(_team: int) -> Array:
	var out := []
	for p: Vector2 in [Vector2(44, 75), Vector2(47, 74), Vector2(51, 75), Vector2(54, 76), Vector2(44, 81), Vector2(47, 80), Vector2(51, 80), Vector2(54, 81)]:
		out.append(MapUtil.face(Vector3(p.x, G, p.y), Vector3(56, G, 78)))
	return out

func points(tag: String) -> Array:
	var out := []
	match tag:
		"pickups": for r: Array in WALL_WEAPONS: out.append(Vector3(r[3]) + Vector3(0.5, -0.5, 0.5))
		"windows": for w: Dictionary in window_list(): out.append(w.spawn)
	return out

func initial_props() -> Array:
	var out := []
	out.append({"id": "gadget_toggle", "xf": MapUtil.prop_xf("gadget_toggle", SWITCH - Vector3(0, 0.25, 0), 0.0), "frozen": true})
	for p: Vector3 in lamp_points():
		out.append({"id": "gadget_lamp", "xf": MapUtil.prop_xf("gadget_lamp", p, 0.0), "frozen": true})
	return out

## Ceiling lamps: two per room, four along the passage.
static func lamp_points() -> Array:
	var out := []
	for id: String in ROOMS:
		var r: Rect2i = ROOMS[id].rect
		var n := 4 if id == "hall" else 2
		for i in n:
			var f := (i + 0.5) / n
			if id == "hall": out.append(Vector3(r.position.x + r.size.x * 0.5, 13.0 - 0.58 + 0.9, r.position.y + r.size.y * f))
			else: out.append(Vector3(r.position.x + r.size.x * f, 13.0 - 0.58 + 0.9, r.position.y + r.size.y * 0.5))
	return out

static func window_list() -> Array:
	var out := []
	for i in WINDOWS.size():
		var w: Array = WINDOWS[i]
		var side: String = w[1]
		var c: int = w[2]
		var cells: Array[Vector3i] = []
		var normal := Vector3i.ZERO
		var outer := 0
		match side:
			"s": normal = Vector3i(0, 0, 1); outer = Z1
			"n": normal = Vector3i(0, 0, -1); outer = Z0
			"e": normal = Vector3i(1, 0, 0); outer = X1
			"w": normal = Vector3i(-1, 0, 0); outer = X0
		for d in range(-1, 2):
			for y in [10, 11]:
				cells.append(Vector3i(c + d, y, outer) if side in ["s", "n"] else Vector3i(outer, y, c + d))
		var mid := Vector3(cells[2]) + Vector3(0.5, 0.0, 0.5)
		out.append({"id": i, "room": w[0], "side": side, "cells": cells, "normal": normal, "center": mid,
			"spawn": Vector3(mid.x, G, mid.z) + Vector3(normal) * 8.0, "inside": Vector3(mid.x, G, mid.z) - Vector3(normal) * 2.5})
	return out

static func layout() -> Dictionary:
	var doors := []
	for d: Array in DOORS: doors.append({"id": d[0], "name": d[1], "kind": d[2], "cost": d[3], "a": d[4], "b": d[5], "lo": d[6], "hi": d[7],
		"pos": (Vector3(d[6]) + Vector3(d[7]) + Vector3.ONE) * 0.5})
	var walls := []
	for r: Array in WALL_WEAPONS:
		var n := _normal(r[4])
		walls.append({"id": "w_%s_%d" % [r[1], int(r[3].x)], "room": r[0], "weapon": r[1], "cost": r[2], "pos": Vector3(r[3]) + Vector3(0.5, 0.5, 0.5) + Vector3(n) * 1.0, "normal": n})
	var machines := []
	for m: Array in MACHINES: machines.append({"id": m[0], "name": m[1], "cost": m[2], "color": m[3], "pos": Vector3(m[4]) + Vector3(1.0, 1.6, 1.0), "room": m[5]})
	return {"rooms": ROOMS, "windows": window_list(), "doors": doors, "walls": walls, "machines": machines, "crate": Vector3(CRATE) + Vector3(1.0, 1.4, 1.0),
		"switch": SWITCH, "start": "kitchen", "start_pos": Vector3(48, G, 78)}

static func _normal(side: String) -> Vector3i:
	match side:
		"e": return Vector3i(1, 0, 0)
		"w": return Vector3i(-1, 0, 0)
		"s": return Vector3i(0, 0, 1)
	return Vector3i(0, 0, -1)

# ============================================================================ blocks
func generate(v: VoxelWorld, seed_value: int) -> void:
	var rng := MapUtil.rng(seed_value % 1000 + 91)
	MapUtil.fill(v, 0, 0, 0, 127, 0, 127, "bedrock")
	MapUtil.fill(v, 0, 1, 0, 127, 7, 127, "stone")
	MapUtil.fill(v, 0, 8, 0, 127, 8, 127, "dirt")
	MapUtil.fill(v, 0, 9, 0, 127, 9, 127, "grass")
	MapUtil.fill(v, 0, 10, 0, 127, 17, 1, "bedrock")
	MapUtil.fill(v, 0, 10, 126, 127, 17, 127, "bedrock")
	MapUtil.fill(v, 0, 10, 0, 1, 17, 127, "bedrock")
	MapUtil.fill(v, 126, 10, 0, 127, 17, 127, "bedrock")
	for x in range(X0 + 12, X1 - 12): for z in range(Z1 + 1, 123): if x in [60, 61]: v.gen_set(Vector3i(x, 9, z), MapUtil.b("dirt"))   # cart track south
	_building(v)
	_rooms(v)
	_windows(v)
	_doors(v)
	_machines(v)
	_field(v, rng)

func _building(v: VoxelWorld) -> void:
	MapUtil.fill(v, X0, 9, Z0, X1, 9, Z1, "stone")
	MapUtil.fill(v, X0, 10, Z0, X1, 14, Z1, "brick")
	for x in range(X0, X1 + 1):
		for z in range(Z0, Z1 + 1): v.gen_set(Vector3i(x, 15, z), MapUtil.b("log") if (x + z) % 4 == 0 else MapUtil.b("planks"))
	for x in range(X0, X1 + 1):
		for y in [10, 11, 12, 13, 14]:   # corner posts and a log plinth
			if x in [X0, X1] or x % 10 == 0: v.gen_set(Vector3i(x, y, Z1), MapUtil.b("log")); v.gen_set(Vector3i(x, y, Z0), MapUtil.b("log"))
	MapUtil.fill(v, X0, 16, Z0, X1, 16, Z0, "log"); MapUtil.fill(v, X0, 16, Z1, X1, 16, Z1, "log")
	MapUtil.fill(v, X0, 16, Z0, X0, 16, Z1, "log"); MapUtil.fill(v, X1, 16, Z0, X1, 16, Z1, "log")
	for x in range(X0 + 4, X1, 8): MapUtil.fill(v, x, 16, Z0 + 2, x, 16, Z0 + 2, "lamp"); MapUtil.fill(v, x, 16, Z1 - 2, x, 16, Z1 - 2, "lamp")
	MapUtil.fill(v, 50, 16, 60, 52, 20, 62, "brick"); MapUtil.fill(v, 51, 21, 61, 51, 21, 61, "lamp")   # chimney of the parlour
	MapUtil.fill(v, 70, 16, 50, 74, 24, 54, "concrete"); MapUtil.fill(v, 70, 25, 50, 74, 25, 54, "metal")   # the silo tower

func _rooms(v: VoxelWorld) -> void:
	for id: String in ROOMS:
		var r: Rect2i = ROOMS[id].rect
		var x1 := r.position.x + r.size.x - 1; var z1 := r.position.y + r.size.y - 1
		MapUtil.fill(v, r.position.x, 10, r.position.y, x1, 13, z1, "air")
		MapUtil.fill(v, r.position.x, 9, r.position.y, x1, 9, z1, str(ROOMS[id].floor))
		for x in range(r.position.x, x1 + 1): v.gen_set(Vector3i(x, 9, r.position.y), MapUtil.b("black")); v.gen_set(Vector3i(x, 9, z1), MapUtil.b("black"))
		for x in range(r.position.x, x1 + 1): if (x - r.position.x) % 4 == 0: for z in range(r.position.y, z1 + 1): v.gen_set(Vector3i(x, 13, z), MapUtil.b("log"))   # ceiling beams
	for id: String in ROOMS:
		var r2: Rect2i = ROOMS[id].rect
		v.gen_set(Vector3i(r2.position.x + r2.size.x / 2, 13, r2.position.y + r2.size.y / 2 + 2), MapUtil.b("lamp"))
	# kitchen: long table, stove; parlour: sofas as brick benches; cellar: wine racks; barn: hay stacks; workshop: benches; silo: generator
	MapUtil.fill(v, 46, 10, 77, 50, 10, 78, "log"); MapUtil.fill(v, 43, 10, 82, 44, 11, 83, "metal")
	MapUtil.fill(v, 46, 10, 63, 49, 10, 64, "planks"); MapUtil.fill(v, 52, 10, 62, 53, 10, 66, "planks"); MapUtil.fill(v, 50, 10, 60, 52, 12, 60, "brick")
	for x in [46, 50]: MapUtil.fill(v, x, 10, 55, x + 2, 12, 56, "log")
	MapUtil.fill(v, 52, 10, 47, 55, 12, 47, "log")
	for p: Vector2i in [Vector2i(70, 74), Vector2i(74, 80), Vector2i(76, 76)]: MapUtil.fill(v, p.x, 10, p.y, p.x + 2, 11, p.y + 1, "sand")
	MapUtil.fill(v, 70, 10, 61, 74, 10, 62, "metal"); MapUtil.fill(v, 75, 10, 66, 78, 10, 67, "metal")
	MapUtil.fill(v, 69, 10, 54, 72, 12, 56, "metal"); MapUtil.fill(v, 69, 12, 54, 72, 12, 56, "neon_cyan")
	MapUtil.fill(v, 58, 10, 56, 59, 10, 57, "brick"); MapUtil.fill(v, 62, 10, 70, 63, 10, 71, "brick")   # passage benches
	MapUtil.fill(v, CRATE.x, 10, CRATE.z, CRATE.x + 1, 10, CRATE.z + 1, "log")
	MapUtil.fill(v, CRATE.x, 11, CRATE.z, CRATE.x + 1, 11, CRATE.z + 1, "obsidian")
	MapUtil.fill(v, CRATE.x, 12, CRATE.z, CRATE.x + 1, 12, CRATE.z + 1, "lamp")
	for d: Array in DOORS:
		var lo: Vector3i = d[6]; var hi: Vector3i = d[7]
		for x in range(lo.x - 1, hi.x + 2):
			for z in range(lo.z - 1, hi.z + 2):
				if v.get_block(Vector3i(x, 9, z)) != 0 and v.get_block(Vector3i(x, 10, z)) == 0: v.gen_set(Vector3i(x, 9, z), MapUtil.b("yellow") if (x + z) % 2 == 0 else MapUtil.b("black"))

func _windows(v: VoxelWorld) -> void:
	for w: Dictionary in window_list():
		var cells: Array = w.cells
		var n: Vector3i = w.normal
		for c: Vector3i in cells:
			v.gen_set(c - n, 0)
			v.gen_set(c, MapUtil.b("planks"))
		for c: Vector3i in [cells[0], cells[2], cells[4]]:
			v.gen_set(c + Vector3i(0, -1, 0), MapUtil.b("log"))
			v.gen_set(c + Vector3i(0, 2, 0), MapUtil.b("log"))
			v.gen_set(c - n + Vector3i(0, 2, 0), MapUtil.b("neon_pink"))

func _doors(v: VoxelWorld) -> void:
	for d: Array in DOORS:
		var key := "planks" if d[2] == "door" else "cobble"
		var lo: Vector3i = d[6]; var hi: Vector3i = d[7]
		MapUtil.fill(v, lo.x, lo.y, lo.z, hi.x, hi.y, hi.z, "metal" if d[2] == "door" else key)
		v.gen_set(Vector3i((lo.x + hi.x) / 2, 13, (lo.z + hi.z) / 2), MapUtil.b("neon_pink") if d[2] == "debris" else MapUtil.b("neon_cyan"))

func _machines(v: VoxelWorld) -> void:
	for m: Array in MACHINES:
		var b: Vector3i = m[4]
		MapUtil.fill(v, b.x, 10, b.z, b.x + 1, 11, b.z + 1, "metal")
		MapUtil.fill(v, b.x, 12, b.z, b.x + 1, 12, b.z + 1, str(m[3]))
		MapUtil.fill(v, b.x, 13, b.z, b.x + 1, 13, b.z + 1, "metal")
		MapUtil.fill(v, b.x, 11, b.z, b.x + 1, 11, b.z, str(m[3]))

## The field: an orchard of trees, a low stone wall and some hay and cover. Nothing inside 8 blocks of the house.
func _field(v: VoxelWorld, rng: RandomNumberGenerator) -> void:
	for i in 26:
		var x := rng.randi_range(6, 120); var z := rng.randi_range(6, 120)
		if x > X0 - 9 and x < X1 + 9 and z > Z0 - 9 and z < Z1 + 9: continue
		if x in [59, 60, 61, 62] and z > Z1: continue
		MapUtil.tree(v, rng, x, G, z)
	for i in 14:
		var x := rng.randi_range(8, 118); var z := rng.randi_range(8, 118)
		if x > X0 - 10 and x < X1 + 10 and z > Z0 - 10 and z < Z1 + 10: continue
		MapUtil.fill(v, x, 10, z, x + rng.randi_range(2, 3), 10 + rng.randi_range(0, 1), z + 1, "cobble" if i % 2 else "sand")
	for x in range(14, 114, 2): if x < 52 or x > 70: MapUtil.fill(v, x, 10, 108, x, 10, 108, "log")   # a low fence far south

func build_decor(parent: Node3D) -> void:
	for p: Vector3 in [Vector3(38, G, 90), Vector3(84, G, 90), Vector3(38, G, 40), Vector3(84, G, 40)]:
		MapUtil.add_decor(parent, "city_streetlight", p, 0.0)
	for p: Vector3 in [Vector3(30, G, 66), Vector3(92, G, 64), Vector3(66, G, 94), Vector3(52, G, 92)]:
		MapUtil.add_decor(parent, "dungeon_barrel_large", p, 0.4)
	if Net.is_dedicated(): return
	for id: String in ROOMS:
		var r: Rect2i = ROOMS[id].rect
		var l := Label3D.new(); l.text = str(ROOMS[id].name).to_upper(); l.pixel_size = 0.006; l.font_size = 64; l.modulate = Color(1.0, 0.86, 0.7, 0.8)
		l.outline_size = 8; l.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y; l.position = Vector3(r.position.x + r.size.x * 0.5, 13.0, r.position.y + r.size.y * 0.5)
		parent.add_child(l)

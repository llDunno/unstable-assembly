extends MapDef
## OWNER Z. The Bunker: a compact night-time concrete bunker in a walled yard, built for Last Stand.
## Seven rooms around a central hall, twelve boarded windows, six sealed doors and rubble piles that are bought open,
## a generator room with the power switch, four boost machines, wall weapons and the supply crate. All of it is described
## by layout() (cells, prices, names) so the mode and the map read one source. The rooms are built from blocks;
## lamps and the switch are logic gadgets wired by the mode.
const G := 10                         ## standing height (blocks up to G - 1 are solid)
const X0 := 40
const X1 := 87
const Z0 := 44
const Z1 := 83
const ROOMS := {
	"mess": {"name": "Mess hall", "rect": Rect2i(57, 69, 14, 13), "floor": "planks"},
	"dorm": {"name": "Dormitory", "rect": Rect2i(42, 69, 14, 13), "floor": "stone"},
	"store": {"name": "Storage", "rect": Rect2i(72, 69, 14, 13), "floor": "cobble"},
	"hall": {"name": "Central hall", "rect": Rect2i(42, 60, 44, 8), "floor": "concrete"},
	"barracks": {"name": "Barracks", "rect": Rect2i(42, 46, 14, 13), "floor": "planks"},
	"armory": {"name": "Armory", "rect": Rect2i(57, 46, 14, 13), "floor": "metal"},
	"gen": {"name": "Generator room", "rect": Rect2i(72, 46, 14, 13), "floor": "metal"}}
## Windows: wall side (S north? no: s = +z, n = -z, e = +x, w = -x), the centre along the wall, the room they open into.
const WINDOWS := [
	["mess", "s", 60], ["mess", "s", 67], ["dorm", "s", 48], ["dorm", "w", 75], ["store", "s", 78], ["store", "e", 75],
	["hall", "w", 63], ["hall", "e", 64], ["barracks", "n", 49], ["barracks", "w", 52], ["gen", "n", 79], ["gen", "e", 52]]
## Doors: id, name, kind, cost, the two rooms, box (min cell, max cell).
const DOORS := [
	["d_hall", "Hall door", "door", 500, "mess", "hall", Vector3i(62, 10, 68), Vector3i(64, 12, 68)],
	["d_dorm", "Dormitory door", "door", 750, "mess", "dorm", Vector3i(56, 10, 74), Vector3i(56, 12, 76)],
	["d_store", "Storage door", "door", 750, "mess", "store", Vector3i(71, 10, 74), Vector3i(71, 12, 76)],
	["d_barracks", "Barracks door", "door", 1000, "hall", "barracks", Vector3i(47, 10, 59), Vector3i(49, 12, 59)],
	["r_armory", "Armory rubble", "debris", 1250, "hall", "armory", Vector3i(62, 10, 58), Vector3i(64, 12, 60)],
	["r_gen", "Generator rubble", "debris", 1000, "hall", "gen", Vector3i(77, 10, 58), Vector3i(79, 12, 60)]]
## Wall weapons: room, weapon, price, wall cell and the side the buyer stands on.
const WALL_WEAPONS := [
	["mess", "repeater", 500, Vector3i(56, 11, 70), "e"], ["hall", "shotgun", 750, Vector3i(41, 11, 66), "e"],
	["barracks", "axe", 400, Vector3i(56, 11, 50), "w"], ["armory", "smg", 1000, Vector3i(60, 11, 45), "s"],
	["armory", "rifle", 1250, Vector3i(65, 11, 45), "s"], ["armory", "marksman", 1750, Vector3i(71, 11, 50), "w"],
	["store", "shotgun", 750, Vector3i(86, 11, 72), "w"]]
## Boost machines: id, name, cost, colour block, base cell (2 x 2), room.
const MACHINES := [
	["tonic", "Ironhide Tonic", 2000, "red", Vector3i(43, 10, 49), "barracks"],
	["rig", "Quickload Rig", 1500, "neon_cyan", Vector3i(83, 10, 79), "store"],
	["coil", "Overcharge Coil", 2500, "neon_pink", Vector3i(68, 10, 47), "armory"],
	["kit", "Lifeline Kit", 1500, "green", Vector3i(43, 10, 79), "dorm"]]
const CRATE := Vector3i(63, 10, 63)
const SWITCH := Vector3(78.5, 11.3, 46.12)

func title() -> String: return "Bunker"
func description() -> String: return "A concrete bunker: board the windows, buy the doors open, switch the power on."
func modes() -> Array: return ["laststand"]
func sky() -> Dictionary:
	return LightLook.of("indoor", {"sun_deg": Vector3(-52, 40, 0), "style": "sand", "sea": -1000.0, "far_y": 10.0, "hills": 14.0, "far_a": Color(0.42, 0.4, 0.36), "far_b": Color(0.32, 0.31, 0.29)})

func surface_y(_x: float, _z: float) -> float: return float(G)

func spawns(_team: int) -> Array:
	var out := []
	for p: Vector2 in [Vector2(61, 74), Vector2(64, 76), Vector2(67, 74), Vector2(62, 78), Vector2(66, 78), Vector2(60, 77), Vector2(68, 77), Vector2(64, 72)]:
		out.append(MapUtil.face(Vector3(p.x, G, p.y), Vector3(64, G, 68)))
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

## Ceiling lamps: two per room, four in the hall.
static func lamp_points() -> Array:
	var out := []
	for id: String in ROOMS:
		var r: Rect2i = ROOMS[id].rect
		var n := 4 if id == "hall" else 2
		for i in n:
			var fx := (i + 0.5) / n
			out.append(Vector3(r.position.x + r.size.x * fx, 13.0 - 0.58 + 0.9, r.position.y + r.size.y * (0.5 if n == 4 else (0.3 if i == 0 else 0.7))))
	return out

## Every window as a dictionary: room, side, boards (cells), spawn point outside, inner point.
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

## What the mode needs to know, in one place.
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
		"switch": SWITCH, "start": "mess", "start_pos": Vector3(64, G, 76)}

static func _normal(side: String) -> Vector3i:
	match side:
		"e": return Vector3i(1, 0, 0)
		"w": return Vector3i(-1, 0, 0)
		"s": return Vector3i(0, 0, 1)
	return Vector3i(0, 0, -1)

# ============================================================================ blocks
func generate(v: VoxelWorld, seed_value: int) -> void:
	var rng := MapUtil.rng(seed_value % 1000 + 77)
	MapUtil.fill(v, 0, 0, 0, 127, 0, 127, "bedrock")
	MapUtil.fill(v, 0, 1, 0, 127, 7, 127, "stone")
	MapUtil.fill(v, 0, 8, 0, 127, 9, 127, "dirt")
	for z in 128:   # gravel yard: scattered cobble and stone
		for x in 128:
			var r := rng.randf()
			if r < 0.16: v.gen_set(Vector3i(x, 9, z), MapUtil.b("cobble"))
			elif r < 0.22: v.gen_set(Vector3i(x, 9, z), MapUtil.b("stone"))
	MapUtil.fill(v, 0, 10, 0, 127, 17, 1, "bedrock")      # yard wall
	MapUtil.fill(v, 0, 10, 126, 127, 17, 127, "bedrock")
	MapUtil.fill(v, 0, 10, 0, 1, 17, 127, "bedrock")
	MapUtil.fill(v, 126, 10, 0, 127, 17, 127, "bedrock")
	_building(v)
	_rooms(v)
	_windows(v)
	_doors(v)
	_machines(v)
	_props_blocks(v, rng)

func _building(v: VoxelWorld) -> void:
	MapUtil.fill(v, X0, 9, Z0, X1, 9, Z1, "concrete")
	MapUtil.fill(v, X0, 10, Z0, X1, 14, Z1, "concrete")     # solid, carved below
	for x in range(X0, X1 + 1):     # roof slab and parapet
		for z in range(Z0, Z1 + 1):
			v.gen_set(Vector3i(x, 15, z), MapUtil.b("metal") if (x + z) % 6 else MapUtil.b("stone"))
	MapUtil.fill(v, X0, 16, Z0, X1, 16, Z0, "concrete"); MapUtil.fill(v, X0, 16, Z1, X1, 16, Z1, "concrete")
	MapUtil.fill(v, X0, 16, Z0, X0, 16, Z1, "concrete"); MapUtil.fill(v, X1, 16, Z0, X1, 16, Z1, "concrete")
	for x in range(X0 + 4, X1, 8):   # roof lights
		MapUtil.fill(v, x, 16, Z0 + 2, x, 16, Z0 + 2, "lamp"); MapUtil.fill(v, x, 16, Z1 - 2, x, 16, Z1 - 2, "lamp")
	# yard: a hazard strip along the front and floodlight posts
	for x in range(X0, X1 + 1): v.gen_set(Vector3i(x, 9, Z1 + 2), MapUtil.b("yellow") if (x >> 1) % 2 == 0 else MapUtil.b("black"))
	for p: Vector2i in [Vector2i(30, 90), Vector2i(98, 90), Vector2i(30, 36), Vector2i(98, 36), Vector2i(64, 96), Vector2i(64, 30)]:
		MapUtil.fill(v, p.x, 10, p.y, p.x, 14, p.y, "metal"); MapUtil.fill(v, p.x, 15, p.y, p.x, 15, p.y, "lamp")

func _rooms(v: VoxelWorld) -> void:
	for id: String in ROOMS:
		var r: Rect2i = ROOMS[id].rect
		var x1 := r.position.x + r.size.x - 1; var z1 := r.position.y + r.size.y - 1
		MapUtil.fill(v, r.position.x, 10, r.position.y, x1, 13, z1, "air")
		MapUtil.fill(v, r.position.x, 9, r.position.y, x1, 9, z1, str(ROOMS[id].floor))
		# a darker border on the floor and a neon strip along the long wall
		for x in range(r.position.x, x1 + 1):
			v.gen_set(Vector3i(x, 9, r.position.y), MapUtil.b("black")); v.gen_set(Vector3i(x, 9, z1), MapUtil.b("black"))
		var neon := "neon_cyan" if id in ["hall", "mess", "store", "gen"] else "neon_pink"
		for x in range(r.position.x + 1, x1, 3): v.gen_set(Vector3i(x, 13, r.position.y), MapUtil.b(neon) if id != "hall" else MapUtil.b("lamp"))
	# ceiling pipes
	for z in range(47, 81, 5):
		for x in range(42, 86): if v.get_block(Vector3i(x, 13, z)) == 0: v.gen_set(Vector3i(x, 13, z), MapUtil.b("metal"))
	for id: String in ROOMS:   # an emergency lamp block in every room (the powered lamps come on top)
		var r2: Rect2i = ROOMS[id].rect
		v.gen_set(Vector3i(r2.position.x + r2.size.x / 2, 13, r2.position.y + r2.size.y / 2 + 2), MapUtil.b("lamp"))
	# furniture (protected block types): tables, bunks, shelves, crates
	_table(v, 61, 72, "log"); _table(v, 66, 72, "log"); _table(v, 61, 79, "log"); _table(v, 66, 79, "log")          # mess
	for z in [71, 74, 77]: MapUtil.fill(v, 44, 10, z, 46, 10, z, "planks"); MapUtil.fill(v, 44, 11, z, 44, 11, z, "red")     # dorm bunks
	for z in [72, 75, 78]: MapUtil.fill(v, 83, 10, z, 85, 10, z, "log")                                            # storage shelves
	MapUtil.fill(v, 74, 10, 70, 77, 11, 71, "planks"); MapUtil.fill(v, 74, 12, 70, 75, 12, 71, "planks")
	for x in [45, 50]: MapUtil.fill(v, x, 10, 55, x + 1, 11, 56, "brick")                                           # barracks lockers
	MapUtil.fill(v, 59, 10, 56, 61, 11, 57, "brick"); MapUtil.fill(v, 66, 10, 56, 68, 11, 57, "brick")             # armory cases
	MapUtil.fill(v, 74, 10, 56, 77, 12, 57, "metal"); MapUtil.fill(v, 74, 12, 56, 77, 12, 57, "neon_cyan")        # generator
	MapUtil.fill(v, 82, 10, 50, 84, 11, 52, "metal")                                                               # generator tank
	for x in [47, 52, 75, 80]: MapUtil.fill(v, x, 10, 63, x + 1, 10, 64, "brick")                                  # hall benches
	# the crate: a metal chest with a glowing lid, centre of the hall
	MapUtil.fill(v, CRATE.x, 10, CRATE.z, CRATE.x + 1, 10, CRATE.z + 1, "metal")
	MapUtil.fill(v, CRATE.x, 11, CRATE.z, CRATE.x + 1, 11, CRATE.z + 1, "obsidian")
	MapUtil.fill(v, CRATE.x, 12, CRATE.z, CRATE.x + 1, 12, CRATE.z + 1, "lamp")
	# floor stripes in front of the doors and the crate
	for d: Array in DOORS:
		var lo: Vector3i = d[6]; var hi: Vector3i = d[7]
		for x in range(lo.x - 1, hi.x + 2):
			for z in range(lo.z - 1, hi.z + 2):
				if v.get_block(Vector3i(x, 9, z)) != 0 and v.get_block(Vector3i(x, 10, z)) == 0: v.gen_set(Vector3i(x, 9, z), MapUtil.b("yellow") if (x + z) % 2 == 0 else MapUtil.b("black"))

func _table(v: VoxelWorld, x: int, z: int, key: String) -> void:
	MapUtil.fill(v, x, 10, z, x + 2, 10, z + 1, key)

func _windows(v: VoxelWorld) -> void:
	for w: Dictionary in window_list():
		var cells: Array = w.cells
		var n: Vector3i = w.normal
		for c: Vector3i in cells:
			v.gen_set(c - n, 0)    # inner layer open
			v.gen_set(c, MapUtil.b("planks"))   # boards in the outer layer
		# frame and sill glow
		for c: Vector3i in [cells[0], cells[2], cells[4]]:
			v.gen_set(c + Vector3i(0, -1, 0), MapUtil.b("yellow") if (c.x + c.z) % 2 == 0 else MapUtil.b("black"))
			v.gen_set(c + Vector3i(0, 2, 0), MapUtil.b("neon_pink"))
			v.gen_set(c - n + Vector3i(0, 2, 0), MapUtil.b("neon_pink"))

func _doors(v: VoxelWorld) -> void:
	for d: Array in DOORS:
		var key := "metal" if d[2] == "door" else "cobble"
		var lo: Vector3i = d[6]; var hi: Vector3i = d[7]
		MapUtil.fill(v, lo.x, lo.y, lo.z, hi.x, hi.y, hi.z, key)
		# a lamp above every door frame
		var mid := Vector3i((lo.x + hi.x) / 2, 13, (lo.z + hi.z) / 2)
		v.gen_set(mid, MapUtil.b("neon_pink") if d[2] == "debris" else MapUtil.b("neon_cyan"))

func _machines(v: VoxelWorld) -> void:
	for m: Array in MACHINES:
		var b: Vector3i = m[4]
		MapUtil.fill(v, b.x, 10, b.z, b.x + 1, 11, b.z + 1, "metal")
		MapUtil.fill(v, b.x, 12, b.z, b.x + 1, 12, b.z + 1, str(m[3]))
		MapUtil.fill(v, b.x, 13, b.z, b.x + 1, 13, b.z + 1, "metal")
		MapUtil.fill(v, b.x, 11, b.z, b.x + 1, 11, b.z, str(m[3]))

func _props_blocks(v: VoxelWorld, rng: RandomNumberGenerator) -> void:
	# wreckage and cover in the yard: low walls and rubble heaps
	for i in 18:
		var x := rng.randi_range(8, 118); var z := rng.randi_range(8, 118)
		if x > X0 - 10 and x < X1 + 10 and z > Z0 - 10 and z < Z1 + 10: continue
		var w := rng.randi_range(2, 4); var h := rng.randi_range(1, 2)
		MapUtil.fill(v, x, 10, z, x + w, 9 + h, z + 1, "cobble" if i % 3 else "concrete")
	for x in range(X0 - 6, X1 + 7, 6):   # fence posts along the front
		if x < X0 or x > X1: continue
		MapUtil.fill(v, x, 10, Z1 + 5, x, 11, Z1 + 5, "metal")

func build_decor(parent: Node3D) -> void:
	for p: Vector3 in [Vector3(30, G, 90), Vector3(98, G, 90), Vector3(30, G, 36), Vector3(98, G, 36)]:
		MapUtil.add_decor(parent, "city_streetlight", p, 0.0)
	for p: Vector3 in [Vector3(52, G, 90), Vector3(76, G, 91), Vector3(20, G, 64), Vector3(108, G, 60)]:
		MapUtil.add_decor(parent, "dungeon_barrier", p, 0.4)
	if Net.is_dedicated(): return
	for id: String in ROOMS:   # room names painted on the walls
		var r: Rect2i = ROOMS[id].rect
		var l := Label3D.new(); l.text = str(ROOMS[id].name).to_upper(); l.pixel_size = 0.006; l.font_size = 64; l.modulate = Color(0.75, 0.85, 0.9, 0.8)
		l.outline_size = 8; l.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y; l.position = Vector3(r.position.x + r.size.x * 0.5, 13.0, r.position.y + r.size.y * 0.5)
		l.no_depth_test = false; parent.add_child(l)

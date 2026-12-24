class_name TlRooms
extends RefCounted
## Team V5, Time Loop Co-op: the eight designed puzzle rooms, as data, and the builder that turns them into blocks.
## A room is 28 x 34 blocks, open to the sky. Local coordinates (lx, lz) are in blocks from the room's corner, the player starts at START.
## Controls (what ghosts and players press): "plate" is held while at least `need` bodies stand on it, "pulse" opens for `hold` seconds
## after somebody steps on it, "latch" stays on until the loop ends. A door opens when its rule holds: ["all", ids] or ["any", ids].
## "gate" doors are walls that go away, "bridge" doors are floor over a pit that appears. `solution` lists, for one player, the path of
## every loop (the last one is the one that reaches the exit); `solution2` the same for two players (list of loops, a list of paths each).
## A path is a list of waypoints [x, z] or [x, z, t]: walk there at 5 m/s, not arriving before t seconds (t -1: stay there until the loop ends).
## tests/v5_rooms.gd plays every solution through the real mode, so a room that cannot be solved fails the suite.
const W := 28
const D := 34
const COLS := 4
const FLOOR_Y := 4               ## the top of the floor; players stand at y 5
const WALL_H := 8
const DOOR_H := 4
const START := Vector2(13.5, 3.5)
const DESIGN_SPEED := 5.0
const PLATE_HALF := 1.5
const LOOP_SECONDS := 30.0
const SAMPLE_HZ := 10.0
const X0 := 4
const Z0 := [6, 56]
const FALL_Y := 4.2              ## below this a body has fallen into a pit

const ROOMS: Array[Dictionary] = [
	{"name": "First Echo", "par": 2, "hint": "Your last run is now a ghost. Let it hold the plate while you walk through the door.",
	 "hint1": "Stand on the red plate until the loop ends (%s skips ahead). Then your run comes back as a ghost and holds it while you walk through the door.",
	 "controls": {"A": {"kind": "plate", "pos": [5.5, 7.5], "color": "red"}},
	 "walls": [16], "doors": [{"id": "d1", "box": [11, 16, 14, 16], "color": "red", "rule": ["all", "A"]}],
	 "exit": [8, 29, 19, 33],
	 "solution": [[[[5.5, 7.5, -1]], [[13.0, 14.5, 4.0], [13.0, 31.0]]]], "solution2": []},
	{"name": "Two Keys", "par": 3, "hint": "Two plates, one door. One body cannot stand on both, but two ghosts can.",
	 "controls": {"A": {"kind": "plate", "pos": [5.5, 7.5], "color": "blue"}, "B": {"kind": "plate", "pos": [21.5, 7.5], "color": "blue"}},
	 "walls": [16], "doors": [{"id": "d1", "box": [11, 16, 14, 16], "color": "blue", "rule": ["all", "A", "B"]}],
	 "exit": [8, 29, 19, 33],
	 "solution": [[[[5.5, 7.5, -1]], [[21.5, 7.5, -1]], [[13.0, 14.5, 5.0], [13.0, 31.0]]]],
	 "solution2": [[[[5.5, 7.5, -1]], [[21.5, 7.5, -1]]], [[[13.0, 14.5, 5.0], [11.5, 31.0]], [[13.0, 14.5, 5.0], [14.5, 31.0]]]]},
	{"name": "Narrow Window", "par": 2, "hint": "The pink pad opens the door for two seconds only. The door is too far away to run to, so a ghost has to press the pad for you.",
	 "controls": {"P": {"kind": "pulse", "pos": [24.5, 2.5], "color": "neon_pink", "hold": 2.5}},
	 "walls": [30], "doors": [{"id": "d1", "box": [11, 30, 14, 30], "color": "orange", "rule": ["all", "P"]}],
	 "exit": [8, 31, 19, 33],
	 "solution": [[[[20.0, 2.5, 3.0], [24.5, 2.5, -1]], [[13.0, 28.5, 5.0], [13.0, 32.0]]]], "solution2": []},
	{"name": "Three Doors", "par": 4, "hint": "Every plate opens the door in front of the next one. Build the chain one ghost at a time.",
	 "controls": {"A": {"kind": "plate", "pos": [5.5, 6.5], "color": "red"}, "B": {"kind": "plate", "pos": [5.5, 15.5], "color": "green"},
		"C": {"kind": "plate", "pos": [5.5, 24.5], "color": "blue"}},
	 "walls": [10, 20, 28], "doors": [{"id": "d1", "box": [11, 10, 14, 10], "color": "red", "rule": ["all", "A"]},
		{"id": "d2", "box": [11, 20, 14, 20], "color": "green", "rule": ["all", "B"]}, {"id": "d3", "box": [11, 28, 14, 28], "color": "blue", "rule": ["all", "C"]}],
	 "exit": [8, 29, 19, 33],
	 "solution": [[[[5.5, 6.5, -1]],
		[[13.0, 8.5, 3.0], [13.0, 15.0], [5.5, 15.5, -1]],
		[[13.0, 8.5, 6.0], [13.0, 18.5], [13.0, 22.5], [5.5, 24.5, -1]],
		[[13.0, 8.5, 8.0], [13.0, 18.5], [13.0, 26.5], [13.0, 31.0]]]], "solution2": []},
	{"name": "Chord", "par": 3, "hint": "Three pads, three seconds each, and all of them have to be lit at once. Time your ghosts.",
	 "controls": {"B1": {"kind": "pulse", "pos": [3.5, 3.5], "color": "neon_pink", "hold": 3.0}, "B2": {"kind": "pulse", "pos": [24.5, 3.5], "color": "neon_pink", "hold": 3.0},
		"B3": {"kind": "pulse", "pos": [13.5, 17.5], "color": "neon_pink", "hold": 3.0}},
	 "walls": [22], "doors": [{"id": "d1", "box": [11, 22, 14, 22], "color": "purple", "rule": ["all", "B1", "B2", "B3"]}],
	 "exit": [8, 24, 19, 33],
	 "solution": [[[[3.5, 3.5, 8.0], [3.5, 3.5, -1]], [[24.5, 3.5, 8.4], [24.5, 3.5, -1]],
		[[13.5, 12.0, 6.0], [13.5, 17.5, 8.6], [13.0, 20.5], [13.0, 30.0]]]], "solution2": []},
	{"name": "Bridge Club", "par": 3, "hint": "Bridges only stand while their plate is held. The second plate is on the island between the gaps. A running jump will not make it.",
	 "controls": {"A": {"kind": "plate", "pos": [5.5, 4.5], "color": "red"}, "B": {"kind": "plate", "pos": [5.5, 17.5], "color": "blue"}},
	 "pits": [[1, 7, 26, 14], [1, 20, 26, 27]],
	 "doors": [{"id": "b1", "kind": "bridge", "box": [11, 7, 14, 14], "color": "red", "rule": ["all", "A"]},
		{"id": "b2", "kind": "bridge", "box": [11, 20, 14, 27], "color": "blue", "rule": ["all", "B"]}],
	 "exit": [8, 29, 19, 33],
	 "solution": [[[[5.5, 4.5, -1]], [[13.0, 5.5, 3.0], [13.0, 17.5], [5.5, 17.5, -1]], [[13.0, 5.5, 6.0], [13.0, 30.0]]]], "solution2": []},
	{"name": "Weighing In", "par": 3, "hint": "The yellow plate is heavy: it needs two bodies. Ghosts weigh as much as you do.",
	 "controls": {"H": {"kind": "plate", "pos": [13.5, 8.5], "color": "yellow", "need": 2}},
	 "walls": [16], "doors": [{"id": "d1", "box": [11, 16, 14, 16], "color": "yellow", "rule": ["all", "H"]}],
	 "exit": [8, 29, 19, 33],
	 "solution": [[[[13.5, 8.5, -1]], [[13.5, 8.5, -1]], [[13.0, 14.5, 4.0], [13.0, 31.0]]]],
	 "solution2": [[[[13.0, 8.5, -1]], [[14.0, 8.5, -1]]], [[[13.0, 14.5, 4.0], [11.5, 31.0]], [[13.0, 14.5, 4.0], [14.5, 31.0]]]]},
	{"name": "The Vault", "par": 5, "hint": "Two plates open the vault door, a third raises the bridge, and the last door opens for a single second. Four ghosts, one thief.",
	 "controls": {"A": {"kind": "plate", "pos": [5.5, 5.5], "color": "red"}, "B": {"kind": "plate", "pos": [22.5, 5.5], "color": "red"},
		"C": {"kind": "plate", "pos": [5.5, 12.5], "color": "blue"}, "P": {"kind": "pulse", "pos": [24.5, 25.5], "color": "neon_pink", "hold": 1.0}},
	 "walls": [10, 28], "pits": [[1, 15, 26, 22]],
	 "doors": [{"id": "d1", "box": [11, 10, 14, 10], "color": "red", "rule": ["all", "A", "B"]},
		{"id": "b1", "kind": "bridge", "box": [11, 15, 14, 22], "color": "blue", "rule": ["all", "C"]},
		{"id": "d2", "box": [11, 28, 14, 28], "color": "purple", "rule": ["all", "P"]}],
	 "exit": [8, 29, 19, 33],
	 "solution": [[[[5.5, 5.5, -1]], [[22.5, 5.5, -1]],
		[[13.0, 8.5, 5.0], [13.0, 12.0], [5.5, 12.5, -1]],
		[[13.0, 8.5, 8.0], [13.0, 13.0], [13.0, 24.0], [24.5, 25.5, 13.0], [24.5, 25.5, -1]],
		[[13.0, 8.5, 8.0], [13.0, 13.0], [13.0, 26.4, 11.0], [13.0, 31.0, 14.0]]]], "solution2": []},
]

static func count() -> int: return ROOMS.size()
static func room(i: int) -> Dictionary: return ROOMS[clampi(i, 0, ROOMS.size() - 1)]

## World position of the corner (lx = 0, lz = 0) of room i, at floor level.
static func origin(i: int) -> Vector3i: return Vector3i(X0 + (i % COLS) * (W + 2), 0, int(Z0[i / COLS]))

## Local (lx, lz) to a world point at the height of the floor surface.
static func world_pos(i: int, l: Vector2) -> Vector3:
	var o := origin(i)
	return Vector3(o.x + l.x, float(FLOOR_Y + 1), o.z + l.y)

## Where a player of a room stands at the start of a loop (up to eight, spread on the start pad).
static func start_pos(i: int, slot: int) -> Vector3:
	return world_pos(i, START + Vector2((float(slot % 4) - 1.5) * 1.3, 0.9 * float(slot / 4)))

## The room a world position is in, or -1.
static func room_at(p: Vector3) -> int:
	for i in ROOMS.size():
		var o := origin(i)
		if p.x >= o.x and p.x < o.x + W and p.z >= o.z and p.z < o.z + D: return i
	return -1

static func local_of(i: int, p: Vector3) -> Vector2:
	var o := origin(i)
	return Vector2(p.x - o.x, p.z - o.z)

static func exit_box(i: int) -> Rect2:
	var e: Array = room(i).exit
	return Rect2(float(e[0]), float(e[1]), float(e[2] - e[0]), float(e[3] - e[1]))

static func plate_rect(c: Dictionary) -> Rect2:
	var p: Array = c.pos
	return Rect2(float(p[0]) - PLATE_HALF, float(p[1]) - PLATE_HALF, PLATE_HALF * 2.0, PLATE_HALF * 2.0)

## The 3 x 3 floor cells of a control, as local cells.
static func plate_cells(c: Dictionary) -> Array[Vector2i]:
	var p: Array = c.pos
	var out: Array[Vector2i] = []
	for dz in 3:
		for dx in 3: out.append(Vector2i(int(floorf(float(p[0]))) - 1 + dx, int(floorf(float(p[1]))) - 1 + dz))
	return out

## Cells (local lx, ly, lz with ly relative to the floor surface block) of a door.
static func door_cells(d: Dictionary) -> Array[Vector3i]:
	var b: Array = d.box
	var out: Array[Vector3i] = []
	var bridge := str(d.get("kind", "gate")) == "bridge"
	var y0 := 0 if bridge else 1
	var y1 := 0 if bridge else DOOR_H
	for z in range(int(b[1]), int(b[3]) + 1):
		for x in range(int(b[0]), int(b[2]) + 1):
			for y in range(y0, y1 + 1): out.append(Vector3i(x, y, z))
	return out

## True when the rule of the door holds for the set of active controls.
static func rule_holds(rule: Array, active: Dictionary) -> bool:
	var ids: Array = rule.slice(1)
	if str(rule[0]) == "any": return ids.any(func(id: String): return bool(active.get(id, false)))
	return ids.all(func(id: String): return bool(active.get(id, false)))

# --- paths (tests and the hint ghosts) -----------------------------------------------------------------
## Where a walker following `path` from `start` is at time t.
static func path_pos(path: Array, t: float, start := START) -> Vector2:
	var cur := start
	var clock := 0.0
	for wp: Array in path:
		var to := Vector2(float(wp[0]), float(wp[1]))
		var travel := cur.distance_to(to) / DESIGN_SPEED
		var arrive := clock + travel
		if wp.size() > 2 and float(wp[2]) >= 0.0: arrive = maxf(arrive, float(wp[2]))
		var depart := arrive - travel
		if t < depart: return cur
		if t < arrive: return cur.lerp(to, (t - depart) / maxf(arrive - depart, 0.0001))
		cur = to; clock = arrive
	return cur

## Seconds a path needs to reach its last waypoint.
static func path_end(path: Array, start := START) -> float:
	var cur := start
	var clock := 0.0
	for wp: Array in path:
		var to := Vector2(float(wp[0]), float(wp[1]))
		var travel := cur.distance_to(to) / DESIGN_SPEED
		var arrive := clock + travel
		if wp.size() > 2 and float(wp[2]) >= 0.0: arrive = maxf(arrive, float(wp[2]))
		cur = to; clock = arrive
	return clock

# --- the map ---------------------------------------------------------------------------------------------
static func b(key: String) -> int: return Registry.block_id(key)

static func _fill(v: VoxelWorld, i: int, lx0: int, ly0: int, lz0: int, lx1: int, ly1: int, lz1: int, key: String) -> void:
	var o := origin(i)
	v.gen_fill(Vector3i(o.x + lx0, ly0, o.z + lz0), Vector3i(o.x + lx1, ly1, o.z + lz1), b(key))

## Writes room i into the voxel world: floor, walls, partitions, pits, plates, doors (closed), start pad and exit.
static func build(v: VoxelWorld, i: int) -> void:
	var r := room(i)
	_fill(v, i, 0, 1, 0, W - 1, FLOOR_Y, D - 1, "concrete")
	_fill(v, i, 0, FLOOR_Y, 0, W - 1, FLOOR_Y, D - 1, "stone")
	_fill(v, i, 1, FLOOR_Y, 1, W - 2, FLOOR_Y, D - 2, "concrete")
	for z in range(1, D - 1):   # a quiet pattern on the floor: every fourth tile a shade darker
		for x in range(1, W - 1):
			if ((x >> 2) + (z >> 2)) % 2 == 0: v.gen_set(Vector3i(origin(i).x + x, FLOOR_Y, origin(i).z + z), b("stone"))
	_fill(v, i, 0, FLOOR_Y + 1, 0, W - 1, FLOOR_Y + WALL_H, 0, "black")
	_fill(v, i, 0, FLOOR_Y + 1, D - 1, W - 1, FLOOR_Y + WALL_H, D - 1, "black")
	_fill(v, i, 0, FLOOR_Y + 1, 0, 0, FLOOR_Y + WALL_H, D - 1, "black")
	_fill(v, i, W - 1, FLOOR_Y + 1, 0, W - 1, FLOOR_Y + WALL_H, D - 1, "black")
	_fill(v, i, 0, FLOOR_Y + WALL_H, 0, W - 1, FLOOR_Y + WALL_H, 0, "orange")      # an amber rim
	_fill(v, i, 0, FLOOR_Y + WALL_H, D - 1, W - 1, FLOOR_Y + WALL_H, D - 1, "orange")
	_fill(v, i, 0, FLOOR_Y + WALL_H, 0, 0, FLOOR_Y + WALL_H, D - 1, "orange")
	_fill(v, i, W - 1, FLOOR_Y + WALL_H, 0, W - 1, FLOOR_Y + WALL_H, D - 1, "orange")
	for corner: Vector2i in [Vector2i(1, 1), Vector2i(W - 2, 1), Vector2i(1, D - 2), Vector2i(W - 2, D - 2)]:
		_fill(v, i, corner.x, FLOOR_Y + 1, corner.y, corner.x, FLOOR_Y + 3, corner.y, "metal")
		_fill(v, i, corner.x, FLOOR_Y + 4, corner.y, corner.x, FLOOR_Y + 4, corner.y, "lamp")
	for z: int in r.get("walls", []): _fill(v, i, 1, FLOOR_Y + 1, z, W - 2, FLOOR_Y + DOOR_H, z, "concrete")
	for pit: Array in r.get("pits", []):
		_fill(v, i, int(pit[0]), 1, int(pit[1]), int(pit[2]), FLOOR_Y, int(pit[3]), "air")
		_fill(v, i, int(pit[0]), 0, int(pit[1]), int(pit[2]), 0, int(pit[3]), "bedrock")
	for id: String in r.controls:
		var c: Dictionary = r.controls[id]
		for cell: Vector2i in plate_cells(c): _fill(v, i, cell.x, FLOOR_Y, cell.y, cell.x, FLOOR_Y, cell.y, str(c.color))
	for d: Dictionary in r.get("doors", []): set_door(v, i, d, false, b(str(d.color)))
	_fill(v, i, 11, FLOOR_Y, 2, 16, FLOOR_Y, 4, "orange")                           # the start pad
	var e: Array = r.exit
	_fill(v, i, int(e[0]), FLOOR_Y, int(e[1]), int(e[2]) - 1, FLOOR_Y, int(e[3]) - 2, "yellow")   # the exit
	_fill(v, i, int(e[0]), FLOOR_Y, int(e[1]), int(e[2]) - 1, FLOOR_Y, int(e[1]), "lamp")

## Writes the door cells: open or closed. `v` is the voxel world on the server (generation or play).
static func set_door(v: VoxelWorld, i: int, d: Dictionary, open: bool, solid_id: int, live := false) -> void:
	var o := origin(i)
	var bridge := str(d.get("kind", "gate")) == "bridge"
	var id := solid_id if (open == bridge) else 0
	for c: Vector3i in door_cells(d):
		var cell := Vector3i(o.x + c.x, FLOOR_Y + c.y, o.z + c.z)
		if live: v.set_block(cell, id)
		else: v.gen_set(cell, id)

static func set_control(v: VoxelWorld, i: int, c: Dictionary, on: bool) -> void:
	var o := origin(i)
	var id := b("lamp") if on else b(str(c.color))
	for cell: Vector2i in plate_cells(c): v.set_block(Vector3i(o.x + cell.x, FLOOR_Y, o.z + cell.y), id)

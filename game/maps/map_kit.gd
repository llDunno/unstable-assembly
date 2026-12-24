class_name MapKit
extends RefCounted
## Builders shared by the newer maps (harbour, topout, neon row, frostline, switchyard): shipping containers,
## stairs, discs, mirroring, and a few decor helpers. Everything is deterministic and writes through gen_set only.

static func b(key: String) -> int: return Registry.block_id(key)

## Fill that accepts its corners in any order.
static func f(v: VoxelWorld, a: Vector3i, c: Vector3i, key: String) -> void:
	v.gen_fill(a, c, b(key))

static func put(v: VoxelWorld, x: int, y: int, z: int, key: String) -> void:
	v.gen_set(Vector3i(x, y, z), b(key))

## A shipping container, 8 long, 3 wide, 3 high. (x, y, z) is the minimum corner; `colour` is a block key.
static func container(v: VoxelWorld, x: int, y: int, z: int, along_x: bool, colour: String) -> void:
	var sx := 8 if along_x else 3
	var sz := 3 if along_x else 8
	f(v, Vector3i(x, y, z), Vector3i(x + sx - 1, y + 2, z + sz - 1), colour)
	f(v, Vector3i(x, y, z), Vector3i(x + sx - 1, y, z + sz - 1), "black")                  # the base rail
	f(v, Vector3i(x, y + 2, z), Vector3i(x + sx - 1, y + 2, z + sz - 1), "metal")          # the roof
	f(v, Vector3i(x + 1 if along_x else x, y + 2, z if along_x else z + 1), Vector3i(x + sx - 2 if along_x else x + sx - 1, y + 2, z + sz - 1 if along_x else z + sz - 2), colour)
	# the door end: a darker steel face with a vertical bar
	if along_x:
		f(v, Vector3i(x + sx - 1, y + 1, z), Vector3i(x + sx - 1, y + 1, z + 2), "metal")
		put(v, x + sx - 1, y + 1, z + 1, "black")
	else:
		f(v, Vector3i(x, y + 1, z + sz - 1), Vector3i(x + 2, y + 1, z + sz - 1), "metal")
		put(v, x + 1, y + 1, z + sz - 1, "black")

## Steps rising from `y` (the first step's top is y) in the direction (dx, dz); `w` wide, centred on the line.
## Each step is a solid column down to `floor_y`.
static func stairs(v: VoxelWorld, x: int, floor_y: int, y: int, z: int, dx: int, dz: int, n: int, w: int, key: String) -> void:
	for i in n:
		var cx := x + dx * i
		var cz := z + dz * i
		if dx != 0: f(v, Vector3i(cx, floor_y, cz), Vector3i(cx, y + i, cz + w - 1), key)
		else: f(v, Vector3i(cx, floor_y, cz), Vector3i(cx + w - 1, y + i, cz), key)

## Filled disc (cylinder) of radius r around the cell (cx, cz).
static func disc(v: VoxelWorld, cx: int, cz: int, r: float, y0: int, y1: int, key: String) -> void:
	var ri := ceili(r)
	for dz in range(-ri, ri + 1):
		for dx in range(-ri, ri + 1):
			if dx * dx + dz * dz <= r * r: v.gen_fill(Vector3i(cx + dx, y0, cz + dz), Vector3i(cx + dx, y1, cz + dz), b(key))

## Hollow ring wall, one block thick.
static func ring(v: VoxelWorld, cx: int, cz: int, r: float, y0: int, y1: int, key: String) -> void:
	var ri := ceili(r) + 1
	for dz in range(-ri, ri + 1):
		for dx in range(-ri, ri + 1):
			var d := dx * dx + dz * dz
			if d <= r * r and d > (r - 1.2) * (r - 1.2): v.gen_fill(Vector3i(cx + dx, y0, cz + dz), Vector3i(cx + dx, y1, cz + dz), b(key))

## A streetlight-like post of blocks with a lamp on top.
static func lamp_post(v: VoxelWorld, x: int, y: int, z: int, h: int) -> void:
	f(v, Vector3i(x, y, z), Vector3i(x, y + h - 1, z), "metal")
	put(v, x, y + h, z, "lamp")

## Copies x in [0, 63] onto 127 - x for y in [0, y_max], swapping the block ids in `swap`.
static func mirror_x(v: VoxelWorld, swap: Dictionary, y_max: int) -> void:
	for y in range(0, y_max + 1):
		for z in 128:
			for x in 64:
				var id := v.get_block(Vector3i(x, y, z))
				if id != 0: v.gen_set(Vector3i(127 - x, y, z), swap.get(id, id))

## Window band on a wall: glass cells every `step` along x or z.
static func windows(v: VoxelWorld, x0: int, z0: int, x1: int, z1: int, y0: int, y1: int, step: int, key := "glass") -> void:
	if x0 == x1:
		for z in range(z0, z1 + 1): if (z - z0) % step < step - 1: f(v, Vector3i(x0, y0, z), Vector3i(x0, y1, z), key)
	else:
		for x in range(x0, x1 + 1): if (x - x0) % step < step - 1: f(v, Vector3i(x, y0, z0), Vector3i(x, y1, z0), key)

## Shorthand for a decor prop standing on the ground.
static func decor(parent: Node3D, id: String, x: float, y: float, z: float, yaw := 0.0) -> void:
	MapUtil.add_decor(parent, id, Vector3(x, y, z), yaw)

## A tower crane: lattice mast from `base` up to the cab at y = 40, a jib with a container hanging from it, a counterweight.
## (x, z) is the mast's minimum corner; `dir` is -1 for a jib towards z = 0, +1 for z = 127.
static func tower_crane(v: VoxelWorld, x: int, z: int, dir: int, base: int) -> void:
	for c: Vector2i in [Vector2i(0, 0), Vector2i(2, 0), Vector2i(0, 2), Vector2i(2, 2)]:
		f(v, Vector3i(x + c.x, base, z + c.y), Vector3i(x + c.x, 39, z + c.y), "yellow")
	f(v, Vector3i(x - 1, base, z - 1), Vector3i(x + 3, base, z + 3), "concrete")
	f(v, Vector3i(x - 1, base + 1, z - 1), Vector3i(x + 3, base + 1, z - 1), "black")
	for y in range(base + 3, 38, 4):
		for p: Vector2i in [Vector2i(1, 0), Vector2i(1, 2), Vector2i(0, 1), Vector2i(2, 1)]: put(v, x + p.x, y, z + p.y, "metal")
	for y in range(base + 2, 38, 4):   # cross braces
		put(v, x + 1, y, z + 1, "metal")
	# cab and slewing ring
	f(v, Vector3i(x - 1, 40, z - 1), Vector3i(x + 3, 40, z + 3), "metal")
	f(v, Vector3i(x, 41, z), Vector3i(x + 2, 42, z + 2), "white")
	f(v, Vector3i(x, 41, z + 1 + dir), Vector3i(x + 2, 42, z + 1 + dir), "glass")
	f(v, Vector3i(x, 43, z), Vector3i(x + 2, 43, z + 2), "yellow")
	f(v, Vector3i(x + 1, 44, z + 1), Vector3i(x + 1, 48, z + 1), "yellow")
	put(v, x + 1, 49, z + 1, "lamp")
	var jz0 := z + 1 + dir * 2
	var jz1 := z + 1 + dir * 27
	var lo := mini(jz0, jz1); var hi := maxi(jz0, jz1)
	f(v, Vector3i(x + 1, 41, lo), Vector3i(x + 1, 41, hi), "yellow")           # lower chord
	f(v, Vector3i(x + 1, 44, lo), Vector3i(x + 1, 44, hi), "yellow")           # upper chord, same length
	for i in range(0, 26, 3):                                                           # struts
		var zz := z + 1 + dir * (2 + i)
		f(v, Vector3i(x + 1, 42, zz), Vector3i(x + 1, 43, zz), "metal")
	f(v, Vector3i(x + 1, 45, z + 1), Vector3i(x + 1, 45, z + 1 + dir * 6), "metal")
	# counterweight behind the mast
	var cz := z + 1 - dir * 4
	f(v, Vector3i(x, 41, cz - 1), Vector3i(x + 2, 43, cz + 1), "concrete")
	f(v, Vector3i(x + 1, 41, z + 1 - dir * 3), Vector3i(x + 1, 41, z + 1 - dir * 2), "yellow")
	# the trolley, its cable and the container it carries
	var tz := z + 1 + dir * 14
	f(v, Vector3i(x + 1, 40, tz), Vector3i(x + 1, 40, tz), "metal")
	f(v, Vector3i(x + 1, 37, tz), Vector3i(x + 1, 39, tz), "black")
	f(v, Vector3i(x - 2, 36, tz), Vector3i(x + 4, 36, tz), "metal")
	container(v, x - 3, 33, tz - 1, true, "green" if dir < 0 else "orange")
	f(v, Vector3i(x - 3, 36, tz), Vector3i(x - 3, 36, tz), "black"); f(v, Vector3i(x + 4, 36, tz), Vector3i(x + 4, 36, tz), "black")

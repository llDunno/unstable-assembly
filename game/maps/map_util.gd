class_name MapUtil
extends RefCounted
## Helpers shared by the maps: block lookups, box fills, trees, decor bodies, spawn rings.

static func b(key: String) -> int: return Registry.block_id(key)

## Static set dressing. `base` is the middle of the bottom face; the body sits so that the model rests on it.
static func add_decor(parent: Node3D, id: String, base: Vector3, yaw := 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD; body.collision_mask = 0
	body.set_meta("kind", "decor")
	body.transform = prop_xf(id, base, yaw)
	for s: Shape3D in Registry.prop_shapes(id):
		var cs := CollisionShape3D.new(); cs.shape = s; body.add_child(cs)
	if not Net.is_dedicated(): body.add_child(Registry.prop_visual(id))
	parent.add_child(body)
	return body

## Transform of a prop's body centre for a prop standing on `base`.
static func prop_xf(id: String, base: Vector3, yaw := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), base + Vector3(0, Registry.prop_size(id).y * 0.5 + 0.02, 0))

## Feet transform at `pos` looking towards `target` (the game's forward is -Z).
static func face(pos: Vector3, target: Vector3) -> Transform3D:
	var d := target - pos; d.y = 0.0
	return Transform3D(Basis.looking_at(d, Vector3.UP) if d.length() > 0.01 else Basis(), pos)

static func fill(v: VoxelWorld, x0: int, y0: int, z0: int, x1: int, y1: int, z1: int, key: String) -> void:
	v.gen_fill(Vector3i(x0, y0, z0), Vector3i(x1, y1, z1), b(key))

## Hollow box: walls and optional floor/roof layers. Used by the town houses and arena cover.
static func shell(v: VoxelWorld, x0: int, y0: int, z0: int, x1: int, y1: int, z1: int, key: String) -> void:
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			v.gen_set(Vector3i(x, y, z0), b(key)); v.gen_set(Vector3i(x, y, z1), b(key))
		for z in range(z0, z1 + 1):
			v.gen_set(Vector3i(x0, y, z), b(key)); v.gen_set(Vector3i(x1, y, z), b(key))

## Blocky tree: log trunk and a rounded leaf crown. (x, y, z) is the cell the trunk starts in.
static func tree(v: VoxelWorld, rng: RandomNumberGenerator, x: int, y: int, z: int, trunk := 0) -> void:
	var h := trunk if trunk > 0 else rng.randi_range(4, 6)
	var log_id := b("log"); var leaf := b("leaves")
	for i in h: v.gen_set(Vector3i(x, y + i, z), log_id)
	var top := y + h
	for dy in range(-2, 2):
		var r := 2 if dy < 0 else 1
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if dy == 1 and absi(dx) + absi(dz) > 1: continue
				if r == 2 and absi(dx) == 2 and absi(dz) == 2 and rng.randf() < 0.6: continue
				var c := Vector3i(x + dx, top + dy, z + dz)
				if v.get_block(c) == 0: v.gen_set(c, leaf)

## Points on a ring around `centre`, facing it; `ground` maps (x, z) to the surface height.
static func ring(centre: Vector3, radius: float, n: int, ground: Callable, phase := 0.0) -> Array:
	var out := []
	for i in n:
		var a := phase + TAU * i / n
		var p := centre + Vector3(cos(a), 0, sin(a)) * radius
		p.y = ground.call(int(p.x), int(p.z))
		out.append(face(p, centre))
	return out

## Seeded generator so server and clients agree on decor.
static func rng(seed_value: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new(); r.seed = seed_value; return r

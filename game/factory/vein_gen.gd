class_name VeinGen
extends RefCounted
## Ore veins as a pure function of (seed, region): docs/FACTORY.md section 3. A vein is an ellipsoid of 40 to 400 ore cells; every 48 x 48 block
## region has its own roll for iron, copper, coal and clay, veins grow richer with the distance from the spawn, and a few "deep veins" per
## world never run out (a drill takes half speed from them). The same call gives the same veins on a server, a client and in a column
## generator, so large streamed maps can ask for any rectangle: `blobs_in(seed, rect, size, ground, spawn)`.
const REGION := 48
const KINDS := ["iron_ore", "copper_ore", "coal_ore", "clay"]
const CHANCE := [0.85, 0.6, 0.8, 0.5]            ## per region and kind
const DEEP_CELL := 64                             ## one deep vein candidate per this many blocks (a quarter as dense on worlds over 256), 3 to 4 in a default world
const REPLACES := ["stone", "cobble", "dirt", "gravel", "grass"]

## One vein: {kind (block key), c: Vector3i centre, r: Vector3 radii, deep: bool, id: int}.
static func _h(a: int, b: int, c: int, d: int) -> int:
	var h := (a * 73856093) ^ (b * 19349663) ^ (c * 83492791) ^ (d * 2654435761)
	h = (h ^ (h >> 13)) * 1274126177
	return (h ^ (h >> 16)) & 0x7fffffff

## Every vein whose centre lies in the rectangle (x, z in blocks). `ground` is a Callable(x, z) -> surface height; `spawn` the map's spawn
## point (veins are bigger far from it).
static func blobs_in(seed_v: int, rect: Rect2i, size: Vector3i, ground: Callable, spawn: Vector2) -> Array:
	var out: Array = []
	for rz in range(floori(float(rect.position.y) / REGION), floori(float(rect.end.y - 1) / REGION) + 1):
		for rx in range(floori(float(rect.position.x) / REGION), floori(float(rect.end.x - 1) / REGION) + 1):
			for k in KINDS.size():
				var h := _h(rx, rz, seed_v, k + 1)
				if float(h % 1000) / 1000.0 > float(CHANCE[k]): continue
				var x := rx * REGION + 6 + (h >> 4) % (REGION - 12)
				var z := rz * REGION + 6 + (h >> 11) % (REGION - 12)
				if not rect.has_point(Vector2i(x, z)): continue
				out.append(_make(seed_v, KINDS[k], x, z, h, size, ground, spawn, false, rx * 1000 + rz * 4 + k))
	out.append_array(deep_in(seed_v, rect, size, ground, spawn))
	return out

static func _make(seed_v: int, kind: String, x: int, z: int, h: int, size: Vector3i, ground: Callable, spawn: Vector2, deep: bool, id: int) -> Dictionary:
	var rich := 1.0 + clampf(Vector2(x, z).distance_to(spawn) / 140.0, 0.0, 1.0) * 0.8
	var rh := (3.0 + float((h >> 17) % 30) / 10.0) * (rich if not deep else 0.9)
	var rv := (2.0 + float((h >> 22) % 18) / 10.0) * (1.0 + (rich - 1.0) * 0.5)
	var g: int = ground.call(x, z)
	var y := g - 2 - (h >> 8) % 6
	if deep: y = g - 11 - (h >> 8) % 4
	y = clampi(y, 4, size.y - 4)
	return {"kind": kind, "c": Vector3i(x, y, z), "r": Vector3(rh, rv, rh * (0.8 + float((h >> 25) % 5) / 10.0)), "deep": deep, "id": id}

## The deep veins: iron, copper or coal, narrower and never exhausted. At least three and at most six in a default world.
static func deep_in(seed_v: int, rect: Rect2i, size: Vector3i, ground: Callable, spawn: Vector2) -> Array:
	var out: Array = []
	var cell := DEEP_CELL if maxi(size.x, size.z) <= 256 else DEEP_CELL * 4
	for gz in range(floori(float(rect.position.y) / cell), floori(float(rect.end.y - 1) / cell) + 1):
		for gx in range(floori(float(rect.position.x) / cell), floori(float(rect.end.x - 1) / cell) + 1):
			var h := _h(gx, gz, seed_v, 77)
			var x := gx * cell + 12 + (h >> 4) % (cell - 24)
			var z := gz * cell + 12 + (h >> 12) % (cell - 24)
			if x >= size.x - 8 or z >= size.z - 8 or not rect.has_point(Vector2i(x, z)): continue
			var d := Vector2(x, z).distance_to(spawn)
			if d < 24.0: continue
			out.append(_make(seed_v, KINDS[(h >> 18) % 3], x, z, h, size, ground, spawn, true, 900000 + gx * 100 + gz))
	return out

## True when the cell is inside the vein (with a little jitter so it is not a perfect egg).
static func inside(b: Dictionary, x: int, y: int, z: int) -> bool:
	var c: Vector3i = b.c
	var r: Vector3 = b.r
	var dx := float(x - c.x) / r.x; var dy := float(y - c.y) / r.y; var dz := float(z - c.z) / r.z
	var d := dx * dx + dy * dy + dz * dz
	var j := float(_h(x, y, z, int(b.id)) % 100) / 100.0 - 0.5
	return d + j * 0.35 <= 1.0

## Writes the veins into a world that is being generated (`v.gen_set`): only stone, cobble, dirt, gravel and grass turn into ore.
static func stamp(v: VoxelWorld, blobs: Array) -> int:
	var ids := {}
	for k: String in REPLACES: ids[Registry.block_id(k)] = true
	var n := 0
	for b: Dictionary in blobs:
		var c: Vector3i = b.c
		var r: Vector3 = b.r
		var ore := Registry.block_id(str(b.kind))
		for y in range(c.y - ceili(r.y), c.y + ceili(r.y) + 1):
			for z in range(c.z - ceili(r.z), c.z + ceili(r.z) + 1):
				for x in range(c.x - ceili(r.x), c.x + ceili(r.x) + 1):
					var cell := Vector3i(x, y, z)
					if not v.in_bounds(cell) or not inside(b, x, y, z): continue
					if ids.has(v.get_block(cell)):
						v.gen_set(cell, ore); n += 1
	return n

## The vein source for FactoryManager.vein_sources: deep veins give {item, units, deep: true} on their ore cells.
static func deep_source(blobs: Array, v: VoxelWorld) -> Callable:
	var deep: Array = blobs.filter(func(b: Dictionary) -> bool: return b.deep)
	return func(cell: Vector3i) -> Dictionary:
		for b: Dictionary in deep:
			var c: Vector3i = b.c
			if absi(cell.x - c.x) > 8 or absi(cell.z - c.z) > 8 or absi(cell.y - c.y) > 8: continue
			if not inside(b, cell.x, cell.y, cell.z): continue
			if v.get_block(cell) != Registry.block_id(str(b.kind)): continue
			var s := FactoryItems.source_of(str(b.kind))
			return {"item": str(s.get("item", "")), "units": int(s.get("units", 30)), "total": int(s.get("units", 30)), "deep": true} if not s.is_empty() else {}
		return {}

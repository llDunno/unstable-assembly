extends MapDef
## OWNER A. Frontier: a large generated continent for streamed worlds (also works small). Biomes (plains, forest,
## desert, snow, rock), mountains, lowland rivers and lakes carved as basins below sea level, spaghetti caves, an
## ocean at the world edge so the border is never visible. Every column is a pure function of (seed, size), so the
## server can create it on demand and the far terrain on clients can sample the same height function.
## Data layers for later systems: deposits() (ore and resource spots, also marked by exposed ore-coloured blocks) and
## sites() (flat, dry places for bases).
## Deadlands (survival against zombies): plan() puts sheds with loot, a radio tower, a truck park and an exit gate on dry flat
## ground on a spiral around the spawn; they are built into the columns (pure function of seed and size, like the terrain) and
## the map points of the mode (loot:<kind>, truck, radio, exit, poi) come from the same plan.

const DEPOSIT_CELL := 96
const SITE_CELL := 192
const BEACH := 0
const PLAIN := 1
const FOREST := 2
const DESERT := 3
const SNOW := 4
const ROCK := 5
const CAP := 6
const KINDS := ["coal", "iron", "copper", "sulfur", "quartz"]
const KIND_BLOCK := ["black", "brick", "orange", "yellow", "white"]

var _mx := Mutex.new()
var _seed := -1
var _sz := Vector3i.ZERO
var _land: FastNoiseLite
var _mtn: FastNoiseLite
var _reg: FastNoiseLite
var _riv: FastNoiseLite
var _lake: FastNoiseLite
var _temp: FastNoiseLite
var _moist: FastNoiseLite
var _cave_a: FastNoiseLite
var _cave_b: FastNoiseLite
var _cave_r: FastNoiseLite
var _sea := 0.0
var _id := {}
var _spawn_cache := []
var _centre_cache := Vector2.ZERO
var _pmx := Mutex.new()
var _plan_key := ""
var _plan_data := {}

func title() -> String: return "Frontier"
func description() -> String: return "A huge generated continent: forests, deserts, snowy peaks, rivers, lakes and caves. Made for exploring and building bases."
func modes() -> Array: return ["sandbox", "millrace", "deadlands"]
func large_ok() -> bool: return true
func default_size() -> Vector3i: return Vector3i(1024, 128, 1024)
func sea_level() -> float: return float(sea_cells()) - 0.12    ## the surface of a water cell just under the sea level (ChunkMesher.WATER_TOP)
func sea_cells() -> int: return roundi(float(size.y) * 0.3)
func sky() -> Dictionary:
	return LightLook.of("clear_day", {"sun_deg": Vector3(-52, 40, 0), "fog_begin": 140.0, "fog_end": 2600.0, "style": "far", "scatter": "", "sea": sea_level()})

# --- terrain function -------------------------------------------------------------------------------------

func _noise(freq: float, octaves: int, seed_off: int, ridged := false) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = _seed + seed_off; n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq; n.fractal_octaves = octaves
	n.fractal_type = FastNoiseLite.FRACTAL_RIDGED if ridged else FastNoiseLite.FRACTAL_FBM if octaves > 1 else FastNoiseLite.FRACTAL_NONE
	return n

## Builds the noise generators for the current seed and size (once; cheap to call).
func _ensure(sd := -1, sz := Vector3i.ZERO) -> void:
	var want_seed := sd if sd >= 0 else seed_value
	var want_size := sz if sz != Vector3i.ZERO else size
	_mx.lock()
	if _seed != want_seed or _sz != want_size:
		_seed = want_seed; _sz = want_size
		_land = _noise(0.0016, 4, 1); _mtn = _noise(0.0042, 4, 2, true); _reg = _noise(0.0011, 2, 3)
		_riv = _noise(0.0024, 3, 4); _lake = _noise(0.0031, 2, 5); _temp = _noise(0.0009, 2, 6); _moist = _noise(0.0013, 3, 7)
		_cave_a = _noise(0.035, 2, 8); _cave_b = _noise(0.035, 2, 9); _cave_r = _noise(0.004, 1, 10)
		_sea = roundf(_sz.y * 0.3)
		for k: String in ["grass", "dirt", "stone", "sand", "snow", "bedrock", "log", "leaves", "cobble", "ice", "black", "brick", "orange", "yellow", "white", "planks", "lamp", "metal"]:
			_id[k] = MapUtil.b(k)
		_spawn_cache = []
	_mx.unlock()

func _h(x: float, z: float) -> float:
	var hh := float(_sz.y)
	var d := minf(minf(x, _sz.x - x), minf(z, _sz.z - z))
	var margin := minf(300.0, 0.22 * minf(_sz.x, _sz.z))
	var mask := smoothstep(-24.0, margin, d)
	var land := _land.get_noise_2d(x, z) * 0.5 + 0.5
	var m := _mtn.get_noise_2d(x, z)
	m = clampf(m * 0.5 + 0.5, 0.0, 1.0)
	var region := smoothstep(0.38, 0.62, _reg.get_noise_2d(x, z) * 0.5 + 0.5)
	var h := _sea + 3.0 + (land - 0.32) * hh * 0.22 + m * m * region * hh * 0.5
	var low := 1.0 - smoothstep(_sea + 3.0, _sea + 16.0 * hh / 128.0, h)
	var river := 1.0 - smoothstep(0.012, 0.05, absf(_riv.get_noise_2d(x, z)))
	h = lerpf(h, _sea - 3.5, river * low)
	var lake := smoothstep(0.58, 0.7, _lake.get_noise_2d(x, z) * 0.5 + 0.5)
	h = lerpf(h, _sea - 5.5, lake * low)
	var floor_y := _sea - 12.0 * hh / 128.0 - 3.0
	return lerpf(floor_y, h, mask)

func _biome(x: float, z: float, h: float) -> int:
	var hh := float(_sz.y)
	if h <= _sea + 1.6: return BEACH
	if h > _sea + hh * 0.5: return CAP
	if h > _sea + hh * 0.34: return ROCK
	var t := _temp.get_noise_2d(x, z) * 0.5 + 0.5 - maxf(0.0, (h - _sea) / hh) * 0.9
	var mo := _moist.get_noise_2d(x, z) * 0.5 + 0.5
	if t < 0.3: return SNOW
	if t > 0.62 and mo < 0.5: return DESERT
	return FOREST if mo > 0.5 else PLAIN

func _surface_block(b: int) -> int:
	match b:
		BEACH, DESERT: return _id.sand
		SNOW, CAP: return _id.snow
		ROCK: return _id.stone
	return _id.grass

func _sub_block(b: int) -> int:
	match b:
		BEACH, DESERT: return _id.sand
		ROCK, CAP: return _id.stone
	return _id.dirt

static func _hash3(a: int, b: int, c: int) -> int:
	var h := (a * 73856093) ^ (b * 19349663) ^ (c * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	return (h ^ (h >> 16)) & 0x7fffffff

# --- far terrain, spawns, data layers -------------------------------------------------------------------------

func surface_y(x: float, z: float) -> float:
	_ensure()
	return maxf(_h(x, z), _sea)

func far_sample(x: float, z: float) -> Dictionary:
	_ensure()
	var h := _h(x, z)
	var b := _biome(x, z, h)
	var col := Color(0.3, 0.43, 0.2)
	match b:
		BEACH: col = Color(0.76, 0.7, 0.5)
		FOREST: col = Color(0.16, 0.3, 0.13)
		DESERT: col = Color(0.8, 0.69, 0.44)
		SNOW: col = Color(0.9, 0.93, 0.96)
		ROCK: col = Color(0.46, 0.45, 0.44)
		CAP: col = Color(0.95, 0.96, 0.98)
	if h < _sea - 1.0: col = Color(0.26, 0.36, 0.34)
	var n := _land.get_noise_2d(x * 5.0, z * 5.0) * 0.06
	return {"h": h, "color": Color(col.r + n, col.g + n, col.b + n)}

## The middle of the spawn ring: the first flat plain on a spiral from the middle of the world.
func _find_centre() -> Vector2:
	var c := Vector2(_sz.x, _sz.z) * 0.5
	for r in range(0, int(minf(_sz.x, _sz.z) * 0.35), 16):
		for k in maxi(1, r / 8):
			var a := TAU * k / maxf(1.0, r / 8.0)
			var p := c + Vector2(cos(a), sin(a)) * r
			var h := _h(p.x, p.y)
			if h > _sea + 3.0 and h < _sea + 14.0 and _biome(p.x, p.y, h) == PLAIN and _flat(p.x, p.y, 8.0, 3.0): return p
	return c

func spawns(_team: int) -> Array:
	_ensure()
	if _spawn_cache.is_empty():
		var best := _find_centre()
		var out := []
		for i in 12:
			var a := TAU * i / 12.0
			var p := (best + Vector2(cos(a), sin(a)) * 5.0).floor() + Vector2(0.5, 0.5)
			var tries := 0
			while _tree_near(int(p.x), int(p.y)) and tries < 8: p += Vector2(1, 0); tries += 1
			var y := float(clampi(floori(_h(p.x, p.y)), 1, _sz.y - 2))
			out.append(MapUtil.face(Vector3(p.x, y + 0.1, p.y), Vector3(best.x, y, best.y)))
		_spawn_cache = out
		_centre_cache = best
	return _spawn_cache

func _tree_near(x: int, z: int) -> bool:
	for o: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
		if _hash3(x + o.x, z + o.y, _seed + 5) % 1000 < 12: return true
	return false

## Pickups, drone spawns and vehicle spots on dry flat ground around the spawn area; the Deadlands tags (loot:<kind>, truck, radio,
## exit, poi, zombies, doors) come from plan().
func points(tag: String) -> Array:
	spawns(0)
	if tag.begins_with("loot:") or tag in ["truck", "radio", "exit", "poi", "zombies", "doors"]: return _plan_points(tag)
	var out := []
	var n := 8 if tag == "pickups" else 4
	var r := 18.0 if tag == "pickups" else (14.0 if tag == "vehicles" else 10.0)
	for i in n:
		var a := TAU * i / n + 0.3
		var x := floorf(_centre_cache.x + cos(a) * r) + 0.5; var z := floorf(_centre_cache.y + sin(a) * r) + 0.5
		var y := floorf(_h(x, z))
		match tag:
			"pickups": out.append(Vector3(x, y + 0.5, z))
			"drone_spawns": out.append(Vector3(x, y + 14.0, z))
			"vehicles": out.append(Vector3(x, y + 1.0, z))
	return out

func _flat(x: float, z: float, r: float, tol: float) -> bool:
	var lo := 1e9; var hi := -1e9
	for o: Vector2 in [Vector2.ZERO, Vector2(r, 0), Vector2(-r, 0), Vector2(0, r), Vector2(0, -r)]:
		var h := _h(x + o.x, z + o.y)
		lo = minf(lo, h); hi = maxf(hi, h)
	return hi - lo <= tol

func _deposit_at(gx: int, gz: int) -> Dictionary:
	var h := _hash3(gx, gz, _seed)
	if (h & 7) > 4: return {}
	var x := gx * DEPOSIT_CELL + 20 + (h >> 3) % (DEPOSIT_CELL - 40)
	var z := gz * DEPOSIT_CELL + 20 + (h >> 9) % (DEPOSIT_CELL - 40)
	if x < 8 or z < 8 or x > _sz.x - 8 or z > _sz.z - 8: return {}
	var y := _h(x, z)
	if y < _sea + 2.5 or y > _sea + _sz.y * 0.45: return {}
	var kind := (h >> 15) % KINDS.size()
	var r := 4.0 + (h >> 20) % 6
	return {"kind": KINDS[kind], "pos": Vector3(x, floorf(y), z), "radius": r, "amount": 400 + (h >> 4) % 1600, "block": _id[KIND_BLOCK[kind]]}

func deposits(rect: Rect2) -> Array:
	_ensure()
	var out := []
	for gz in range(floori(rect.position.y / DEPOSIT_CELL) - 1, floori(rect.end.y / DEPOSIT_CELL) + 2):
		for gx in range(floori(rect.position.x / DEPOSIT_CELL) - 1, floori(rect.end.x / DEPOSIT_CELL) + 2):
			var d := _deposit_at(gx, gz)
			if not d.is_empty() and rect.has_point(Vector2(d.pos.x, d.pos.z)):
				out.append({"kind": d.kind, "pos": d.pos, "radius": d.radius, "amount": d.amount})
	return out

func sites(rect: Rect2) -> Array:
	_ensure()
	var out := []
	for gz in range(floori(rect.position.y / SITE_CELL), floori(rect.end.y / SITE_CELL) + 1):
		for gx in range(floori(rect.position.x / SITE_CELL), floori(rect.end.x / SITE_CELL) + 1):
			var h := _hash3(gx, gz, _seed + 77)
			var x := gx * SITE_CELL + 30 + (h >> 3) % (SITE_CELL - 60)
			var z := gz * SITE_CELL + 30 + (h >> 11) % (SITE_CELL - 60)
			if x < 24 or z < 24 or x > _sz.x - 24 or z > _sz.z - 24 or not rect.has_point(Vector2(x, z)): continue
			var y := _h(x, z)
			if y > _sea + 3.0 and y < _sea + _sz.y * 0.3 and _flat(x, z, 14.0, 3.0) and _biome(x, z, y) <= FOREST:
				out.append({"kind": "base", "pos": Vector3(x, floorf(y), z), "radius": 14.0})
	return out

# --- Deadlands places -----------------------------------------------------------------------------------------

const KINDS_LOOT := ["house", "store", "medical", "garage", "gas", "farm", "industrial", "crash", "tower", "street", "wild", "camp"]
const SHED := 7                   ## footprint of a shed
const SHEDS := 24

## Where things stand: {sheds: [{x, z, y}], radio: {x, z, y}, exit: {x, z, y}, truck: Vector3}, built once per seed and size.
## Every position is a pure function of the terrain function, so server, clients and the column generator agree.
func plan() -> Dictionary:
	_ensure()
	var key := "%d:%d:%d:%d" % [_seed, _sz.x, _sz.y, _sz.z]
	_pmx.lock()
	if _plan_key != key:
		_plan_data = _make_plan()
		_plan_key = key
	var out := _plan_data
	_pmx.unlock()
	return out

func _site_ok(x: float, z: float, taken: Array) -> bool:
	if x < 40.0 or z < 40.0 or x > _sz.x - 40.0 or z > _sz.z - 40.0: return false
	var h := _h(x, z)
	if h < _sea + 3.0 or h > _sea + _sz.y * 0.28 or _biome(x, z, h) > FOREST or not _flat(x, z, 6.0, 2.0): return false
	for t: Vector2 in taken: if t.distance_to(Vector2(x, z)) < 22.0: return false
	return true

## The first fitting place on a small spiral around (x, z), or Vector2.INF.
func _near_site(x: float, z: float, taken: Array) -> Vector2:
	for r in range(0, 56, 6):
		for k in maxi(1, r / 3):
			var a := TAU * k / maxf(1.0, r / 3.0)
			var px := floorf(x + cos(a) * r) + 0.5; var pz := floorf(z + sin(a) * r) + 0.5
			if _site_ok(px, pz, taken): return Vector2(px, pz)
	return Vector2.INF

func _make_plan() -> Dictionary:
	var c := _find_centre()
	var reach := minf(_sz.x, _sz.z) * 0.4
	var taken: Array = [c]
	var sheds := []
	for i in SHEDS:
		var a := 0.7 + i * 2.399963
		var r := 50.0 + (reach - 50.0) * sqrt((i + 0.5) / SHEDS)
		var p := _near_site(c.x + cos(a) * r, c.y + sin(a) * r, taken)
		if p == Vector2.INF: continue
		taken.append(p)
		sheds.append({"x": int(p.x), "z": int(p.y), "y": clampi(floori(_h(p.x, p.y)), 4, _sz.y - 24)})
	var cand: Array[Vector2] = []
	for k in 24:
		var a := 2.1 + k * 0.26
		var p := _near_site(c.x + cos(a) * reach * 0.85, c.y + sin(a) * reach * 0.85, taken)
		if p != Vector2.INF and not cand.any(func(q: Vector2) -> bool: return q.distance_to(p) < 30.0): cand.append(p)
	var radio := {}
	var exit := {}
	if not cand.is_empty():   # the radio on the first fitting place, the exit on the one farthest from it
		var rp := cand[0]
		var ep := cand[0]
		for q in cand: if q.distance_to(rp) > ep.distance_to(rp): ep = q
		radio = {"x": int(rp.x), "z": int(rp.y), "y": clampi(floori(_h(rp.x, rp.y)), 4, _sz.y - 24)}
		if ep != rp: exit = {"x": int(ep.x), "z": int(ep.y), "y": clampi(floori(_h(ep.x, ep.y)), 4, _sz.y - 24)}
	var truck := Vector3.ZERO
	if not sheds.is_empty():
		var s: Dictionary = sheds[0]
		truck = Vector3(s.x + 0.5, s.y + 0.1, s.z + 7.5)
	return {"sheds": sheds, "radio": radio, "exit": exit, "truck": truck, "centre": c}

func _plan_points(tag: String) -> Array:
	var pl := plan()
	var sheds: Array = pl.sheds
	if tag.begins_with("loot:"):
		if sheds.is_empty(): return []
		var kind := KINDS_LOOT.find(tag.get_slice(":", 1))
		if kind < 0: return []
		var out := []
		for i in range(kind, sheds.size(), KINDS_LOOT.size()):   # kinds are dealt out over the sheds in turn
			var s: Dictionary = sheds[i]
			for o: Vector2 in [Vector2(-2, -2), Vector2(2, -2), Vector2(0, 2)]: out.append(Vector3(s.x + 0.5 + o.x, s.y + 0.1, s.z + 0.5 + o.y))
		if out.is_empty():
			var s: Dictionary = sheds[kind % sheds.size()]
			out.append(Vector3(s.x + 0.5, s.y + 0.1, s.z + 0.5))
		return out
	match tag:
		"truck": return [pl.truck] if pl.truck != Vector3.ZERO else [Vector3(pl.centre.x, _h(pl.centre.x, pl.centre.y) + 1.0, pl.centre.y)]
		"radio", "exit":
			var d: Dictionary = pl[tag]
			return [Vector3(d.x + 0.5, d.y + 0.1, d.z + 0.5)] if not d.is_empty() else [Vector3(pl.centre.x + 60.0, 40.0, pl.centre.y + 60.0)]
		"poi": return sheds.map(func(s: Dictionary) -> Vector3: return Vector3(s.x + 0.5, s.y + 0.1, s.z + 0.5))
	return []

## Builds the places that touch this column into `feat` (exact blocks, also air, so the ground inside is cleared).
func _structures(feat: Dictionary, x0: int, z0: int) -> void:
	var pl := plan()
	for s: Dictionary in pl.sheds:
		if absi(s.x - (x0 + 8)) < SHED / 2 + 15 and absi(s.z - (z0 + 8)) < SHED / 2 + 15: _shed(feat, x0, z0, s.x, s.y, s.z)
	for k: String in ["radio", "exit"]:
		var d: Dictionary = pl[k]
		if d.is_empty() or absi(d.x - (x0 + 8)) > 16 or absi(d.z - (z0 + 8)) > 16: continue
		if k == "radio": _tower(feat, x0, z0, d.x, d.y, d.z)
		else: _gate(feat, x0, z0, d.x, d.y, d.z)

func _s(feat: Dictionary, x0: int, z0: int, x: int, y: int, z: int, id: int) -> void:
	var lx := x - x0; var lz := z - z0
	if lx < 0 or lx > 15 or lz < 0 or lz > 15 or y < 1 or y >= _sz.y: return
	var l: Array = feat.get_or_add(y >> 4, [])
	l.append([((y & 15) << 8) | (lz << 4) | lx, id, 2])

## Air over a square around a place, so trees and bumps do not stand in the way.
func _clear(feat: Dictionary, x0: int, z0: int, cx: int, g: int, cz: int, r: int, top: int) -> void:
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var x := cx + dx; var z := cz + dz
			if x < x0 or x > x0 + 15 or z < z0 or z > z0 + 15: continue
			for y in range(g, g + top): _s(feat, x0, z0, x, y, z, 0)

## A shed: planks floor, walls three high, a roof, a doorway on the +z side, a lamp inside.
func _shed(feat: Dictionary, x0: int, z0: int, cx: int, g: int, cz: int) -> void:
	var h := SHED / 2
	_clear(feat, x0, z0, cx, g, cz, h + 3, 9)
	for dz in range(-h, h + 1):
		for dx in range(-h, h + 1):
			var x := cx + dx; var z := cz + dz
			if x < x0 or x > x0 + 15 or z < z0 or z > z0 + 15: continue
			var edge := absi(dx) == h or absi(dz) == h
			for y in range(g - 4, g - 1): _put(feat, x - x0, y, z - z0, _id.cobble, false)   # a foundation where the ground is lower
			_s(feat, x0, z0, x, g - 1, z, _id.planks)
			for y in range(g, g + 5):
				var wall := edge and y < g + 3
				if wall and dz == h and dx == 0 and y < g + 2: wall = false   # the doorway
				_s(feat, x0, z0, x, y, z, _id.planks if (wall or y == g + 3) else 0)
	_s(feat, x0, z0, cx - h + 1, g + 2, cz - h + 1, _id.lamp)

## The radio tower: a pad, four legs, a platform and a lamp on top, a console block on the pad.
func _tower(feat: Dictionary, x0: int, z0: int, cx: int, g: int, cz: int) -> void:
	_clear(feat, x0, z0, cx, g, cz, 6, 14)
	for dz in range(-3, 4):
		for dx in range(-3, 4):
			_s(feat, x0, z0, cx + dx, g - 1, cz + dz, _id.cobble)
			for y in range(g, g + 12): _s(feat, x0, z0, cx + dx, y, cz + dz, 0)
	for dz in [-2, 2]:
		for dx in [-2, 2]:
			for y in range(g, g + 10): _s(feat, x0, z0, cx + dx, y, cz + dz, _id.cobble)
	for dz in range(-2, 3):
		for dx in range(-2, 3): _s(feat, x0, z0, cx + dx, g + 10, cz + dz, _id.planks)
	_s(feat, x0, z0, cx, g + 11, cz, _id.lamp)
	_s(feat, x0, z0, cx, g, cz, _id.metal); _s(feat, x0, z0, cx, g + 1, cz, _id.black)
	_s(feat, x0, z0, cx + 1, g, cz, _id.lamp)

## The exit: two brick posts and a beam over the road, a lamp on each.
func _gate(feat: Dictionary, x0: int, z0: int, cx: int, g: int, cz: int) -> void:
	_clear(feat, x0, z0, cx, g, cz, 7, 10)
	for dz in range(-1, 2):
		for dx in range(-5, 6):
			_s(feat, x0, z0, cx + dx, g - 1, cz + dz, _id.cobble)
			for y in range(g, g + 8): _s(feat, x0, z0, cx + dx, y, cz + dz, 0)
	for dx in [-5, 5]:
		for y in range(g, g + 6): _s(feat, x0, z0, cx + dx, y, cz, _id.brick)
		_s(feat, x0, z0, cx + dx, g + 6, cz, _id.lamp)
	for dx in range(-5, 6): _s(feat, x0, z0, cx + dx, g + 5, cz, _id.brick)

# --- columns -----------------------------------------------------------------------------------------------

func generate(v: VoxelWorld, seed_v: int) -> void:
	size = v.size; seed_value = seed_v
	v.generate_columns(self, seed_v)

func column(cx: int, cz: int, sz: Vector3i, sd: int) -> Array:
	_ensure(sd, sz)
	var hh := sz.y
	var ny := hh >> 4
	var x0 := cx * 16; var z0 := cz * 16
	# padded ground heights and biomes (trees reach 3 blocks into neighbouring columns)
	const PAD := 4
	const W := 24
	var gh := PackedInt32Array(); gh.resize(W * W)
	var bio := PackedByteArray(); bio.resize(W * W)
	var hf := PackedFloat32Array(); hf.resize(W * W)
	for j in W:
		for i in W:
			var x := x0 + i - PAD; var z := z0 + j - PAD
			var h := _h(x + 0.5, z + 0.5)
			hf[j * W + i] = h
			gh[j * W + i] = clampi(floori(h), 1, hh - 2)
			bio[j * W + i] = _biome(x, z, h)
	var minh := 1 << 20; var maxh := 0
	for j in 16:
		for i in 16:
			var g := gh[(j + PAD) * W + i + PAD]
			minh = mini(minh, g); maxh = maxi(maxh, g)
	var feat := {}   # chunk layer -> [local index, block id, override]
	_trees(feat, gh, bio, x0, z0, hh, W, PAD)
	_ores(feat, gh, x0, z0, hh, W, PAD)
	_veins(feat, x0, z0)
	_structures(feat, x0, z0)
	# caves exist only in some columns
	var caves := _cave_r.get_noise_2d(x0 + 8, z0 + 8) > 0.05 and minh > 14
	var cave_hi := minh - 7
	var out: Array = []
	for cy in ny:
		var y0 := cy << 4
		var data := PackedByteArray()
		if y0 > maxh + 14:
			out.append(data); continue
		data.resize(4096)
		var plain_stone := cy > 0 and y0 + 15 < minh - 4 and not (caves and y0 < cave_hi and y0 + 15 > 8)
		if plain_stone:
			data.fill(_id.stone)
		else:
			_fill_chunk(data, cy, gh, bio, W, PAD, caves, cave_hi, x0, z0)
		for f: Array in feat.get(cy, []):
			var i: int = f[0]
			if f[2] is int and f[2] == 2: data[i] = f[1]
			elif f[2]:
				if data[i] != 0: data[i] = f[1]
			elif data[i] == 0: data[i] = f[1]
		out.append(data)
	return out

func _fill_chunk(data: PackedByteArray, cy: int, gh: PackedInt32Array, bio: PackedByteArray, W: int, PAD: int, caves: bool, cave_hi: int, x0: int, z0: int) -> void:
	var y0 := cy << 4
	var stone: int = _id.stone; var bedrock: int = _id.bedrock
	for z in 16:
		for x in 16:
			var k := (z + PAD) * W + x + PAD
			var g := gh[k]
			var top := _surface_block(bio[k]); var sub := _sub_block(bio[k])
			for y in 16:
				var gy := y0 + y
				if gy >= g: continue
				var i := (y << 8) | (z << 4) | x
				if gy == 0: data[i] = bedrock; continue
				var depth := g - 1 - gy
				var id := top if depth == 0 else (sub if depth < 4 else stone)
				if caves and gy < cave_hi and gy > 4:
					if absf(_cave_a.get_noise_3d(x0 + x, gy * 1.4, z0 + z)) < 0.07 and absf(_cave_b.get_noise_3d(x0 + x, gy * 1.4, z0 + z)) < 0.07:
						continue
				data[i] = id

func _trees(feat: Dictionary, gh: PackedInt32Array, bio: PackedByteArray, x0: int, z0: int, hh: int, W: int, PAD: int) -> void:
	var log_id: int = _id.log; var leaf: int = _id.leaves
	for j in range(1, W - 1):
		for i in range(1, W - 1):
			var k := j * W + i
			var b := bio[k]
			if b != FOREST and b != PLAIN and b != SNOW: continue
			var x := x0 + i - PAD; var z := z0 + j - PAD
			var h := _hash3(x, z, _seed + 5)
			var p := 9 if b == FOREST else (1 if b == PLAIN else 2)   # per 1000
			if h % 1000 >= p: continue
			var g := gh[k]
			if g <= _sea + 1 or g > hh - 24: continue
			var th := 4 + (h >> 10) % 3
			for t in th: _put(feat, i - PAD, g + t, j - PAD, log_id, false)
			var top := g + th
			for dy in range(-2, 2):
				var r := 2 if dy < 0 else 1
				for dz in range(-r, r + 1):
					for dx in range(-r, r + 1):
						if dy == 1 and absi(dx) + absi(dz) > 1: continue
						if r == 2 and absi(dx) == 2 and absi(dz) == 2 and ((h >> (4 + dx + dz * 3 + 8)) & 1) == 0: continue
						if dx == 0 and dz == 0 and dy < 0: continue
						_put(feat, i - PAD + dx, top + dy, j - PAD + dz, leaf, false)

func _ores(feat: Dictionary, gh: PackedInt32Array, x0: int, z0: int, hh: int, W: int, PAD: int) -> void:
	for gz in range(floori((z0 - 12.0) / DEPOSIT_CELL), floori((z0 + 28.0) / DEPOSIT_CELL) + 1):
		for gx in range(floori((x0 - 12.0) / DEPOSIT_CELL), floori((x0 + 28.0) / DEPOSIT_CELL) + 1):
			var d := _deposit_at(gx, gz)
			if d.is_empty(): continue
			var r: float = d.radius
			var px := int(d.pos.x); var pz := int(d.pos.z)
			for z in range(maxi(z0, int(pz - r)), mini(z0 + 16, int(pz + r) + 1)):
				for x in range(maxi(x0, int(px - r)), mini(x0 + 16, int(px + r) + 1)):
					var dist := Vector2(x - px, z - pz).length()
					if dist > r: continue
					var g := gh[(z - z0 + PAD) * W + x - x0 + PAD]
					var depth := 2 if dist > r * 0.6 else 5
					for dy in depth: _put(feat, x - x0, g - 1 - dy, z - z0, d.block, true)

## Iron, copper, coal and clay veins for the factory modes (VeinGen: a pure function of the seed, the same on every column and every machine, richer far from the spawn).
## They are ordinary ore blocks inside the stone, so a drill, a pickaxe and Sandbox all see them.
func _veins(feat: Dictionary, x0: int, z0: int) -> void:
	if _spawn_cache.is_empty(): spawns(0)
	var rect := Rect2i(x0 - 14, z0 - 14, 44, 44)
	var blobs: Array = VeinGen.blobs_in(_seed, rect, _sz, _vein_ground, _centre_cache)
	for b: Dictionary in _starter_veins():
		if rect.has_point(Vector2i((b.c as Vector3i).x, (b.c as Vector3i).z)): blobs.append(b)
	for b: Dictionary in blobs:
		var c: Vector3i = b.c
		var r: Vector3 = b.r
		var ore := Registry.block_id(str(b.kind))
		for z in range(maxi(z0, c.z - ceili(r.z)), mini(z0 + 16, c.z + ceili(r.z) + 1)):
			for x in range(maxi(x0, c.x - ceili(r.x)), mini(x0 + 16, c.x + ceili(r.x) + 1)):
				for y in range(c.y - ceili(r.y), c.y + ceili(r.y) + 1):
					if VeinGen.inside(b, x, y, z): _put(feat, x - x0, y, z - z0, ore, true)

## Iron and coal a short walk from the spawn and clay a little further, so that a factory world has a first hour wherever the seed puts the spawn.
func _starter_veins() -> Array:
	var sp := Vector2i(roundi(_centre_cache.x), roundi(_centre_cache.y))
	var out: Array = []
	var rows := [["iron_ore", Vector2i(18, 4), Vector3(4.6, 3.4, 4.2), 800001], ["coal_ore", Vector2i(20, 14), Vector3(3.6, 3.0, 3.4), 800002], ["clay", Vector2i(8, 24), Vector3(4.0, 2.4, 3.6), 800003]]
	for r: Array in rows:
		var p: Vector2i = sp + (r[1] as Vector2i)
		out.append({"kind": r[0], "c": Vector3i(p.x, _vein_ground(p.x, p.y) - 2, p.y), "r": r[2], "deep": false, "id": r[3]})
	return out

func _vein_ground(x: int, z: int) -> int: return clampi(floori(_h(x + 0.5, z + 0.5)), 1, _sz.y - 2)

## The deep veins of the whole world (they never run out); the factory asks for them when a Millrace world starts.
func veins(sd: int) -> Array:
	_ensure(sd, size)
	if _spawn_cache.is_empty(): spawns(0)
	return VeinGen.deep_in(sd, Rect2i(0, 0, _sz.x, _sz.z), _sz, _vein_ground, _centre_cache)

func _put(feat: Dictionary, lx: int, y: int, lz: int, id: int, override: bool) -> void:
	if lx < 0 or lx > 15 or lz < 0 or lz > 15 or y < 1 or y >= _sz.y: return
	var cy := y >> 4
	var l: Array = feat.get_or_add(cy, [])
	l.append([((y & 15) << 8) | (lz << 4) | lx, id, override])

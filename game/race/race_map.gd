class_name RaceMapBase
extends MapDef
## Team P2. Base of the race maps: a voxel terrain (the subclass says how high it is, `terrain(x, z)`), a race track ribbon dug and
## filled into it (RaceRibbon.bed), the ribbon's collision and mesh (build_decor, both sides), the gates, pit bays and grid.
## A subclass provides `make_track()`, `terrain()`, its sky and its scenery.
static var _cache := {}

func make_track() -> RaceTrack: return null
func terrain(_x: int, _z: int) -> int: return 8

## One track object per map class and process: the data is constant.
func track() -> RaceTrack:
	var key: String = get_script().resource_path
	if not _cache.has(key): _cache[key] = make_track().setup()
	return _cache[key]

func surface_y(x: float, z: float) -> float: return float(terrain(clampi(int(x), 0, 127), clampi(int(z), 0, 127)))
## Metres from the middle of a pit bay to where its builder stands: facing the bay, off the pad's edge (a pad reaches 4 m).
func stand() -> float: return 6.5
func spawns(_team: int) -> Array:
	var out := []
	for p: Vector3 in track().pits: out.append(MapUtil.face(p + Vector3(0, 0.05, stand()), p))
	return out

func points(tag: String) -> Array:
	var t := track()
	match tag:
		"pits": return t.pits
		"gates": return t.gates.map(func(g: Dictionary) -> Vector3: return g.pos)
		"pickups":   # sandbox use of the track: health and weapon pickups beside the pit bays
			return t.pits.slice(0, 8).map(func(p: Vector3) -> Vector3: return p + Vector3(0, 0.5, 6.0))
		"drone_spawns": return t.pits.slice(0, 4).map(func(p: Vector3) -> Vector3: return Vector3(p.x, minf(p.y + 8.0, 44.0), p.z))
		"vehicles": return t.pits.slice(0, 4).map(func(p: Vector3) -> Vector3: return p + Vector3(3.0, 1.2, 0))
	return []

func generate(v: VoxelWorld, seed_value: int) -> void:
	var t := track()
	var stone := MapUtil.b("stone"); var dirt := MapUtil.b("dirt"); var grass := MapUtil.b("grass"); var bedrock := MapUtil.b("bedrock")
	var snow := MapUtil.b("snow")
	var hs := PackedInt32Array(); hs.resize(128 * 128)
	for z in 128:
		for x in 128:
			var h := terrain(x, z)
			hs[z * 128 + x] = h
			v.gen_set(Vector3i(x, 0, z), bedrock)
			v.gen_fill(Vector3i(x, 1, z), Vector3i(x, h - 4, z), stone)
			v.gen_fill(Vector3i(x, h - 3, z), Vector3i(x, h - 2, z), dirt)
			v.gen_set(Vector3i(x, h - 1, z), snow if h > 38 else grass)
	var bed := RaceRibbon.bed(t.samples, t.closed)
	for key: Vector2i in bed:
		if key.x < 0 or key.y < 0 or key.x > 127 or key.y > 127: continue
		var target: int = bed[key]
		var h: int = hs[key.y * 128 + key.x]
		if target + 1 < h: v.gen_fill(Vector3i(key.x, target + 1, key.y), Vector3i(key.x, h + 1, key.y), 0)
		elif target + 1 > h: v.gen_fill(Vector3i(key.x, h, key.y), Vector3i(key.x, target, key.y), dirt)
		if target + 1 != h: v.gen_set(Vector3i(key.x, target, key.y), grass)
	for i in t.samples.size():   # a jump leaves a pit under the missing stretch
		var a := t.samples[i]
		if not a.gap: continue
		var b := t.samples[(i + 1) % t.samples.size()]
		for k in 5:
			var c := a.pos.lerp(b.pos, float(k) / 4.0)
			for dx in range(-8, 9): for dz in range(-8, 9):
				var q := Vector3i(floori(c.x) + dx, 0, floori(c.z) + dz)
				if Vector2(dx, dz).length() <= a.width * 0.5 + 2.0 and q.x >= 0 and q.z >= 0 and q.x < 128 and q.z < 128:
					v.gen_fill(Vector3i(q.x, 3, q.z), Vector3i(q.x, 30, q.z), 0)
	_scenery(v, MapUtil.rng(seed_value + 11), hs)

func _scenery(_v: VoxelWorld, _rng: RandomNumberGenerator, _hs: PackedInt32Array) -> void: pass

## Distance from (x, z) to the nearest track sample.
func off_track(x: float, z: float) -> float:
	var t := track()
	var best := INF
	for sm: RaceRibbon.Sample in t.samples:
		var d := Vector2(sm.pos.x - x, sm.pos.z - z).length() - sm.width * 0.5
		if d < best: best = d
	return best

func build_decor(parent: Node3D) -> void:
	var t := track()
	var holder := Node3D.new(); holder.name = "Track"; parent.add_child(holder)
	RaceRibbon.build(holder, t.samples, t.closed, not Net.is_dedicated(), t.palette)
	if not Net.is_dedicated(): t.build_gates(holder)
	_decor(parent)

func _decor(_parent: Node3D) -> void: pass

## A concrete pit bay with a coloured border: its centre is the first point of the bay list.
static func pit_pad(v: VoxelWorld, c: Vector3, col: String) -> void:
	var x := int(c.x); var z := int(c.z); var y := int(c.y) - 1
	MapKit.f(v, Vector3i(x - 4, y, z - 4), Vector3i(x + 4, y, z + 4), "concrete")
	for k in range(-4, 5):
		for e: Vector2i in [Vector2i(k, -4), Vector2i(k, 4), Vector2i(-4, k), Vector2i(4, k)]: MapKit.put(v, x + e.x, y, z + e.y, col)

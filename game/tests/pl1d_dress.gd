extends Node
## Map dressing test (polish wave 6, part two), offline: for each dressed map checks that
##  - every dress piece with collision stands on the ground (no floating) and does not sit inside blocks,
##  - nothing solid stands on a spawn point, a tagged point, or inside a prop that the map places,
##  - routes stay open: every ground cell that the player could reach from the first spawn without the dressing is still reachable with it,
##  - no block cluster of the map hangs in the air (the "upper rows of a wall float" fault),
##  - the voxel dressing (hall walls, Yard backdrop, wall art) changes the shape of the world only at the rim and in the Yard's backdrop strips: the play space, sight lines and routes are the same as without it,
##    and no tree is cut by or touches a building of the backdrop,
##  - the Vault Row gate frame never narrows the 5 x 5 gate, nothing but the start line stands within 9 m of a Gravel Ring spawn,
##  - the dedicated server builds the same collision from the same list and loads no dress mesh.
## Run: ./gd run -- --no-ui --no-save --test=res://tests/pl1d_dress.gd [-- --maps=yard,arena]
const MAPS := ["yard", "arena", "echo_works", "whisper_hall", "vault_row", "vault_row_day", "race_ring", "tidewater", "town", "surf_light", "machine_zoo"]
## Block clusters that are meant to hang (none today): "map:x,y,z" of any cell of the cluster.
const FLOATING_OK := []
var fails := 0

func _check(ok: bool, what: String) -> void:
	print("[pl1d_dress] ", "ok   " if ok else "FAIL ", what)
	if not ok: fails += 1

func _ready() -> void:
	get_tree().create_timer(170.0).timeout.connect(func() -> void: print("[pl1d_dress] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _run() -> void:
	var only := str(Config.args.get("maps", ""))
	for id: String in MAPS:
		if only != "" and not (id in only.split(",")): continue
		await _map(id)
	print("[pl1d_dress] ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	get_tree().quit(0 if fails == 0 else 1)

func _map(id: String) -> void:
	var m := Registry.new_map(id)
	var v := VoxelWorld.new(); add_child(v); v.setup(null)
	var t0 := Time.get_ticks_msec()
	m.generate(v, 1234)
	var t1 := Time.get_ticks_msec()
	v.finish_generation()
	var t2 := Time.get_ticks_msec()
	var decor := Node3D.new(); add_child(decor)
	m.build_decor(decor)
	var t3 := Time.get_ticks_msec()
	var boxes := _boxes(decor)
	var dress_meshes := 0
	for c in decor.get_children(): if c is MeshInstance3D and str(c.name).begins_with("dress_"): dress_meshes += 1
	print("[pl1d_dress] %s: generate %d ms, finish %d ms, decor %d ms, %d dress boxes, %d dress meshes" % [id, t1 - t0, t2 - t1, t3 - t2, boxes.size(), dress_meshes])
	# 0. the dedicated server builds the same collision from the same list and no dress mesh at all
	var had := Config.args.has("server")
	Config.args["server"] = true
	var srv := Node3D.new(); add_child(srv)
	m.build_decor(srv)
	var srv_boxes := _boxes(srv)
	var srv_meshes := 0
	for c in srv.get_children(): if c is MeshInstance3D and str(c.name).begins_with("dress_"): srv_meshes += 1
	if not had: Config.args.erase("server")
	var same := srv_boxes.size() == boxes.size()
	if same: for k in boxes.size(): if not (boxes[k][0] as Transform3D).is_equal_approx(srv_boxes[k][0]) or boxes[k][1] != srv_boxes[k][1]: same = false
	_check(same and srv_meshes == 0, "%s: the dedicated server gets the same %d collision boxes and %d dress meshes" % [id, boxes.size(), srv_meshes])
	srv.queue_free()
	# 1. solid pieces stand on the ground and are not inside blocks
	var bad_float := 0; var bad_in := 0
	for b: Array in boxes:
		var xf: Transform3D = b[0]; var size: Vector3 = b[1]
		var half := size * 0.5
		var low := xf.origin.y - half.y
		var ground := _ground_under(v, xf.origin)
		if ground == INF or absf(low - ground) > 0.35: bad_float += 1; print("[pl1d_dress]   floats: ", xf.origin, " low ", low, " ground ", ground)
		var inside := 0
		for sx in 3: for sz in 3: for sy in 2:
			var p := xf * Vector3((sx - 1) * half.x * 0.9, -half.y + 0.25 + sy * (size.y - 0.4), (sz - 1) * half.z * 0.9)
			if v.get_block(Vector3i(p.floor())) != 0: inside += 1
		if inside > 0: bad_in += 1; print("[pl1d_dress]   in blocks: ", xf.origin, " samples ", inside)
	_check(bad_float == 0, "%s: solid dress pieces rest on the ground (%d floating)" % [id, bad_float])
	_check(bad_in == 0, "%s: solid dress pieces do not clash with blocks (%d)" % [id, bad_in])
	# 1b. every piece (solid or not) rests on the ground unless it is marked "air" (wall mounts, stacks, planters) and is not buried in a block
	var floaters := 0; var buried := 0
	for l: Array in MapDress.placed_log:
		var o: Dictionary = l[2]; var p: Vector3 = l[1]
		var g := _ground_under(v, p)
		if g == INF or bool(o.get("air", false)): continue
		if absf(p.y - g) > 0.35: floaters += 1; print("[pl1d_dress]   piece ", l[0], " at ", p, " is ", p.y - g, " above the ground")
		elif v.get_block(Vector3i(floori(p.x), floori(p.y + 0.4), floori(p.z))) != 0: buried += 1; print("[pl1d_dress]   piece ", l[0], " at ", p, " is inside a block")
	_check(floaters == 0, "%s: no dress piece hovers above the ground (%d)" % [id, floaters])
	_check(buried == 0, "%s: no dress piece is buried in a block (%d)" % [id, buried])
	# 2. not on spawns, points, props
	var blocked := 0
	var spots: Array[Vector3] = []
	for t in 3: for xf: Transform3D in m.spawns(t): spots.append(xf.origin)
	for tag: String in ["pickups", "vehicles", "core_1", "core_2", "rafts", "pads"]: for p: Vector3 in m.points(tag): spots.append(p)
	for p: Vector3 in spots:
		for b: Array in boxes:
			if _box_near(b, p, 0.9): blocked += 1; print("[pl1d_dress]   on a spot ", p, " by box at ", (b[0] as Transform3D).origin)
	_check(blocked == 0, "%s: no solid dress piece within 0.9 m of a spawn or a tagged point (%d)" % [id, blocked])
	var hit_props := 0
	for pd: Dictionary in m.initial_props():
		var pxf: Transform3D = pd.xf; var ps := Registry.prop_size(pd.id)
		for b: Array in boxes:
			if _box_overlaps_aabb(b, AABB(pxf.origin - ps * 0.5 - Vector3.ONE * 0.1, ps + Vector3.ONE * 0.2)): hit_props += 1; print("[pl1d_dress]   prop ", pd.id, " at ", pxf.origin, " touches box ", (b[0] as Transform3D).origin)
	_check(hit_props == 0, "%s: no solid dress piece touches a placed prop (%d)" % [id, hit_props])
	# 3. routes stay open
	if not boxes.is_empty():
		var cut := _cut_off(v, m, boxes)
		_check(cut == 0, "%s: no ground becomes unreachable because of the dressing (%d cells)" % [id, cut])
	# 4. nothing hangs in the air
	var floating := _floating(v)
	for f: Array in floating: print("[pl1d_dress]   floating cluster of %d blocks, lowest cell %s" % [f[0], f[1]])
	var allowed := 0
	for f: Array in floating:
		if ("%s:%d,%d,%d" % [id, f[1].x, f[1].y, f[1].z]) in FLOATING_OK: allowed += 1
	_check(floating.size() == allowed, "%s: no block cluster hangs in the air (%d found)" % [id, floating.size() - allowed])
	# 5. the voxel dressing leaves the play space alone; no tree is cut by a building
	if id in VOXEL_DRESS: await _shape_diff(id, v)
	# 6. the gate frame of Vault Row keeps the gate wide open
	if id.begins_with("vault_row"): _gate_clear(m)
	# 7. no tall dress piece next to a spawn (it would fill the first view)
	var near := 0
	for l: Array in MapDress.placed_log:
		var p: Vector3 = l[1]
		var h := MapDress.size_of(l[0]).y
		if h * (l[3] as Vector3).y < 0.5: continue
		for t in 3: for xf: Transform3D in m.spawns(t):
			var lim := 9.0 if id == "race_ring" else 2.5
			if Vector2(p.x - xf.origin.x, p.z - xf.origin.z).length() < lim: near += 1; print("[pl1d_dress]   piece ", l[0], " at ", p, " is next to a spawn")
	_check(near == 0, "%s: nothing tall stands next to a spawn (%d)" % [id, near])
	decor.queue_free(); v.queue_free()
	await get_tree().process_frame

## Maps whose generate() has voxel dressing, and the strips where it may change the shape of the world (besides the 2-block rim).
const VOXEL_DRESS := ["yard", "arena", "echo_works", "whisper_hall", "vault_row", "vault_row_day"]
func _shape_zone(id: String, c: Vector3i) -> bool:
	if c.x < 2 or c.z < 2 or c.x > 125 or c.z > 125: return true
	if id.begins_with("vault_row"): return c.x < 6 or c.z < 6 or c.x > 121 or c.z > 121   # the warehouse fronts along the rim are five blocks deep, with a pier one block more
	if id == "yard": return c.z <= 30 or (c.x >= 105 and c.z >= 36 and c.z <= 56)
	return false

## Builds the map again without its voxel dressing and compares: an air block that becomes solid (or the other way) is allowed only in `_shape_zone`;
## then checks that no tree block is left next to a block the dressing changed.
func _shape_diff(id: String, on: VoxelWorld) -> void:
	MapDress.off = true
	var v2 := VoxelWorld.new(); add_child(v2); v2.setup(null)
	Registry.new_map(id).generate(v2, 1234)
	v2.finish_generation()
	MapDress.off = false
	var log_id := Registry.block_id("log"); var leaf := Registry.block_id("leaves")
	var changed := 0; var shape := 0; var bad := 0
	var cells: Array[Vector3i] = []
	for z in 128: for y in VoxelWorld.SIZE.y: for x in 128:
		var c := Vector3i(x, y, z)
		var a := v2.get_block(c); var b := on.get_block(c)
		if a == b: continue
		changed += 1
		if (a == 0) != (b == 0):
			shape += 1; cells.append(c)
			if not _shape_zone(id, c):
				bad += 1
				if bad <= 5: print("[pl1d_dress]   play space changed at ", c, " ", a, " -> ", b)
	_check(changed > 0, "%s: the voxel dressing exists (%d blocks differ)" % [id, changed])
	_check(bad == 0, "%s: the voxel dressing changes the shape of the world only at the rim and in its own strips (%d outside)" % [id, bad])
	# a tree block next to a changed cell, or a tree block that the dressing had to remove: only whole trees may go (no crown is cut)
	var leaning := 0
	for c: Vector3i in cells:
		if on.get_block(c) == 0: continue
		for dz in range(-1, 2): for dy in range(-1, 2): for dx in range(-1, 2):
			var n := on.get_block(c + Vector3i(dx, dy, dz))
			if n == log_id or n == leaf: leaning += 1
	_check(leaning == 0, "%s: no tree touches a block of the backdrop (%d)" % [id, leaning])
	v2.queue_free()

## The frame stands outside the gate blocks; none of its vertices may be inside the gate's opening (5 wide, 5 high).
func _gate_clear(m: MapDef) -> void:
	var inside := 0; var frames := 0
	var mesh: Mesh = load("res://assets/dress/door_frame.res")
	var verts: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for it: Array in m.dress():
		if it[0] != "door_frame": continue
		frames += 1
		var pos: Vector3 = it[1]; var sc: Vector3 = it[3]
		var team_gx := pos.x - 0.5
		var d: Dictionary = preload("res://assets/dress/dress_index.gd").INDEX["door_frame"]
		var foot := Vector3((d.min[0] + d.max[0]) * 0.5, d.min[1], (d.min[2] + d.max[2]) * 0.5)
		for p: Vector3 in verts:
			var w := pos + (p - foot) * sc
			# the opening: x from gate_x - 2 to gate_x + 3, y from the floor to 5 above it (the frame has a floor mat at its foot, under 0.5 m, that is no obstacle)
			if w.x > team_gx - 2.0 + 0.05 and w.x < team_gx + 3.0 - 0.05 and w.y > pos.y + 0.5 and w.y < pos.y + 5.0 - 0.05: inside += 1
	_check(frames == 2 and inside == 0, "vault_row: the %d gate frames leave the 5 x 5 gate opening clear (%d vertices inside it)" % [frames, inside])

## [[Transform3D of the box centre, size]] of every box in the dress bodies of `decor`.
func _boxes(decor: Node) -> Array:
	var out := []
	for c in decor.get_children():
		if c is StaticBody3D and c.name == "DressBody":
			for cs in c.get_children():
				if cs is CollisionShape3D: out.append([(c as Node3D).transform * (cs as CollisionShape3D).transform, ((cs as CollisionShape3D).shape as BoxShape3D).size])
	return out

## Height of the first solid block's top under (x, z) searching down from above `p`, or INF.
func _ground_under(v: VoxelWorld, p: Vector3) -> float:
	var x := int(floor(p.x)); var z := int(floor(p.z))
	for y in range(mini(int(p.y) + 2, VoxelWorld.SIZE.y - 1), -1, -1):
		if v.get_block(Vector3i(x, y, z)) != 0: return float(y + 1)
	return INF

func _box_near(b: Array, p: Vector3, margin: float) -> bool:
	var local: Vector3 = (b[0] as Transform3D).affine_inverse() * p
	var h: Vector3 = (b[1] as Vector3) * 0.5 + Vector3(margin, 0.0, margin)
	return absf(local.x) <= h.x and absf(local.z) <= h.z and p.y >= (b[0] as Transform3D).origin.y - (b[1] as Vector3).y * 0.5 - 1.8 and p.y <= (b[0] as Transform3D).origin.y + (b[1] as Vector3).y * 0.5 + 0.2

func _box_overlaps_aabb(b: Array, a: AABB) -> bool:
	var xf: Transform3D = b[0]; var h: Vector3 = (b[1] as Vector3) * 0.5
	for sx in 3: for sy in 3: for sz in 3:
		if a.has_point(xf * Vector3((sx - 1) * h.x, (sy - 1) * h.y, (sz - 1) * h.z)): return true
	var inv := xf.affine_inverse()
	for sx in 3: for sy in 3: for sz in 3:
		var corner := a.position + a.size * Vector3(sx * 0.5, sy * 0.5, sz * 0.5)
		var l := inv * corner
		if absf(l.x) <= h.x and absf(l.y) <= h.y and absf(l.z) <= h.z: return true
	return false

## The walkable cells reachable from the first spawn without the dressing that are not reachable with it, not counting the cells the boxes cover.
func _cut_off(v: VoxelWorld, m: MapDef, boxes: Array) -> int:
	var sp: Array = m.spawns(0)
	if sp.is_empty(): return 0
	var start := Vector2i(int((sp[0] as Transform3D).origin.x), int((sp[0] as Transform3D).origin.z))
	var covered := {}
	for b: Array in boxes:
		var xf: Transform3D = b[0]; var h: Vector3 = (b[1] as Vector3) * 0.5
		var r := h.length() + 0.5
		for z in range(int(xf.origin.z - r), int(xf.origin.z + r) + 1):
			for x in range(int(xf.origin.x - r), int(xf.origin.x + r) + 1):
				var l := xf.affine_inverse() * Vector3(x + 0.5, xf.origin.y, z + 0.5)
				if absf(l.x) <= h.x + 0.35 and absf(l.z) <= h.z + 0.35: covered[Vector2i(x, z)] = true
	var heights := {}
	var open := _bfs(v, start, {}, heights)
	var with := _bfs(v, start, covered, heights)
	var cut := 0
	for c: Vector2i in open: if not with.has(c) and not covered.has(c): cut += 1
	return cut

func _bfs(v: VoxelWorld, start: Vector2i, blocked: Dictionary, heights: Dictionary) -> Dictionary:
	var seen := {start: true}
	var queue := [start]
	var i := 0
	while i < queue.size():
		var c: Vector2i = queue[i]; i += 1
		var h := _height(v, c, heights)
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n := c + d
			if seen.has(n) or n.x < 0 or n.y < 0 or n.x >= VoxelWorld.SIZE.x or n.y >= VoxelWorld.SIZE.z or blocked.has(n): continue
			var nh := _height(v, n, heights)
			if nh < 0 or absi(nh - h) > 1: continue
			seen[n] = true; queue.append(n)
	return seen

## Height of the top solid block + 1 at a column that has two blocks of air above it; -1 when the cell is not walkable (water, ledge).
func _height(v: VoxelWorld, c: Vector2i, cache: Dictionary) -> int:
	if cache.has(c): return cache[c]
	var h := -1
	for y in range(VoxelWorld.SIZE.y - 3, -1, -1):
		if v.get_block(Vector3i(c.x, y, c.y)) != 0:
			if v.get_block(Vector3i(c.x, y + 1, c.y)) == 0 and v.get_block(Vector3i(c.x, y + 2, c.y)) == 0: h = y + 1
			break
	cache[c] = h
	return h

## Clusters of solid blocks (6-neighbour) that touch neither the bottom layer nor the edge of the world's lowest bedrock: [[size, lowest cell]].
func _floating(v: VoxelWorld) -> Array:
	var out := []
	var seen := {}
	var sx: int = VoxelWorld.SIZE.x; var sy: int = VoxelWorld.SIZE.y; var sz: int = VoxelWorld.SIZE.z
	var grounded := {}
	# flood from y = 0 upwards through solid cells: everything reached is supported
	var queue: Array[Vector3i] = []
	for z in sz: for x in sx:
		if v.get_block(Vector3i(x, 0, z)) != 0: grounded[Vector3i(x, 0, z)] = true; queue.append(Vector3i(x, 0, z))
	var i := 0
	while i < queue.size():
		var c: Vector3i = queue[i]; i += 1
		for d: Vector3i in [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]:
			var n := c + d
			if n.x < 0 or n.y < 0 or n.z < 0 or n.x >= sx or n.y >= sy or n.z >= sz or grounded.has(n): continue
			var id := v.get_block(n)
			if id == 0 or id == Registry.block_id("water"): continue
			grounded[n] = true; queue.append(n)
	for z in sz: for y in sy: for x in sx:
		var c := Vector3i(x, y, z)
		if seen.has(c) or grounded.has(c): continue
		var id := v.get_block(c)
		if id == 0 or id == Registry.block_id("water"): continue
		var cluster := 1; var low := c
		var q: Array[Vector3i] = [c]; seen[c] = true
		var j := 0
		while j < q.size():
			var cc: Vector3i = q[j]; j += 1
			for d: Vector3i in [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]:
				var n := cc + d
				if n.x < 0 or n.y < 0 or n.z < 0 or n.x >= sx or n.y >= sy or n.z >= sz or seen.has(n) or grounded.has(n): continue
				var nid := v.get_block(n)
				if nid == 0 or nid == Registry.block_id("water"): continue
				seen[n] = true; q.append(n); cluster += 1
				if n.y < low.y: low = n
		out.append([cluster, low])
	return out

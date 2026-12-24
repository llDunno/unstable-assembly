class_name PUtil
extends RefCounted
## OWNER P. Helpers shared by the party modes: message ids 200-219, weapon lookups, spot and spawn picking at run
## time, AFK tracking and small client-side drawing helpers.
const KOTH := 200         ## S->C [zone pos, radius, status 0 free 1 held 2 contested, key, ffa, move in, warn, next pos, rows]
const GG_STATE := 201     ## S->C [[peer, level] ..., leader peer]
const GG_PROTECT := 202   ## S->C one player [seconds of spawn protection]
const HS_BLIND := 203     ## S->C [seconds, text] black screen for the frozen seekers, 0 clears
const HS_WHISTLE := 204   ## C->S []
const HS_PULSE := 205     ## S->C one seeker [direction (unit, flat), distance band in metres]
const TR_ROLE := 207      ## S->C one player [role, [fellow saboteur ids], credits]
const TR_PUBLIC := 208    ## S->C everyone [inspector peer id or 0]
const TR_BUY := 209       ## C->S [item id]
const TR_SHOP := 210      ## S->C one player [credits, [owned counts]]
const TR_INSPECT := 211   ## S->C one player [[lines]]
const TR_DETONATE := 212  ## C->S []
const TR_BODIES := 213    ## S->C everyone [[body prop ids]]
const TR_TOAST := 214     ## S->C one player [text]

const AFK_SECONDS := 40.0

static func weapon_def(cause: String) -> Dictionary:
	var key := cause.to_lower()
	if Registry.weapons.has(key): return Registry.weapons[key]
	for id: String in Registry.weapons:
		if String(Registry.weapons[id].get("name", "")).to_lower() == key: return Registry.weapons[id]
	return {}

static func is_melee(cause: String) -> bool:
	return String(weapon_def(cause).get("type", "")) == "melee"

## Short word for the kind of damage that killed somebody (used on inspected bodies).
static func cause_kind(cause: String) -> String:
	var t := String(weapon_def(cause).get("type", ""))
	match t:
		"gun": return "gunfire"
		"melee": return "a melee weapon"
		"projectile", "thrown": return "an explosive"
	match cause:
		"explosion": return "an explosion"
		"fall", "void": return "a fall"
		"electric": return "an electric shock"
		"turret": return "a turret"
		"cactus": return "a cactus"
		"crash": return "a crash"
	return "something else"

## The first weapon id of `ids` that exists in the catalogue, else `fallback`.
static func weapon_or(id: String, fallback: String) -> String:
	return id if Registry.weapons.has(id) else fallback

## True on a dedicated server and on test bots started with --no-ui: nothing is drawn there.
static func no_visuals() -> bool: return Net.is_dedicated() or Config.args.has("no-ui")

static func flat(v: Vector3) -> Vector3: return Vector3(v.x, 0.0, v.z)

static func hdist(a: Vector3, b: Vector3) -> float: return flat(a).distance_to(flat(b))

## Flat open ground for zones and decoys, chosen from the loaded voxels at run time: the surface inside
## `radius` varies by at most one block. Falls back to the map's spawn and pickup points.
## Boxes of the map's ready-made buildings and other decor, which VoxelWorld heights know nothing about.
static func decor_boxes(world: World) -> Array[AABB]:
	var out: Array[AABB] = []
	for cs: CollisionShape3D in world.decor.find_children("*", "CollisionShape3D", true, false):
		var xf := world.decor.global_transform.affine_inverse() * cs.global_transform
		var box := AABB()
		if cs.shape is ConvexPolygonShape3D:
			var pts := (cs.shape as ConvexPolygonShape3D).points
			if pts.is_empty(): continue
			box = AABB(xf * pts[0], Vector3.ZERO)
			for p in pts: box = box.expand(xf * p)
		elif cs.shape is BoxShape3D:
			var s := (cs.shape as BoxShape3D).size
			box = xf * AABB(-s * 0.5, s)
		else: continue
		out.append(box)
	return out

## True when a standing person at `feet` (with `margin` around) would touch decor; roads and pavements do not count.
static func inside_decor(boxes: Array[AABB], feet: Vector3, margin := 0.6) -> bool:
	var body := AABB(feet + Vector3(-margin, 0.45, -margin), Vector3(margin * 2.0, 1.5, margin * 2.0))
	for b in boxes: if b.intersects(body): return true
	return false

## A slightly fat standing capsule fits at `feet` among blocks, decor and props.
static func _body_free(world: World, feet: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var c := CapsuleShape3D.new(); c.radius = 0.45; c.height = 1.8
	q.shape = c; q.collision_mask = Layers.WORLD | Layers.PROPS; q.transform = Transform3D(Basis(), feet + Vector3(0, 0.95, 0))
	return world.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

## Every column of the disc, not only every third: a wall one block wide must not run through a hill.
static func _flat_fine(world: World, at: Vector3, r: int, memo: Dictionary, key: Array) -> bool:
	var v := world.voxels
	var id: Vector3 = key[0]
	if memo.has(id): return memo[id]
	var x := int(at.x); var z := int(at.z)
	var lo := int(at.y); var hi := lo
	var tol := 3 if r > 3 else 1
	for b in range(-r, r + 1):
		for a in range(-r, r + 1):
			var h := v.height_at(x + a, z + b)
			lo = mini(lo, h); hi = maxi(hi, h)
		if hi - lo > tol: break
	memo[id] = hi - lo <= tol and _body_free(world, at)
	return memo[id]

static func flat_spots(world: World, count: int, radius: float, sep: float) -> Array[Vector3]:
	var cands: Array = []
	var v := world.voxels
	var r := int(radius)
	for x in range(12, 116, 4):
		for z in range(12, 116, 4):
			var h0 := v.height_at(x, z)
			if h0 < 1: continue
			if float(h0) - world.map.surface_y(x, z) > 1.5: continue   # roofs, towers and crowns are not open ground
			var lo := h0; var hi := h0
			for a in range(-r, r + 1, 3):
				for b in range(-r, r + 1, 3):
					var h := v.height_at(x + a, z + b)
					lo = mini(lo, h); hi = maxi(hi, h)
			if hi - lo <= 2 and v.get_block(Vector3i(x, h0, z)) == 0:
				cands.append([Vector3(x + 0.5, h0, z + 0.5), hi - lo])
	var solid := decor_boxes(world)
	var board := RecordBoard.nominal_spot(world.map)   # the record board settles within a few metres of it (clients only)
	cands = cands.filter(func(c: Array): return not inside_decor(solid, c[0], clampf(radius * 0.5, 1.0, 3.0)) and hdist(c[0], board) > 11.0)
	for c: Array in cands: c.append(inside_decor(solid, c[0], minf(radius, 6.0)))   # the whole zone clear of buildings is better
	cands.shuffle()
	cands.sort_custom(func(a: Array, b: Array): return a[2] < b[2] if a[2] != b[2] else a[1] < b[1])
	var out: Array[Vector3] = []
	var checked := {}   ## candidate index -> passed the one-block-resolution check (1-wide walls hide between the coarse samples)
	for c: Array in cands:
		if not _flat_fine(world, c[0], r, checked, c): continue
		var ok := true
		for o: Vector3 in out: if hdist(o, c[0]) < sep: ok = false; break
		if ok: out.append(c[0])
		if out.size() >= count: break
	if out.size() < count / 2:
		out.clear()
		for c: Array in cands:
			if not _flat_fine(world, c[0], r, checked, c): continue
			var ok := true
			for o: Vector3 in out: if hdist(o, c[0]) < sep * 0.5: ok = false; break
			if ok: out.append(c[0])
			if out.size() >= count: break
	if out.size() < 4:   # last resort: the map's own spawn and pickup points, standing on the ground and clear of geometry
		var pts: Array = []
		for p: Vector3 in world.map.points("pickups"): pts.append(Vector3(p.x, v.height_at(int(p.x), int(p.z)), p.z))
		for t in [0, 1, 2]: for xf: Transform3D in world.map.spawns(t): pts.append(xf.origin)
		pts.shuffle()
		for p: Vector3 in pts:
			if not world.spot_free(p) or inside_decor(solid, p, 1.0) or not _flat_fine(world, p, mini(r, 3), {}, [p]): continue
			var ok := true
			for o: Vector3 in out: if hdist(o, p) < sep * 0.5: ok = false; break
			if ok: out.append(p)
			if out.size() >= mini(count, 4): break
	return out

## `at` itself, or the nearest of a few nearby points where a loot item (a 0.3 m ball) is not inside a prop or block.
static func free_item_pos(world: World, at: Vector3) -> Vector3:
	var q := PhysicsShapeQueryParameters3D.new()
	var sph := SphereShape3D.new(); sph.radius = 0.3
	q.shape = sph; q.collision_mask = Layers.WORLD | Layers.PROPS
	var space := world.get_world_3d().direct_space_state
	var tries: Array[Vector3] = [Vector3.ZERO]
	for r: float in [0.9, 1.5, 2.2]: for k in 8: tries.append(Vector3(cos(k * TAU / 8.0), 0, sin(k * TAU / 8.0)) * r)
	for off: Vector3 in tries:
		q.transform = Transform3D(Basis(), at + off)
		if space.intersect_shape(q, 1).is_empty(): return at + off
	return at

const SPAWN_PROTECT := 1.5   ## seconds of protection after a respawn (ends with the first shot)
const SPAWN_FAR := 15.0      ## nobody respawns closer than this to a living enemy while a farther free spot exists

## Whether `enemy` has a clear line to somebody standing at `spot` (eye to eye, blocks and props in between hide it).
static func sees_spot(world: World, enemy: PlayerInfo, spot: Vector3) -> bool:
	var from := enemy.position + Vector3.UP * 1.6
	var to := spot + Vector3.UP * 1.6
	var q := PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD | Layers.PROPS)
	return world.get_world_3d().direct_space_state.intersect_ray(q).is_empty()

## THE respawn rule (Brawl, King of the Hill, Gun Game; docs/finish/shooter_modes.md): a free spot (never inside blocks, a building or a prop) that is at least
## SPAWN_FAR from every living enemy and out of their sight; when there is none, one out of sight, then one far away, then the farthest. Of the best group a
## random one, and not a spot somebody already stands on. `avoid` = [[centre, radius]] circles that count as zero distance (the hill). The 1.5 s of
## protection that goes with it is RoundMode.respawn_protect_for().
static func spawn_away(world: World, p: PlayerInfo, enemies: Array, avoid := [], team := -1) -> Transform3D:
	var all: Array = []
	if team >= 0: all.append_array(world.map.spawns(team))
	else: for t in [0, 1, 2]: all.append_array(world.map.spawns(t))
	if all.is_empty(): return Transform3D(Basis(), Vector3(64, 20, 64))
	var scored: Array = []   # [rank, distance, transform]: rank 0 far and unseen, 1 unseen, 2 far, 3 neither
	for xf: Transform3D in all:
		if not world.spot_free(xf.origin): continue
		var best := 999.0
		var seen := false
		for e: PlayerInfo in enemies:
			if e == p or not e.alive: continue
			best = minf(best, e.position.distance_to(xf.origin))
			if not seen and sees_spot(world, e, xf.origin): seen = true
		for a: Array in avoid:
			if hdist(xf.origin, a[0]) < a[1]: best = minf(best, 0.0)
		var far := best >= SPAWN_FAR
		scored.append([(0 if far else 1) if not seen else (2 if far else 3), best, xf])
	if enemies.size() > 0 and not scored.any(func(s: Array) -> bool: return s[0] == 0):
		scored.append_array(_open_ground_picks(world, p, enemies, avoid, scored.any(func(s: Array) -> bool: return s[0] == 2)))   # the map's own points hold no far, unseen spot (Meadow and Town: one small ring)
	var roomy := scored.filter(func(s: Array) -> bool:   # nobody, teammates included, already standing on the spot
		for o: PlayerInfo in Game.players.values():
			if o != p and o.alive and o.position.distance_to((s[2] as Transform3D).origin) < 1.5: return false
		return true)
	if not roomy.is_empty(): scored = roomy
	if scored.is_empty(): return world.mode.free_spawn(all)
	scored.shuffle()
	scored.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] > b[1]))
	var rank: int = scored[0][0]
	var group := scored.filter(func(s: Array) -> bool: return s[0] == rank)
	if rank != 0: group = group.slice(0, 3)   # no spot is both far and unseen: one of the three best of the next kind
	return group[randi() % group.size()][2]

## Extra respawn candidates for a map whose spawn points all lie close together: free open ground (a grid over the map, no roofs, no water, room for a
## body) at least SPAWN_FAR from every living enemy and out of their sight, preferably within 55 m of the nearest one. Same [rank 0, distance, transform] shape.
static func _open_ground_picks(world: World, p: PlayerInfo, enemies: Array, avoid: Array, have_far_seen := false) -> Array:
	var foes: Array = enemies.filter(func(e: PlayerInfo) -> bool: return e != p and e.alive)
	var out: Array = []
	if foes.is_empty(): return out
	var v := world.voxels
	var pts: Array[Vector3] = []
	for x in range(10, v.size.x - 10, 4):
		for z in range(10, v.size.z - 10, 4):
			var h := v.height_at(x, z)
			if h < 1 or float(h) - world.map.surface_y(x, z) > 1.5: continue   # roofs, towers and crowns are not open ground
			var at := Vector3(x + 0.5, float(h), z + 0.5)
			if v.get_block(Vector3i(x, h, z)) != 0 or BlockTable.fluid[v.get_block(Vector3i(x, h - 1, z))] == 1 or BlockTable.fluid[v.get_block(Vector3i(x, h, z))] == 1: continue
			pts.append(at)
	pts.shuffle()
	var far_pts: Array = []   # [nearest enemy, spot]
	for at: Vector3 in pts:
		var best := 999.0
		for e: PlayerInfo in foes: best = minf(best, e.position.distance_to(at))
		for a: Array in avoid: if hdist(at, a[0]) < a[1]: best = 0.0
		if best >= SPAWN_FAR: far_pts.append([best, at])
	var near_band: Array = far_pts.filter(func(f: Array) -> bool: return f[0] <= 55.0)
	if not near_band.is_empty(): far_pts = near_band
	var tried := 0
	var exposed: Array = []
	for f: Array in far_pts:
		var at: Vector3 = f[1]
		if tried >= 40 or out.size() >= 8 or (exposed.size() >= 8 and tried >= 16): break
		tried += 1
		if not world.spot_free(at) or not _body_free(world, at): continue
		var seen := false
		for e: PlayerInfo in foes: if sees_spot(world, e, at): seen = true; break
		var xf := Transform3D(Basis.from_euler(Vector3(0, randf() * TAU, 0)), at)
		if not seen: out.append([0, f[0], xf])
		elif exposed.size() < 8: exposed.append([2, f[0], xf])
	if out.is_empty() and not have_far_seen: return exposed   # a map with no cover (Flatgrass): still far, though in sight
	return out

## Tracks who has not moved or looked around for a while.
class Afk extends RefCounted:
	var _t := {}
	var _anchor := {}
	func tick(players: Array, dt: float) -> void:
		var seen := {}
		for p: PlayerInfo in players:
			seen[p.id] = true
			var a: Array = _anchor.get(p.id, [])
			var look := Vector2(p.yaw, p.pitch)
			if a.is_empty() or not p.alive or a[0].distance_to(p.position) > 0.6 or absf(wrapf(a[1].x - look.x, -PI, PI)) > 0.05 or absf(a[1].y - look.y) > 0.05:
				_anchor[p.id] = [p.position, look]; _t[p.id] = 0.0
			else: _t[p.id] = _t.get(p.id, 0.0) + dt
		for id: int in _t.keys(): if not seen.has(id): _t.erase(id); _anchor.erase(id)
	func idle(id: int) -> float: return _t.get(id, 0.0)
	func is_afk(id: int) -> bool: return _t.get(id, 0.0) >= PUtil.AFK_SECONDS * Config.rule_scale
	func forget(id: int) -> void: _t.erase(id); _anchor.erase(id)

# --- client helpers ----------------------------------------------------------------------------
## Billboard text that stays readable at any distance and through walls.
static func marker(text: String, color: Color, px := 0.045) -> Label3D:
	var l := Label3D.new()
	l.text = text; l.modulate = color; l.outline_modulate = Color(0, 0, 0, 0.85); l.outline_size = 10
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED; l.no_depth_test = true; l.fixed_size = true; l.pixel_size = px * 0.024
	l.font_size = 64; l.render_priority = 10
	return l

static func glow(color: Color, alpha := 0.3) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(color.r, color.g, color.b, alpha)
	return m

## A themed CanvasLayer with a full-screen click-through root; the mode's own panels go inside.
static func ui_layer(parent: Node) -> Control:
	var cl := CanvasLayer.new(); cl.layer = 9
	var root := Control.new()
	root.theme = BYTheme.build()
	root.set_anchors_preset(Control.PRESET_FULL_RECT); root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cl.add_child(root); parent.add_child(cl)
	return root

static func hud_panel(root: Control, preset: int, margin := 16) -> PanelContainer:
	var p := UIKit.panel("Hud")
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(p)
	p.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE, margin)
	if preset in [Control.PRESET_CENTER_RIGHT, Control.PRESET_TOP_RIGHT, Control.PRESET_BOTTOM_RIGHT]: p.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	return p

static func team_color(team: int) -> Color:
	return Palette.team(clampi(team, 0, 2))

## Local player's node position, or ZERO.
static func node_pos(world: World, peer: int) -> Vector3:
	var n: Node3D = world.players.node_of(peer)
	return n.global_position if n != null and is_instance_valid(n) else Vector3.ZERO

## Angle in radians between the camera's forward direction and `target`, positive = to the right.
static func bearing(world: World, target: Vector3) -> float:
	var cam := world.players.camera()
	if cam == null: return 0.0
	var d := cam.global_transform.basis.inverse() * (target - cam.global_position)
	return atan2(d.x, -d.z)

class_name V4Truck
extends RefCounted
## Barricade, variant "Rolling Fortress" (idea 131): the Beacon rides on a flatbed truck (prop "v4_truck", modes/v4_visuals.gd) that drives a loop across the
## map while a wave is on and stands still in the breaks. The truck is a live prop that is steered by velocity (its weight cancelled, locked to yaw), so it is an
## ordinary moving body for everything else: players standing on it are carried by their own client (player/platform.gd) and the server's movement check
## reads its velocity, remote clients see it in the prop snapshots, zombies climb its 0.95 m high deck. Props that players put on the deck are unfrozen and
## welded to it within half a second, so a wall on the bed travels with the bed; a pothole every 20 to 35 s shakes the deck and can shake things loose.
## The route is a loop around the map found by testing the ground and the space above it (`find_route`); on a map without one the truck drives
## back and forth along the longest clear straight.
const DEF := "v4_truck"
const SPEED := 1.5            ## m/s while a wave is on
const ACCEL := 0.9            ## m/s^2
const TURN := 0.32            ## rad/s
const CENTER_Y := 1.5         ## prop centre above the ground
const DECK_TOP := 0.95        ## deck height above the ground
const DECK_X := 2.0           ## half width of the deck
const DECK_Z0 := -4.5         ## deck rear and front end in the truck's own space (the cab starts at +2.1)
const DECK_Z1 := 2.0
const BEACON_AT := Vector3(0.0, -0.55, 1.0)   ## the Beacon, in the truck's own space (centre of the prop is the origin)
const REACH := 1.6            ## zombies on the deck within this distance of the Beacon hit it
const CLEAR := 1.3            ## nobody builds closer to the Beacon than this (3 m in the normal game)
const JOLT_GAP := Vector2(20.0, 35.0)
const WELD_GAP := 0.5
const CORRIDOR := 3.4         ## half width of the strip the truck needs
const STALL_SECONDS := 2.0    ## commanded to drive and not moving for this long: whatever stands in front of it is cleared
const AHEAD := Vector3(3.6, 0.0, 9.0)   ## the strip in front of the truck that is cleared: half width, (unused), metres from the centre of the prop

var world: World
var prop: Prop
var route: Array[Vector2] = []
var leg := 1
var speed := 0.0
var travelled := 0.0
var moving := false
var loop := true
var welded := {}               ## prop id -> constraint id
var jolts := 0
var cleared := 0               ## props removed from the road so far
var stalls := 0                ## times the truck had to clear its way
var _stall_t := 0.0
var _stall_n := 0
var _last_pos := Vector3.ZERO
var _jolt_in := 20.0
var _jolt_t := 0.0
var _weld_t := 0.0
var _decor: Array[AABB] = []   ## the map's ready-made buildings, trees and signs: boxes the truck must keep clear of
var _decor_read := false

func _init(w: World) -> void: world = w

## Finds the route and puts the truck at its start. False when the map has no room for it.
func setup(rng: RandomNumberGenerator) -> bool:
	route = find_route(world, rng)
	if route.size() < 2: return false
	var a := route[0]; var b := route[1]
	var yaw := atan2(b.x - a.x, b.y - a.y)
	var pr := world.props.spawn(DEF, Transform3D(Basis(Vector3.UP, yaw), Vector3(a.x, _ground(a.x, a.y) + CENTER_Y, a.y)), 0, false)
	if pr == null: return false
	prop = pr
	prop.can_sleep = false; prop.sleeping = false
	prop.set_meta("keep_awake", true)   # the watchdog never sleeps, holds or blames it (a held truck would stop the round)
	prop.linear_damp = 0.0; prop.angular_damp = 0.0
	prop.axis_lock_angular_x = true; prop.axis_lock_angular_z = true
	prop.continuous_cd = false
	_jolt_in = rng.randf_range(JOLT_GAP.x, JOLT_GAP.y)
	return true

# --- route ---------------------------------------------------------------------------------------------------------------------------
func _ground(x: float, z: float) -> float: return world.map.surface_y(clampf(x, 0.0, 127.0), clampf(z, 0.0, 127.0))

## Highest ground under the footprint of the truck at (x, z).
func ground_under(x: float, z: float) -> float:
	var h := -1000.0
	for o: Vector2 in [Vector2.ZERO, Vector2(2.2, 4.5), Vector2(-2.2, 4.5), Vector2(2.2, -4.5), Vector2(-2.2, -4.5)]: h = maxf(h, _ground(x + o.x, z + o.y))
	return h

## Space for the truck at (x, z): level enough, and nothing solid between the ground and four metres above it inside a strip of CORRIDOR on each side.
func clear_at(x: float, z: float) -> bool:
	var g := _ground(x, z)
	if not _decor_read: _decor = PUtil.decor_boxes(world); _decor_read = true
	var foot := AABB(Vector3(x - 5.4, g + 0.3, z - 5.4), Vector3(10.8, 4.2, 10.8))
	for b: AABB in _decor: if b.intersects(foot): return false
	for o: Vector2 in [Vector2(CORRIDOR, 0), Vector2(-CORRIDOR, 0), Vector2(0, CORRIDOR), Vector2(0, -CORRIDOR), Vector2(CORRIDOR, CORRIDOR), Vector2(-CORRIDOR, -CORRIDOR), Vector2(CORRIDOR, -CORRIDOR), Vector2(-CORRIDOR, CORRIDOR), Vector2.ZERO]:
		var px := x + o.x; var pz := z + o.y
		if px < 3.0 or pz < 3.0 or px > 124.0 or pz > 124.0: return false
		if absf(_ground(px, pz) - g) > 1.2: return false
		for y in range(int(g) + 1, int(g) + 5):
			if world.voxels.is_solid(Vector3i(floori(px), y, floori(pz))): return false
	return true

func leg_clear(a: Vector2, b: Vector2) -> bool:
	var n := int(ceil(a.distance_to(b) / 2.0))
	for i in n + 1:
		var p := a.lerp(b, float(i) / maxf(1.0, float(n)))
		if not clear_at(p.x, p.y): return false
	return true

func find_route(w: World, rng: RandomNumberGenerator) -> Array[Vector2]:
	var insets := [26.0, 22.0, 32.0, 18.0, 38.0]
	for inset: float in insets:
		var lo := inset; var hi := 127.0 - inset
		var corners: Array[Vector2] = [Vector2(lo, lo), Vector2(hi, lo), Vector2(hi, hi), Vector2(lo, hi)]
		var shift := rng.randi_range(0, 3)
		var out: Array[Vector2] = []
		for i in 4: out.append(corners[(i + shift) % 4])
		if rng.randf() < 0.5: out.reverse()
		var ok := true
		for i in 4: if not leg_clear(out[i], out[(i + 1) % 4]): ok = false; break
		if ok: loop = true; return out
	# a straight line back and forth: the longest clear stretch along a row or a column
	var best: Array[Vector2] = []
	var best_len := 0.0
	for fixed in range(14, 114, 8):
		for horizontal in [true, false]:
			var run_start := -1.0
			for t in range(8, 121, 2):
				var x: float = float(t) if horizontal else float(fixed)
				var z: float = float(fixed) if horizontal else float(t)
				if clear_at(x, z):
					if run_start < 0.0: run_start = float(t)
					var len: float = float(t) - run_start
					if len > best_len:
						best_len = len
						best = [Vector2(run_start, fixed) if horizontal else Vector2(fixed, run_start), Vector2(float(t), fixed) if horizontal else Vector2(fixed, float(t))]
				else: run_start = -1.0
	if best_len < 24.0: return []
	loop = false
	var a: Vector2 = best[0]; var b: Vector2 = best[1]
	var dir := (b - a).normalized()
	return [a + dir * 4.0, b - dir * 4.0]

# --- driving -------------------------------------------------------------------------------------------------------------------------
## Every physics step. `go` = a wave is on.
func tick(dt: float, go: bool) -> void:
	if prop == null or not is_instance_valid(prop) or not prop.is_inside_tree(): return
	if go and not moving: Net.broadcast(V4Msg.TRUCK, [world.session, "go", prop.global_position, 0, 0], Proto.CH_CTRL)
	moving = go
	var pos := prop.global_position
	_stall_t += dt   # one measuring window a second: the truck pushing against a wall jitters a few cm, so single steps say nothing
	if _stall_t >= 1.0:
		var d := Vector2(pos.x - _last_pos.x, pos.z - _last_pos.z).length()
		_stall_n = _stall_n + 1 if go and speed > 1.0 and d < 0.3 else 0
		_stall_t = 0.0; _last_pos = pos
		if _stall_n >= int(STALL_SECONDS):
			_stall_n = 0
			clear_ahead()
	var yaw := atan2(prop.global_basis.z.x, prop.global_basis.z.z)
	var to := route[leg] - Vector2(pos.x, pos.z)
	if to.length() < 3.5:
		leg = (leg + 1) % route.size()
		to = route[leg] - Vector2(pos.x, pos.z)
	var want := atan2(to.x, to.y)
	var err := wrapf(want - yaw, -PI, PI)
	var omega := clampf(err * 1.4, -TURN, TURN)
	var target := SPEED if go else 0.0
	if absf(err) > 0.7: target = minf(target, 0.5)
	speed = move_toward(speed, target, ACCEL * dt)
	var vy := clampf((ground_under(pos.x, pos.z) + CENTER_Y - pos.y) * 5.0, -2.5, 2.5)
	_jolt_in -= dt if go else 0.0
	if _jolt_in <= 0.0:
		_jolt_in = randf_range(JOLT_GAP.x, JOLT_GAP.y); _jolt_t = 0.14; jolts += 1
		Net.broadcast(V4Msg.TRUCK, [world.session, "jolt", pos, 0, 0], Proto.CH_CTRL)
	if _jolt_t > 0.0: _jolt_t -= dt; vy += 2.4
	prop.sleeping = false
	prop.ext_force = Vector3.UP * prop.mass * float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)) * prop.gravity_scale   # the truck does not fall: its weight is carried by the road
	prop.linear_velocity = Vector3(sin(yaw) * speed, vy, cos(yaw) * speed)
	prop.angular_velocity = Vector3(0.0, omega * (0.4 + 0.6 * clampf(speed / SPEED, 0.0, 1.0) if speed > 0.05 else 0.0), 0.0)
	travelled += speed * dt
	_weld_t += dt
	if _weld_t >= WELD_GAP: _weld_t = 0.0; weld_props()

## The truck cannot move: players built across its road (Barricade has no placeable blocks, so those are props in the strip ahead). They are removed and
## refunded and everybody is told. Never touches the truck, what is welded to it, held props or vehicles. Returns how many props went.
func clear_ahead() -> int:
	if prop == null or not is_instance_valid(prop): return 0
	var inv := prop.global_transform.affine_inverse()
	var n := 0
	var mode: Object = world.mode
	for pr: Prop in world.props.props.values():
		if pr == prop or welded.has(pr.pid) or pr.held_by != 0 or pr.def.get("vehicle", false): continue
		var l: Vector3 = inv * pr.global_position
		if absf(l.x) > AHEAD.x or l.z < DECK_Z0 + 0.5 or l.z > AHEAD.z or l.y < -CENTER_Y - 0.2 or l.y > 3.5: continue
		if on_deck(pr.global_position, 4.0): continue
		var pid := pr.pid
		if mode != null and "props_info" in mode and mode.props_info.has(pid):
			mode.eco.refund(int(mode.props_info[pid].owner), float(mode.props_info[pid].price))
		world.props.remove(pid); n += 1
	if n > 0:
		cleared += n; stalls += 1
		Game.announce("The truck pushed through a barrier on its road (%d props cleared and refunded)" % n, Color(1.0, 0.75, 0.3), 3.0)
	return n

## Where a player or the Beacon stands, in the world.
func beacon_world() -> Vector3:
	return prop.global_transform * BEACON_AT if prop != null and is_instance_valid(prop) and prop.is_inside_tree() else Vector3.ZERO

## A spot on the deck for somebody who arrives (a spawn): the one farthest from the people already standing on it.
func deck_point(rng: RandomNumberGenerator, others: Array = []) -> Vector3:
	# the free rear of the deck as a 5 x 5 grid (3.2 m wide, 3.6 m long: the Beacon and the cab are further forward); the spot farthest from everyone already there, so eight
	# players stand at least 1.5 m apart (about 1.6 m measured) instead of in a heap (the old 3 x 3 m of random picks gave 1 m)
	var best := Vector3.ZERO
	var best_d := -1.0
	for ix in 5:
		for iz in 5:
			var local := Vector3(-1.6 + ix * 0.8, -CENTER_Y + DECK_TOP + 0.15, -4.2 + iz * 0.9)
			var w: Vector3 = prop.global_transform * local
			var d := 99.0
			for o: Vector3 in others: d = minf(d, Vector2(o.x - w.x, o.z - w.z).length() if absf(o.y - w.y) < 2.5 else 99.0)
			d += rng.randf() * 0.05   # (ties: not always the same corner)
			if d > best_d: best_d = d; best = w
	return best

## True when `pos` is over the deck (inside its rectangle, from the deck up to `up` metres).
func on_deck(pos: Vector3, up := 4.5, margin := 0.0) -> bool:
	if prop == null or not is_instance_valid(prop): return false
	var l := prop.global_transform.affine_inverse() * pos
	return absf(l.x) <= DECK_X + margin and l.z >= DECK_Z0 - margin and l.z <= DECK_Z1 + margin and l.y >= -CENTER_Y + DECK_TOP - 0.3 and l.y <= -CENTER_Y + DECK_TOP + up

## Distance of a point on the deck to the Beacon, flat.
func beacon_dist(pos: Vector3) -> float:
	var l := prop.global_transform.affine_inverse() * pos
	return Vector2(l.x - BEACON_AT.x, l.z - BEACON_AT.z).length()

## Props that stand on the deck join it: unfrozen if they were frozen, then welded to the truck.
func weld_props() -> void:
	for pid: int in welded.keys():
		if world.props.get_prop(pid) == null or not world.constraints.has(int(welded[pid])): welded.erase(pid)
	for pr: Prop in world.props.props.values():
		if pr == prop or pr.owner_peer <= 0 or welded.has(pr.pid) or pr.held_by != 0 or pr.def.get("vehicle", false): continue
		if not on_deck(pr.global_position, 4.0): continue
		if pr.user_frozen: world.props.set_user_frozen(pr, false)
		var cid := world.constraints.add("weld", pr.pid, prop.pid, {"pos": pr.global_position}, 0)
		if cid != 0: welded[pr.pid] = cid

func stats() -> Dictionary:
	return {"pid": prop.pid if prop != null else 0, "speed": snappedf(speed, 0.1), "travelled": roundi(travelled), "moving": moving and speed > 0.05, "welded": welded.size(), "cleared": cleared}

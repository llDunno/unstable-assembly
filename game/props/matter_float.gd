class_name MatterFloat
extends RefCounted
## Server buoyancy and water contact of props (docs/DEPTH.md items 226 and 230). A prop floats or sinks by the density
## of its material: the submerged fraction of its box, found in five columns (centre and four around it), pushes up
## with fraction x mass x 1000 / density x g, so a wooden barrel (600) rides 60% deep and a metal one (7800) sinks
## at about a metre a second. The force goes through Prop.ext_force; the five columns also give a righting torque.
## Water slows a prop (drag per second 8 up and down, 2 sideways, damping 2) and a prop that has been still for a
## moment is put to sleep, because a bobbing prop would send snapshots forever. A sleeping prop is looked at twice a
## second and woken when the water around it rose or drained. First contact at speed splashes.

const DRAG_V := 8.0
const DRAG_H := 2.0
const WET_DAMP := 2.0
const CALM_SPEED := 0.12
const CALM_SPIN := 0.35
const CALM_TIME := 1.0
const SPLASH_MIN := 3.0         ## mass x downward speed below which nothing splashes
const WAKE_STEP := 0.08         ## change of the submerged fraction that wakes a sleeper
const WAKE_ROUND := 0.5      ## seconds in which every sleeping prop is looked at once
const COLUMNS := 5

var m: PropMatter
var _wet := {}                  ## pid -> seconds the prop has been calm (touching water, awake)
var _rest := {}                 ## pid -> submerged fraction when it was put to sleep
var _scan := 0.0
var _round: Array = []       ## pids of the current wake round, see _wake_sleepers
var _round_i := 0
var _round_due := 0.0
var _g := 9.8
var riders: RaftRiders      ## people standing on a floating prop do not shove it (flood/raft_riders.gd)

func _init(matter: PropMatter) -> void:
	m = matter
	riders = RaftRiders.new(matter.world)
	_g = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))

func forget(pid: int) -> void:
	_wet.erase(pid); _rest.erase(pid)

func step(dt: float) -> void:
	var props: Dictionary = m.world.props.props
	_scan += dt
	if _scan >= 0.1:
		_scan = 0.0
		_find_wet(props)
	_wake_sleepers(props, dt)
	riders.step(dt)
	for pid: int in _wet.keys():
		var p: Prop = props.get(pid)
		if p == null or not is_instance_valid(p) or p.freeze or p.sleeping or p.held_by != 0: _release(pid, p); continue
		_push(p, pid, dt)

# --- finding what touches water ---------------------------------------------------------------------------------

func _eligible(p: Prop) -> bool:
	return is_instance_valid(p) and not p.mirror and not p.def.get("vehicle", false) and p.held_by == 0

func _find_wet(props: Dictionary) -> void:
	for p: Prop in props.values():
		if p.freeze or p.sleeping or not _eligible(p) or _wet.has(p.pid): continue
		if _dry_around(p) or not touches(p): continue   # (a box with no water cell in it cannot touch water: the cheap look first)
		_wet[p.pid] = 0.0
		_enter(p)

## Sleeping props wake when the water around them rose or fell. Every one is looked at once per WAKE_ROUND, a few per step: all of
## them in one step cost 9 ms on Town (230 props).
func _wake_sleepers(props: Dictionary, dt: float) -> void:
	if _round_i >= _round.size():
		_round = props.keys(); _round_i = 0
	_round_due = minf(_round_due + _round.size() * dt / WAKE_ROUND, float(_round.size()))
	while _round_due >= 1.0 and _round_i < _round.size():
		_round_due -= 1.0
		var p: Prop = props.get(_round[_round_i])
		_round_i += 1
		if p == null or not is_instance_valid(p) or not p.sleeping or p.freeze or p.user_frozen or not _eligible(p): continue
		var rest: float = _rest.get(p.pid, 0.0)
		if rest == 0.0 and _dry_around(p): continue
		var frac := fraction(p)[0] as float
		if absf(frac - rest) > WAKE_STEP:
			_rest.erase(p.pid)
			p.sleeping = false

## True when no cell of the box around the prop holds water (cheap; big props are left to `fraction`).
func _dry_around(p: Prop) -> bool:
	var box := p.global_transform * AABB(-p.size * 0.5, p.size)
	var lo := Vector3i(box.position.floor()); var hi := Vector3i(box.end.floor())
	var n := hi - lo + Vector3i.ONE
	if n.x * n.y * n.z > 60: return false
	var vox := m.world.voxels
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.z, hi.z + 1):
			for y in range(lo.y, hi.y + 1):
				if vox.is_fluid(Vector3i(x, y, z)): return false
	return true

## True when the prop's box dips into a water cell. Looks at the centre column and, for big props, the four around.
func touches(p: Prop) -> bool:
	var pts := _points(p)
	for i in (1 if p.size.x < 0.5 and p.size.z < 0.5 else COLUMNS):
		var chord := _chord(p, pts[i])
		if chord.y > chord.x and _column(pts[i].x, pts[i].z, chord.x, chord.y) > 0.0: return true
	return false

## [fraction of the box under water, arms: Vector3(dx, fraction, dz) per column, surface y of the centre column]. A
## column is the vertical line through one of five points of the box (its centre and four around it); its fraction is
## the part of the line inside the box that is under water, so a tilted box is deeper on its low side.
func fraction(p: Prop) -> Array:
	var pts := _points(p)
	var c := p.global_position
	var total := 0.0
	var arms := PackedVector3Array()
	var surface := c.y
	for i in COLUMNS:
		var chord := _chord(p, pts[i])
		var f := 0.0
		if chord.y > chord.x + 0.001:
			f = _column(pts[i].x, pts[i].z, chord.x, chord.y) / (chord.y - chord.x)
			if i == 0: surface = _surface(pts[i].x, pts[i].z, chord.x, chord.y)
		total += f
		arms.append(Vector3(pts[i].x - c.x, f, pts[i].z - c.z))
	return [total / float(COLUMNS), arms, surface]

# --- forces ---------------------------------------------------------------------------------------------------------

func _push(p: Prop, pid: int, dt: float) -> void:
	var r := fraction(p)
	var frac: float = r[0]
	if frac <= 0.0:
		_release(pid, p); return
	var rho := maxf(Materials.density[p.mat], 30.0)
	var fmax := p.mass * 1000.0 / rho * _g
	var arms: PackedVector3Array = r[1]
	var torque := Vector3.ZERO
	var share := fmax / float(COLUMNS)
	for a in arms: torque += Vector3(-a.z, 0.0, a.x) * a.y * share
	var v := p.linear_velocity
	var drag := Vector3(-v.x * DRAG_H, -v.y * DRAG_V, -v.z * DRAG_H) * p.mass * frac
	p.ext_force = Vector3(0.0, fmax * frac, 0.0) + drag
	p.apply_torque(torque)
	p.linear_damp = lerpf(0.05, WET_DAMP, frac); p.angular_damp = lerpf(0.6, 2.5, frac)
	var calm: float = float(_wet[pid])
	if v.length() < CALM_SPEED and p.angular_velocity.length() < CALM_SPIN: calm += dt
	else: calm = 0.0
	_wet[pid] = calm
	if calm >= CALM_TIME:
		_sleep(p, pid, frac)
	elif frac > 0.5 and Engine.get_physics_frames() % 6 == 0: _wash(p)

func _release(pid: int, p: Prop) -> void:
	_wet.erase(pid)
	if p == null or not is_instance_valid(p): return
	p.ext_force = Vector3.ZERO
	p.linear_damp = 0.05; p.angular_damp = 0.6

func _sleep(p: Prop, pid: int, frac: float) -> void:
	_wet.erase(pid)
	_rest[pid] = frac
	p.ext_force = Vector3.ZERO
	p.linear_damp = 0.05; p.angular_damp = 0.6
	p.linear_velocity = Vector3.ZERO; p.angular_velocity = Vector3.ZERO
	p.sleeping = true

## The water wets, puts fires out and washes: events for props that react to it.
func _wash(p: Prop) -> void:
	if m.is_burning(p) or m.is_lit(p) or not PropState.next(p.def_id, "wash").is_empty(): m.event(p, "wash")

func _enter(p: Prop) -> void:
	var v := p.linear_velocity
	var impulse := p.mass * maxf(-v.y, 0.0) + p.mass * Vector2(v.x, v.z).length() * 0.25
	m._soak(p, PropMatter.WET_SECONDS)
	_wash(p)
	if impulse < SPLASH_MIN: return
	var r := fraction(p)
	var pos := p.global_position
	pos.y = float(r[2])
	m._fx("splash", pos, impulse, p.mat)

# --- sampling the voxels ----------------------------------------------------------------------------------------------

## The five sample points in world space: box centre and four around it, at 70% of the half sizes.
func _points(p: Prop) -> PackedVector3Array:
	var h := p.size * 0.5 * 0.7
	var out := PackedVector3Array()
	out.append(p.global_position)
	for l: Vector3 in [Vector3(h.x, 0, 0), Vector3(-h.x, 0, 0), Vector3(0, 0, h.z), Vector3(0, 0, -h.z)]: out.append(p.to_global(l))
	return out

## Where the vertical line through `pt` is inside the prop's box: Vector2(y in, y out); y out <= y in when it misses.
func _chord(p: Prop, pt: Vector3) -> Vector2:
	var inv := p.global_transform.affine_inverse()
	var a := inv * Vector3(pt.x, 0.0, pt.z)
	var d := inv.basis * Vector3.UP
	var half := p.size * 0.5
	var lo := -INF; var hi := INF
	for i in 3:
		if absf(d[i]) < 0.00001:
			if absf(a[i]) > half[i]: return Vector2(0, -1)
			continue
		var t0 := (-half[i] - a[i]) / d[i]; var t1 := (half[i] - a[i]) / d[i]
		lo = maxf(lo, minf(t0, t1)); hi = minf(hi, maxf(t0, t1))
	return Vector2(lo, hi) if hi > lo else Vector2(0, -1)

## Metres of water in the column (x, z) between y0 and y1.
func _column(x: float, z: float, y0: float, y1: float) -> float:
	var vox := m.world.voxels
	var cx := floori(x); var cz := floori(z)
	var sum := 0.0
	for cy in range(floori(y0), floori(y1) + 1):
		if vox.is_fluid(Vector3i(cx, cy, cz)): sum += maxf(0.0, minf(y1, _top(vox, cx, cy, cz)) - maxf(y0, float(cy)))
	return sum

## Top of a water cell: the surface the player sees sits WATER_TOP up in the topmost cell of a column (the sea plane does the same), so a raft
## rides at the depth it is drawn at instead of hovering 12 cm above the water.
func _top(vox: VoxelWorld, cx: int, cy: int, cz: int) -> float:
	return float(cy + 1) if vox.is_fluid(Vector3i(cx, cy + 1, cz)) else float(cy) + ChunkMesher.WATER_TOP

## y of the water surface in the column within [y0, y1]: the top of the highest water cell, the box centre when dry.
func _surface(x: float, z: float, y0: float, y1: float) -> float:
	var vox := m.world.voxels
	var cx := floori(x); var cz := floori(z)
	for cy in range(floori(y1), floori(y0) - 1, -1):
		if vox.is_fluid(Vector3i(cx, cy, cz)): return _top(vox, cx, cy, cz)
	return (y0 + y1) * 0.5

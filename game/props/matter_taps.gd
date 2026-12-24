class_name MatterTaps
extends RefCounted
## Taps and hydrants (docs/DEPTH.md item 229): a fixture of kind "tap" in data/states.json that is switched on (E, or a hit of
## `burst` damage for a hydrant) runs a stream of water. Server side here, the look is MatterView. A stream starts at the first of the
## fixture's `at` points and goes along `dir` for `reach` metres or until it hits something solid:
##  - props within 0.25 m of the stream are doused (wet, `wash` rows: a dirty plate under a tap comes out clean), fire cells and
##    burning players near its end go out;
##  - a fixture with `lift` > 0 (the hydrant) pushes props in a column of 1.3 m radius up with `lift` x gravity at the nozzle, fading
##    to a third of it at the top, and keeps them from drifting out of the column;
##  - `secs` > 0 shuts it off by itself (a broken hydrant jets 20 s).
## The host rule `water` governs it: off, nothing runs. No water blocks are written, so a tap never floods a room.
const SLOW := 0.25
const COLUMN := 1.3
const BURST_MIN := 12.0      ## damage that opens a hydrant
const MAX_TAPS := 24         ## running taps looked at per step

var m: PropMatter
var _started := {}           ## pid -> clock when it was switched on
var _slow := 0.0

func _init(matter: PropMatter) -> void: m = matter

## Every physics step (server): lift props over running hydrants; every SLOW seconds douse what the streams hit.
func work(dt: float, clock: float) -> void:
	var running := _running()
	if running.is_empty():
		if not _started.is_empty(): _started.clear()
		return
	var water_off: bool = m.world.sim.level("water") == "off"
	_slow += dt
	var tick := _slow >= SLOW
	if tick: _slow = 0.0
	var n := 0
	for p: Prop in running:
		var f: Dictionary = PropState.fixture(p.def_id)
		if not _started.has(p.pid): _started[p.pid] = clock
		if water_off or (float(f.secs) > 0.0 and clock - float(_started[p.pid]) > float(f.secs)):
			m.set_lit(p, false); _started.erase(p.pid); continue
		n += 1
		if n > MAX_TAPS: break
		if float(f.lift) > 0.0: _lift(p, f)
		if tick: _wash(p, f)
	for pid: int in _started.keys():
		if m.flags.get(pid, 0) & PropMatter.LIT == 0: _started.erase(pid)

## A prop took damage: a hydrant with `burst` opens when hit hard enough (by a shot, a blast, a car).
func hit(p: Prop, amount: float) -> void:
	var f: Dictionary = PropState.fixture(p.def_id)
	if f.is_empty() or f.kind != "tap" or not f.burst or amount < BURST_MIN or m.is_lit(p): return
	m.set_lit(p, true)

## Where the stream leaves the prop and which way it goes (world space).
static func nozzle(p: Prop, f: Dictionary) -> Array:
	var at: Vector3 = f.at[0] * p.size
	return [p.to_global(at), (p.global_basis * (f.dir as Vector3)).normalized()]

func _running() -> Array[Prop]:
	var out: Array[Prop] = []
	for pid: int in m.flags:
		if int(m.flags[pid]) & PropMatter.LIT == 0: continue
		var p: Prop = m.world.props.get_prop(pid)
		if p == null or not m.live(p): continue
		var f: Dictionary = PropState.fixture(p.def_id)
		if not f.is_empty() and f.kind == "tap": out.append(p)
	return out

func _end(p: Prop, f: Dictionary) -> Array:
	var nz := nozzle(p, f)
	var o: Vector3 = nz[0]
	var d: Vector3 = nz[1]
	var hit := m.world.aim(o, d, float(f.reach), Layers.WORLD, [p.get_rid()])
	return [o, o + d * (float(hit.dist) if not hit.is_empty() else float(f.reach))]

func _wash(p: Prop, f: Dictionary) -> void:
	var seg := _end(p, f)
	var a: Vector3 = seg[0]
	var b: Vector3 = seg[1]
	for q: Prop in m.world.props.props.values():
		if q == p or not m.live(q): continue
		var near := Geometry3D.get_closest_point_to_segment(q.global_position, a, b)
		if near.distance_to(q.global_position) > 0.25 + q.radius() * 0.5: continue
		m.douse(q)
	m.world.sim.fire.douse_area(b, 0.7)

func _lift(p: Prop, f: Dictionary) -> void:
	var seg := _end(p, f)
	var base: Vector3 = seg[0]
	var up: Vector3 = (seg[1] - seg[0])
	var reach := up.length()
	if reach < 0.5: return
	up = up / reach
	for q: Prop in m.world.props.props.values():
		if q == p or not m.live(q) or q.freeze or q.held_by != 0: continue
		var rel := q.global_position - base
		var along := rel.dot(up)
		if along < -0.2 or along > reach + 1.0: continue
		var off := rel - up * along
		if off.length() > COLUMN: continue
		var k := lerpf(1.0, 0.33, clampf(along / reach, 0.0, 1.0))
		q.sleeping = false
		q.apply_central_force(up * q.mass * 9.8 * float(f.lift) * k)
		q.linear_velocity = Vector3(q.linear_velocity.x * 0.96, q.linear_velocity.y, q.linear_velocity.z * 0.96) - off * 3.0 * get_dt()

func get_dt() -> float: return 1.0 / float(Engine.physics_ticks_per_second)

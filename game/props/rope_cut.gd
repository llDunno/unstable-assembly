class_name RopeCut
extends RefCounted
## Ropes end where a shot, a knife or a flame touches the line (docs/DEPTH.md item 211). Server side helpers for ConstraintManager.
## A rope belongs to whoever tied it: only a player who may modify one of its two props cuts it with a shot or a blade (the same right as
## the tools); fire cuts any rope it reaches, under the host rule `fire`. Burning cells and burning props within RADIUS of the line count.
const RADIUS := 0.3
const STEP := 0.5            ## seconds between two fire checks

static var _t := 0.0

## The two ends of rope `c` in world space, or [] when a prop is gone.
static func ends(world: World, c: ConstraintManager.Con) -> Array:
	var pa: Prop = world.props.get_prop(c.a)
	var pb: Prop = world.props.get_prop(c.b) if c.b != 0 else null
	if pa == null: return []
	return [pa.to_global(c.params.la), pb.to_global(c.params.lb) if pb != null else (c.params.lb as Vector3)]

## A shot from `from` to `to` or a blade swing: cuts every rope of `by` rights within RADIUS of the path. Returns how many were cut.
static func cut_path(cm: ConstraintManager, from: Vector3, to: Vector3, by: int) -> int:
	var n := 0
	var p: PlayerInfo = Game.players.get(by)
	for cid: int in cm.cons.keys():
		var c: ConstraintManager.Con = cm.cons.get(cid)
		if c == null or c.kind != "rope": continue
		var e := ends(cm.world, c)
		if e.is_empty(): continue
		var pts := Geometry3D.get_closest_points_between_segments(from, to, e[0], e[1])
		if pts[0].distance_to(pts[1]) > RADIUS: continue
		if p != null and not _may(cm.world, p, c): continue
		_cut(cm, cid, pts[1])
		n += 1
	return n

## Every STEP seconds: ropes touched by fire end.
static func burn(cm: ConstraintManager, dt: float) -> void:
	_t += dt
	if _t < STEP or cm.cons.is_empty(): return
	_t = 0.0
	var world := cm.world
	if world.sim.level("fire") == "off": return
	var fire_props: Array[Prop] = []
	for pid: int in world.matter.flags:
		if int(world.matter.flags[pid]) & PropMatter.BURN != 0:
			var p: Prop = world.props.get_prop(pid)
			if p != null: fire_props.append(p)
	if fire_props.is_empty() and world.sim.fire.cells.is_empty(): return
	for cid: int in cm.cons.keys():
		var c: ConstraintManager.Con = cm.cons.get(cid)
		if c == null or c.kind != "rope": continue
		var e := ends(world, c)
		if e.is_empty(): continue
		var hit := _burning_near(world, e[0], e[1], fire_props)
		if hit != Vector3.INF: _cut(cm, cid, hit)

static func _burning_near(world: World, a: Vector3, b: Vector3, fire_props: Array[Prop]) -> Vector3:
	for q: Prop in fire_props:
		var near := Geometry3D.get_closest_point_to_segment(q.global_position, a, b)
		if near.distance_to(q.global_position) <= RADIUS + q.radius() * 0.5: return near
	if world.sim.fire.cells.is_empty(): return Vector3.INF
	var len := a.distance_to(b)
	var steps := maxi(1, int(len / 0.5))
	for i in steps + 1:
		var pt := a.lerp(b, float(i) / float(steps))
		var c0 := Vector3i(pt.floor())
		for x in range(-1, 2): for y in range(-1, 2): for z in range(-1, 2):
			var cell := c0 + Vector3i(x, y, z)
			if world.sim.fire.cells.has(cell) and (Vector3(cell) + Vector3.ONE * 0.5).distance_to(pt) <= RADIUS + 0.5: return pt
	return Vector3.INF

static func _may(world: World, p: PlayerInfo, c: ConstraintManager.Con) -> bool:
	if c.owner == p.id: return true
	for pid: int in [c.a, c.b]:
		var prop: Prop = world.props.get_prop(pid) if pid != 0 else null
		if prop != null and world.props.may_modify(p, prop): return true
	return false

static func _cut(cm: ConstraintManager, cid: int, at: Vector3) -> void:
	cm.remove(cid)
	cm.world.matter.cut_effect(at)

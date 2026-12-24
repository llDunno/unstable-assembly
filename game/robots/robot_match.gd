class_name RobotMatch
extends RefCounted
## OWNER P3. One fight of the robot league: two machines pasted from their entries, frozen until the start, then released with
## their chips approved at the same moment. `check` says when somebody is out (off the platform, on their back) and `timeout_winner`
## settles a fight that runs out of time (closest to the middle wins).
const FLIP_SECONDS := 4.0
const SHRINK_FROM := 0.4            ## fraction of the fight after which the platform starts to crumble
const MIN_RADIUS := 2.0
const BLADE_SPIN := 2.5             ## rad/s a blade must turn at to hit anything
const BLADE_REACH := 0.6            ## metres from a blade tip to a part of the foe that it hits
const BLADE_COOLDOWN := 0.7
const BLADE_SHOVE := 2.4            ## m/s the foe is thrown away from the blade (a speed, so a heavy foe is hit as hard as a light one)
const BLADE_LIFT := 1.6             ## m/s upwards: the hit tips the foe, it lands on its back or slides to the rim
const BUDGET_BASE := 900000          ## chips are budgeted per robot: key = BUDGET_BASE + robot id

var world: World
var slots: Array[Dictionary] = []    ## per slot {entry, pids: Array[int], chips: Array[int], core: int, flip: float, out: String}
var started := false
var radius := RobotArena.R          ## the platform crumbles from the rim once the fight is half over
var _gone: Array = []              ## [[cell, block id]] removed from the platform, put back by restore_platform

## entries: two entry dictionaries (bp inside). robot_id: first id; the second is robot_id + 1.
static func create(w: World, a: Dictionary, b: Dictionary, robot_id: int) -> RobotMatch:
	var m := RobotMatch.new()
	m.world = w
	for i in 2:
		var entry: Dictionary = [a, b][i]
		var xf := RobotArena.start_xf(i)
		var res := Blueprint.paste(w, entry.bp, 0, xf.origin, xf.basis.get_euler().y, true)
		var slot := {"entry": entry, "pids": [], "chips": [], "core": 0, "flip": 0.0, "out": "", "id": robot_id + i}
		if not res.ok:
			push_error("robot %s: %s" % [entry.name, res.text])
			m.slots.append(slot); continue
		slot.pids = res.pids; slot.chips = res.chips
		for pid: int in res.pids:
			var p: Prop = w.props.get_prop(pid)
			if p == null: continue
			p.set_meta("robot", slot.id)
			if slot.core == 0 and p.def_id == "gadget_chip": slot.core = pid
		for pid: int in res.chips:
			var g: Gadget = w.logic.gadgets.get(pid)
			if g == null: continue
			g.owner_name = str(entry.owner_name)
			g.scratch["league"] = true
			g.scratch["budget_key"] = BUDGET_BASE + int(slot.id)
			g.scratch["cap_ops"] = RobotRules.CHIP_OPS_EVENT
			g.scratch["cap_ops_second"] = RobotRules.CHIP_OPS_SECOND
		m.slots.append(slot)
	return m

## The bell: everything is released at once.
func start() -> void:
	started = true
	for s: Dictionary in slots:
		for pid: int in s.pids:
			var p: Prop = world.props.get_prop(pid)
			if p != null: world.props.set_user_frozen(p, false)
		for pid: int in s.chips: world.logic.approve_chips(pid)

func core_prop(i: int) -> Prop:
	var s: Dictionary = slots[i]
	return world.props.get_prop(s.core) if s.core != 0 else null

## Where robot i is (its chip), Vector3.INF when it is gone.
func position_of(i: int) -> Vector3:
	var p := core_prop(i)
	return p.global_position if p != null else Vector3.INF

func middle_distance(i: int) -> float:
	var p := position_of(i)
	return INF if p == Vector3.INF else Vector2(p.x - RobotArena.CX, p.z - RobotArena.CZ).length()

## Called every physics frame while the fight runs. Returns {} while it goes on, else {winner: slot or -1, reason}.
func check(dt: float) -> Dictionary:
	for i in 2: _blades(i, dt)
	for i in 2:
		var s: Dictionary = slots[i]
		if s.out != "": continue
		var p := core_prop(i)
		if p == null: s.out = "was destroyed"; continue
		if p.global_position.y < RobotArena.G - 1.2: s.out = "fell off the platform"; continue
		if p.global_basis.y.y < 0.25 and p.linear_velocity.length() < 1.5: s.flip += dt
		else: s.flip = maxf(0.0, s.flip - dt)
		if s.flip >= FLIP_SECONDS: s.out = "was stuck on its back"
	var out_a: bool = slots[0].out != ""
	var out_b: bool = slots[1].out != ""
	if out_a and out_b: return {"winner": -1, "reason": "both robots are out at once"}
	if out_a: return {"winner": 1, "reason": "%s %s" % [slots[0].entry.name, slots[0].out]}
	if out_b: return {"winner": 0, "reason": "%s %s" % [slots[1].entry.name, slots[1].out]}
	return {}

## A spinning blade that touches the foe throws it: the whole foe gets a push away and a tip upwards (the game has no damage, so
## fights are won by shoving, tipping and spinning the foe off the platform).
func _blades(i: int, dt: float) -> void:
	var s: Dictionary = slots[i]
	s["blade_cd"] = float(s.get("blade_cd", 0.0)) - dt
	if not started or s.out != "" or float(s.get("blade_cd", 0.0)) > 0.0: return
	var foe: Dictionary = slots[1 - i]
	if foe.out != "": return
	for pid: int in s.pids:
		var b: Prop = world.props.get_prop(pid)
		if b == null or b.def_id != "robot_blade" or absf(b.angular_velocity.y) < BLADE_SPIN: continue
		var hit: Prop = null
		var best := BLADE_REACH
		var half := b.global_basis.x.normalized() * 0.75
		for q: int in foe.pids:
			var o: Prop = world.props.get_prop(q)
			if o == null or o.freeze: continue
			if absf(o.global_position.y - b.global_position.y) > 1.0: continue
			var rel := o.global_position - b.global_position; rel.y = 0.0
			var d := minf(rel.distance_to(Vector3(half.x, 0, half.z)), rel.distance_to(Vector3(-half.x, 0, -half.z)))
			if d < best: best = d; hit = o
		if hit == null: continue
		var away := hit.global_position - b.global_position; away.y = 0.0
		away = away.normalized() if away.length() > 0.01 else Vector3.FORWARD
		var dv := away * BLADE_SHOVE + Vector3.UP * BLADE_LIFT
		for q: int in foe.pids:
			var o: Prop = world.props.get_prop(q)
			if o != null and not o.freeze: o.sleeping = false; o.linear_velocity += dv
		s["blade_cd"] = BLADE_COOLDOWN; s["hits"] = int(s.get("hits", 0)) + 1
		return

## Time is up: the robot nearer to the middle wins; a tie goes to the lighter one, then to the first.
func timeout_winner() -> Dictionary:
	var da := middle_distance(0); var db := middle_distance(1)
	if absf(da - db) > 0.25: return {"winner": 0 if da < db else 1, "reason": "time is up: it holds the middle"}
	var ma: float = slots[0].entry.mass; var mb: float = slots[1].entry.mass
	if absf(ma - mb) > 0.5: return {"winner": 0 if ma < mb else 1, "reason": "time is up, level in the middle: the lighter robot wins"}
	return {"winner": 0, "reason": "time is up, level in every way: the first seed wins"}

## The platform shrinks towards MIN_RADIUS between SHRINK_FROM and the end of the fight (frac = time spent / fight time), so a
## stand-off cannot last. Returns true the first time it removes something.
func shrink(frac: float) -> bool:
	if frac < SHRINK_FROM: return false
	var target := lerpf(RobotArena.R, MIN_RADIUS, clampf((frac - SHRINK_FROM) / (1.0 - SHRINK_FROM), 0.0, 1.0))
	if target > radius - 0.4: return false
	var first := _gone.is_empty()
	var cells: Array = []
	var cx := int(RobotArena.CX); var cz := int(RobotArena.CZ)
	var reach := ceili(RobotArena.R) + 1
	for z in range(cz - reach, cz + reach + 1):
		for x in range(cx - reach, cx + reach + 1):
			var d := RobotArena.column_radius(x, z)
			if d < target or d >= radius: continue
			for y in range(RobotArena.PIT_BOTTOM + 1, RobotArena.G):
				var c := Vector3i(x, y, z)
				var id := world.voxels.get_block(c)
				if id != 0: _gone.append([c, id]); cells.append(c)
	radius = target
	world.set_meta("robot_radius", radius)   # the gyros read it
	world.voxels.set_blocks(cells, 0, 0)
	return first

func restore_platform() -> void:
	for e: Array in _gone: world.voxels.set_block(e[0], e[1], 0)
	_gone = []; radius = RobotArena.R
	world.set_meta("robot_radius", radius)

func cleanup() -> void:
	restore_platform()
	for s: Dictionary in slots:
		for pid: int in s.pids: world.props.remove(pid)
		s.pids = []; s.chips = []

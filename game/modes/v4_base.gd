class_name V4Base
extends RefCounted
## Turncoat on the Bunker, variant "The Base Turns On You" (idea 125). The base is a real circuit (V4Grid: generator, a Breaker, cables, lamps)
## and a hidden console in the corner of the storage room which only the saboteurs can use. While the console has current (its cable branch is whole)
## a saboteur at it can switch off the lights (opens the Breaker), lock the doors of the building and arm four turrets that shoot the crew. The crew
## answers by finding the cable and cutting it (any shot cuts a cable), by resetting the Breaker (E) or by shooting the turrets. Cables are mended by
## holding E. Everything has a cool-down and a global gap. Without the variant the Bunker is only a map: doors and boards are open, the lamps burn.
const CONSOLE := "gadget_screen"
const TURRET := "v4_turret"
const SYSTEMS := {
	"lights": {"name": "Lights out", "last": 20.0, "cool": 45.0, "desc": "Opens the Breaker: every lamp in the base goes out for 20 s (the crew can reset it)."},
	"doors": {"name": "Lock the doors", "last": 12.0, "cool": 60.0, "desc": "Seals every door of the building for 12 s."},
	"turrets": {"name": "Arm the turrets", "last": 20.0, "cool": 75.0, "desc": "Four turrets shoot the crew in sight for 20 s. They need current."}}
const GAP := 6.0
const TURRET_AT := [Vector3(47.5, 10.0, 61.4), Vector3(63.5, 10.0, 66.4), Vector3(80.5, 10.0, 61.4), Vector3(64.0, 10.0, 71.2)]
const TURRET_RANGE := 13.0
const TURRET_DAMAGE := 8
const TURRET_GAP := 0.55
const USE_REACH := 4.5

var mode: Node
var world: World
var lay: Dictionary
var grid: V4Grid
var variant := false
var console_pid := 0
var console_at := Vector3.ZERO
var turrets: Array[Dictionary] = []   ## {pid, pos, shot}
var until := {}                        ## system id -> seconds on the clock when it ends
var ready_at := {}                     ## system id -> clock when it may be used again
var last_act := -99.0
var clock := 0.0
var used := 0
var shots := 0
var _t := 0.0
var _locked: Array[Vector3i] = []

func _init(m: Node, variant_on: bool) -> void:
	mode = m; world = m.world; variant = variant_on
	lay = world.map.layout() if world.map.has_method("layout") else {}

## The crew arrives through the windows: the boards come off, the doors between the rooms are open. Server, once.
func open_base() -> void:
	for w: Dictionary in lay.windows:
		for c: Vector3i in w.cells: world.voxels.set_block(c, 0, 0)
	for d: Dictionary in lay.doors: _fill(d, 0)

func _fill(d: Dictionary, id: int) -> void:
	var lo: Vector3i = d.lo; var hi: Vector3i = d.hi
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for z in range(lo.z, hi.z + 1): world.voxels.set_block(Vector3i(x, y, z), id, 0)

func setup() -> void:
	open_base()
	if not variant:
		for pr: Prop in world.props.props.values():   # without the variant there is no circuit: the lamps are simply on
			if pr.def_id == V4Grid.LAMP:
				var g: Gadget = world.logic.gadgets.get(pr.pid)
				if g != null: world.logic.deliver(g, "On", 1.0, "number", 0)
		return
	grid = V4Grid.new(mode, lay, {}, {"breaker": true, "console": true})
	grid.build(lay.rooms)
	world.props.prop_removed.connect(grid.prop_removed)
	var spark: Gadget = world.logic.gadgets.get(grid.spark_pid)
	if spark != null: world.logic.deliver(spark, "Enable", 1.0, "number", 0)   # the generator runs from the start
	console_at = grid.console_pos
	var cp := world.props.spawn(CONSOLE, Transform3D(Basis(Vector3.UP, deg_to_rad(135.0)), console_at + Vector3(0, 0.495, 0)), 0, true)
	console_pid = cp.pid if cp != null else 0
	for at: Vector3 in TURRET_AT:
		var tp := world.props.spawn(TURRET, MapUtil.prop_xf(TURRET, at), 0, true)
		if tp != null: turrets.append({"pid": tp.pid, "pos": at + Vector3(0, 1.2, 0), "shot": 0.0})
	Net.on_server(V4Msg.BASE_ACT, _sv_act, [Proto.S], 4.0)

## Bunker floor points inside the rooms for the start of a round (two per room).
static func spots(layout: Dictionary) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for id: String in layout.rooms:
		var r: Rect2i = layout.rooms[id].rect
		out.append(Vector3(r.position.x + r.size.x * 0.3, 10.0, r.position.y + r.size.y * 0.5 + 0.5))
		out.append(Vector3(r.position.x + r.size.x * 0.7, 10.0, r.position.y + r.size.y * 0.5 - 0.5))
	return out

# --- E on the console and on the breaker ---------------------------------------------------------------------------------------------
func on_use(p: PlayerInfo, hit: Dictionary) -> bool:
	if grid == null or hit.get("kind", "") != "prop": return false
	var pid := int(hit.ref)
	if pid == console_pid and console_pid != 0:
		if mode.role_of(p) != "saboteur": mode.note(p, "A dead terminal. It does not answer you.", 0); return true
		send_console(p); return true
	if grid.breaker_slot >= 0 and pid == grid.slots[grid.breaker_slot].pid:
		if grid.breaker_closed(): mode.note(p, "The breaker is closed", 0); return true
		grid.set_breaker(true); until.erase("lights")
		Net.broadcast(V4Msg.BASE_FX, ["breaker", grid.slots[grid.breaker_slot].pos], Proto.CH_CTRL)
		mode.note_all("%s reset the breaker" % p.name, 1)
		return true
	return false

func send_console(p: PlayerInfo) -> void:
	var rows := []
	for id: String in SYSTEMS:
		var d: Dictionary = SYSTEMS[id]
		rows.append([id, d.name, d.desc, maxf(0.0, float(ready_at.get(id, 0.0)) - clock), maxf(0.0, float(until.get(id, 0.0)) - clock)])
	Net.send(p.id, V4Msg.BASE_STATE, [grid.console_live(), maxf(0.0, last_act + GAP - clock), rows])

func _sv_act(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	var id := String(d[0])
	if p == null or not p.alive or mode.phase != GameMode.Phase.PLAY or mode.role_of(p) != "saboteur" or not SYSTEMS.has(id) or grid == null: return
	if p.position.distance_to(console_at) > USE_REACH + 2.0: mode.note(p, "Stay at the console", 2); return
	var err := ""
	if not grid.console_live(): err = "No current: the console cable is cut"
	elif clock - last_act < GAP: err = "The console is busy"
	elif float(ready_at.get(id, 0.0)) > clock: err = "%s is recharging" % SYSTEMS[id].name
	elif id == "lights" and not grid.breaker_closed(): err = "The lights are out already"
	if err != "": mode.note(p, err, 2); send_console(p); return
	_run(id)
	send_console(p)

func _run(id: String) -> void:
	var d: Dictionary = SYSTEMS[id]
	last_act = clock; used += 1
	ready_at[id] = clock + sc(float(d.cool)); until[id] = clock + sc(float(d.last))
	match id:
		"lights": grid.set_breaker(false)
		"doors": _lock_doors()
		"turrets": pass
	Net.broadcast(V4Msg.BASE_FX, [id, console_at], Proto.CH_CTRL)
	mode.mark_dirty()

func sc(seconds: float) -> float: return seconds * Config.rule_scale

func _lock_doors() -> void:
	_locked.clear()
	for dd: Dictionary in lay.doors:
		var id := Registry.block_id("metal" if dd.kind == "door" else "cobble")
		var blocked := false
		var box := AABB(Vector3(dd.lo), Vector3(dd.hi - dd.lo + Vector3i.ONE)).grow(0.4)
		for q: PlayerInfo in Game.players.values(): if q.alive and q.ready and box.has_point(q.position + Vector3.UP * 0.9): blocked = true
		if blocked: continue   # nobody is walled in
		_fill(dd, id)
		_locked.append(dd.lo)

func _unlock_doors() -> void:
	for dd: Dictionary in lay.doors:
		if dd.lo in _locked: _fill(dd, 0)
	_locked.clear()

# --- tick ----------------------------------------------------------------------------------------------------------------------------
func tick(dt: float) -> void:
	if grid == null: return
	clock += dt
	grid.tick(dt)
	for id: String in until.keys():
		if clock < float(until[id]): continue
		until.erase(id)
		match id:
			"lights": grid.set_breaker(true)
			"doors": _unlock_doors()
		mode.mark_dirty()
	_t += dt
	if _t < TURRET_GAP: return
	_t = 0.0
	if until.has("turrets"): _fire()

func armed() -> bool: return until.has("turrets")

func _fire() -> void:
	var crew: Array = mode.members().filter(func(p: PlayerInfo) -> bool: return p.alive and mode.role_of(p) != "saboteur")
	for t: Dictionary in turrets:
		var pr := world.props.get_prop(t.pid)
		if pr == null or not grid.live_near(t.pos, 9.0): continue
		var best: PlayerInfo = null
		var bd := TURRET_RANGE
		for p: PlayerInfo in crew:
			var d: float = (t.pos as Vector3).distance_to(p.position + Vector3.UP * 1.2)
			if d < bd and _sees(t.pos, p.position + Vector3.UP * 1.2): bd = d; best = p
		if best == null: continue
		var chest := best.position + Vector3.UP * 1.2
		world.combat.damage(best, TURRET_DAMAGE, null, "turret", (chest - t.pos).normalized())
		world.combat.fx("tracer", t.pos, chest)
		Net.broadcast(V4Msg.BASE_FX, ["shot", t.pos, chest], Proto.CH_CTRL)   # the heads of the turrets turn to who is hit
		shots += 1

func _sees(from: Vector3, to: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD)
	return world.get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func state() -> Dictionary:
	if grid == null: return {}
	var s := grid.state()
	s["breaker"] = grid.breaker_closed()
	s["turrets"] = turrets.map(func(t: Dictionary) -> Array: return [t.pid, t.pos])
	s["armed"] = armed()
	s["locked"] = until.has("doors")
	s["console"] = console_at
	return s

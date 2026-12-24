class_name ZooBlocks
extends Node
## Integration (V0): the last row of the Machine Zoo, six plots of signal blocks (blocklogic/, moonshot 18) next to the thirty machines of ZooMachines. Each is built from
## ordinary blocks and the Block port gadget, with a red reset button like the machines. A child of the World, made by the map (maps/machine_zoo.gd).
const WIRES := 2                  ## gadget wires of the whole row (tests count them next to the machines' wires)
const IDS := ["lb_switch_lamp", "lb_and", "lb_not", "lb_delay", "lb_to_gadgets", "lb_from_gadgets"]
const FIRST := 30                  ## plot index of the first one (the machines use 0..29, six to a row)
const LABELS := {
	"lb_switch_lamp": ["SIGNAL WIRE", "Flip the switch ({use}): the wire line and the lamp light."],
	"lb_and": ["AND GATE", "The lamp needs both switches on. {use} on the gate turns it."],
	"lb_not": ["NOT GATE", "The lamp is on while the switch is off."],
	"lb_delay": ["DELAY", "The lamp follows the switch a second later. {use} on the delay sets the time."],
	"lb_to_gadgets": ["BLOCKS TO GADGETS", "A switch block, a Block port and a gadget lamp: the port's Level is wired to the lamp."],
	"lb_from_gadgets": ["GADGETS TO BLOCKS", "A gadget toggle drives a Block port, and the port lights a wire and a lamp block."]}

var world: World
var floor_y := 12.0
var plots := {}          ## id -> {cell: Vector3i (the plot's middle on the floor), pids: Array[int], reset: int, tags: Dictionary}
var resets := 0
var _held := {}

static func title(id: String) -> String: return str(LABELS[id][0])
static func note(id: String) -> String: return str(LABELS[id][1])
static func origin_of(i: int, y: float) -> Vector3: return ZooWorld.origin_of(FIRST + i, y)

func setup(w: World, ground: float) -> void:
	world = w; floor_y = ground
	for i in IDS.size(): _build(IDS[i], i)

func _put(c: Vector3i, kind: int, f := 0, on := false) -> void: world.voxels.set_block(c, LbDefs.id_for(kind, f, on), 0)

func _wires(from: Vector3i, to: Vector3i) -> void:
	var d := Vector3i(signi(to.x - from.x), 0, signi(to.z - from.z))
	var c := from
	while true:
		_put(c, LbDefs.WIRE)
		if c == to: break
		c += d

func _prop(plot: Dictionary, def: String, pos: Vector3, tag: String) -> Prop:
	var p := world.props.spawn(def, Transform3D(Basis(), pos), 0, true)
	if p != null:
		(plot.pids as Array).append(p.pid); plot.tags[tag] = p.pid
	return p

func _build(id: String, index: int) -> void:
	var o := origin_of(index, floor_y)
	var m := Vector3i(int(o.x), int(o.y), int(o.z))   # on the plinth of the plot (the map builds it)
	var plot: Dictionary = plots.get(id, {})
	if plot.is_empty():
		plot = {"cell": m, "pids": [], "reset": 0, "tags": {}}
		plots[id] = plot
		var btn := world.props.spawn("gadget_button", Transform3D(Basis(), o + Vector3(-4.5, 0.12 - ZooWorld.PLINTH, 4.6)), 0, true)
		if btn != null:
			plot.reset = btn.pid
			world.props.set_tint(btn, 1)
			var g: Gadget = world.logic.gadgets.get(btn.pid)
			if g != null: g.cfg["duration"] = ZooWorld.BUTTON_HOLD
	plot.pids = []; plot.tags = {}
	match id:
		"lb_switch_lamp":
			_put(m + Vector3i(-3, 0, 0), LbDefs.SWITCH); _wires(m + Vector3i(-2, 0, 0), m + Vector3i(2, 0, 0)); _put(m + Vector3i(3, 0, 0), LbDefs.LAMP)
		"lb_and":
			_put(m + Vector3i(0, 0, -3), LbDefs.SWITCH); _wires(m + Vector3i(0, 0, -2), m + Vector3i(0, 0, -1))
			_put(m + Vector3i(0, 0, 3), LbDefs.SWITCH); _wires(m + Vector3i(0, 0, 2), m + Vector3i(0, 0, 1))
			_put(m, LbDefs.AND, 1); _wires(m + Vector3i(1, 0, 0), m + Vector3i(3, 0, 0)); _put(m + Vector3i(4, 0, 0), LbDefs.LAMP)
		"lb_not":
			_put(m + Vector3i(-4, 0, 0), LbDefs.SWITCH); _wires(m + Vector3i(-3, 0, 0), m + Vector3i(-2, 0, 0))
			_put(m + Vector3i(-1, 0, 0), LbDefs.NOT, 1); _wires(m + Vector3i(0, 0, 0), m + Vector3i(2, 0, 0)); _put(m + Vector3i(3, 0, 0), LbDefs.LAMP)
		"lb_delay":
			_put(m + Vector3i(-4, 0, 0), LbDefs.SWITCH); _wires(m + Vector3i(-3, 0, 0), m + Vector3i(-2, 0, 0))
			_put(m + Vector3i(-1, 0, 0), LbDefs.DELAY, 1); _wires(m + Vector3i(0, 0, 0), m + Vector3i(2, 0, 0)); _put(m + Vector3i(3, 0, 0), LbDefs.LAMP)
		"lb_to_gadgets":
			_put(m + Vector3i(-4, 0, 0), LbDefs.SWITCH); _wires(m + Vector3i(-3, 0, 0), m + Vector3i(-1, 0, 0))
			var port := _prop(plot, "gadget_blockport", Vector3(m.x + 0.5, float(m.y), m.z + 0.5), "port")
			var lamp := _prop(plot, "gadget_lamp", Vector3(m.x + 3.5, float(m.y), m.z + 0.5), "lamp")
			if port != null and lamp != null: world.logic.add_wire(port.pid, "Level", lamp.pid, "On")
		"lb_from_gadgets":
			var tog := _prop(plot, "gadget_toggle", Vector3(m.x - 4.5, float(m.y), m.z + 0.5), "toggle")
			var port2 := _prop(plot, "gadget_blockport", Vector3(m.x - 2.5, float(m.y), m.z + 0.5), "port")
			if tog != null and port2 != null: world.logic.add_wire(tog.pid, "Out", port2.pid, "Drive")
			_wires(m + Vector3i(-2, 0, 0), m + Vector3i(1, 0, 0)); _put(m + Vector3i(2, 0, 0), LbDefs.LAMP)

## Puts a plot back as it was: its blocks and props go, then it is built again.
func reset(id: String) -> void:
	var plot: Dictionary = plots.get(id, {})
	if plot.is_empty(): return
	var m: Vector3i = plot.cell
	for pid: int in plot.pids: world.props.remove(pid)
	for x in range(m.x - 5, m.x + 6): for z in range(m.z - 3, m.z + 4): for y in range(m.y, m.y + 3):   # the stand of the plot: not the row wall behind it
		var c := Vector3i(x, y, z)
		if world.voxels.get_block(c) != 0: world.voxels.set_block(c, 0, 0)
	resets += 1
	_build(id, IDS.find(id))

## The cell of the n-th logic block of the plot, for tests and signs: "switch", "lamp" and so on by position (the plot's middle plus an offset).
func cell(id: String, dx: int, dz := 0) -> Vector3i: return (plots[id].cell as Vector3i) + Vector3i(dx, 0, dz)

func _physics_process(_dt: float) -> void:
	if not Net.is_server() or world == null or world.logic == null: return
	for id: String in plots:
		var pid: int = plots[id].reset
		var g: Gadget = world.logic.gadgets.get(pid)
		if g == null: continue
		var on := float(g.outs.get("Out", 0.0)) != 0.0
		if on and not _held.has(pid):
			_held[pid] = true
			reset(id)
		elif not on: _held.erase(pid)

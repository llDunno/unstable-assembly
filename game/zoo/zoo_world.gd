class_name ZooWorld
extends Node
## Team V1, idea 80. The machines of the Machine Zoo standing in a world (server): one plot each, built by pasting the machine's blueprint, and a red reset
## button beside it that puts the machine back as it was. A child of the World, made by the map (maps/machine_zoo.gd).
const COLS := 6
## The layout of the plots (the map builds the floor, the walls and the signs from the same numbers). Plot c of a row stands at x = X0 + c * DX; row r has the front edge of
## its stands at z = ROW_F[r] (the first row is next to the entrance, at high z) and its row wall, the backdrop, at the cell WALL_Z[r]. A machine stands on a stand (a block-high
## plinth, or the floor where it needs the floor) as wide as it is and as deep as it is, its front 0.4 m behind the front edge, and the visitor stands on an orange mark 1.5 m in front
## of the stand's front edge. The machines' controls face +z, where the visitor is. Rows are 13 m apart; row 4 holds the vehicles, with a lane behind each of them for driving (the cart that
## is driven a few seconds goes 11 to 17 m); row 5 is the signal blocks.
const X0 := 37.0
const DX := 11.0
const ROW_F := [107.0, 94.0, 81.0, 68.0, 55.0, 27.0]
const WALL_Z := [100, 87, 74, 61, 33, 18]
const LANE := [0.0, 0.0, 0.0, 0.0, 19.5, 0.0]           ## free drive lane behind the machine's origin (row 4 only; the wall that ends it stands there)
const MARK_D := 1.5                                      ## the viewing mark's middle is this far in front of the stand's front edge
const PLINTH := 1.0                                      ## the height of the stand: a block, so that the machine stands at eye height (the aisle's floor is 1 m lower)
const ON_FLOOR := ["plate_door", "pallet_cart", "sofa_car", "tank", "rover_avoider", "jet_sled", "brake_lever_cart"]   ## machines that need the floor (a plate to stand on, wheels)
## id -> [x0, x1, z0, z1]: everything of the machine in its own frame, in metres: at rest and in the course of the steps that prove it works (tests/nx_zoo_measure.gd prints them;
## a vehicle at rest, it drives down its lane). Rounded outwards to 0.1 m.
const TALL := ["toggle_door", "keypad_door", "lever_gate", "airlock"]   ## machines with a 3.4 m door on the plinth: their wall panel is two blocks higher
const FOOT := {"switch_lamp": [-1.1, 1.1, -0.6, 0.6], "doorbell": [-1.1, 1.1, -0.6, 0.6], "blinker": [-1.1, 1.1, -0.6, 0.6], "plate_door": [-0.8, 2.3, -1.1, 2.3], "toggle_door": [-1.1, 2.3, -2.1, 0.6], "keypad_door": [-0.8, 2.3, -1.6, 0.1], "proximity_lamp": [-1.1, 1.1, -0.6, 0.6], "piston_pusher": [-1.6, 1.9, -0.5, 1.8], "lift": [-0.8, 2.2, -0.8, 0.8], "thruster_hopper": [-0.8, 2.3, -0.7, 1.1], "motor_fan": [-0.8, 2.3, -0.8, 0.8], "counter": [-1.1, 1.1, -0.6, 0.6], "traffic_light": [-1.1, 1.1, -0.6, 0.6], "latch": [-1.1, 1.1, -0.6, 0.6], "combo_lock": [-1.1, 1.1, -0.7, 0.6], "vending": [-1.6, 1.9, -0.5, 1.9], "elevator_call": [-0.8, 2.3, -0.8, 1.3], "tripwire_alarm": [-1.8, 2.2, -2.0, 2.1], "pixel_counter": [-1.1, 1.1, -0.6, 0.6], "lever_gate": [-0.8, 2.3, -2.1, 0.7], "exhibit_lift": [-0.8, 2.5, -0.8, 1.5], "joystick_lamps": [-1.1, 2.2, -0.6, 0.6], "airlock": [-2.3, 2.9, -2.1, 0.6], "compass": [-1.1, 2.2, -0.6, 0.6], "pallet_cart": [-1.0, 2.4, -0.8, 0.8], "sofa_car": [-1.2, 1.2, -0.7, 0.7], "tank": [-1.0, 1.0, -0.7, 0.8], "rover_avoider": [-0.7, 2.2, -2.4, 1.6], "jet_sled": [-0.8, 2.3, -0.7, 1.1], "brake_lever_cart": [-1.0, 2.4, -0.8, 0.8]}
const BUTTON_HOLD := 0.3
const RETURN_AFTER := 25.0   ## seconds a machine may stand outside its plot, with nobody in it or holding it, before it is put back
const CHECK_EVERY := 0.5
const STUCK_AFTER := 15.0   ## seconds a machine may lie still more than 3 m from its stand (jammed against a wall) with nobody in it before it is put back

var world: World
var floor_y := 12.0
var plots := {}          ## id -> {origin: Vector3, pids: Array[int], reset: int}
var resets := 0          ## how many times a machine was put back (tests read it)
var _held := {}          ## reset button pid -> true while it is pressed
var return_after := RETURN_AFTER   ## tests shorten it
var returns := 0         ## how many machines were put back because they had left their plot
var returned := {}        ## plot id -> how many times that machine was put back for leaving its plot
var _away := {}          ## plot id -> seconds its loose parts have been outside the plot, nobody in or holding them
var _chk := 0.0
var _still := {}         ## plot id -> {at: where its loose parts were, t: seconds they have lain within half a metre of that}
var stuck_after := STUCK_AFTER   ## tests shorten it

## How far in front of the stand's front edge the red button lies: 0.4 m; the rover's lane is closed by a kerb right in front of its stand, so its button lies in front of the kerb.
static func _reset_dz(id: String) -> float: return 1.4 if id == "rover_avoider" else 0.4

static func is_machine(index: int) -> bool: return index < ZooMachines.IDS.size()
static func foot(id: String) -> Array: return FOOT.get(id, [-0.8, 0.8, -0.6, 0.6])
static func centre_x(id: String) -> float: var f := foot(id); return snappedf((float(f[0]) + float(f[1])) * 0.5, 0.05)

## The width in cells (even) and the depth in cells of the stand of a machine: the machine and 0.2 m round it (0.4 deeper), at least 4 wide.
static func stand_w(id: String) -> int:
	var f := foot(id)
	return maxi(4, int(ceil((float(f[1]) - float(f[0]) + 0.4) * 0.5)) * 2)
static func stand_d(id: String) -> int:
	var f := foot(id)
	return maxi(2, int(ceil(float(f[3]) - float(f[2]) + 0.8)))

static func mark_d(_index: int) -> float: return MARK_D

## Where a visitor stands to look at plot `index` (on the floor; the eye is 1.7 m higher): the middle of the orange mark.
static func view_spot(index: int, y: float) -> Vector3:
	return Vector3(X0 + (index % COLS) * DX, y, float(ROW_F[index / COLS]) + mark_d(index))

static func plinth_of(index: int) -> float:
	return 0.0 if is_machine(index) and ON_FLOOR.has(ZooMachines.IDS[index]) else PLINTH

## The middle of the plot's stand along x and, in z, the middle of the visitor's side of the plot (for signs and props); `y` as given.
static func plot_of(index: int, y: float) -> Vector3:
	var row := index / COLS
	var x := X0 + (index % COLS) * DX
	if is_machine(index): return Vector3(x, y, float(ROW_F[row]) - 2.5)
	return Vector3(x, y, float(ROW_F[row]) - 3.5)

## Where the machine's own origin goes: its middle over the middle of the stand, its front 0.4 m behind the stand's front edge; the stand's height added to `y`. The signal blocks: the middle of the stand.
static func origin_of(index: int, y: float) -> Vector3:
	var row := index / COLS
	var p := plot_of(index, y + plinth_of(index))
	if is_machine(index):
		var id: String = ZooMachines.IDS[index]
		p.x -= centre_x(id)
		p.z = float(ROW_F[row]) - 0.4 - float(foot(id)[3])
	return p

## Where things of a plot stand, in cells: {x0, x1, z0, z1} of the stand (the front edge of the stand is at z1 + 1), `cx` its middle cell, `wz` the cell of the row wall behind, `mark` the cell z of the
## viewing mark. A machine's stand is as wide and as deep as the machine; the signal blocks have a 9 x 7 stand.
static func plot_cells(i: int) -> Dictionary:
	var row := i / COLS
	var cx := int(X0) + (i % COLS) * int(DX)
	var c := {"cx": cx, "row": row, "wz": WALL_Z[row]}
	var front := int(ROW_F[row])
	c.z1 = front - 1
	if is_machine(i):
		var id: String = ZooMachines.IDS[i]
		var w := stand_w(id)
		c.x0 = cx - w / 2; c.x1 = cx + w / 2 - 1; c.z0 = front - stand_d(id)
	else:
		c.x0 = cx - 4; c.x1 = cx + 4; c.z0 = front - 7
	c.mark = front + int(mark_d(i) - 0.5)   ## the mark's cell: its middle is 1.5 m in front of the front edge
	return c

func setup(w: World, ground: float) -> void:
	world = w; floor_y = ground
	for i in ZooMachines.IDS.size(): _build(ZooMachines.IDS[i], i)

func _build(id: String, index: int) -> void:
	var origin := origin_of(index, floor_y + 0.02)
	var plot: Dictionary = plots.get(id, {})
	if plot.is_empty():
		plot = {"origin": origin, "pids": [], "reset": 0, "lane": float(LANE[index / COLS]), "centre": centre_x(id)}
		plots[id] = plot
		var btn := world.props.spawn("gadget_button", Transform3D(Basis(), origin + Vector3(centre_x(id) - 2.6, 0.12 - origin.y + floor_y, float(ROW_F[index / COLS]) + _reset_dz(id) - origin.z)), 0, true)
		if btn != null:
			plot.reset = btn.pid
			world.props.set_tint(btn, 1)
			var g: Gadget = world.logic.gadgets.get(btn.pid)
			if g != null: g.cfg["duration"] = BUTTON_HOLD
	var placed := ZooCheck.place(world, id, origin)
	if not placed.ok: push_error("zoo %s: %s" % [id, placed.text]); return
	plot.pids = placed.all

## Puts one machine back as it was: everything of it that is still there goes, then a fresh copy is pasted.
func reset(id: String) -> void:
	var plot: Dictionary = plots.get(id, {})
	if plot.is_empty(): return
	for pid: int in plot.pids: world.props.remove(pid)
	resets += 1
	_build(id, ZooMachines.IDS.find(id))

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
	_watch_strays(_dt)

## A vehicle of the zoo can drive (or be thrown) off its plot. A few times a second: when the middle of a machine's loose (unfrozen) parts has been outside
## its plot for `return_after` seconds and nobody sits in any part or holds one, the machine is put back as the red button would. Cheap: a few props per plot.
func _watch_strays(dt: float) -> void:
	_chk += dt
	if _chk < CHECK_EVERY: return
	var step := _chk
	_chk = 0.0
	for id: String in plots:
		var plot: Dictionary = plots[id]
		if _is_stuck(id, plot, step):
			_still.erase(id); _away.erase(id)
			returns += 1; returned[id] = int(returned.get(id, 0)) + 1
			reset(id)
			continue
		if is_stray(plot): _away[id] = float(_away.get(id, 0.0)) + step
		else: _away.erase(id)
		if float(_away.get(id, 0.0)) >= return_after:
			_away.erase(id)
			returns += 1; returned[id] = int(returned.get(id, 0)) + 1
			reset(id)

## True when the loose parts of a plot's machine have lain still, further than 3 m from where the machine starts, for `stuck_after` seconds, and nobody is using them.
func _is_stuck(id: String, plot: Dictionary, step: float) -> bool:
	var mid := Vector3.ZERO
	var n := 0
	for pid: int in plot.pids:
		var p := world.props.get_prop(pid)
		if p == null or p.freeze: continue
		if p.held_by != 0: _still.erase(id); return false
		for seat in world.vehicles.seats_of(p).size(): if world.vehicles.occupant(p, seat) != 0: _still.erase(id); return false
		mid += p.global_position; n += 1
	if n == 0: return false
	mid /= float(n)
	var st: Dictionary = _still.get(id, {})
	if st.is_empty() or mid.distance_to(st.at) > 0.5:
		_still[id] = {"at": mid, "t": 0.0}
		return false
	st.t = float(st.t) + step
	var o: Vector3 = plot.origin
	return float(st.t) >= stuck_after and Vector2(mid.x - o.x, mid.z - o.z).length() > 3.0

## True when the loose parts of a plot's machine are away from the plot and nobody is using them.
func is_stray(plot: Dictionary) -> bool:
	var mid := Vector3.ZERO
	var n := 0
	for pid: int in plot.pids:
		var p := world.props.get_prop(pid)
		if p == null or p.freeze: continue
		if p.held_by != 0: return false
		for seat in world.vehicles.seats_of(p).size(): if world.vehicles.occupant(p, seat) != 0: return false
		mid += p.global_position; n += 1
	if n == 0: return false
	mid /= float(n)
	var o: Vector3 = plot.origin
	return absf(mid.x - o.x) > DX * 0.5 or mid.z > o.z + 4.0 or mid.z < o.z - maxf(8.0, float(plot.get("lane", 8.0))) - 1.0 or mid.y < o.y - 4.0

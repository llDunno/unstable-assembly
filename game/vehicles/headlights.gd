class_name Headlights
extends RefCounted
## Headlights (docs/DEPTH.md item 250): the driver's key (default U; L is the outfit key) switches two spotlights at the front of the
## vehicle that everybody sees. The server keeps which vehicles have them on, switches them off when the vehicle has been
## without a driver for IDLE_OFF seconds or is gone, and tells late joiners. Brake lights are automatic and need no message: each
## client reads them from how the vehicle moves (`HeadlightView`, client only). Message ids 530-531 (inside 530-539).
const SET := 530          ## C->S [on]: the headlights of the vehicle I drive
const STATE := 531        ## S->C [vehicle pid, on, world.session]
const IDLE_OFF := 12.0

var world: World
var on := {}              ## vehicle pid -> true; server, and clients through STATE (a listen host shares it)
var idle_off := IDLE_OFF  ## seconds without a driver until the lights go out (tests shorten it)
var _empty := {}          ## server: vehicle pid -> clock since which nobody drives it

func setup(w: World) -> void:
	world = w
	Net.on_server(SET, _sv_set, [Proto.B], 4.0)
	Net.on_client(STATE, func(d: Array):
		if d.size() < 3 or d[2] != world.session: return   # a late message of the world before
		_put(int(d[0]), bool(d[1])))

## Client: switch the headlights of the vehicle I drive (the server confirms).
func request(want: bool) -> void:
	Net.to_server(SET, [want])

func is_on(pid: int) -> bool: return on.has(pid)

func _put(pid: int, v: bool) -> void:
	if v: on[pid] = true
	else: on.erase(pid)

func _sv_set(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null or not p.ready or not p.alive or p.vehicle == 0: return
	var prop: Prop = world.props.get_prop(p.vehicle)
	if prop == null or not prop.def.get("vehicle", false) or world.vehicles.driver_of(prop) != peer: return
	var want: bool = d[0]
	if want == on.has(prop.pid): return
	_put(prop.pid, want)
	Net.broadcast(STATE, [prop.pid, want, world.session])

## Server, every 0.25 s: no driver for a while, or no vehicle: the lights go out.
func tick() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	for pid: int in on.keys():
		var prop: Prop = world.props.get_prop(pid)
		if prop == null: _off(pid); continue
		if world.vehicles.driver_of(prop) != 0: _empty.erase(pid); continue
		if not _empty.has(pid): _empty[pid] = now
		elif now - float(_empty[pid]) >= idle_off: _off(pid)

func _off(pid: int) -> void:
	_empty.erase(pid)
	if on.erase(pid): Net.broadcast(STATE, [pid, false, world.session])

func sync_to(peer: int) -> void:
	for pid: int in on.keys(): Net.send(peer, STATE, [pid, true, world.session])

## Where the lamps of vehicle definition `def_id` sit in prop space: {"head": [left, right], "tail": [left, right]}. From the box of the
## model and the height of its wheels: lamps 0.62 m above the wheel centres, 0.3 m in from the sides, on the front and rear faces.
static func lamps(def_id: String) -> Dictionary:
	var d := Registry.prop(def_id)
	var size := Registry.prop_size(def_id)
	var wy := -size.y * 0.5 + 0.55
	var wheels: Array = d.get("wheels", [])
	if not wheels.is_empty(): wy = float((wheels[0] as Dictionary).pos[1]) + 0.62
	var x := maxf(size.x * 0.5 - 0.3, 0.2)
	if (d.get("wheels", []) as Array).size() == 2: x = 0.0   # a motorcycle has one lamp on the centre line
	var xs := [x, -x] if x > 0.0 else [0.0]
	var out := {"head": [], "tail": []}
	for sx: float in xs:
		out.head.append(Vector3(sx, wy, size.z * 0.5 - 0.02))
		out.tail.append(Vector3(sx, wy + 0.04, -size.z * 0.5 + 0.02))
	return out

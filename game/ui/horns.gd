class_name Horns
extends RefCounted
## Horns (docs/DEPTH.md item 249). The driver's horn key sends HORN [on]; the server checks that the sender really drives
## a vehicle, limits each vehicle (SourceLimits "horn"), caps how many horns sound at once and for how long, tells the
## players inside the distance cap, and wakes idle npcs (npc_manager.noise). Clients play a looping positional horn on the
## vehicle (client part: InterfaceClient). One key press = one honk of at most MAX_HOLD seconds; a new honk needs a release and a new press (and a limiter token).
const MAX_ACTIVE := 6      ## horns sounding at once on the server
const MAX_HOLD := 4.0      ## seconds one press may sound

var world: World
var active := {}           ## server: vehicle pid -> {peer, end}
var playing := {}          ## client: vehicle pid -> true while a horn is on (listen host: same as the server's)

func setup(w: World) -> void:
	world = w
	Net.on_server(IMsg.HORN, _sv_horn, [Proto.B], 8.0)
	Net.on_client(IMsg.HORN_STATE, _cl_state)

## Client: the horn key went down (true) or up (false).
func press(on: bool) -> void:
	Net.to_server(IMsg.HORN, [on])

func _sv_horn(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null or not p.alive: return
	var prop: Prop = world.props.get_prop(p.vehicle) if p.vehicle != 0 else null
	if not d[0]:
		if prop != null and active.has(prop.pid) and int(active[prop.pid].peer) == peer: _stop(prop.pid)
		else: _stop_of(peer)
		return
	if prop == null or not prop.def.get("vehicle", false) or world.vehicles.driver_of(prop) != peer: return
	if active.has(prop.pid): return   # a repeated "on" never extends a honk: the cap counts from the press
	if active.size() >= MAX_ACTIVE or not world.ping.limits.take("horn", prop.pid): return
	active[prop.pid] = {"peer": peer, "end": _now() + MAX_HOLD}
	world.ping.noise.emit("horn", prop.global_position, peer)
	world.ping.send_near("horn", prop.global_position, IMsg.HORN_STATE, [peer, prop.pid, true])

## Server: end the horn of this vehicle for everybody.
func _stop(pid: int) -> void:
	if active.erase(pid): Net.broadcast(IMsg.HORN_STATE, [0, pid, false])

func _stop_of(peer: int) -> void:
	for pid: int in active.keys(): if int(active[pid].peer) == peer: _stop(pid)

func _now() -> float: return Time.get_ticks_msec() / 1000.0

## Server, every 0.25 s: end horns that ran out, whose driver left the seat or whose vehicle is gone.
func tick() -> void:
	for pid: int in active.keys():
		var e: Dictionary = active[pid]
		var prop: Prop = world.props.get_prop(pid)
		var p: PlayerInfo = Game.players.get(int(e.peer))
		if prop == null or p == null or not p.alive or p.vehicle != pid or _now() >= float(e.end): _stop(pid)

func player_left(peer: int) -> void:
	_stop_of(peer)

func _cl_state(d: Array) -> void:
	if d[2] and Game.services != null:   # a blocked player's horn is not heard
		var from: PlayerInfo = Game.players.get(int(d[0]))
		if from != null and Game.services.social.is_blocked(from.alias): return
	if d[2]: playing[int(d[1])] = true
	else: playing.erase(int(d[1]))

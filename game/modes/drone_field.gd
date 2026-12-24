class_name DroneField
extends Node3D
## OWNER E. All drones of a mode. Server: simulates and replicates them (unreliable, 12 Hz). Clients: show
## DroneView nodes from the state packets.
var mode: RoundMode
var world: World
var _drones := {}          ## server: id -> Drone
var _views := {}           ## client: id -> {node: DroneView, seen: float}
var _next := 1
var _t := 0.0
var _clock := 0.0

func _ready() -> void: world = mode.world

func count() -> int: return _drones.size()

## Server: a new drone at pos. Returns it so the caller can tune it.
func spawn(pos: Vector3, hp := 30.0) -> Drone:
	var d := Drone.new()
	d.drone_id = _next; _next += 1
	d.hp = hp; d.max_hp = hp; d.field = self
	d.set_meta("ref", d.drone_id)
	d.died.connect(_on_died)
	add_child(d); d.global_position = pos
	_drones[d.drone_id] = d
	return d

func list() -> Array: return _drones.values()

func clear() -> void:
	for d: Drone in _drones.values(): d.queue_free()
	_drones.clear()

func _on_died(d: Drone, by: int) -> void:
	_drones.erase(d.drone_id)
	if world.combat: world.combat.fx("drone_death", d.global_position)
	d.queue_free()
	mode.on_drone_killed(d, by)

func _physics_process(dt: float) -> void:
	if not Net.is_server() or _drones.is_empty(): return
	_t += dt
	if _t < 1.0 / 12.0: return
	_t = 0.0
	if Proto.large:   # streamed world: each viewer gets the drones near it, relative to the viewer (a drone can be anywhere in a world of kilometres)
		for peer: int in Net.peers() + ([1] if not Net.is_dedicated() else []):
			var v: PlayerInfo = Game.players.get(peer)
			if v == null or not v.ready: continue
			var vb := StreamPeerBuffer.new()
			Proto.begin_view(v.position); Proto.write_origin(vb)
			for d: Drone in _drones.values():
				if Proto.near(v.position, d.global_position): _put(vb, d)
				if vb.get_size() > 3900: break
			Proto.end_view()
			if vb.get_size() > 6: Net.send(peer, EMsg.DRONES, [vb.data_array], Proto.CH_SNAP)
		return
	var b := StreamPeerBuffer.new()
	for d: Drone in _drones.values():
		_put(b, d)
		if b.get_size() > 3900: break
	Net.broadcast(EMsg.DRONES, [b.data_array], Proto.CH_SNAP)

func _put(b: StreamPeerBuffer, d: Drone) -> void:
	b.put_32(d.drone_id); Proto.put_pos(b, d.global_position)
	b.put_u8(clampi(roundi(fposmod(d.yaw(), TAU) / TAU * 255.0), 0, 255))
	b.put_u8(clampi(roundi(d.hp / d.max_hp * 100.0), 0, 100))

## Client: apply a state packet.
func client_state(bytes: PackedByteArray) -> void:
	if Net.is_dedicated(): return
	var b := StreamPeerBuffer.new(); b.data_array = bytes
	Proto.read_origin(b)
	while b.get_available_bytes() >= 12:   # id 4, position 6, yaw 1, hp 1
		var id := b.get_32(); var pos := Proto.get_pos(b)
		var yaw := b.get_u8() / 255.0 * TAU; var hp := b.get_u8() / 100.0
		var v: Dictionary = _views.get_or_add(id, {})
		if v.is_empty():
			var n := DroneView.new(); add_child(n); n.global_position = pos
			v.node = n
		(v.node as DroneView).set_target(pos, yaw, hp)
		v.seen = _clock

func _process(dt: float) -> void:
	_clock += dt
	for id: int in _views.keys():
		if _clock - _views[id].seen > 0.6:
			(_views[id].node as Node).queue_free(); _views.erase(id)

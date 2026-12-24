class_name RaftRiders
extends RefCounted
## Server. People standing on something that floats (a raft in the Flood sea, a pallet on a pond). The body the server keeps for a player is a
## kinematic proxy that props collide with; under a floating deck it shoves the deck sideways while the water lifts it, the raft tips and the
## rider slides off. A rider's proxy therefore ignores the floating contraption under the feet, as a seated body ignores its seat (player_manager
## _sync_exceptions); it still shoves every other prop. The rider is carried by the client's Platform code, so nothing else changes.
const EVERY := 0.1
var world: World
var _t := 0.0
var _exc := {}          ## peer -> pids the proxy is told to ignore
var riding := {}        ## peer -> pid of the floating prop under the feet (tests read it)

func _init(w: World) -> void: world = w

## Called every physics step by MatterFloat.
func step(dt: float) -> void:
	_t += dt
	if _t < EVERY: return
	_t = 0.0
	if world.players == null: return
	var space := world.get_world_3d().direct_space_state
	for peer: int in riding.keys() + _exc.keys():   # somebody who left while standing on a raft: the entries go with him (the proxy is freed with the player)
		if not Game.players.has(peer): _let_go(peer, null)
	for peer: int in Game.players.keys():
		var p: PlayerInfo = Game.players.get(peer)
		var sp: ServerPlayer = world.players.server_player(peer)
		if p == null or sp == null or not p.alive or p.vehicle != 0: _let_go(peer, sp); continue
		var deck := _deck(space, sp, p.position)
		if deck == null: _let_go(peer, sp); continue
		riding[peer] = deck.pid
		_hold(peer, sp, world.constraints.connected_props(deck.pid))

## The floating prop right under the feet, null when the feet stand on anything else.
func _deck(space: PhysicsDirectSpaceState3D, sp: ServerPlayer, pos: Vector3) -> Prop:
	for o: Vector3 in [Vector3.ZERO, Vector3(0.28, 0, 0), Vector3(-0.28, 0, 0), Vector3(0, 0, 0.28), Vector3(0, 0, -0.28)]:
		var q := PhysicsRayQueryParameters3D.create(pos + o + Vector3.UP * 0.25, pos + o - Vector3.UP * 0.45, Layers.ALL_SOLID, [sp.proxy.get_rid()])
		var hit := space.intersect_ray(q)
		if hit.is_empty(): continue
		var pr := hit.collider as Prop
		if pr != null and not pr.freeze and pr.held_by == 0 and world.matter.water.fraction(pr)[0] as float > 0.0: return pr
		return null
	return null

func _hold(peer: int, sp: ServerPlayer, want: Array) -> void:
	var have: Array = _exc.get(peer, [])
	for pid: int in have:
		if pid in want: continue
		var o := world.props.get_prop(pid)
		if o != null: sp.proxy.remove_collision_exception_with(o)
	for pid: int in want:
		if pid in have: continue
		var o2 := world.props.get_prop(pid)
		if o2 != null: sp.proxy.add_collision_exception_with(o2)
	_exc[peer] = want

func _let_go(peer: int, sp: ServerPlayer) -> void:
	riding.erase(peer)
	if not _exc.has(peer): return
	if sp != null and is_instance_valid(sp.proxy):
		for pid: int in _exc[peer]:
			var o := world.props.get_prop(pid)
			if o != null: sp.proxy.remove_collision_exception_with(o)
	_exc.erase(peer)

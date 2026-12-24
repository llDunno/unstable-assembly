class_name Drone
extends AnimatableBody3D
## OWNER E. Server-simulated flying enemy (Kenney enemy-flying model, shown by DroneView on clients).
## It is a body on Layers.PLAYERS with meta kind = "drone", ref = drone id, in group "drones", so a hitscan
## sees it. HOW TO HURT IT (owner C): when a ray, bullet or explosion touches a collider that
## has_method("take_damage"), call collider.take_damage(amount, shooter_peer). Explosions: loop over
## get_tree().get_nodes_in_group("drones") and call take_damage(damage_at_distance, peer).
signal died(drone: Drone, by: int)
const SPEED := 4.5
const SHOOT_RANGE := 26.0
var drone_id := 0
var hp := 30.0
var max_hp := 30.0
var field: DroneField
var shot_damage := 6
var core_target := Vector3.INF      ## when set, the drone bombs this point instead of chasing players
var core_hit: Callable              ## called with no arguments when the drone hits the core
var _cool := randf_range(0.5, 1.5)
var _phase := randf() * TAU
var _strafe := 1.0
var _yaw := 0.0

func _init() -> void:
	collision_layer = Layers.PLAYERS; collision_mask = 0
	sync_to_physics = false
	var cs := CollisionShape3D.new(); var sh := SphereShape3D.new(); sh.radius = 0.7; cs.shape = sh; add_child(cs)
	set_meta("kind", "drone")
	add_to_group("drones")

func take_damage(amount: float, by := 0) -> void:
	if hp <= 0.0: return
	hp -= amount
	if hp <= 0.0: died.emit(self, by)

func yaw() -> float: return _yaw

func _physics_process(dt: float) -> void:
	if hp <= 0.0 or field == null or not Net.is_server(): return
	_phase += dt
	var goal := Vector3.INF
	var chase: PlayerInfo = null
	if core_target.is_finite():
		goal = core_target + Vector3(sin(_phase * 0.7) * 3.0, 4.5, cos(_phase * 0.7) * 3.0)
	else:
		var best := INF
		for p: PlayerInfo in Game.players.values():
			if not p.ready or not p.alive: continue
			var d := p.position.distance_to(global_position)
			if d < best: best = d; chase = p
		if chase:
			var to := chase.position + Vector3.UP * 3.0 - global_position
			var flat := Vector3(to.x, 0, to.z)
			var side := Vector3(-flat.z, 0, flat.x).normalized() * _strafe * 3.0
			goal = chase.position + Vector3.UP * (3.5 + sin(_phase) * 0.8) - flat.normalized() * minf(flat.length(), 9.0) + side
	if goal.is_finite():
		var dir := goal - global_position
		if dir.length() > 0.3: global_position += dir.normalized() * minf(SPEED * dt, dir.length())
	var look := (chase.position - global_position) if chase else (core_target - global_position if core_target.is_finite() else Vector3.ZERO)
	if Vector3(look.x, 0, look.z).length() > 0.1: _yaw = lerp_angle(_yaw, atan2(look.x, look.z), minf(1.0, dt * 6.0))
	if randf() < dt * 0.3: _strafe = -_strafe
	_cool -= dt
	if _cool > 0.0: return
	if chase and chase.position.distance_to(global_position) < SHOOT_RANGE and _clear(chase.position + Vector3.UP * 1.2):
		_cool = randf_range(1.2, 2.0)
		if field.world.combat: field.world.combat.fx("tracer", global_position, chase.position + Vector3.UP * 1.2)
		if field.world.combat: field.world.combat.damage(chase, shot_damage, null, "drone", (chase.position - global_position).normalized())
	elif core_target.is_finite() and global_position.distance_to(core_target) < 9.0:
		_cool = 2.4
		if core_hit.is_valid(): core_hit.call()

func _clear(to: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position, to, Layers.WORLD)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

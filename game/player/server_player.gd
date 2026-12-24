class_name ServerPlayer
extends RefCounted
## Server-side record of one player: the physics proxy that props collide with, a short position history for
## lag compensation, and the movement validator (PLAN.md section 4).
const HISTORY_SECONDS := 0.6
const MAX_STEP := 3.0
## Longest pause between two states that is credited in full (seconds): a lag spike or a stalled PC must not pull a walking player back.
const MAX_GAP := 3.0
const FALL_MAX := 60.0
const RISE_SPEED := 26.0          ## m/s, generous: legitimate upward speed is a jump or a bounce pad
const MIN_RISE_DT := 0.04         ## s, a burst of states after a stall must not look like a climb of 500 m/s
const GROUND_RISE := 1.8          ## highest legitimate rise above the last ground contact (jump apex 1.3)
const PROXY_SPEED := 14.0         ## cap on how fast the proxy may shove props

var peer := 0
var proxy: AnimatableBody3D
var shape: CapsuleShape3D
var height := PMsg.STAND_H
var radius := PMsg.RADIUS
var crouch := false
var grounded := false
var sprint := false
var held := 0
var extra := 0                    ## client-reported animation bits (PMsg.EXTRA_MASK): swim, surf, emote
var vel := Vector3.ZERO
var last_t := 0.0
var budget := 4.0
var bonus := 0.0                  ## extra distance allowance from knockback
var boost_rise := 0.0             ## extra rise allowance after a bounce pad or knockback
var boost_until := 0.0
var ground_y := 0.0
var air_peak := 0.0
var corr_id := 0
var frozen := false
var respawn_at := -1.0
var seen_vehicle := 0
var history: Array = []           ## [time, position, height, radius]
var fire_ready := 0.0
var on_ground := false            ## set by validate(): grounded flag confirmed by a support ray
var on_bounce := false
var climb_ok := false             ## validate() confirmed a ladder, a rope or a wall for the climbing flag
var ride_vel := Vector3.ZERO       ## velocity of the prop under the feet at the last grounded check (a truck bed, a lift)
var ride_until := 0.0
var climbing := false            ## the client says it is on a ladder, a rope or a ledge (PMsg.F_CLIMB)
var crouch_grace := 0.0           ## seconds the standing allowance below still holds after the last state that was not crouched (a body that crouches in the air sheds its speed over a few frames)
var stand_allowed := 0.0
var hop_air := 0.0                ## seconds the hop allowance (Hop.MAX) still lasts: refilled by every state that says the body is in the air, only while the host rule is on
var swimming := false             ## chest or shoulders in water, for the snapshot flag

func _init(p: int, world: World) -> void:
	peer = p
	proxy = AnimatableBody3D.new()
	proxy.name = "Proxy%d" % p
	proxy.collision_layer = Layers.PLAYERS; proxy.collision_mask = 0
	proxy.set_meta("kind", "player"); proxy.set_meta("ref", p)
	shape = CapsuleShape3D.new()
	var cs := CollisionShape3D.new(); cs.shape = shape; proxy.add_child(cs)
	set_size(PMsg.STAND_H, PMsg.RADIUS)
	world.players.add_child(proxy)

func set_size(h: float, r: float) -> void:
	height = h; radius = r
	shape.radius = r; shape.height = maxf(h, r * 2.0 + 0.01)
	(proxy.get_child(0) as CollisionShape3D).position.y = h * 0.5

func free_proxy() -> void:
	if is_instance_valid(proxy): proxy.queue_free()

func set_proxy_enabled(on: bool) -> void:
	proxy.collision_layer = Layers.PLAYERS if on else 0

## In a vehicle the proxy sits inside the seat: props (the car included) must not collide with it or they are thrown away.
func set_seated(on: bool) -> void:
	if proxy.collision_layer != 0: proxy.collision_layer = Layers.SEATED if on else Layers.PLAYERS

func reset_motion(pos: Vector3) -> void:
	vel = Vector3.ZERO; ground_y = pos.y; air_peak = pos.y; budget = 6.0; bonus = 0.0
	boost_rise = 0.0; boost_until = 0.0; history.clear(); last_t = Time.get_ticks_msec() / 1000.0
	proxy.global_position = pos

func record(pos: Vector3) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	history.append([t, pos, height, radius])
	while history.size() > 2 and t - history[0][0] > HISTORY_SECONDS: history.pop_front()

## Position and size `back` seconds ago: [pos, height, radius].
func at(back: float, now_pos: Vector3) -> Array:
	var t := Time.get_ticks_msec() / 1000.0 - back
	if history.is_empty() or t >= history[history.size() - 1][0]: return [now_pos, height, radius]
	for i in range(history.size() - 1, 0, -1):
		var b: Array = history[i]; var a: Array = history[i - 1]
		if a[0] <= t:
			var k := clampf((t - a[0]) / maxf(b[0] - a[0], 0.0001), 0.0, 1.0)
			return [(a[1] as Vector3).lerp(b[1], k), b[2], b[3]]
	return [history[0][1], history[0][2], history[0][3]]

func chase_proxy(target: Vector3, dt: float) -> void:
	var cur := proxy.global_position
	if cur.distance_to(target) > 4.0: proxy.global_position = target
	else: proxy.global_position = cur.move_toward(target, PROXY_SPEED * dt)

## Allow extra movement after knockback `v`.
func add_boost(v: Vector3) -> void:
	bonus += Vector2(v.x, v.z).length() * 1.5 + 1.0
	boost_rise = maxf(boost_rise, maxf(v.y, 0.0) * maxf(v.y, 0.0) / (2.0 * PMsg.GRAVITY) + 0.5)
	boost_until = Time.get_ticks_msec() / 1000.0 + 0.5

## Returns "" when the new state is plausible, else the reason. Commits budgets only when it passes.
func validate(world: World, p: PlayerInfo, pos: Vector3, st_grounded: bool, st_crouch: bool, st_sprint: bool, dt: float) -> String:
	var sz := world.voxels.size
	if not pos.is_finite() or pos.x < -8.0 or pos.x > sz.x + 8.0 or pos.z < -8.0 or pos.z > sz.z + 8.0 or pos.y < -64.0 or pos.y > sz.y + 72.0:
		return "out of bounds"
	hop_air = Hop.AIR_GRACE if not st_grounded else maxf(hop_air - dt, 0.0)   # the hop allowance needs a jump in the last moments: speed on the ground alone gets none of it
	var d := pos - p.position
	var allowed := 30.0 if p.noclip else (PMsg.SPRINT if st_sprint and not st_crouch else (3.0 if st_crouch else PMsg.WALK)) * PMsg.speed_scale + (Hop.MAX if PMsg.hop_on and not st_crouch and hop_air > 0.0 else 0.0)
	if not st_crouch: crouch_grace = Hop.CROUCH_GRACE; stand_allowed = allowed
	else:
		crouch_grace = maxf(crouch_grace - dt, 0.0)
		if crouch_grace > 0.0 and not p.noclip: allowed = maxf(allowed, stand_allowed)
	var ride := Vector2(ride_vel.x, ride_vel.z).length() if Time.get_ticks_msec() / 1000.0 < ride_until else 0.0   # the ground moves too
	var gain := (allowed * 1.25 + ride * 1.3) * dt
	if Vector2(d.x, d.z).length() > MAX_STEP + bonus + gain or absf(d.y) > MAX_STEP + bonus + FALL_MAX * dt: return "step %.1f m" % d.length()
	var cap := (allowed * 1.25 + ride * 0.5) * (1.5 + dt) + 1.5   # 1.5 s in reserve: after a stall of the server the waiting states arrive in one burst
	var nb := minf(budget + gain, cap)
	var hd := Vector2(d.x, d.z).length()
	var nbonus := bonus
	nb -= hd
	if nb < 0.0:
		var take := minf(-nb, nbonus); nb += take; nbonus -= take
	if nb < -0.01: return "speed %.1f m/s" % (hd / dt)
	if frozen and hd > 0.2: return "frozen"
	var bounce_id := Registry.block_id("bounce")
	climb_ok = false
	var ng := ground_y; var nr := boost_rise; var nu := boost_until
	var sup := false; var bnc := false
	if p.noclip: ng = pos.y; nr = 0.0   # flying: the height budget starts where flying ends
	else:
		var now := Time.get_ticks_msec() / 1000.0
		# two states that reach the server in one frame have a dt near zero but a whole interval between them: never judge the rise by less than MIN_RISE_DT, and
		# let the moments after a boost (leaving flight, a knockback) rise as high as the boost carries it
		if d.y > RISE_SPEED * maxf(dt, MIN_RISE_DT) + 0.35 + (boost_rise if now < boost_until else 0.0): return "fly: rose %.2f m in %.3f s" % [d.y, dt]
		if st_grounded and _supported(world, pos):
			sup = true; ng = pos.y
			if now > nu: nr = 0.0
			if bounce_id != 0 and world.voxels.get_block(Vector3i(floori(pos.x), floori(pos.y - 0.1), floori(pos.z))) == bounce_id:
				bnc = true; nr = 10.0; nu = now + 0.5
		if not sup and d.y <= 0.0:   # a body that is falling to a floor within a step of it has touched the ground as far as the height budget goes: the state of the landing itself may be lost, or never sent (a landing and the next jump are a frame apart)
			var fy := _floor_y(world, pos)
			if fy > -1.0e8 and fy > ng: ng = fy
		if not sup and Swim.chest_wet(world, pos, height):   # swimmers rise and sink freely, and may hop out of the water
			ng = pos.y; nr = maxf(nr, Swim.HOP_RISE); nu = now + 0.8
		climb_ok = climbing and Climb.assist(world, pos, height)
		if climb_ok:   # ladders, ropes and ledges: the rise is as long as the climb, and nothing falls
			ng = pos.y; nr = maxf(nr, Climb.MANTLE_MAX); nu = now + 0.8
		if pos.y - ng > GROUND_RISE + PMsg.extra_rise() + nr: return "fly: %.2f m above the ground contact (allowed %.2f, climbing %s)" % [pos.y - ng, GROUND_RISE + PMsg.extra_rise() + nr, str(climb_ok)]
		for y: float in ([0.3, 0.9, 1.5] if height > 1.5 else [0.3, 0.9]):
			if world.voxels.is_solid(Vector3i(floori(pos.x), floori(pos.y + y), floori(pos.z))): return "inside block"
	budget = nb; bonus = nbonus; ground_y = ng; boost_rise = nr; boost_until = nu; on_ground = sup; on_bounce = bnc
	return ""

## Height of the solid under the feet (within a step), or -1e9.
func _floor_y(world: World, pos: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.25, pos - Vector3.UP * 0.3, Layers.ALL_SOLID, [proxy.get_rid()])
	var hit := world.get_world_3d().direct_space_state.intersect_ray(q)
	return -1.0e9 if hit.is_empty() else float((hit.position as Vector3).y)

func _supported(world: World, pos: Vector3) -> bool:
	var ss := world.get_world_3d().direct_space_state
	for o in [Vector3.ZERO, Vector3(0.28, 0, 0), Vector3(-0.28, 0, 0), Vector3(0, 0, 0.28), Vector3(0, 0, -0.28)]:
		var q := PhysicsRayQueryParameters3D.create(pos + o + Vector3.UP * 0.25, pos + o - Vector3.UP * 0.3, Layers.ALL_SOLID, [proxy.get_rid()])
		var hit := ss.intersect_ray(q)
		if hit.is_empty(): continue
		var ground: Object = hit.collider
		if ground is Prop and not (ground as Prop).freeze:
			ride_vel = (ground as Prop).linear_velocity; ride_until = Time.get_ticks_msec() / 1000.0 + 1.0   # the speed carries on for a second after a jump
		return true
	return false

func aabb(pos: Vector3) -> AABB:
	return AABB(pos - Vector3(radius, 0, radius), Vector3(radius * 2.0, height, radius * 2.0))

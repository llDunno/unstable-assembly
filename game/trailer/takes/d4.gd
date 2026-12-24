extends TrailerShot
## D4 (3 s): Town, Barricade, variant "Rolling Fortress". The Beacon rides on a flatbed truck that drives down the street while a wave is on; two defenders on the
## bed hold the line with blasters behind a low barricade of boxes (props on the deck, welded to it by the game) and the zombies run after the truck and climb at
## the tailgate. The camera runs ahead of the truck at bumper height, then rises over the cab to look down the bed at the crowd. The mode, the truck and the
## zombies are the game's own (eight more runners are added behind the truck); the guards' shots are staged: a tracer and damage on the nearest zombie.
const SHOTS := [0.05, 0.4, 0.8, 1.15, 1.55, 1.9, 2.3, 2.65]
var mode: Node
var truck: V4Truck
var guards: Array[TrailerPuppet] = []
var _local := [Vector3(-0.9, 0.0, -2.7), Vector3(0.95, 0.0, -2.2)]
var _fired := 0

func setup() -> void:
	mode = rig.w.mode
	rig.park_local(Vector3(10, 16, 10))
	rig.sun(42.0, 245.0)
	mode.tune.set_key("setup_s", 3)
	var n := 0
	while mode.sub != "wave" and n < 2000: await rig.wait(0.2); n += 1
	truck = mode.truck
	guards.append(rig.puppet(1, _deck(0), PI * 0.5, 7)); guards.append(rig.puppet(2, _deck(1), PI * 0.5, 0))
	guards[0].hold("repeater"); guards[1].hold("blaster")
	for g in guards: g.face(truck.prop.global_position + Vector3(-30.0, 1.0, 0.0))
	# the low barricade: boxes across the bed behind the guards, the game welds what stands on the deck
	var xf := truck.prop.global_transform
	for i in 4:
		rig.w.props.spawn("proto_box_a", Transform3D(xf.basis, xf * Vector3(-1.5 + i * 1.0, -0.4, -3.9)), 1, true)
	for i in 3:
		rig.w.props.spawn("proto_box_a", Transform3D(xf.basis, xf * Vector3(-1.0 + i * 1.0, 0.1, -3.9)), 1, true)
	await rig.wait(1.0)
	var tp := truck.prop.global_position
	for i in 15:
		var p := Vector3(tp.x - 3.5 - float(i) * 0.95, 0.0, tp.z + (float(i % 5) - 2.0) * 1.2)
		p.y = rig.w.map.surface_y(p.x, p.z)
		rig.w.npcs.spawn("runner" if i % 5 != 0 else "walker", p, {"target": "players"})
	await rig.wait(2.0)
	print("[d4] truck at ", truck.prop.global_position, " speed ", truck.speed, " npcs ", rig.w.npcs.count())

func _deck(i: int) -> Vector3:
	var q := truck.prop.global_transform
	var w: Vector3 = q * (_local[i] as Vector3)
	w.y = truck.prop.global_position.y - V4Truck.CENTER_Y + V4Truck.DECK_TOP
	return w

func _zombies_behind() -> Array:
	var tp := truck.prop.global_position
	var out := []
	for n in rig.w.npcs._list:
		if is_instance_valid(n) and n.alive and n.pos.x < tp.x + 1.0 and n.pos.distance_to(tp) < 26.0: out.append(n)
	out.sort_custom(func(a, b) -> bool: return a.pos.distance_squared_to(tp) < b.pos.distance_squared_to(tp))
	return out

func camera() -> void:
	var f := func(t: float) -> float: return CamPath.shape((t + 0.5) / 4.0, CamPath.SMOOTH)
	cam = rig.path().pos_fn(func(_u: float, t: float) -> Vector3:
		var k: float = f.call(t)
		return truck.prop.global_position + Vector3(lerpf(7.5, -2.6, k), lerpf(0.5, 3.4, k), lerpf(5.2, 5.8, k))
	).look_at(func() -> Vector3:
		var k: float = f.call(rig.t)
		return truck.prop.global_position + Vector3(lerpf(-0.5, -4.0, k), lerpf(1.0, 1.0, k), lerpf(0.0, -0.6, k))
	).lens(60.0, 56.0)

func frame(t: float, _dt: float) -> void:
	if truck == null: return
	for i in guards.size():
		var g: TrailerPuppet = guards[i]
		var d := _deck(i)
		g.position = d; g.pos = d; g.yaw = PI * 0.5; g.info.health = 9999
	mode.beacon_hp = mode.beacon_max
	if not rig.recording: return
	while _fired < SHOTS.size() and t >= float(SHOTS[_fired]):
		var g: TrailerPuppet = guards[_fired % 2]
		var zs := _zombies_behind()
		if not zs.is_empty():
			var z = zs[mini(_fired % 3, zs.size() - 1)]
			var muzzle := g.eye() + Vector3(-0.7, -0.35, 0.15)
			Fx.tracer(rig.w, muzzle, (z.pos as Vector3) + Vector3(0, 1.0, 0))
			g.avatar.shoot()
			(z as Npc).take_damage(22.0, g.info.id)
		_fired += 1

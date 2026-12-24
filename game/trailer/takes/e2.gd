extends TrailerShot
## E2 (1.5 s): Town. Explosive barrels stand in a row along the brick house south of the main street (the Plaza road). A player at the near end shoots the far
## one; the game explodes it (damage on a barrel = the real blast: it breaks the bricks, throws props and blocks), and the rest of the row follows a fifth of a second
## apart, marching to the lens. The staged part is the timing of the follow-up bangs (each is a real barrel taking lethal damage on its own beat) and the shot.
const G := 16
const BARREL := "proto_barrel_c"
const XS := [83.0, 80.6, 78.2, 75.8, 73.4]
const ZB := 41.15
const BEAT := 0.2
var shooter: TrailerPuppet
var barrels: Array[Prop] = []
var _fired := 0
var _alive_prev := 99

func setup() -> void:
	rig.park_local(Vector3(60, 16, 110))
	rig.sun(38.0, 212.0)
	for x: float in XS:
		barrels.append(rig.w.props.spawn(BARREL, Transform3D(Basis(Vector3.UP, x * 1.7), Vector3(x, G + 0.45, ZB)), 0, false))
	# a second barrel on the last one makes the final blast the biggest, as the storyboard asks
	barrels.append(rig.w.props.spawn(BARREL, Transform3D(Basis(Vector3.UP, 0.3), Vector3(73.5, G + 1.35, ZB)), 0, false))
	shooter = rig.puppet(1, Vector3(71.4, G, 34.6), -PI * 0.5, 7)
	shooter.hold("blaster")
	shooter.face(Vector3(83.0, G + 1.0, ZB))
	await rig.wait(1.5)
	print("[e2] barrels ", barrels.size(), " alive ", _alive())

func _alive() -> int:
	var n := 0
	for b in barrels: if is_instance_valid(b) and b.is_inside_tree() and not b.broken: n += 1
	return n

func camera() -> void:
	cam = rig.path().dolly(Vector3(65.2, 17.2, 32.6), Vector3(66.6, 17.3, 33.4)).look_path(Vector3(78.5, 18.2, 41.5), Vector3(77.5, 18.2, 41.5)).lens(66.0, 62.0)
	rig.dof(60.0, 50.0, 0.04)

func frame(t: float, _dt: float) -> void:
	if not rig.recording: return
	while _fired < 5 and t >= BEAT * float(_fired):
		var target := barrels[_fired]
		if _fired == 0:
			var from := shooter.eye() + Vector3(-0.5, -0.2, 0.0)
			Fx.tracer(rig.w, from, target.global_position)
			shooter.avatar.shoot()
		if is_instance_valid(target): rig.w.props.damage(target, 400.0, shooter.info.id, "bullet")
		if _fired == 4 and barrels.size() > 5 and is_instance_valid(barrels[5]): rig.w.props.damage(barrels[5], 400.0, shooter.info.id, "bullet")
		_fired += 1
	var a := _alive()
	if a != _alive_prev: print("[e2] t %.2f alive %d" % [t, a]); _alive_prev = a

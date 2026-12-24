extends Node
## Headlights and brake lights (DEPTH 250): the driver switches the lights, nobody else can, they go out when the car is left alone,
## brake lights follow the driver, the client draws two lamps and a pooled spotlight pair.
## ./gd run -- --host --map=void --port=32904 --no-ui --no-save --test=res://tests/g1_lights.gd
const T := preload("res://tests/b_util.gd")
const U := preload("res://tests/u_util.gd")
var w: World
var me: PlayerInfo

func wait(s: float) -> void:
	for i in maxi(1, roundi(s * 60.0)): await get_tree().physics_frame

func _ready() -> void:
	get_tree().create_timer(50.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "g1_lights"))
	await get_tree().process_frame
	w = Game.world
	T.add_floor(w)
	me = T.player(1, Vector3(0, 0.05, 0))
	var hl := w.ping.headlights
	hl.idle_off = 1.5
	T.ok(InputMap.has_action("headlights") and ExtraInput.KEYS.headlights == KEY_U, "the action exists on U")
	var l := Headlights.lamps("vehicle_car_sedan")
	var size := Registry.prop_size("vehicle_car_sedan")
	T.ok(l.head.size() == 2 and l.tail.size() == 2 and absf(l.head[0].z - size.z * 0.5) < 0.05 and absf(l.tail[0].z + size.z * 0.5) < 0.05, "two lamps at the front and two at the back")
	T.ok(Headlights.lamps("vehicle_motorcycle").head.size() == 1, "a motorcycle has one headlamp")
	var car := U.prop(w, "vehicle_car_sedan", Vector3(0, 1.3, -4), PI, true)
	await wait(0.3)
	hl.request(true)
	await wait(0.1)
	T.ok(not hl.is_on(car.pid), "on foot nobody switches a car's lights")
	U.aim_at(w, me, Vector3(-2.2, 0.05, -4), car.global_position + Vector3(-0.67, 0.2, -0.2))
	U.press_e(w, me)
	T.ok(w.vehicles.driver_of(car) == 1, "the driver sits")
	var p2 := U.fake(w, 3040, Vector3(2.5, 0.05, -4))
	U.aim_at(w, p2, Vector3(2.5, 0.05, -4), car.global_position + Vector3(0.67, 0.2, -0.2))
	U.press_e(w, p2)
	T.ok(p2.vehicle == car.pid, "a passenger gets in")
	hl._sv_set(3040, [true])
	T.ok(not hl.is_on(car.pid), "the passenger cannot switch the lights")
	hl.request(true)
	await wait(0.3)
	T.ok(hl.is_on(car.pid), "the driver can")
	var view: HeadlightView = w.ping.client.headlights
	await wait(0.5)
	var rig: HeadlightView.Rig = view._rigs.get(car.pid)
	T.ok(rig != null and rig.heads.size() == 2 and rig.tails.size() == 2, "the client built two headlamps and two tail lamps")
	var lit := 0
	for s: SpotLight3D in view._spots: if s.visible: lit += 1
	T.ok(lit == 2, "and two pooled spotlights shine (%d)" % lit)
	T.ok(rig.heads[0].material_override.emission_enabled, "the lamps glow")
	T.ok(view.is_braking(car.pid), "a car standing with its driver shows brake lights")
	hl.request(false)
	await wait(0.3)
	T.ok(not hl.is_on(car.pid), "the driver switches them off again")
	hl.request(true)
	await wait(0.3)
	w.vehicles.exit(p2)
	w.vehicles.exit(me)
	await wait(2.4)
	T.ok(not hl.is_on(car.pid), "left alone the lights go out by themselves")
	await wait(0.5)
	T.ok(not view.is_braking(car.pid), "and nobody holds the brake")
	U.drop_fake(w, 3040)
	T.finish(get_tree(), "g1_lights")

extends Node
## Taps and hydrants (docs/DEPTH.md 229): E turns a sink on, its stream washes a dirty plate under it and wets what it hits; a hit
## opens a hydrant, its jet lifts a barrel and shuts itself off after `secs`; the host rule water off stops them.
## ./gd run -- --host --map=void --port=32530 --no-ui --no-save --test=res://tests/p1_taps.gd
const T := preload("res://tests/b_util.gd")
var w: World
var m: PropMatter

func _ready() -> void:
	get_tree().create_timer(50.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "p1_taps"))
	await get_tree().process_frame
	w = Game.world; m = w.matter
	T.add_floor(w)
	T.player(1, Vector3(40, 5, 40))
	await _sink()
	await _hydrant()
	await _rule()
	T.finish(get_tree(), "p1_taps")

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _sink() -> void:
	var sink := w.props.spawn("kitchen_kitchencounter_sink", Transform3D(Basis(), Vector3(0, 0.54, 0)), 1, true)
	var f: Dictionary = PropState.fixture(sink.def_id)
	T.ok(f.kind == "tap" and PropMatter.usable(sink.def_id), "a sink is a tap fixture and E can use it")
	var nz := MatterTaps.nozzle(sink, f)
	var plate := w.props.spawn("kitchen_plate_dirty", Transform3D(Basis(), (nz[0] as Vector3) + Vector3(0, 0.05, 0)), 1, true)
	var bowl := w.props.spawn("kitchen_bowl_dirty", Transform3D(Basis(), Vector3(8, 0.2, 8)), 1, true)
	await wait(0.3)
	T.ok(plate.def_id == "kitchen_plate_dirty", "the plate is dirty")
	m.set_lit(sink, true)
	T.ok(m.is_lit(sink), "the tap runs")
	await wait(1.0)
	T.ok(w.props.get_prop(plate.pid).def_id == "kitchen_plate" and m.is_wet(w.props.get_prop(plate.pid)), "its stream washed the plate clean and left it wet")
	T.ok(w.props.get_prop(bowl.pid).def_id == "kitchen_bowl_dirty", "a bowl away from the stream stays dirty")
	m.set_lit(sink, false)
	T.ok(not m.is_lit(sink), "and it turns off")

func _hydrant() -> void:
	var h := w.props.spawn("city_firehydrant", Transform3D(Basis(), Vector3(20, 0.56, 0)), 1, true)
	var barrel := w.props.spawn("proto_barrel_a", Transform3D(Basis(), Vector3(20.1, 1.6, 0.05)), 1, false)
	var crate := w.props.spawn("proto_box_a", Transform3D(Basis(), Vector3(30, 0.5, 0)), 1, false)
	await wait(0.5)
	var rest := barrel.global_position.y
	T.ok(not m.is_lit(h), "the hydrant is shut")
	m.on_damage(h, 3.0, 1, "")
	T.ok(not m.is_lit(h), "a tap on it does not open it")
	PropState._fixtures["city_firehydrant"].secs = 2.0   # a test does not wait 20 s
	m.on_damage(h, 30.0, 1, "")
	T.ok(m.is_lit(h), "a hit of 30 opens the hydrant")
	var top := rest
	for i in 90:
		await get_tree().physics_frame
		top = maxf(top, barrel.global_position.y)
	T.ok(top > rest + 1.0, "the jet lifts the barrel (%.2f to %.2f m)" % [rest, top])
	T.ok(crate.global_position.y < 1.0, "a crate away from the jet stays on the floor")
	await wait(1.5)
	T.ok(not m.is_lit(h), "after its time the hydrant shuts itself off")

func _rule() -> void:
	var sink := w.props.spawn("kitchen_kitchentable_sink", Transform3D(Basis(), Vector3(0, 0.54, 20)), 1, true)
	m.set_lit(sink, true)
	T.ok(m.is_lit(sink), "a second sink runs")
	Config.set_rule("water", "off")
	await wait(0.6)
	T.ok(not m.is_lit(sink), "the host rule water off stops it")
	Config.set_rule("water", "on")

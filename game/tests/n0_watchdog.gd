extends Node
## Integration (N0): the tick watchdog knows the factory and falling debris. Step times are injected like in p3_watchdog; the load of the factory and of the debris is
## injected as the milliseconds the watchdog would have measured. Nothing is deleted, the factory keeps its items, everything is given back when the server is calm.
## ./gd run -- --host --map=void --port=32881 --no-ui --no-save --test=res://tests/n0_watchdog.gd
const T := preload("res://tests/b_util.gd")
var w: World
var dog: TickWatchdog
var reports: Array = []

func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func() -> void: T.ok(false, "timeout"); T.finish(get_tree(), "n0_watchdog"))
	await get_tree().process_frame
	w = Game.world; dog = w.watchdog
	T.add_floor(w)
	dog.manual_ms = 6.0
	dog.reported.connect(func(kind: String, text: String, owner: int) -> void: reports.append([kind, text, owner]))
	await _factory()
	await _debris()
	T.finish(get_tree(), "n0_watchdog")

func _calm() -> void:
	reports.clear(); dog.release_all(); dog._last_step = -99.0; dog._chip_ms.clear(); dog._sim_ms = 0.0; dog._fac_ms = 0.0; dog._deb_ms = 0.0
	w.sim.load_now = {"row": [0, 0, 0, 0, 0, 0, 0]}

func _factory() -> void:
	_calm()
	var fm := w.factory
	var p := fm._place("f_bin", Vector3i(30, 1, 30), 0.0, 1)
	var bin := fm.machine_of_pid(p.pid)
	bin.outbuf["coal"] = 50
	dog.manual_ms = 40.0; dog._fac_ms = 20.0
	dog.advance(4.0, 40.0)
	T.ok(reports.size() == 1 and dog.calm.has("factory") and str(reports[0][1]).contains("The factory"), "the factory is named: %s" % [str(reports[0][1]).substr(0, 90) if not reports.is_empty() else "no report"])
	dog.advance(6.5, 40.0)
	T.ok(is_equal_approx(fm.throttle, 0.5) and not fm.paused, "step two runs it every second step (%.2f)" % fm.throttle)
	dog.advance(6.5, 40.0)
	T.ok(is_equal_approx(fm.throttle, 0.2), "step three every fifth")
	dog.advance(6.5, 40.0)
	T.ok(fm.paused, "step four holds it")
	var before := fm.clock
	await get_tree().create_timer(0.3).timeout
	T.ok(is_equal_approx(fm.clock, before) and int(bin.outbuf.get("coal", 0)) == 50, "a held factory stands still and keeps its items (%d coal)" % int(bin.outbuf.get("coal", 0)))
	dog.manual_ms = 6.0; dog._fac_ms = 0.0
	dog.advance(80.0, 6.0)
	T.ok(not fm.paused and is_equal_approx(fm.throttle, 1.0) and dog.calm.is_empty(), "and calm gives it back")
	T.ok(w.props.get_prop(p.pid) != null, "the machine is still there")

func _debris() -> void:
	_calm()
	var d := w.debris
	dog.manual_ms = 40.0; dog._deb_ms = 15.0
	dog.advance(4.0, 40.0)
	T.ok(reports.size() == 1 and dog.calm.has("debris") and str(reports[0][1]).contains("falling debris"), "debris is named: %s" % [str(reports[0][1]).substr(0, 90) if not reports.is_empty() else "no report"])
	dog.advance(6.5, 40.0)
	T.ok(is_equal_approx(d.throttle, 0.5), "step two halves the searches (%.2f)" % d.throttle)
	dog.advance(13.0, 40.0)
	T.ok(d.paused, "step four holds new searches")
	# a hanging cut made while held waits and is searched when released
	var v := w.voxels
	for x in 4: for z in 4: for y in 3: v.set_block(Vector3i(90 + x, 20 + y, 90 + z), Registry.block_id("stone"))
	d.step(0.1)
	T.ok(d.bodies.is_empty(), "nothing falls while held")
	dog.manual_ms = 6.0; dog._deb_ms = 0.0
	dog.advance(80.0, 6.0)
	T.ok(not d.paused and is_equal_approx(d.throttle, 1.0) and dog.calm.is_empty(), "and calm gives it back")

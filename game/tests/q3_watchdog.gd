extends Node
## Q3: the watchdog must not blame a start-up spike (or a few hitches) and must never hold the Rolling Fortress truck.
## ./gd run -- --host --map=flatgrass --mode=barricade --barricade_variant=1 --port=33855 --no-ui --no-save --test=res://tests/q3_watchdog.gd
const T := preload("res://tests/b_util.gd")
var w: World
var dog
var reports: Array = []
var hitch_in := -1.0     ## clock value from which the next hitch happens
var hitches := 0
var hitch_ms := 450

func _ready() -> void:
	get_tree().create_timer(80.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "q3_watchdog"))
	_run.call_deferred()

func _physics_process(_dt: float) -> void:
	if dog == null or hitch_in < 0.0 or dog.clock < hitch_in: return
	OS.delay_msec(hitch_ms); hitches += 1
	hitch_in = dog.clock + 1.1      # the next one in the next second

func _run() -> void:
	await get_tree().create_timer(0.5).timeout
	w = Game.world; dog = w.watchdog
	dog.reported.connect(func(kind: String, text: String, owner: int) -> void: reports.append([kind, text, owner]))
	var truck: Prop = w.mode.truck.prop
	if Config.args.has("hitch_only"):   # also runs on the old watchdog: four real hitches in four seconds
		dog.clock = 15.0
		await get_tree().create_timer(2.0).timeout
		hitch_in = dog.clock + 0.2
		await get_tree().create_timer(5.0).timeout
		hitch_in = -1.0
		T.ok(hitches >= 3, "%d real hitches of %d ms" % [hitches, hitch_ms])
		T.ok(reports.is_empty() and dog.calm.is_empty(), "no report and nothing eased for them (p90 %.1f ms, slow_for %.1f; reports %s)" % [dog.p90, dog._slow_for, str(reports.map(func(r): return str(r[1]).substr(0, 120)))])
		T.finish(get_tree(), "q3_watchdog"); return
	T.ok(truck != null and truck.has_meta("keep_awake"), "the truck prop is marked keep_awake")
	# 1. the warm-up: a huge step time during the first seconds is ignored
	dog.clock = 0.0; dog._warm = false; dog._ring.clear(); dog.manual_ms = 499.0
	await get_tree().create_timer(4.0).timeout
	T.ok(reports.is_empty() and dog.calm.is_empty() and dog.p90 < 1.0, "499 ms steps during the warm-up: no report, nothing eased, nothing measured (p90 %.1f, clock %.1f)" % [dog.p90, dog.clock])
	# 2. the same numbers after the warm-up are a real, sustained slowness (positive control) and still never touch the truck
	dog.clock = dog.WARMUP + 0.1
	await get_tree().create_timer(2.0).timeout
	T.ok(dog._warm, "the warm-up ended")
	dog.manual_ms = 40.0
	for i in 3: w.props.spawn(Registry.prop_ids[0], Transform3D(Basis.IDENTITY, Vector3(10 + i * 2, 400.0, 10)), 0, false)   # something loose that can be blamed (falls for a long time)
	await get_tree().create_timer(5.5).timeout
	T.ok(not reports.is_empty(), "40 ms steps for five seconds after the warm-up are reported (positive control; p90 %.1f slow_for %.1f smooth_for %.1f clock %.1f)" % [dog.p90, dog._slow_for, dog._smooth_for, dog.clock])
	T.ok(not reports.is_empty() and not str(reports[0][1]).contains("machine of"), "and the report does not blame the truck's machine: %s" % [str(reports[0][1]).substr(0, 140) if not reports.is_empty() else "none"])
	dog.advance(30.0, 40.0)
	T.ok(not truck.freeze and not truck.sleeping and not truck.can_sleep, "the truck was never frozen or slept by the watchdog (freeze %s sleeping %s)" % [truck.freeze, truck.sleeping])
	for k: String in dog.calm: T.ok(not dog.calm[k].pids.has(truck.pid), "no step holds the truck (%s)" % k)
	dog.release_all(); dog.manual_ms = -1.0; dog._ring.clear(); reports.clear()
	await get_tree().create_timer(1.0).timeout
	# 3. real hitches (the thread is blocked for 450 ms) in four consecutive seconds are not a slow server
	hitch_in = dog.clock + 0.2
	var t0: float = dog.clock
	await get_tree().create_timer(7.0).timeout
	hitch_in = -1.0
	T.ok(hitches >= 4, "%d real hitches of %d ms in %.1f s of game time" % [hitches, hitch_ms, dog.clock - t0])
	T.ok(reports.is_empty() and dog.calm.is_empty(), "no report and nothing eased for them (p90 %.1f ms)" % dog.p90)
	T.finish(get_tree(), "q3_watchdog")

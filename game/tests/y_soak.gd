extends Node
## Soak: Deadlands at night with 4 moving fake players and 60 hunting zombies for 20 seconds; reports npc and frame cost.
## ./gd run -- --server --port=26440 --no-save --map=wasteland --mode=deadlands --rule-scale=0.5 --test=res://tests/y_soak.gd
var world: World
var ps: Array[PlayerInfo] = []
var ticks := PackedFloat32Array()
var t := 0.0

func _ready() -> void:
	get_tree().create_timer(58.0).timeout.connect(func(): print("[y_soak] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _run() -> void:
	while Game.world == null or Game.world.mode == null: await get_tree().process_frame
	world = Game.world
	for i in 4:
		var p := PlayerInfo.new(); p.id = 5001 + i; p.name = "S%d" % i; p.uid = "s%d" % i
		Game.players[p.id] = p; Game._enter(p); ps.append(p)
	while world.mode.phase != GameMode.Phase.PLAY: await get_tree().process_frame
	var m = world.mode
	m.clock = 722.0
	await get_tree().create_timer(0.3).timeout
	var spawned := 0
	var pts: Array = world.map.points("zombies")
	for i in int(Config.args.get("npcs", 60)):
		var z := world.npcs.spawn(["walker", "runner", "crawler", "brute", "climber"][i % 5], pts[i % pts.size()] + Vector3(0, 0.2, 0), {"breaks": true})
		if z != null: spawned += 1
	print("[y_soak] spawned ", spawned, " zombies, total ", world.npcs.count())
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < 20000:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		for i in ps.size():
			var a := t * 0.3 + i * 1.6
			var base := Vector3(64 + cos(a) * 20.0, 21, 64 + sin(a) * 20.0)
			ps[i].position = base
			m.clock = 722.0 + fmod(t, 100.0)        # stay at night
		ticks.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	var t0 := Time.get_ticks_usec()
	for i in 200: m.tick(1.0 / 60.0)
	print("[y_soak] the mode's own tick costs %.0f us" % ((Time.get_ticks_usec() - t0) / 200.0))
	ticks.sort()
	var perf: Array = world.npcs.perf()
	var p95 := ticks[int(ticks.size() * 0.95)]
	print("[y_soak] physics frame p50 %.2f ms p95 %.2f ms max %.2f ms; npc sim us p50 %d p95 %d max %d; npcs %d" % [ticks[ticks.size() / 2], p95, ticks[-1], perf[0], perf[1], perf[2], world.npcs.count()])
	var ok: bool = int(perf[1]) < 8000 and world.npcs.count() >= int(Config.args.get("npcs", 60)) - 5
	print("[y_soak] ", "PASS" if ok else "FAIL")
	get_tree().quit(0 if ok else 1)

extends Node
## Picture: the new human undead (all five kinds) in view on the Frontier. Run through ./gd shot, from the work folder:
##   ./gd shot 200 -- --host --port=33541 --no-save --map=frontier --mode=deadlands --world-size=1024x128x1024 --world-dir=<abs dir> --seed=4242 --rule-scale=0.5 --test=res://tests/gaps_zombies_shot.gd
## Saves shot_gaps_zombies_a.png and _b.png into the work folder.
var w: World
var mode

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../shot_gaps_zombies_%s.png" % n)
	print("[gz] saved ", n)

func _hud(on: bool) -> void:
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		(n as CanvasLayer).visible = on

func _ready() -> void:
	get_tree().create_timer(190.0).timeout.connect(func() -> void: print("[gz] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _run() -> void:
	await _wait(5.0)
	w = Game.world; mode = w.mode
	var t0 := Time.get_ticks_msec()
	while not mode.started and Time.get_ticks_msec() - t0 < 60000: await _wait(0.5)
	await _wait(3.0)
	var sp: Vector3 = w.map.spawns(0)[0].origin
	var pos := sp + Vector3(0, 1, 0)
	w.players.teleport(Game.me(), Transform3D(Basis(), pos))
	for i in 40:
		await _wait(0.5)
		if w.voxels.streamer.collision_ready(pos) and i > 6: break
	await _wait(2.0)
	w.npcs.clear()
	_hud(false)
	var kinds := ["walker", "runner", "brute", "crawler", "climber", "walker", "walker"]
	var zs: Array[Npc] = []
	for i in kinds.size():   # an arc in front of the player (looking along -Z), 6 to 10 m away
		var k := float(i) - (kinds.size() - 1) * 0.5
		var want := pos + Vector3(k * 2.6, 0, -8.0 - absf(k) * 0.5)
		var spot: Vector3 = w.npcs.find_spawn(want, 0.3, 2.5)
		if spot == Vector3.INF: continue
		var z: Npc = w.npcs.spawn(kinds[i], spot, {"idle": true})
		if z != null: zs.append(z)
	print("[gz] zombies ", zs.size())
	var lc := w.players.local
	lc.yaw = 0.0; lc.pitch = -0.03
	for i in 20:   # keep them standing: the dead wake up when they hear or see somebody
		for z in zs: z.idle = true
		await _wait(0.1)
	await _snap("a")
	for i in 30:
		for z in zs: z.idle = true
		await _wait(0.1)
	lc.pitch = 0.0
	await _snap("b")
	get_tree().quit(0)

extends Node
## Undead in the real game modes, pictures from the player's view with the real UI:
## ./gd shot 100 -- --host --no-save --port=32040 --map=town --mode=barricade --rule-scale=0.12 --test=res://tests/c2_mode_shot.gd --tag=barricade
func _ready() -> void:
	get_tree().create_timer(95.0).timeout.connect(func(): print("[c2m] timeout"); get_tree().quit(1))
	_run()

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../shot_c2m_%s_%s.png" % [str(Config.args.get("tag", "x")), name])
	print("[c2m] saved ", name)

func _run() -> void:
	var w: World
	while true:
		await _wait(0.5)
		w = Game.world
		if w != null and w.players.local != null and Game.me() != null and Game.me().alive: break
	await _wait(2.0)
	var c := w.players.local
	var me := Game.me()
	var p: Vector3 = (c as Node3D).global_position
	var fwd := Vector3(0, 0, -1)
	c.bot = {"yaw": 0.0, "pitch": -0.04}
	var got := []
	var i := 0
	for k: String in NpcKinds.IDS:
		var n = w.npcs.spawn(k, p + Vector3(-5.0 + i * 2.5, 0.3, -8.0), {"idle": true, "hp": 9999.0})
		got.append(n); i += 1
	await _wait(0.3)
	var spawned := 0
	for n in got: if n != null: spawned += 1
	print("[c2m] spawned ", spawned)
	await _wait(2.5)
	await _snap("kinds_near")
	# a crowd of 60 for the frame time
	var rng := RandomNumberGenerator.new(); rng.seed = 3
	for j in 55:
		var ang := rng.randf_range(-0.8, 0.8); var dist := rng.randf_range(10.0, 60.0)
		w.npcs.spawn(NpcKinds.IDS[j % 5], p + Vector3(sin(ang), 0.3, -cos(ang)) * dist, {"idle": not Config.args.has("moving"), "hp": 9999.0})
	var topcam: Camera3D = null
	if Config.args.has("topcam"):
		topcam = Camera3D.new(); w.add_child(topcam); topcam.fov = 60; topcam.global_position = p + Vector3(0, 11, 12); topcam.look_at(p + Vector3(0, 0.5, -24)); topcam.current = true
	await _wait(3.0)
	await _snap("crowd")
	if Config.args.has("moving"):
		for s in 3:
			await _wait(2.0)
			await _snap("crowd_t%d" % s)
	if not is_instance_valid(Game.world): print("[c2m] world ended"); get_tree().quit(0); return
	var t0 := Time.get_ticks_msec(); var fr := 0
	while Time.get_ticks_msec() - t0 < 4000: await get_tree().process_frame; fr += 1
	print("[c2m] %s: %d npcs, %.1f frames/s over 4 s (vsync on, window 1600x900?)" % [str(Config.args.get("tag", "")), (w.npcs.count() if is_instance_valid(Game.world) else -1), fr / 4.0])
	print("[c2m] PASS")
	get_tree().quit(0)

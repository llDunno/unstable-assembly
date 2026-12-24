extends Node
## Wave 2 pictures: the death and respawn sequence, and the blocked uncrouch. On the invisible desktop:
##   ./gd shot 90 --resolution 1280x720 -- --host --map=yard --mode=sandbox --port=P --no-save --no-vsync --test=res://tests/pl1b_shots.gd --stage=death|stand --out=<dir>
## Pictures are <out>/<stage>_<name>.png.
var out := ""
var stage := "death"
var l: LocalController

func _ready() -> void:
	out = str(Config.args.get("out", ProjectSettings.globalize_path("res://../shots/pl1b")))
	stage = str(Config.args.get("stage", "death"))
	DirAccess.make_dir_recursive_absolute(out)
	get_tree().create_timer(80.0).timeout.connect(func() -> void: print("[pl1b] FAIL timeout"); get_tree().quit(1))
	var win := get_window(); win.borderless = true; win.mode = Window.MODE_WINDOWED; win.position = Vector2i.ZERO
	var wh := str(Config.args.get("size", "1280x720")).split("x"); win.size = Vector2i(int(wh[0]), int(wh[1]))
	_run.call_deferred()

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _snap(name_: String) -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [out, stage, name_])
	print("[pl1b] saved ", name_)

func _run() -> void:
	while Game.world == null or Game.me() == null or not Game.me().ready or Game.world.players.local == null: await get_tree().process_frame
	await _wait(2.5)
	l = Game.world.players.local
	Config.settings.set_value("user", "hints_done", true)
	var spot := Vector3(64, 16, 80)
	Game.world.players.teleport(Game.me(), Transform3D(Basis(), spot))
	l.yaw = 0.0; l.pitch = -0.05
	await _wait(1.0)
	match stage:
		"death": await _death(spot)
		"stand": await _stand()
	print("[pl1b] PASS ", stage)
	get_tree().quit(0)

## Alive, then 0.15 / 0.5 / 1.0 / 2.0 s after the death, then the respawn at 0.05 / 0.2 / 0.45 / 0.9 s.
func _death(spot: Vector3) -> void:
	await _snap("0_alive")
	l.die()
	var t := 0.0
	for pair: Array in [[0.15, "1_dead_0.15s"], [0.5, "2_dead_0.5s"], [1.0, "3_dead_1.0s"], [2.0, "4_dead_2.0s"]]:
		await _wait(float(pair[0]) - t); t = float(pair[0])
		await _snap(pair[1])
	l.respawn(spot, 0.0, l.corr_echo)
	t = 0.0
	for pair: Array in [[0.05, "5_respawn_0.05s"], [0.2, "6_respawn_0.2s"], [0.45, "7_respawn_0.45s"], [0.9, "8_respawn_0.9s"]]:
		await _wait(float(pair[0]) - t); t = float(pair[0])
		await _snap(pair[1])

## Crouched under a low ceiling, the key let go: the words and the body stays low (third person to see it).
func _stand() -> void:
	l.bot = {"move": Vector2.ZERO, "crouch": true}
	await _wait(0.5)
	var ceil_body := StaticBody3D.new()
	ceil_body.collision_layer = Layers.WORLD; ceil_body.collision_mask = 0
	var cs := CollisionShape3D.new(); var bs := BoxShape3D.new(); bs.size = Vector3(4, 0.2, 4); cs.shape = bs; ceil_body.add_child(cs)
	Game.world.add_child(ceil_body); ceil_body.global_position = l.global_position + Vector3(0, 1.7, 0)
	await _wait(0.3)
	l.bot = {"move": Vector2.ZERO, "crouch": false}
	await _wait(0.25)
	await _snap("1_refused")
	await _wait(1.5)
	ceil_body.queue_free()
	await _wait(0.5)
	await _snap("2_stands_when_free")

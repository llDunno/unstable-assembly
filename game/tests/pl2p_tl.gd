extends Node
## Wave 8, party: Time Loop pictures of rooms 1, 4 and 6 (the exit behind gaps and across a bridge) with the HUD, to see the exit mark and the first-loop plate mark.
##   ./gd shot 120 --resolution 1280x720 -- --host --map=echo_works --mode=timeloop --port=34537 --no-vsync --no-save --seed=4242 --test=res://tests/pl2p_tl.gd --out=<absolute dir>
## Prints "[pl2p-tl] saved <room>" for every picture.
func _ready() -> void:
	Config.settings.set_value("user", "hints_done", true)
	get_tree().create_timer(100.0).timeout.connect(func(): print("[pl2p-tl] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _run() -> void:
	var out := str(Config.args.get("out", ProjectSettings.globalize_path("res://../shots/pl2p")))
	DirAccess.make_dir_recursive_absolute(out)
	var win := get_window(); win.borderless = true; win.mode = Window.MODE_WINDOWED; win.position = Vector2i.ZERO; win.size = Vector2i(1280, 720)
	while Game.world == null or Game.me() == null or Game.world.get_node_or_null("Gfx") == null: await get_tree().process_frame
	await get_tree().create_timer(3.0).timeout
	var m := Game.world.mode as TimeLoopMode
	m.force_phase(GameMode.Phase.PLAY)
	for room: int in [0, 3, 5]:
		m.enter_room(room)
		await get_tree().create_timer(2.5).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/tl_room%d.png" % [out, room + 1])
		print("[pl2p-tl] saved ", room + 1, " ", TlRooms.room(room).name)
	print("[pl2p-tl] PASS")
	get_tree().quit(0)

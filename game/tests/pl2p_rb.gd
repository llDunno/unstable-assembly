extends Node
## Wave 8, party: the garage mark of Robot League before and after the robot is entered (pictures: "E enter your robot" / "E change your entry"), facing the screen and with it behind you.
##   ./gd shot 120 --resolution 1280x720 -- --host --map=robot_arena --mode=robots --port=34538 --no-vsync --no-save --seed=4242 --test=res://tests/pl2p_rb.gd --out=<absolute dir>
func _init() -> void:
	Config.settings.set_value("user", "hints_done", true)

func _ready() -> void:
	get_tree().create_timer(100.0).timeout.connect(func(): print("[pl2p-rb] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _snap(out: String, name_: String) -> void:
	await get_tree().create_timer(0.8).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name_])
	print("[pl2p-rb] saved ", name_)

func _run() -> void:
	var out := str(Config.args.get("out", ProjectSettings.globalize_path("res://../shots/pl2p")))
	DirAccess.make_dir_recursive_absolute(out)
	var win := get_window(); win.borderless = true; win.mode = Window.MODE_WINDOWED; win.position = Vector2i.ZERO; win.size = Vector2i(1280, 720)
	while Game.world == null or Game.me() == null or Game.world.get_node_or_null("Gfx") == null: await get_tree().process_frame
	var m := Game.world.mode as RobotLeague
	m.force_phase(GameMode.Phase.BUILD)
	while m.phase != GameMode.Phase.BUILD: await get_tree().process_frame
	var p := Game.me()
	var bay := int(p.meta.bay)
	await get_tree().create_timer(2.0).timeout
	await _snap(out, "rb_before_behind")
	var t := RobotArena.terminal_xf(bay).origin
	Game.world.players.teleport(p, MapUtil.face(Vector3(t.x - 1.0, RobotArena.G, t.z + 4.0), t + Vector3(0, 1.2, 0)))
	await _snap(out, "rb_before_facing")
	var bp := RobotExamples.blueprint("dodger", RobotArena.CX, RobotArena.CZ)
	var res := Blueprint.paste(Game.world, bp, 0, Vector3(RobotArena.bay_x0(bay) + 6.0, RobotArena.G + 0.02, RobotArena.BAY_Z0 + 5.0), 0.0, false)
	for pid in res.pids: Game.world.props.give_to(Game.world.props.get_prop(pid), p.id)
	var r := m.submit(p)
	print("[pl2p-rb] entered: ", r.ok)
	await _snap(out, "rb_after_facing")
	Game.world.players.teleport(p, RobotArena.bay_spawn(bay))
	await _snap(out, "rb_after_behind")
	print("[pl2p-rb] PASS")
	get_tree().quit(0)

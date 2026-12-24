extends Node
## Screenshots of the lessons interface: the Lessons menu, the panel in a lesson world, the lobby board, the Yard's lessons board.
## ./gd shot 50 -- --shots=menu    or    ./gd shot 60 -- --host --no-save --port=31422 --map=lesson_physics --shots=panel,board
var ui: CanvasLayer
var _cam: Camera3D

func _ready() -> void:
	get_tree().create_timer(50.0).timeout.connect(func() -> void: print("[l5ui] timeout"); get_tree().quit(1))
	for c in get_parent().get_children(): if c is CanvasLayer: ui = c
	for _i in 8: await get_tree().process_frame
	if Config.args.has("host"):
		while Game.me() == null or not Game.me().ready or ui.state != "game": await get_tree().process_frame
		await get_tree().create_timer(2.5).timeout
		_cam = Camera3D.new(); _cam.fov = 72; Game.world.add_child(_cam); _cam.current = true
	for name in str(Config.args.get("shots", "menu")).split(","): await call("_s_" + name)
	get_tree().quit(0)

func _snap(name: String, frames := 8) -> void:
	for _i in frames: await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("res://../shots/l5ui_%s.png" % name)
	print("[l5ui] saved ", name)

func _look(from: Vector3, to: Vector3) -> void:
	_cam.position = from; _cam.look_at(to)

func _s_menu() -> void:
	await _snap("menu", 20)
	ui.main.lessons.emit()
	await _snap("lessons", 12)

func _s_panel() -> void:
	_look(Vector3(64, 17.6, 66), Vector3(64, 18, 40))
	await _snap("panel", 10)

func _s_board() -> void:
	_look(Vector3(94, 17.8, 80.5), Vector3(100, 17.0, 76))
	await _snap("board", 10)

func _s_board2() -> void:
	_look(Vector3(98.0, 18.4, 79.0), Vector3(100, 16.8, 75.5))
	await _snap("board2", 10)
	_look(Vector3(100, 17.8, 71.5), Vector3(100, 16.8, 75.5))
	await _snap("board3", 10)

func _s_yard() -> void:
	_look(Vector3(60, 17.8, 62), Vector3(56, 17.0, 56))
	await _snap("yard", 10)

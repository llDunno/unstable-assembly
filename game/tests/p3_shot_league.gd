extends Node
## Pictures of the league as a player sees it: the garage terminal window, the board during a fight. Writes shot_p3_league_*.png.
## ./gd shot 150 -- --no-ui --host --no-save --port=32614 --map=robot_arena --mode=robots --rule-scale=0.12 --test=res://tests/p3_shot_league.gd
var w: World
var mode: RobotLeague
var cam: Camera3D

func _ready() -> void:
	await get_tree().create_timer(2.0).timeout
	w = Game.world; mode = w.mode as RobotLeague
	await _scene()
	get_tree().quit(0)

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func snap(name_: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../shot_%s.png" % name_)

func _scene() -> void:
	var me: PlayerInfo = Game.players[1]
	while mode.phase != GameMode.Phase.BUILD: await wait(0.2)
	var bay := int(me.meta.bay)
	var origin := Vector3(RobotArena.bay_x0(bay) + 5.0, RobotArena.G + 0.02, RobotArena.BAY_Z0 + 6.0)
	var res := Blueprint.paste(w, RobotExamples.blueprint("hunter", RobotArena.CX, RobotArena.CZ), 0, origin, 0.5, false)
	for pid in res.pids: w.props.give_to(w.props.get_prop(pid), 1)
	await wait(1.0)
	mode.submit(me)
	await wait(1.0)
	await snap("p3_league_panel")
	mode._panel.close()
	cam = Camera3D.new(); cam.fov = 62.0; cam.current = true; w.add_child(cam)
	cam.global_position = Vector3(origin.x + 3.5, RobotArena.G + 3.0, origin.z + 4.5); cam.look_at(origin + Vector3(0, 0.5, 0))
	await wait(0.5)
	await snap("p3_league_garage")
	while not (mode.phase == GameMode.Phase.PLAY and mode.sub == "fight"): await wait(0.2)
	await wait(2.5)
	cam.global_position = Vector3(RobotArena.CX + 5.0, RobotArena.G + 7.0, RobotArena.CZ + 14.0); cam.look_at(Vector3(RobotArena.CX, RobotArena.G, RobotArena.CZ))
	await wait(0.5)
	await snap("p3_league_fight")
	await wait(2.0)
	await snap("p3_league_fight2")

extends Node
## Pictures of the Yard from fixed viewpoints. ./gd shot 90 -- --host --port=26030 --no-save --map=yard --mode=sandbox --test=res://tests/q_yard_shots.gd [--nohud] [--only=door,ramp]
## Saves shots/yard_<name>.png.
const VIEWS := [   # name, eye position (feet), look target, pitch override (NAN = aim at the target)
	["spawn", Vector3(64, 16, 80), Vector3(64, 19, 55), NAN],
	["door", Vector3(41, 16, 59), Vector3(41.5, 18, 49), NAN],
	["door_close", Vector3(40.5, 16, 53), Vector3(41, 17.8, 49), NAN],
	["catapult", Vector3(78, 16, 58), Vector3(84, 18, 49.5), NAN],
	["catapult_side", Vector3(86, 16, 56), Vector3(83, 18, 49.5), NAN],
	["counter_close", Vector3(46, 16, 84), Vector3(46.5, 17.2, 80), NAN],
	["car", Vector3(70, 16, 82), Vector3(76.5, 19.5, 75.5), NAN],
	["counter", Vector3(46, 16, 87), Vector3(46, 17, 80), NAN],
	["ramp", Vector3(89, 16, 68), Vector3(77, 19, 76), NAN],
	["range", Vector3(64, 16, 86), Vector3(64, 17.5, 106), NAN],
	["range_sign", Vector3(60, 16, 82), Vector3(59.5, 18.5, 88), NAN],
	["board", Vector3(60, 16, 70), Vector3(64, 18, 62), NAN],
	["overview", Vector3(64, 16, 100), Vector3(64, 22, 40), -0.06],
]
var w: World

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://").path_join("../shots"))
	get_tree().create_timer(85.0).timeout.connect(func(): print("[q] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _run() -> void:
	await get_tree().create_timer(4.0).timeout
	w = Game.world
	if Config.args.has("nohud"):
		for h in get_tree().root.find_children("*", "CanvasLayer", true, false): (h as CanvasLayer).visible = false
	var only := str(Config.args.get("only", "")).split(",", false)
	for v in VIEWS:
		if not only.is_empty() and v[0] not in only: continue
		var pos: Vector3 = v[1]; var target: Vector3 = v[2]
		w.players.teleport(Game.me(), Transform3D(Basis(), pos))
		var d := target - (pos + Vector3.UP * 1.62)
		w.players.local.yaw = atan2(-d.x, -d.z)
		w.players.local.pitch = float(v[3]) if not is_nan(v[3]) else atan2(d.y, Vector2(d.x, d.z).length())
		await get_tree().create_timer(1.4).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://../shots/yard_%s.png" % v[0])
		print("[q] saved ", v[0])
	get_tree().quit(0)

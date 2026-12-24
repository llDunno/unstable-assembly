extends Node
## Wave 6 part two (map dressing): pictures and cost of one map, same eyes every run, so before and after compare one to one.
## ./gd shot 90 --resolution 1920x1080 -- --no-vsync --no-save --seed=4242 --name=Player100 --test=res://tests/pl1d_look.gd --host --map=yard --mode=sandbox --port=34300 --out=<dir> --pl-prefix=yard
## Prints "[pl1d] cost ..." lines (load time to the first playable frame, draw calls, triangles, ms per frame at every view) and saves <prefix>_<view>.png.
## Eyes: the map's first spawn looking four ways, plus the extra eyes in VIEWS below.
const SEED := 20261222
const VIEWS := {
	"yard": [["first", Vector3(64, 16, 62), Vector3(64, 18.5, 45)], ["door", Vector3(41, 16, 59), Vector3(41.5, 18, 49)], ["catapult", Vector3(78, 16, 58), Vector3(84, 18, 49.5)],
		["car", Vector3(70, 16, 82), Vector3(76.5, 19.5, 75.5)], ["range", Vector3(64, 16, 86), Vector3(64, 17.5, 106)], ["overview", Vector3(64, 16, 100), Vector3(64, 22, 40)],
		["west", Vector3(50, 16, 70), Vector3(20, 18, 70)], ["east", Vector3(80, 16, 62), Vector3(112, 18, 62)]],
	"arena": [["red_base", Vector3(24, 16, 64), Vector3(64, 18, 64)], ["midline", Vector3(50, 16, 64), Vector3(90, 18, 64)], ["corner", Vector3(8, 16, 8), Vector3(64, 18, 64)],
		["core", Vector3(30, 16, 64), Vector3(14, 18, 64)], ["rim", Vector3(40, 16, 120), Vector3(40, 18, 4)], ["high", Vector3(64, 40, 110), Vector3(64, 16, 50)]],
	"echo_works": [["room_start", Vector3(17.5, 5, 9.5), Vector3(17.5, 7, 40)], ["room_back", Vector3(17.5, 5, 34), Vector3(17.5, 8, 7)], ["corridor", Vector3(60, 5, 47), Vector3(100, 8, 47)],
		["high", Vector3(60, 34, 100), Vector3(60, 5, 50)], ["row2", Vector3(40, 5, 52), Vector3(40, 9, 90)]],
	"whisper_hall": [["audience", Vector3(64, 5, 38), Vector3(64, 8, 64)], ["stage", Vector3(64, 5, 80), Vector3(64, 8, 64)], ["backrow", Vector3(64, 5, 40), Vector3(57, 7, 110)], ["plot", Vector3(16, 5, 30), Vector3(16, 8, 10)],
		["wide", Vector3(10, 5, 60), Vector3(100, 8, 60)], ["high", Vector3(64, 30, 124), Vector3(64, 5, 64)]],
	"vault_row": [["yard", Vector3(64, 5, 75), Vector3(30, 12, 55)], ["gate", Vector3(26, 5, 70), Vector3(26, 9, 56)], ["gate_front", Vector3(25.5, 6.6, 66), Vector3(25.5, 8.0, 56)], ["gate_close", Vector3(25.5, 6.6, 61), Vector3(25.5, 8.0, 56)], ["inside", Vector3(26, 5, 52), Vector3(26, 9, 26)],
		["row", Vector3(8, 5, 70), Vector3(120, 12, 40)], ["high", Vector3(64, 40, 118), Vector3(64, 5, 45)]],
	"race_ring": [["grid", Vector3(60, 8, 106), Vector3(100, 8, 104)], ["infield", Vector3(64, 8, 76), Vector3(100, 9, 40)], ["bend", Vector3(100, 8, 90), Vector3(116, 9, 78)],
		["north", Vector3(60, 8, 22), Vector3(30, 9, 17)], ["high", Vector3(64, 30, 124), Vector3(64, 8, 50)]],
	"tidewater": [["pad", Vector3(90.5, 8, 63.5), Vector3(63.5, 24, 63.5)], ["island", Vector3(63.5, 8, 90.5), Vector3(63.5, 30, 63.5)], ["cliff", Vector3(63.5, 8, 36.5), Vector3(63.5, 38, 5)],
		["village", Vector3(40, 8, 40), Vector3(80, 10, 80)], ["high", Vector3(110, 40, 110), Vector3(63.5, 8, 63.5)]],
	"town": [["centre", Vector3(64, 16, 64), Vector3(64, 18, 30)], ["road", Vector3(92, 16, 100), Vector3(92, 18, 30)], ["west", Vector3(64, 16, 64), Vector3(10, 18, 64)],
		["high", Vector3(64, 50, 120), Vector3(64, 16, 60)]],
	"surf_light": [["start", Vector3(0, 0, 0), Vector3(0, 0, 0)]]}
var out := ""
var prefix := ""
var map_id := ""
var t0 := 0
var fails := 0
var cost := []

func _init() -> void:
	seed(SEED)
	Config.settings.set_value("user", "hints_done", true)   # first-run toasts are not part of the map
	Config.settings.set_value("user", "quality", int(Config.args.get("pl-quality", 1)))   # Medium unless asked: the first-run check picks by the PC's load that minute and would change the numbers
	Config.settings.set_value("user", "quality_auto", false); Config.settings.set_value("user", "gfx_checked", true)

func _ready() -> void:
	t0 = Time.get_ticks_msec()
	out = str(Config.args.get("out", ProjectSettings.globalize_path("res://../shots/pl1d")))
	prefix = str(Config.args.get("pl-prefix", Config.args.get("map", "map")))
	map_id = str(Config.args.get("map", "yard"))
	DirAccess.make_dir_recursive_absolute(out)
	get_tree().create_timer(float(Config.args.get("pl-limit", 100.0))).timeout.connect(func(): print("[pl1d] FAIL timeout"); get_tree().quit(1))
	var win := get_window(); win.borderless = true; win.mode = Window.MODE_WINDOWED
	var wh := str(Config.args.get("pl-size", "1920x1080")).split("x")
	win.position = Vector2i.ZERO; win.size = Vector2i(int(wh[0]), int(wh[1]))
	_run.call_deferred()

func _ui() -> CanvasLayer:
	for c in get_parent().get_children(): if c is CanvasLayer: return c
	return null

func _run() -> void:
	var ui := _ui()
	while Game.world == null or Game.me() == null or not Game.me().ready or Game.world.players.local == null or ui == null or ui.state != "game":
		await get_tree().process_frame
	var load_ms := Time.get_ticks_msec() - t0
	print("[pl1d] cost %s load_ms=%d (test start to playable, after the engine's own start)" % [map_id, load_ms])
	await get_tree().create_timer(2.5).timeout
	var views: Array = _views()
	for v in views:
		_look(v[1], v[2])
		await get_tree().create_timer(0.9).timeout
		var ms := await _frame_ms(30)
		await RenderingServer.frame_post_draw
		var calls := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		var prims := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
		var img := get_viewport().get_texture().get_image()
		img.save_png("%s/%s_%s.png" % [out, prefix, v[0]])
		print("[pl1d] cost %s view=%s draw_calls=%d primitives=%d frame_ms=%.2f worst_ms=%.1f" % [map_id, v[0], calls, prims, ms[0], ms[1]])
		cost.append({"view": v[0], "calls": calls, "prims": prims, "ms": ms[0], "worst": ms[1]})
	var f := FileAccess.open("%s/%s_cost.json" % [out, prefix], FileAccess.WRITE)
	f.store_string(JSON.stringify({"map": map_id, "load_ms": load_ms, "views": cost}, "\t")); f.close()
	print("[pl1d] PASS ", map_id)
	get_tree().quit(0)

func _views() -> Array:
	var vs: Array = VIEWS.get(map_id, []).duplicate()
	var sp: Array = Game.world.map.spawns(0)
	if not sp.is_empty():
		var o: Vector3 = sp[0].origin
		for k in 4:
			var d := Vector3(0, 0, -1).rotated(Vector3.UP, k * PI / 2.0) * 20.0
			vs.append(["spawn%d" % k, o, o + d + Vector3(0, 3, 0)])
	return vs

func _look(pos: Vector3, at: Vector3) -> void:
	if pos == Vector3.ZERO and at == Vector3.ZERO: return
	var l: LocalController = Game.world.players.local
	Game.world.players.teleport(Game.me(), Transform3D(Basis(), pos))
	var d := at - (pos + Vector3.UP * 1.62)
	l.yaw = atan2(-d.x, -d.z)
	l.pitch = atan2(d.y, Vector2(d.x, d.z).length())

func _frame_ms(n: int) -> Array:
	var worst := 0.0; var total := 0.0
	var last := Time.get_ticks_usec()
	for i in n:
		await get_tree().process_frame
		var now := Time.get_ticks_usec(); var dt := (now - last) / 1000.0; last = now
		total += dt; worst = maxf(worst, dt)
	return [total / n, worst]

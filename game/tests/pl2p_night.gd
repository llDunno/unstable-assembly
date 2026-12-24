extends Node
## Wave 8, party: Heist by night and by day (the two versions of Vault Row), measured and pictured the same way.
##   ./gd shot 300 --resolution 1280x720 -- --host --map=vault_row --mode=sandbox --no-vsync --no-save --no-ui --port=34532 --seed=4242 \
##        --test=res://tests/pl2p_night.gd --out=<absolute dir> --tag=high [--pl-quality=0|1|2] [--maps=vault_row,vault_row_day] [--fair=1]
## One process walks through the maps with Game.change_session. Six places, the same in both versions (the eyes of the break-in and of the build):
##   yard    where the thieves start, looking at the gate         gate    the same gate from 9 m, a thief ahead
##   inside  from the gate to the core, a thief ahead             build   a defender's spawn looking at the back wall
##   deck    the balcony, looking down into the vault             plaza   from the open ground, both vaults and both cores
## Per picture: mean luma, contrast, share of near-black (< 0.08) and near-white pixels (the light team's measure, tests/pl1l_light.gd), written to <out>/<tag>_night.csv.
## --fair=1 also measures how far a person is seen: a grown human stands 10 to 110 m away in the open plaza, far from every lamp, and the picture is compared with the same
## picture without the person. Per distance: pixels that changed by more than 0.05 of luma (at 1280x720), their mean change, and the largest distance at which at least 12 pixels
## changed by that much ("seen"). Printed as "[pl2p] FAIR ..." and written to <out>/<tag>_fair.csv.
## --views=0 skips the six places (fairness only).
## --nospots=1 hides the floodlights for the whole run (the Low form without them).
## --looks=5,11,23 (default 5): the person wears each of these outfits (WardrobeHub.default_look peers) in turn. --ab=1: every view is also timed with the spot lights hidden (the floodlights of the night: what do they cost?).
const L := preload("res://tests/pl1l_light.gd")
const VIEWS := [   # name, eye (feet position, the eye is 1.7 above), look at, a person stands 8 m ahead
	["yard", Vector3(22.5, 5, 66), Vector3(25.5, 9, 55), true],
	["gate", Vector3(25.5, 5, 66), Vector3(25.5, 8, 50), true],
	["inside", Vector3(25.5, 5, 52), Vector3(25.5, 6.5, 28), true],
	["build", Vector3(25.5, 5, 50), Vector3(25.5, 9, 25), false],
	["deck", Vector3(25.5, 30, 26.5), Vector3(25.5, 8, 48), false],
	["plaza", Vector3(64, 5, 108), Vector3(64, 14, 40), false],
	["eye0", Vector3(22.8, 5, 50), Vector3(32.27, 6.0, 53.22), false]]   # the light team's eye view of this map (tests/pl1l_light.gd): the first spawn, looking at the middle of the world
const SEEN_PX := 12
const SEEN_DELTA := 0.05
var _cam: Camera3D
var _rows: Array[String] = []
var _fair: Array[String] = []
var _fails := 0
var _look := 5

func _init() -> void:
	seed(20261222)
	Config.settings.set_value("user", "hints_done", true)
	Config.settings.set_value("user", "quality", int(Config.args.get("pl-quality", 2)))
	Config.settings.set_value("user", "quality_auto", false); Config.settings.set_value("user", "gfx_checked", true)

func _ready() -> void:
	get_tree().create_timer(float(Config.args.get("limit", 280.0))).timeout.connect(func() -> void: print("[pl2p] FAIL timeout"); _write(); get_tree().quit(1))
	_run.call_deferred()

func _out() -> String: return str(Config.args.get("out", ProjectSettings.globalize_path("res://../shots/pl2p")))

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out())
	var wh := str(Config.args.get("size", "1280x720")).split("x")
	var win := get_window()
	win.borderless = true; win.mode = Window.MODE_WINDOWED; win.position = Vector2i.ZERO; win.size = Vector2i(int(wh[0]), int(wh[1]))
	_rows.append("map,view,mean,contrast,black,white,frame_ms,frame_ms_no_spots")
	_fair.append("map,look,distance,px,mean_delta,seen")
	var list: PackedStringArray = str(Config.args.get("maps", "vault_row,vault_row_day")).split(",", false)
	for id: String in list:
		if Game.map_id != id: Game.change_session(id, "sandbox")
		await _settle(id)
		if int(Config.args.get("views", 1)) == 1: for v: Array in VIEWS: await _view(id, v)
		if int(Config.args.get("fair", 0)) == 1: await _fairness(id)
	_write()
	print("[pl2p] ", "PASS" if _fails == 0 else "FAIL", " ", _rows.size() - 1, " rows")
	get_tree().quit(0 if _fails == 0 else 1)

func _write() -> void:
	var tag := str(Config.args.get("tag", "night"))
	var f := FileAccess.open("%s/%s_night.csv" % [_out(), tag], FileAccess.WRITE)
	if f != null: f.store_string("\n".join(_rows) + "\n")
	if _fair.size() > 1:
		f = FileAccess.open("%s/%s_fair.csv" % [_out(), tag], FileAccess.WRITE)
		if f != null: f.store_string("\n".join(_fair) + "\n")

func _settle(id: String) -> void:
	var t0 := Time.get_ticks_msec()
	while Game.world == null or Game.world.map == null or Game.world.map.id != id or Game.world.players.local == null or Game.world.get_node_or_null("Gfx") == null:
		await get_tree().process_frame
		if Time.get_ticks_msec() - t0 > 40000: print("[pl2p] FAIL world of ", id, " did not come up"); _fails += 1; return
	var w: World = Game.world
	while not w.voxels.is_idle() or Time.get_ticks_msec() - t0 < 2500: await get_tree().process_frame
	await get_tree().create_timer(1.5).timeout

func _camera() -> void:
	if _cam == null or not is_instance_valid(_cam) or _cam.get_parent() != Game.world:
		_cam = Camera3D.new(); _cam.fov = 70.0; _cam.far = 900.0; Game.world.add_child(_cam)
	_cam.current = true

func _person(at: Vector3, toward: Vector3) -> Avatar:
	var w: World = Game.world
	var av := Avatar.new(); av.show_tag = false; w.add_child(av)
	av.set_view({"outfit": WardrobeHub.default_look(_look), "team_color": Color(0, 0, 0, 0), "key": "pl2p"}, 0)
	av.global_position = at
	var d := toward - at
	av.rotation.y = atan2(-d.x, -d.z) + PI
	av.update_motion(0.016, Vector3.ZERO, av.rotation.y, 0.0, PMsg.F_ALIVE | PMsg.F_GROUND)
	return av

func _view(id: String, v: Array) -> void:
	_camera()
	if int(Config.args.get("nospots", 0)) == 1: for s: Node in Game.world.find_children("*", "SpotLight3D", true, false): (s as Light3D).visible = false   # what the walls look like without the floodlights
	var eye: Vector3 = v[1] + Vector3(0, 1.7, 0)
	_cam.global_position = eye; _cam.look_at(v[2], Vector3.UP)
	var av: Avatar = null
	if bool(v[3]):
		var dir := (_cam.global_transform.basis * Vector3(0, 0, -1)); dir.y = 0; dir = dir.normalized()
		av = _person(v[1] + dir * 8.0 + _cam.global_transform.basis.x * 0.8, v[1] - dir * 8.0)
	for i in 8: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s_%s_%s.png" % [_out(), str(Config.args.get("tag", "night")), id, v[0]])
	var m := L.measure(img)
	var t0 := Time.get_ticks_usec()
	for i in 30: await get_tree().process_frame
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0 / 30.0
	var ms2 := -1.0   # the same view with the spot lights hidden
	if int(Config.args.get("ab", 0)) == 1:
		var spots := Game.world.find_children("*", "SpotLight3D", true, false)
		for s: Node in spots: (s as Light3D).visible = false
		for i in 6: await get_tree().process_frame
		t0 = Time.get_ticks_usec()
		for i in 30: await get_tree().process_frame
		ms2 = float(Time.get_ticks_usec() - t0) / 1000.0 / 30.0
		for s: Node in spots: (s as Light3D).visible = true
	var row := "%s,%s,%.3f,%.3f,%.3f,%.3f,%.1f,%.1f" % [id, v[0], m.mean, m.contrast, m.black, m.white, ms, ms2]
	_rows.append(row); print("[pl2p] ", row)
	if av != null: av.queue_free()

func _luma(img: Image) -> PackedFloat32Array:
	var im := img.duplicate() as Image
	im.convert(Image.FORMAT_RGB8)
	var d := im.get_data()
	var out := PackedFloat32Array(); out.resize(d.size() / 3)
	for i in out.size(): out[i] = (0.2126 * d[i * 3] + 0.7152 * d[i * 3 + 1] + 0.0722 * d[i * 3 + 2]) / 255.0
	return out

func _snap_luma() -> PackedFloat32Array:
	for i in 6: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	return _luma(get_viewport().get_texture().get_image())

## A person at 10 .. 110 m in the open plaza, on the line x = 48 (16 m from the nearest lamp post), seen from the south edge looking north, once per outfit of --looks.
func _fairness(id: String) -> void:
	for look_s: String in str(Config.args.get("looks", "5")).split(",", false):
		_look = int(look_s)
		await _fairness_one(id)

## The picture with the person is compared with the empty picture taken just BEFORE it and the one taken just AFTER it: a pixel counts only when it differs from both (clouds and
## the sky move between pictures; one early reference let that drift count as a person).
func _fairness_one(id: String) -> void:
	_camera()
	var eye := Vector3(48, 5, 126) + Vector3(0, 1.7, 0)
	_cam.global_position = eye; _cam.look_at(Vector3(48, 6.5, 20), Vector3.UP)
	var far_seen := 0.0
	for d: float in [10.0, 20.0, 30.0, 45.0, 60.0, 80.0, 100.0, 110.0]:
		var before := await _snap_luma()
		var av := _person(Vector3(48, 5, 126.0 - d), Vector3(48, 5, 126.0))
		var img := await _snap_luma()
		av.queue_free()
		var after := await _snap_luma()
		var n := 0; var sum := 0.0
		for i in img.size():
			var dl := minf(absf(img[i] - before[i]), absf(img[i] - after[i]))
			if dl > SEEN_DELTA: n += 1; sum += dl
		var seen := n >= SEEN_PX
		if seen: far_seen = d
		var row := "%s,%d,%.0f,%d,%.3f,%s" % [id, _look, d, n, sum / maxf(float(n), 1.0), "yes" if seen else "no"]
		_fair.append(row); print("[pl2p] FAIR ", row)
	print("[pl2p] FAIR ", id, " look ", _look, " seen out to ", far_seen, " m")

class_name TrailerRig
extends Node
## Film rig: the entry point of the instance that films ONE trailer shot (docs/TRAILER.md). Started by tools/trailer.sh with
##   --write-movie raw.avi --fixed-fps 60 --resolution 1920x1080 -- --host --map=<m> --mode=<m> --no-ui --no-save --test=res://trailer/trailer_rig.gd --shot=<ID>
## It waits for the world, runs the shot's setup() with the 3D view switched off (so the staging costs almost nothing to record),
## lets the picture settle for a moment, then records seconds + 2 x HANDLE of film and quits. The first recorded frame number
## goes to the status file so the encoder can drop everything before it.
const FPS := 60
const HANDLE := 0.5            ## seconds of film before and after the cut, so the edit can slide on the beat
const SETTLE := 90             ## frames shown with the camera in place before recording starts (sky, shadows, GI and particles settle)
const SHOT_DIR := "res://trailer/takes/"
var shot: TrailerShot
var meta := {}
var w: World
var cam: Camera3D
var t := 0.0                    ## shot time in seconds, 0 = first frame of the cut proper, negative inside the front handle
var recording := false
var puppets: Array[TrailerPuppet] = []
var _status_path := ""
var _start_frame := 0
var _total := 0
var _focus: Callable = Callable()
var _t_wall := 0
var _gfx: GfxEnv
var _preview := PackedFloat32Array()     ## --preview=0,1,2.5: save stills of these shot times to trailer_out/preview (a fast look without a movie)

func _ready() -> void:
	DirAccess.remove_absolute("user://ovr.cfg")        # the size override (tools/trailer.sh) was meant for this run only
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Music"), true)   # the game's own sound only; the trailer's music is laid in the edit
	_status_path = str(Config.args.get("status", ""))
	for v in str(Config.args.get("preview", "")).split(",", false): _preview.append(snappedf(float(v), 0.01))
	var id := str(Config.args.get("shot", ""))
	meta = _meta(id)
	if meta.is_empty(): _fail("unknown shot id '%s' (see trailer/shots.json)" % id); return
	var sc := load(SHOT_DIR + str(meta.file) + ".gd")
	if sc == null: _fail("cannot load the shot script " + str(meta.file)); return
	shot = sc.new(); shot.rig = self
	shot.seconds = float(meta.seconds)
	get_tree().create_timer(float(Config.args.get("limit", 420.0)), true, false, true).timeout.connect(func() -> void: _fail("timeout"))
	_run.call_deferred()

static func _meta(id: String) -> Dictionary:
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://trailer/shots.json"))
	if v is Dictionary:
		for s: Dictionary in (v as Dictionary).get("shots", []):
			if str(s.id) == id: return s
	return {}

func _perf_loop() -> void:
	while true:
		for _i in 60: await get_tree().process_frame
		var vp := get_viewport().get_viewport_rid()
		print("[perf] frame %d  process %.1f ms  physics %.1f ms  render cpu %.1f gpu %.1f ms  nodes %d  draw calls %d  bodies %d  wall %.1f s" % [Engine.get_frames_drawn(),
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
			RenderingServer.viewport_get_measured_render_time_cpu(vp), RenderingServer.viewport_get_measured_render_time_gpu(vp),
			int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
			int(Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)), (Time.get_ticks_msec() - _t_wall) / 1000.0])

func _run() -> void:
	if Config.args.has("perf"): _perf_loop()
	_t_wall = Time.get_ticks_msec()
	while Game.world == null or Game.me() == null or not Game.me().ready or Game.world.players.local == null: await get_tree().process_frame
	w = Game.world
	_gfx = w.get_node_or_null("Gfx") as GfxEnv
	get_viewport().disable_3d = true
	cam = Camera3D.new(); cam.name = "TrailerCam"; cam.far = 1500.0; cam.near = 0.08; w.add_child(cam); cam.current = true
	w.players.local.visible = false
	for _i in 30: await get_tree().process_frame
	_status("staging")
	print("[trailer] world ready after %.1f s" % ((Time.get_ticks_msec() - _t_wall) / 1000.0))
	await shot.setup()
	print("[trailer] setup done after %.1f s, movie frame %d" % [(Time.get_ticks_msec() - _t_wall) / 1000.0, Engine.get_frames_drawn()])
	shot.camera()
	if shot.cam == null: _fail("the shot built no camera"); return
	hide_ui()
	_apply_cam(-HANDLE, 0.0)
	get_viewport().disable_3d = false
	for i in SETTLE:
		await get_tree().process_frame
		_apply_cam(-HANDLE, 0.0)
		if i % 20 == 0: hide_ui()
	print("[trailer] settled after %.1f s" % ((Time.get_ticks_msec() - _t_wall) / 1000.0))
	_total = roundi((shot.seconds + 2.0 * HANDLE) * FPS)
	_start_frame = Engine.get_frames_drawn()
	recording = true
	_status("rolling")
	print("[trailer] rolling %s: %d frames from movie frame %d" % [meta.id, _total, _start_frame])
	shot.play()
	var dt := 1.0 / float(FPS)
	for f in _total:
		t = -HANDLE + float(f) * dt
		_apply_cam(t, dt)
		if f % 30 == 0: hide_ui()
		await get_tree().process_frame
		if _preview.has(snappedf(t, 0.01)): await _snap(t)
	recording = false
	_status("done")
	print("[trailer] done %s in %.1f s of wall time" % [meta.id, (Time.get_ticks_msec() - _t_wall) / 1000.0])
	for _i in 4: await get_tree().process_frame
	get_tree().quit(0)

# --- what the shots use ---------------------------------------------------------------------------------------------
## A camera move spanning the whole shot, handles included.
func path() -> CamPath: return CamPath.make(-HANDLE, shot.seconds + HANDLE)

## Simulation time passes (the 3D view is off during setup, so this is cheap).
func wait(seconds: float) -> void:
	var n := roundi(seconds * FPS)
	for _i in n: await get_tree().process_frame

## Waits until shot time `at` has been reached (inside play()).
func until(at: float) -> void:
	while t < at - 0.0001: await get_tree().process_frame

## A scripted player. slot 1.. gives the player id; preset picks the outfit.
func puppet(slot: int, feet: Vector3, yaw: float, preset := -1) -> TrailerPuppet:
	var p := TrailerPuppet.create(w, slot, feet, yaw, preset)
	puppets.append(p)
	return p

## Fixed time of day: the sun's elevation (degrees above the horizon) and compass direction (the yaw of the light), energy factor.
func sun(elevation_deg: float, yaw_deg: float, energy := -1.0) -> void:
	if _gfx == null or _gfx.sun == null: return
	_gfx.sun.rotation_degrees = Vector3(-elevation_deg, yaw_deg, 0.0)
	if energy >= 0.0: _gfx.sun.light_energy = energy

## Depth of field: everything farther than `focus` metres softens (cheap, far side only; near side off). Pass a Callable to refocus per frame.
func dof(focus, transition := 40.0, amount := 0.08) -> void:
	var a := CameraAttributesPractical.new()
	a.dof_blur_far_enabled = true; a.dof_blur_amount = amount; a.dof_blur_far_transition = transition
	a.dof_blur_far_distance = 60.0
	cam.attributes = a
	if focus is Callable: _focus = focus
	else: a.dof_blur_far_distance = float(focus)

func dof_off() -> void: cam.attributes = null; _focus = Callable()

## Hides everything that is not the world: HUD layers, signs and floating text, the player's own body. Called again while filming.
func hide_ui() -> void:
	for n: Node in get_tree().root.find_children("*", "CanvasLayer", true, false): (n as CanvasLayer).visible = false
	for n: Node in get_tree().root.find_children("*", "Label3D", true, false):
		if not str((n as Label3D).get_meta("trailer_keep", "")) == "1":
			(n as Label3D).visible = false
			(n as Label3D).visibility_range_end = 0.01        # machine signs switch themselves on again every frame; culled by distance they stay out of the picture
	if w != null and w.players.local != null: w.players.local.visible = false

## The real prop of a map or staged prop by definition id, nearest to `near`.
func prop_near(def_id: String, near: Vector3) -> Prop:
	var best: Prop = null; var bd := 1.0e9
	for pr: Prop in w.props.props.values():
		if pr.def_id != def_id: continue
		var d := pr.global_position.distance_to(near)
		if d < bd: bd = d; best = pr
	return best

# --- internals ---------------------------------------------------------------------------------------------------
func _apply_cam(tt: float, dt: float) -> void:
	shot.frame(tt, dt)
	var c := shot.cam.eval(tt)
	cam.global_transform = c.xf
	cam.fov = clampf(float(c.fov), 5.0, 150.0)
	if _focus.is_valid() and cam.attributes is CameraAttributesPractical:
		(cam.attributes as CameraAttributesPractical).dof_blur_far_distance = maxf(float(_focus.call()), 1.0)

func _status(state: String) -> void:
	if _status_path == "": return
	var f := FileAccess.open(_status_path, FileAccess.WRITE)
	if f == null: return
	f.store_string(JSON.stringify({"state": state, "id": meta.get("id", ""), "start_frame": _start_frame, "frames": _total, "fps": FPS, "handle": HANDLE,
		"seconds": float(meta.get("seconds", 0)), "wall": (Time.get_ticks_msec() - _t_wall) / 1000.0}))
	f.close()

func _fail(why: String) -> void:
	printerr("[trailer] FAIL ", why)
	_status("failed:" + why)
	get_tree().quit(2)

## Moves the host's own (invisible) player somewhere out of every picture and out of the way of the staging.
func park_local(at: Vector3) -> void:
	w.players.teleport(Game.me(), Transform3D(Basis(), at))

func _snap(tt: float) -> void:
	await RenderingServer.frame_post_draw
	var dir := ProjectSettings.globalize_path("res://").path_join("../trailer_out/preview")
	DirAccess.make_dir_recursive_absolute(dir)
	get_viewport().get_texture().get_image().save_png(dir.path_join("%s_%+.2f.png" % [meta.id, tt]))

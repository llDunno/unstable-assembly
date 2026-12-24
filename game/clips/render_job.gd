extends Node
## OWNER H. Entry point of the second game instance that renders one clip with Movie Maker (start it with
## --no-window --write-movie <avi> --fixed-fps 30 -- --no-ui --no-save --test=res://clips/render_job.gd --job=<json>).
## It plays the replay with ReplayStage, draws the overlay, and quits when the last frame is written. Progress goes to
## the status file named in the job. Nothing here talks to the network.
const WARM := 4                    ## frames held on the first picture so the sky and shadows settle; the encoder drops them
var _job := {}
var _spec := {}
var _data: ReplayData
var _stage: ReplayStage
var _rig := ClipSpec.Rig.new()
var _overlay: ClipOverlay
var _frame := 0
var _total := 0
var _fps := 30
var _size := Vector2i(1280, 720)
var _t_start := 0

func _ready() -> void:
	DirAccess.remove_absolute("user://ovr.cfg")        # the size override was meant for this run only
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED   # overlay coordinates are output pixels
	var f := FileAccess.open(str(Config.args.get("job", "")), FileAccess.READ)
	if f == null: _fail("no job file"); return
	var v: Variant = JSON.parse_string(f.get_as_text())
	if not v is Dictionary: _fail("bad job file"); return
	_job = v
	_data = ReplayData.load_file(str(_job.get("replay", "")))
	if _data == null: _fail("cannot read the replay"); return
	_spec = ClipSpec.normalise(_job.get("spec", {}), _data)
	_fps = int(_spec.fps); _size = ClipSpec.size(_spec)
	_total = ceili(ClipSpec.out_duration(_spec) * _fps)
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Music"), true)
	_stage = ReplayStage.new()
	add_child(_stage)
	_stage.setup(_data)
	_stage.hide_names = bool(_spec.hide_names)
	_stage.seek(ClipSpec.clip_time(_spec, 0.0))
	_stage.voxels.focus = _stage.player_pos(_stage.me)
	_stage.voxels.pump(12, 0, true)
	var layer := CanvasLayer.new(); layer.layer = 5; add_child(layer)
	_overlay = ClipOverlay.new(); layer.add_child(_overlay)
	_overlay.configure(_spec, Vector2(_size))
	_t_start = Time.get_ticks_msec()
	_status("rendering")
	print("[clip] rendering %d frames at %dx%d" % [_total, _size.x, _size.y])

func _process(dt: float) -> void:
	if _stage == null: return
	var s := maxf(0.0, float(_frame - WARM)) / float(_fps)
	var t := ClipSpec.clip_time(_spec, s)
	_stage.advance(t)
	_stage.voxels.pump(12, 0, true)
	var c := _rig.evaluate(_spec, _stage, t, dt)
	_stage.cam.global_transform = c.xf
	ClipSpec.apply_camera(_stage.cam, c.fov, _size)
	_overlay.update_feed(_stage, t)
	_frame += 1
	if _frame % 10 == 0: _status("rendering")
	if _frame >= _total + WARM:
		_status("done")
		print("[clip] done: %d frames in %.1f s" % [_frame, (Time.get_ticks_msec() - _t_start) / 1000.0])
		get_tree().quit(0)

func _status(state: String) -> void:
	var p := str(_job.get("status", ""))
	if p == "": return
	var f := FileAccess.open(p, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"state": state, "frame": _frame, "total": _total + WARM, "warm": WARM}))
		f.close()

func _fail(why: String) -> void:
	printerr("[clip] ", why)
	_job["_why"] = why
	_status("failed")
	get_tree().quit.call_deferred(2)

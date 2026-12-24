class_name ClipRender
extends Node
## OWNER H. Renders one clip: starts a second instance of this game that plays the replay with Movie Maker (AVI),
## then runs the bundled FFmpeg to make the MP4 (WebM without H.264). Both run at low priority so the game stays playable.
## Movie Maker needs a real window, and --no-window does not prevent it in Godot 4.8, so on Windows the instance is
## started far off-screen with a borderless, no-focus (tool window) style: nothing appears on any monitor or in the
## taskbar. On Linux it needs xvfb-run (see start_low). The output size is passed through user://ovr.cfg
## (project setting application/config/project_settings_override), which the instance deletes at start-up.
signal progress(fraction: float, text: String)
signal finished(ok: bool, file: String, message: String)

var id := ""
var spec := {}
var out_file := ""
var _base := ""                ## file name stem of this render (clip id plus share suffix)
var avi := ""
var render_seconds := 0.0
var _phase := ""               ## render | encode | ""
var _pid := 0
var _status := ""
var _t0 := 0
var _warm := 4
var _total := 0
var _args_job := ""
var _retried := false
var _extra := {}               ## test and share hooks: {suffix, mbit, codec}

func busy() -> bool: return _phase != ""

## Starts rendering. `suffix` is added to the file name (for share variants). Returns false when it cannot start.
func start(clip_id: String, spec_: Dictionary, suffix := "", extra := {}) -> bool:
	if busy(): finished.emit(false, "", "A render is already running."); return false
	var data := ClipStore.load_replay(clip_id)
	if data == null: finished.emit(false, "", "The clip file is missing or damaged."); return false
	id = clip_id; spec = ClipSpec.normalise(spec_, data); _extra = extra
	var base := "%s%s" % [id, suffix]
	_base = base
	avi = ProjectSettings.globalize_path(ClipStore.path(base, "avi"))
	out_file = ProjectSettings.globalize_path(ClipStore.path(base, Ffmpeg.extension() if Ffmpeg.available() else "avi"))
	_status = ProjectSettings.globalize_path(ClipStore.path(base, "status"))
	DirAccess.remove_absolute(avi); DirAccess.remove_absolute(out_file); DirAccess.remove_absolute(_status)
	var job := ProjectSettings.globalize_path(ClipStore.path(base, "job"))
	var f := FileAccess.open(job, FileAccess.WRITE)
	if f == null: finished.emit(false, "", "Cannot write to the clips folder."); return false
	f.store_string(JSON.stringify({"replay": ProjectSettings.globalize_path(ClipStore.path(id, "byr")), "spec": spec, "status": _status}))
	f.close()
	_args_job = job
	_retried = false
	return _launch()

func _launch() -> bool:
	var size_ := ClipSpec.size(spec)
	var ov := FileAccess.open("user://ovr.cfg", FileAccess.WRITE)
	if ov == null: finished.emit(false, "", "Cannot prepare the render."); return false
	ov.store_string("[display]\nwindow/size/viewport_width=%d\nwindow/size/viewport_height=%d\nwindow/size/borderless=true\nwindow/size/no_focus=true\n[editor]\nmovie_writer/mjpeg_quality=0.9\n" % [size_.x, size_.y])
	ov.close()
	_total = ceili(ClipSpec.out_duration(spec) * int(spec.fps))
	var args := PackedStringArray()
	if OS.has_feature("editor"): args.append_array(["--path", ProjectSettings.globalize_path("res://").rstrip("/")])
	args.append_array(["--audio-driver", "Dummy"])    # the sound goes into the movie, never to the speakers
	args.append_array(["--log-file", avi.get_basename() + ".log", "--write-movie", avi, "--fixed-fps", str(int(spec.fps))])
	if OS.get_name() == "Windows": args.append_array(["--position", "-32000,-32000"])
	args.append_array(["--", "--no-ui", "--no-save", "--test=res://clips/render_job.gd", "--job=" + _args_job])
	_t0 = Time.get_ticks_msec()
	_pid = start_low(OS.get_executable_path(), args, true)
	if _pid <= 0:
		DirAccess.remove_absolute("user://ovr.cfg")
		finished.emit(false, "", "Could not start the render process."); return false
	_phase = "render"
	progress.emit(0.0, "Starting the renderer")
	set_process(true)
	return true

func cancel() -> void:
	_kill_children()   # the tree first: killing the leader alone would orphan the game process
	if _pid > 0 and OS.is_process_running(_pid): OS.kill(_pid)
	_phase = ""; _pid = 0
	DirAccess.remove_absolute("user://ovr.cfg")
	if _base != "": ClipStore.clean_render_files(_base)

## Windows: the whole process tree (cmd -> game) is stopped by taskkill; elsewhere kill() on the leader is enough.
func _kill_children() -> void:
	if OS.get_name() == "Windows" and _pid > 0: OS.execute("taskkill", ["/PID", str(_pid), "/T", "/F"], [], true, false)

func _process(_dt: float) -> void:
	if _phase == "": set_process(false); return
	if _pid > 0 and OS.is_process_running(_pid):
		if _phase == "render":
			var s := _read_status()
			if s.get("total", 0) > 0: progress.emit(0.9 * float(s.frame) / float(s.total), "Rendering %d / %d frames" % [s.frame, s.total])
		else: progress.emit(0.95, "Encoding the video")
		return
	_pid = 0
	if _phase == "render": _after_render()
	elif _phase == "encode": _after_encode()

func _read_status() -> Dictionary:
	var f := FileAccess.open(_status, FileAccess.READ)
	if f == null: return {}
	var v: Variant = JSON.parse_string(f.get_as_text())
	return v if v is Dictionary else {}

func _after_render() -> void:
	DirAccess.remove_absolute("user://ovr.cfg")
	var s := _read_status()
	render_seconds = (Time.get_ticks_msec() - _t0) / 1000.0
	if s.get("state", "") != "done" or not FileAccess.file_exists(avi):
		if not _retried:
			_retried = true; _phase = ""
			DirAccess.remove_absolute(avi)
			if _launch(): return
		_phase = ""; ClipStore.clean_render_files(_base)
		finished.emit(false, "", "The renderer stopped before the clip was finished."); return
	if not Ffmpeg.available():
		_phase = ""; ClipStore.clean_render_files(_base, avi)
		finished.emit(true, avi, "FFmpeg is not installed, so the clip was kept as an AVI. Install the full game package to get MP4 files.")
		return
	_phase = "encode"
	_warm = int(s.get("warm", 4))
	var mbit := float(_extra.get("mbit", spec.mbit))
	var args := Ffmpeg.encode_args(avi, out_file, mbit, int(spec.fps), _warm)
	_pid = start_low(Ffmpeg.find(), args, false)
	if _pid <= 0: _phase = ""; finished.emit(true, avi, "Could not start FFmpeg; the clip was kept as an AVI.")

func _after_encode() -> void:
	_phase = ""
	var good := FileAccess.file_exists(out_file) and _file_size(out_file) > 2000
	if good:
		DirAccess.remove_absolute(avi)
		ClipStore.clean_render_files(_base)
		finished.emit(true, out_file, "")
	else:
		ClipStore.clean_render_files(_base, avi)
		finished.emit(true, avi, "FFmpeg could not encode the clip; it was kept as an AVI.")

static func _file_size(p: String) -> int:
	var f := FileAccess.open(p, FileAccess.READ)
	return f.get_length() if f != null else 0

## Starts a program at low priority without a window; returns its process id (0 on failure).
## Windows: cmd runs `start /b /low /wait`. Linux: nice, and xvfb-run for the game itself.
static func start_low(exe: String, args: PackedStringArray, is_game: bool) -> int:
	if OS.get_name() == "Windows":
		# The title has a space so it is always quoted (start would take a quoted exe for the title). Arguments go straight to CreateProcessW (no batch file, so any Unicode path works); cmd only provides `start /low`.
		var cmd := PackedStringArray(["/c", "start", "clip render", "/b", "/low", "/wait", exe.replace("/", "\\")])
		cmd.append_array(args)
		return OS.create_process("cmd.exe", cmd)
	var list := PackedStringArray(["-n", "19", exe])
	list.append_array(args)
	if is_game:
		var xvfb := _which("xvfb-run")
		if xvfb != "":
			var all := PackedStringArray(["-a", "-s", "-screen 0 1920x1920x24", "nice"]); all.append_array(list)
			return OS.create_process(xvfb, all)
	return OS.create_process("nice", list)

static func _which(n: String) -> String:
	for dir in OS.get_environment("PATH").split(":"):
		if FileAccess.file_exists(dir.path_join(n)): return dir.path_join(n)
	return ""

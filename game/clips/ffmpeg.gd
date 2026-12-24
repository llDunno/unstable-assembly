class_name Ffmpeg
extends RefCounted
## OWNER H. Finds the bundled FFmpeg (an unmodified LGPL build, run as a separate process; see CREDITS.md and
## ffmpeg/README.txt next to the game) and builds its command lines. Without it the game keeps the AVI.
static var _path := ""
static var _probe := ""
static var _encoders := PackedStringArray()
static var _checked := false

static func exe_name(base: String) -> String: return base + (".exe" if OS.get_name() == "Windows" else "")

## Candidate folders, nearest first: next to the game, then the developer tools folder above a work copy.
static func _candidates(base: String) -> Array[String]:
	var out: Array[String] = []
	var custom := str(Config.setting("ffmpeg_dir", ""))
	if custom != "": out.append(custom.path_join(exe_name(base)))
	var d := OS.get_executable_path().get_base_dir()
	out.append(d.path_join("ffmpeg").path_join(exe_name(base)))
	out.append(d.path_join("ffmpeg").path_join("bin").path_join(exe_name(base)))
	out.append(d.path_join(exe_name(base)))
	var up := ProjectSettings.globalize_path("res://").rstrip("/")
	for i in 7:
		var root := up.path_join(".tools/ffmpeg")
		for plat in ["win64", "linux64"]:
			var dir := DirAccess.open(root.path_join(plat))
			if dir == null: continue
			for sub in dir.get_directories(): out.append(root.path_join(plat).path_join(sub).path_join("bin").path_join(exe_name(base)))
		up = up.get_base_dir()
	return out

static func find(base := "ffmpeg") -> String:
	if base == "ffmpeg" and _path != "": return _path
	if base == "ffprobe" and _probe != "": return _probe
	for c in _candidates(base):
		if FileAccess.file_exists(c):
			if base == "ffmpeg": _path = c
			else: _probe = c
			return c
	return ""

static func available() -> bool: return find() != ""

## Names of the encoders the bundled build offers.
static func encoders() -> PackedStringArray:
	if _checked: return _encoders
	_checked = true
	var exe := find()
	if exe == "": return _encoders
	var out := []
	OS.execute(exe, ["-hide_banner", "-encoders"], out, true)
	for line in str(out[0] if not out.is_empty() else "").split("\n"):
		var parts := line.strip_edges().split(" ", false)
		if parts.size() >= 2 and parts[0].length() == 6: _encoders.append(parts[1])
	return _encoders

## H.264 through the operating system (h264_mf, Windows) or the built-in OpenH264; VP9 WebM otherwise.
static func video_codec() -> Dictionary:
	var enc := encoders()
	if "h264_mf" in enc and OS.get_name() == "Windows": return {"name": "h264_mf", "ext": "mp4", "audio": "aac"}
	if "libopenh264" in enc: return {"name": "libopenh264", "ext": "mp4", "audio": "aac"}
	if "libvpx-vp9" in enc: return {"name": "libvpx-vp9", "ext": "webm", "audio": "libopus"}
	return {}

## Arguments that turn the Movie Maker AVI into the final file. skip_frames drops warm-up frames at the start.
static func encode_args(avi: String, out: String, mbit: float, fps: int, skip_frames := 0, audio := true) -> PackedStringArray:
	var c := video_codec()
	var a := PackedStringArray(["-hide_banner", "-y", "-i", avi])
	var vf := "setpts=PTS-STARTPTS"
	if skip_frames > 0: vf = "trim=start_frame=%d,setpts=PTS-STARTPTS" % skip_frames
	a.append_array(["-vf", vf, "-r", str(fps)])
	match c.name:
		"h264_mf": a.append_array(["-c:v", "h264_mf", "-b:v", "%dk" % roundi(mbit * 1000.0), "-pix_fmt", "nv12"])
		"libopenh264": a.append_array(["-c:v", "libopenh264", "-b:v", "%dk" % roundi(mbit * 1000.0), "-pix_fmt", "yuv420p", "-allow_skip_frames", "1"])
		_: a.append_array(["-c:v", "libvpx-vp9", "-b:v", "%dk" % roundi(mbit * 1000.0), "-deadline", "realtime", "-cpu-used", "6", "-row-mt", "1", "-pix_fmt", "yuv420p"])
	if audio:
		var af := "asetpts=PTS-STARTPTS"
		if skip_frames > 0: af = "atrim=start=%.4f,asetpts=PTS-STARTPTS" % (float(skip_frames) / float(fps))
		a.append_array(["-af", af, "-c:a", c.audio, "-b:a", "128k", "-ac", "2"])
	else: a.append("-an")
	if c.ext == "mp4": a.append_array(["-movflags", "+faststart"])
	a.append(out)
	return a

static func extension() -> String: return str(video_codec().get("ext", "avi"))

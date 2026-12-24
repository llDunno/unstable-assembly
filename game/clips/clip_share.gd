class_name ClipShare
extends RefCounted
## OWNER H. Sharing a finished clip (docs/LOOP_AND_CLIPS.md section C). Every share is one explicit click for one clip.
## Nothing is posted automatically and no platform API is used. The Discord webhook address is typed or pasted by the
## player, lives only in user://share.cfg on this computer, is never printed, logged or sent to a game server, and is
## accepted only for https://discord.com/api/webhooks/ or https://discordapp.com/api/webhooks/.
const CFG := "user://share.cfg"
const DISCORD_LIMIT := 10 * 1024 * 1024        ## bytes: the safe target for a free server (the real limit has changed over time)
const SITES := {
	"youtube": {"label": "YouTube", "url": "https://www.youtube.com/upload", "preset": "hd", "watermark": true},
	"tiktok": {"label": "TikTok", "url": "https://www.tiktok.com/upload", "preset": "vertical", "watermark": false},
	"x": {"label": "X", "url": "https://x.com/compose/post", "preset": "discord", "watermark": true},
	"reddit": {"label": "Reddit", "url": "https://www.reddit.com/submit", "preset": "discord", "watermark": true},
}
## Tests only: replaces the destination of an upload with a local fake server. Never set by the game.
static var test_destination := ""

# --- local actions -------------------------------------------------------------------------------------------------------
static func show_in_folder(file: String) -> void:
	OS.shell_show_in_file_manager(ProjectSettings.globalize_path(file) if file.begins_with("user://") else file, true)

static func open_file(file: String) -> void:
	OS.shell_open(ProjectSettings.globalize_path(file) if file.begins_with("user://") else file)

## Puts the file itself on the clipboard (Windows: as a file, so it can be pasted into a chat or a mail). Elsewhere, or when
## it fails, the path is copied as text. Returns true when the file was copied as a file.
static func copy_file(file: String) -> bool:
	var p := ProjectSettings.globalize_path(file) if file.begins_with("user://") else file
	if OS.get_name() == "Windows":
		var out := []
		var code := OS.execute("powershell", ["-NoProfile", "-NonInteractive", "-Command", "Set-Clipboard -LiteralPath '%s'" % p.replace("'", "''").replace("/", "\\")], out, true, false)
		if code == 0: return true
	elif OS.get_name() == "Linux":
		var uri := "file://" + p
		if OS.execute("sh", ["-c", "printf '%s\\n' \"$0\" | (wl-copy -t text/uri-list 2>/dev/null || xclip -selection clipboard -t text/uri-list 2>/dev/null)", uri], [], true, false) == 0: return true
	DisplayServer.clipboard_set(p)
	return false

static func open_site(key: String) -> void:
	OS.shell_open(str(SITES[key].url))

# --- the webhook address ---------------------------------------------------------------------------------------------------
static func valid_webhook(url: String) -> bool:
	var re := RegEx.new()
	re.compile("^https://(discord|discordapp)\\.com/api/webhooks/[0-9]{5,25}/[A-Za-z0-9_\\-]{20,120}$")
	return re.search(url.strip_edges()) != null

static func webhook() -> String:
	var c := ConfigFile.new()
	if c.load(CFG) != OK: return ""
	var u := str(c.get_value("discord", "webhook", ""))
	return u if valid_webhook(u) else ""

static func save_webhook(url: String) -> bool:
	url = url.strip_edges()
	if not valid_webhook(url): return false
	var c := ConfigFile.new()
	c.load(CFG)
	c.set_value("discord", "webhook", url)
	return c.save(CFG) == OK

static func forget_webhook() -> void:
	DirAccess.remove_absolute(CFG)

## What the player sees as the destination: the server and the channel number, never the secret part.
static func describe_webhook(url: String) -> String:
	if url == "": return "no address yet"
	var parts := url.split("/")
	return "Discord webhook %s...  (%s)" % [parts[parts.size() - 2].substr(0, 6), parts[2]] if parts.size() > 6 else "Discord webhook"

# --- size handling ------------------------------------------------------------------------------------------------------------
## Video bitrate (kbit/s) that brings a clip of `seconds` under `limit` bytes with 128 kbit/s audio.
static func bitrate_for(limit: int, seconds: float) -> int:
	return maxi(200, int(float(limit) * 8.0 * 0.9 / maxf(seconds, 1.0) / 1000.0) - 128)

static func file_size(p: String) -> int:
	var f := FileAccess.open(p, FileAccess.READ)
	return f.get_length() if f != null else 0

## Arguments for a smaller copy of an MP4 (video re-encoded at `kbps`, audio kept).
static func shrink_args(src: String, dst: String, kbps: int) -> PackedStringArray:
	var c := Ffmpeg.video_codec()
	var a := PackedStringArray(["-hide_banner", "-y", "-i", src, "-c:v", str(c.get("name", "libx264")), "-b:v", "%dk" % kbps])
	if str(c.get("name", "")) == "h264_mf": a.append_array(["-pix_fmt", "nv12"])
	elif str(c.get("name", "")) == "libopenh264": a.append_array(["-pix_fmt", "yuv420p", "-allow_skip_frames", "1"])
	else: a.append_array(["-pix_fmt", "yuv420p"])
	a.append_array(["-c:a", "copy", "-movflags", "+faststart", dst])
	return a

# --- Discord upload ---------------------------------------------------------------------------------------------------------
## One multipart POST of one file to the player's own webhook. Emits done(ok, http_code, message).
class DiscordUpload extends Node:
	signal done(ok: bool, code: int, message: String)
	var _req: HTTPRequest

	func start(url: String, file: String, text: String) -> void:
		var dest := ClipShare.test_destination if ClipShare.test_destination != "" else url
		if ClipShare.test_destination == "" and not ClipShare.valid_webhook(url):
			done.emit(false, 0, "That is not a Discord webhook address."); return
		var f := FileAccess.open(file, FileAccess.READ)
		if f == null: done.emit(false, 0, "The video file is missing."); return
		var bytes := f.get_buffer(f.get_length())
		f.close()
		var boundary := "----byclip%d" % Time.get_ticks_usec()
		var json := JSON.stringify({"content": text.substr(0, 1900), "username": BYTheme.game_name(), "allowed_mentions": {"parse": []}})
		var body := PackedByteArray()
		body.append_array(("--%s\r\nContent-Disposition: form-data; name=\"payload_json\"\r\nContent-Type: application/json\r\n\r\n%s\r\n" % [boundary, json]).to_utf8_buffer())
		body.append_array(("--%s\r\nContent-Disposition: form-data; name=\"files[0]\"; filename=\"%s\"\r\nContent-Type: %s\r\n\r\n" % [boundary, file.get_file().replace("\"", ""), "video/mp4" if file.ends_with(".mp4") else "video/webm"]).to_utf8_buffer())
		body.append_array(bytes)
		body.append_array(("\r\n--%s--\r\n" % boundary).to_utf8_buffer())
		_req = HTTPRequest.new(); _req.timeout = 120.0
		add_child(_req)
		_req.request_completed.connect(_finished)
		var err := _req.request_raw(dest, PackedStringArray(["Content-Type: multipart/form-data; boundary=" + boundary, "User-Agent: UnstableAssembly-clips"]), HTTPClient.METHOD_POST, body)
		if err != OK: done.emit(false, 0, "Could not start the upload (%s)." % error_string(err))

	func _finished(result: int, code: int, _h: PackedStringArray, _b: PackedByteArray) -> void:
		if result != HTTPRequest.RESULT_SUCCESS:
			done.emit(false, 0, "Could not reach Discord (network error %d)." % result)
		elif code >= 200 and code < 300: done.emit(true, code, "Posted.")
		elif code == 413: done.emit(false, code, "The file is too big for this channel.")
		elif code == 404 or code == 401: done.emit(false, code, "Discord does not know this webhook any more. Paste a new address.")
		elif code == 429: done.emit(false, code, "Discord asks to wait a moment. Try again in a minute.")
		else: done.emit(false, code, "Discord refused the upload (code %d)." % code)

class_name ShareDialog
extends Control
## OWNER H. "Post to Discord": shows the clip (still, length, size), the message and the destination before anything is
## sent. One click on "Post" sends this one clip to the webhook the player pasted; the address stays in user://share.cfg.
## A clip over the size limit is first re-encoded smaller (and once more if Discord still says it is too big).
var file := ""
var clip_id := ""
var seconds := 10.0
var default_text := ""
var _hook: LineEdit
var _text: LineEdit
var _status: Label
var _post: Button
var _dest: Label
var _up: ClipShare.DiscordUpload
var _work := ""
var _pid := 0
var _retry := false
var _small := ""

func _ready() -> void:
	UIKit.full_rect(self)
	var dim := ColorRect.new(); dim.color = Color(0, 0, 0, 0.7); UIKit.full_rect(dim); add_child(dim)
	var p := UIKit.panel(); p.custom_minimum_size = Vector2(760, 0); UIKit.centered(self, p)
	var v := UIKit.vbox(10); p.add_child(v)
	v.add_child(UIKit.label("Post to Discord", 34, BYTheme.TEXT, "Display"))
	var row := UIKit.hbox(14); v.add_child(row)
	var thumb := TextureRect.new(); thumb.custom_minimum_size = Vector2(288, 162); thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumb.texture = _still()
	row.add_child(thumb)
	var info := UIKit.vbox(4); row.add_child(info)
	info.add_child(UIKit.label(file.get_file(), 20, BYTheme.TEXT))
	info.add_child(UIKit.muted("%.1f s   %.1f MB" % [seconds, float(ClipShare.file_size(file)) / 1048576.0], 18))
	info.add_child(UIKit.button("Play it first", "", func() -> void: ClipShare.open_file(file)))
	v.add_child(UIKit.caps("Message"))
	_text = UIKit.line_edit("Message that goes with the video", default_text, 200); v.add_child(_text)
	v.add_child(UIKit.caps("Destination"))
	_hook = UIKit.line_edit("Paste your Discord webhook address", ""); _hook.secret = true
	v.add_child(_hook)
	_dest = UIKit.muted("", 16); v.add_child(_dest)
	var saved := ClipShare.webhook()
	if saved != "": _hook.text = saved
	_hook.text_changed.connect(func(_s: String) -> void: _refresh())
	v.add_child(UIKit.muted("In Discord: channel settings, Integrations, Webhooks, Copy Webhook URL. The address stays on this computer, only for sending this video to your channel.", 15))
	_status = UIKit.muted("", 17); v.add_child(_status)
	var btns := UIKit.hbox(10); v.add_child(btns)
	_post = UIKit.button("Post this clip", "Primary", _on_post); _post.custom_minimum_size = Vector2(200, 52); btns.add_child(_post)
	btns.add_child(UIKit.button("Cancel", "", queue_free))
	btns.add_child(UIKit.spacer())
	btns.add_child(UIKit.button("Forget saved address", "", func() -> void: ClipShare.forget_webhook(); _hook.text = ""; _refresh()))
	_refresh()

func _still() -> Texture2D:
	var ff := Ffmpeg.find()
	if ff == "" or not FileAccess.file_exists(file): return null
	var png := ProjectSettings.globalize_path(ClipStore.path("_still", "png"))
	OS.execute(ff, ["-hide_banner", "-y", "-v", "error", "-ss", "%.2f" % (seconds * 0.5), "-i", file, "-frames:v", "1", "-vf", "scale=576:-2", png], [], true, false)
	var img := Image.load_from_file(png)
	return ImageTexture.create_from_image(img) if img != null else null

func _refresh() -> void:
	var ok := ClipShare.valid_webhook(_hook.text)
	_dest.text = "Posting to: " + ClipShare.describe_webhook(_hook.text.strip_edges()) if ok else "Paste a webhook address that starts with https://discord.com/api/webhooks/"
	_post.disabled = not ok or _up != null or _pid != 0

func _on_post() -> void:
	var size_ := ClipShare.file_size(file)
	_post.disabled = true
	if size_ > ClipShare.DISCORD_LIMIT: _shrink(ClipShare.DISCORD_LIMIT)
	else: _send(file)

func _shrink(limit: int) -> void:
	_small = ProjectSettings.globalize_path(ClipStore.path(clip_id + "_discord", file.get_extension()))
	DirAccess.remove_absolute(_small)
	_status.text = "The clip is over %d MB, so a smaller copy is made first..." % (ClipShare.DISCORD_LIMIT / 1048576)
	_pid = ClipRender.start_low(Ffmpeg.find(), ClipShare.shrink_args(file, _small, ClipShare.bitrate_for(limit, seconds)), false)
	if _pid <= 0: _fail("Could not make a smaller copy.")
	set_process(true)

func _process(_dt: float) -> void:
	if _pid != 0 and not OS.is_process_running(_pid):
		_pid = 0
		if ClipShare.file_size(_small) > 1000: _send(_small)
		else: _fail("Could not make a smaller copy of the clip.")

func _send(f: String) -> void:
	ClipShare.save_webhook(_hook.text)
	_status.text = "Sending..."
	_up = ClipShare.DiscordUpload.new(); add_child(_up)
	_up.done.connect(_done.bind(f))
	_up.start(_hook.text.strip_edges(), f, _text.text)

func _done(ok: bool, code: int, msg: String, f: String) -> void:
	_up.queue_free(); _up = null
	if ok: _status.text = "Posted to your Discord channel."; _refresh(); _post.disabled = true; return
	if code == 413 and not _retry:
		_retry = true; _shrink(int(ClipShare.DISCORD_LIMIT * 0.6)); return
	_fail(msg)

func _fail(msg: String) -> void:
	_status.text = msg; _refresh()

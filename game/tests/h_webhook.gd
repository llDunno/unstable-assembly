extends Node
## H test: the Discord upload against a LOCAL fake server only (never a real service). Checks the multipart body, the address
## rules, that the address is stored in user://share.cfg and nowhere else, and the retry at a lower bitrate after a "413".
## Run: ./gd run -- --no-ui --no-save --test=res://tests/h_webhook.gd [--video=path.mp4]
const PORT := 26130
const FAKE_HOOK := "https://discord.com/api/webhooks/123456789012345678/abcdefghijklmnopqrstuvwxyz0123456789ABCDEFG"
var srv := TCPServer.new()
var conns: Array = []              ## [{peer, buf, got}]
var requests: Array = []           ## [{path, ctype, body_size, json, file_size, name}]
var reject_first := false
var _step := 0
var _video := ""

func _ready() -> void:
	get_tree().create_timer(90.0).timeout.connect(func() -> void: _finish(false, "timeout"))
	if srv.listen(PORT, "127.0.0.1") != OK: _finish(false, "port"); return
	ClipShare.test_destination = "http://127.0.0.1:%d/api/webhooks/1/x" % PORT
	_run.call_deferred()

func _process(_dt: float) -> void:
	while srv.is_connection_available(): conns.append({"peer": srv.take_connection(), "buf": PackedByteArray(), "done": false})
	for c: Dictionary in conns:
		if c.done: continue
		var p: StreamPeerTCP = c.peer
		p.poll()
		var n := p.get_available_bytes()
		var buf: PackedByteArray = c.buf
		if n > 0: buf.append_array(p.get_data(n)[1]); c.buf = buf
		var s := buf.get_string_from_ascii()
		var he := s.find("\r\n\r\n")
		if he < 0: continue
		var head := s.substr(0, he)
		var cl := 0
		for line in head.split("\r\n"): if line.to_lower().begins_with("content-length:"): cl = int(line.get_slice(":", 1))
		if buf.size() < he + 4 + cl: continue
		c.done = true
		var body := buf.slice(he + 4)
		var ct := ""
		for line in head.split("\r\n"): if line.to_lower().begins_with("content-type:"): ct = line.get_slice(":", 1).strip_edges()
		var text := body.get_string_from_ascii()
		var js := text.substr(text.find("{"), text.find("}\r\n--") - text.find("{") + 1) if text.contains("{") else ""
		var fs := body.size() - text.find("\r\n\r\n", text.find("files[0]")) - 4 - ("\r\n--%s--\r\n" % ct.get_slice("boundary=", 1)).length()
		requests.append({"path": head.get_slice(" ", 1), "ctype": ct, "body": body.size(), "json": js, "file": fs, "head": head})
		var code := "413 Payload Too Large" if reject_first and requests.size() == 2 else "200 OK"
		p.put_data(("HTTP/1.1 %s\r\nContent-Length: 0\r\nConnection: close\r\n\r\n" % code).to_utf8_buffer())
		p.disconnect_from_host()

func _wait_requests(n: int, secs := 25.0) -> bool:
	var t := 0.0
	while requests.size() < n and t < secs:
		await get_tree().create_timer(0.1).timeout; t += 0.1
	return requests.size() >= n

func _run() -> void:
	# 1. address rules
	var ok := ClipShare.valid_webhook(FAKE_HOOK) and ClipShare.valid_webhook(FAKE_HOOK.replace("discord.com", "discordapp.com"))
	for bad in ["http://discord.com/api/webhooks/123456789/abcdefghijklmnopqrstuvwxyz", "https://evil.example/api/webhooks/123456789/abcdefghijklmnopqrstuvwxyz",
			"https://discord.com.evil.example/api/webhooks/123456789/abcdefghijklmnopqrstuvwxyz", "https://discord.com/api/webhooks/123456789/short", "javascript:alert(1)", ""]:
		if ClipShare.valid_webhook(bad): ok = false; print("[h] accepted a bad address: ", bad.substr(0, 40))
	if not ok: _finish(false, "address rules"); return
	# 2. store
	ClipShare.forget_webhook()
	ClipShare.save_webhook(FAKE_HOOK)
	if ClipShare.webhook() != FAKE_HOOK: _finish(false, "store"); return
	var cfg := FileAccess.get_file_as_string(ClipShare.CFG)
	if not cfg.contains(FAKE_HOOK): _finish(false, "cfg content"); return
	if ClipShare.save_webhook("https://example.org/hook"): _finish(false, "stored a bad address"); return
	# 3. a video file
	_video = str(Config.args.get("video", ""))
	if _video == "" or not FileAccess.file_exists(_video):
		_video = ProjectSettings.globalize_path(ClipStore.path("h_fake_video", "mp4"))
		var f := FileAccess.open(_video, FileAccess.WRITE); var junk := PackedByteArray(); junk.resize(300000)
		for i in junk.size(): junk[i] = (i * 31) & 255
		f.store_buffer(junk); f.close()
	var vsize := ClipShare.file_size(_video)
	# 4. one upload
	var up := ClipShare.DiscordUpload.new(); add_child(up)
	var res := {}
	up.done.connect(func(o: bool, c: int, m: String) -> void: res.ok = o)
	up.start(ClipShare.webhook(), _video, "Look at this @everyone boom")
	up.done.connect(func(o: bool, c: int, m: String) -> void: print("[h] done ", o, " ", c, " ", m))
	if not await _wait_requests(1): _finish(false, "no request"); return
	await get_tree().create_timer(0.3).timeout
	var r: Dictionary = requests[0]
	print("[h] request: path=%s content-type=%s body=%d file=%d json=%s" % [r.path, str(r.ctype).substr(0, 30), r.body, r.file, r.json])
	var good: bool = r.path == "/api/webhooks/1/x" and str(r.ctype).begins_with("multipart/form-data; boundary=") and r.file == vsize and str(r.json).contains("allowed_mentions") and str(r.json).contains("\"parse\":[]") and not str(r.head).contains(FAKE_HOOK.get_slice("/", 6))
	if not good or not res.get("ok", false): _finish(false, "upload content %s" % [res]); return
	# 5. the 413 path through the dialog, with a real mp4 when one is given
	if not _video.ends_with(".mp4") or not Ffmpeg.available():
		print("[h] retry test skipped: no mp4 / ffmpeg"); _finish(true, "webhook"); return
	reject_first = true
	var dlg := ShareDialog.new(); dlg.file = _video; dlg.clip_id = "h_retry"; dlg.seconds = 10.8; dlg.default_text = "retry"
	add_child(dlg)
	await get_tree().process_frame
	dlg._hook.text = FAKE_HOOK
	dlg._refresh()
	dlg._retry = false
	dlg._shrink(ClipShare.DISCORD_LIMIT)              # as if the file were over the limit
	if not await _wait_requests(3, 40.0): _finish(false, "no retry request (%d)" % requests.size()); return
	print("[h] retry sizes: first %d, second %d" % [requests[1].file, requests[2].file])
	_finish(requests[1].file <= ClipShare.DISCORD_LIMIT * 1.1 and requests[2].file < requests[1].file, "413 retry at a lower bitrate")

func _finish(ok: bool, why: String) -> void:
	ClipShare.test_destination = ""
	ClipShare.forget_webhook()
	print("[test] ", "PASS" if ok else "FAIL", " ", why)
	get_tree().quit(0 if ok else 1)

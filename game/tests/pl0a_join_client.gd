extends Node
## Client side of tests/pl0a_join.sh, with the real UI (headless). Stages (--stage=):
##   dialog   wait for the message box and check its title and text:  --expect=<title part>  [--expect-text=<text part>]  [--then-password=<pw>]  [--shot=<png>] (a picture of it)
##   address  type bad things into the join box of the Join screen and check what it says (no connection)
##   hold     stay connected as a player for --limit seconds (takes a slot)
##   banner   join, then print when the "connection lost" banner shows (the shell script kills the server)
var ui: Node
var fails := 0
var t0 := 0.0

func _ready() -> void:
	t0 = Time.get_ticks_msec()
	var limit := float(Config.args.get("limit", 40))
	get_tree().create_timer(limit).timeout.connect(func():
		if str(Config.args.get("stage", "dialog")) == "hold": print("[pl0a-join] held"); get_tree().quit(0)
		else: print("[pl0a-join] FAIL timeout after %.0f s (dialog visible %s)" % [limit, ui.dialog.visible if ui else "?"]); get_tree().quit(1))
	ui = get_tree().get_first_node_in_group("ui_root")
	match str(Config.args.get("stage", "dialog")):
		"dialog": await _dialog()
		"address": _address()
		"hold": return
		"banner": await _banner()

func check(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print("[pl0a-join] ", "ok   " if ok else "FAIL ", what)

func _box() -> Array: return [ui.dialog._title.text, ui.dialog._text.text]

func _dialog() -> void:
	while not ui.dialog.visible: await get_tree().process_frame
	var b := _box()
	print("[pl0a-join] after %.1f s: [%s] %s" % [(Time.get_ticks_msec() - t0) / 1000.0, b[0], b[1]])
	if Config.args.has("shot"):
		await get_tree().create_timer(0.4).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(str(Config.args.shot))
		print("[pl0a-join] picture saved")
	var pw := str(Config.args.get("then-password", ""))
	if pw != "" and ui.dialog._edit.visible:
		check(true, "asked for a password: [%s]" % b[0])
		ui.dialog._accept(pw)
		await get_tree().create_timer(0.5).timeout
		while not ui.dialog.visible: await get_tree().process_frame
		b = _box()
		print("[pl0a-join] second answer: [%s] %s" % [b[0], b[1]])
	check(str(b[0]).containsn(str(Config.args.get("expect", ""))), "title has '%s'" % Config.args.get("expect", ""))
	var et := str(Config.args.get("expect-text", ""))
	if et != "": check(str(b[1]).containsn(et), "text has '%s'" % et)
	check(str(b[1]).length() > 40 or str(b[0]).containsn("password"), "the text says what to try (%d characters)" % str(b[1]).length())
	_end()

func _address() -> void:
	var br: ServerBrowser = ui.browser
	br.visible = true
	var cases := {
		"": "Type a join code", "K7Q-M4U": "cannot be in a join code", "K7Q-M4": "6 characters", "0123456789A": "10",
		"http://203.0.113.5:24565": "web prefix", "192.168.1.300:24565": "four numbers", "192.168.1:24565": "four numbers", "203.0.113.5:abc": "port", "203.0.113.5:99999": "between 1 and 65535",
		"my pc!:24565": "letters, digits"}
	for text: String in cases:
		br._direct.text = text
		br._join_direct()
		var m: String = br._direct_msg.text
		check(m.containsn(cases[text]), "'%s' -> %s" % [text, m])
	for ok_text: String in ["K7Q-M4D", "k7qm4d", "192.168.1.20:24565", "localhost:24565", "00AQK-GPA5P", "example.com"]:
		check(JoinCode.explain_bad(ok_text) == "", "'%s' is accepted" % ok_text)
	_end()

func _banner() -> void:
	while ui.state != "game": await get_tree().process_frame
	print("[pl0a-join] in game, unix %d" % int(Time.get_unix_time_from_system() * 1000.0))
	while not ui.link.shown: await get_tree().process_frame
	print("[pl0a-join] banner shown, unix %d, silence %.2f s, text: %s" % [int(Time.get_unix_time_from_system() * 1000.0), Net.silence(), ui.link._label.text])
	var ended_at := -1.0
	Game.session_ended.connect(func(r: String): ended_at = Time.get_ticks_msec(); print("[pl0a-join] session ended: ", r))
	_end()

func _end() -> void:
	print("[pl0a-join] ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	get_tree().quit(1 if fails else 0)

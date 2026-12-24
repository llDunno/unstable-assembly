extends Node
## H test (run by tests/h_run.sh): privacy of recording.
##   server --scn=denied|open : a dedicated server, with allow_recording off or on and a password
##   bot    --scn=denied      : the client keeps no buffer, F9 refuses, nothing is written
##   bot    --scn=open        : a clip is saved; its file holds no chat text, password, address or identity token; hidden names work
const CHAT := "SECRETCHAT-4711"
var scn := ""
var hub: ReplayHub
var t := 0.0
var _done := false

func _ready() -> void:
	scn = str(Config.args.get("scn", "open"))
	get_tree().create_timer(60.0).timeout.connect(func() -> void: _finish(false, "timeout"))
	if Config.is_dedicated():
		get_tree().create_timer(40.0).timeout.connect(func() -> void: _finish(true, "server done"))
		return
	hub = ReplayHub.new(); add_child(hub)
	Game.session_ready.connect(_ready_in_game)

func _ready_in_game() -> void:
	hub._on_ready()
	await get_tree().create_timer(2.5).timeout
	if scn == "denied": _denied()
	else: _open()

func _denied() -> void:
	var before := ClipStore.list().size()
	var ok: bool = not hub.allowed and not hub.recorder.running and not hub.save_clip() and hub.recorder.extract() == null
	await get_tree().create_timer(0.5).timeout
	ok = ok and ClipStore.list().size() == before and not ReplayHub.recording_allowed()
	_finish(ok, "recording refused: allowed=%s running=%s" % [hub.allowed, hub.recorder.running])

func _open() -> void:
	Game.services.say(CHAT + " hello")
	var local: LocalController = Game.world.players.local
	local.bot = {"move": Vector2(0, 1), "yaw": 1.0}
	await get_tree().create_timer(5.0).timeout
	if not (hub.allowed and hub.recorder.running and ReplayHub.recording_allowed()): _finish(false, "should be recording"); return
	var d := hub.recorder.extract(5.0)
	var path := ProjectSettings.globalize_path("user://h_privacy.byr")
	d.save(path)
	var f := FileAccess.open(path, FileAccess.READ)
	var n := f.get_32()
	var raw := f.get_buffer(f.get_length() - 4).decompress(n, FileAccess.COMPRESSION_ZSTD)
	var text := raw.get_string_from_ascii().to_lower() + raw.get_string_from_utf8().to_lower()
	Identity.ensure_sync()
	var secrets := [CHAT.to_lower(), "pw-secret-9", "127.0.0.1", Identity.uid().substr(0, 24)]
	var leaks := secrets.filter(func(s: String) -> bool: return text.contains(s))
	# hidden names
	var stage := ReplayStage.new(); add_child(stage); stage.setup(d, "none")
	stage.hide_names = true
	stage.me = Net.my_id()
	stage._set_info(Net.my_id(), "MyName", 0, 0, ""); stage._set_info(77, "SomeoneElse", 0, 0, ""); stage._set_info(78, "AndAnother", 0, 0, "")
	var names_ok: bool = stage.display_name(Net.my_id()) == "MyName" and stage.display_name(77) == "Player 1" and stage.display_name(78) == "Player 2" and stage.display_name(77) == "Player 1"
	stage.hide_names = false
	names_ok = names_ok and stage.display_name(77) == "SomeoneElse"
	_finish(leaks.is_empty() and names_ok, "leaks=%s names_ok=%s file=%d bytes" % [leaks, names_ok, n])

func _finish(ok: bool, why: String) -> void:
	if _done: return
	_done = true
	print("[test] ", "PASS" if ok else "FAIL", " ", scn, ": ", why)
	get_tree().quit(0 if ok else 1)

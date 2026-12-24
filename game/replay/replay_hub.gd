class_name ReplayHub
extends Node
## OWNER H. The client side of replays and clips, created once by the interface root: owns the recorder, the F9 key
## ("clip"), highlight toasts, the end-screen highlight, and opens the clip list and editor. Also remembers whether the
## server allows recording (setting allow_recording; it binds this client only).
static var instance: ReplayHub

var recorder: ReplayRecorder
var render: ClipRender
var allowed := true
var best := {}                      ## best highlight of this round: {score, kind, text, pos, peers, t, data}
var end_view: EndView
var last_saved := ""
var _layer: CanvasLayer
var _menu: Control
var _best_score := 0
var _saving := 0

static func recording_allowed() -> bool:
	return instance != null and instance.allowed and instance.recorder.running

func _ready() -> void:
	instance = self
	name = "ReplayHub"
	InputSetup.bind_key("clip", int(Config.setting("bind_clip", KEY_F9)))
	recorder = ReplayRecorder.new(); recorder.name = "Recorder"; add_child(recorder)
	render = ClipRender.new(); render.name = "Render"; add_child(render)
	render.finished.connect(_render_done)
	_layer = CanvasLayer.new(); _layer.layer = 30; add_child(_layer)
	Net.on_client(ReplayMsg.SETTINGS, _cl_settings)
	Net.on_client(ReplayMsg.HIGHLIGHT, _cl_highlight)
	Game.session_started.connect(_on_new_world)
	Game.session_ready.connect(_on_ready)
	Game.session_ended.connect(func(_r: String) -> void: _on_new_world())
	Game.mode_state_changed.connect(_on_state)

func _exit_tree() -> void:
	if instance == self: instance = null

func _ui() -> Node:
	var p := get_parent()
	return p if p != null and "hud" in p else null

func toast(text: String, seconds := 5.0, color := BYTheme.AMBER) -> void:
	var ui := _ui()
	if ui != null and ui.hud != null: ui.hud.toasts.toast(text, seconds, color)
	else: print("[clip] ", text)

# --- session -------------------------------------------------------------------------------------------------------------
func _on_new_world() -> void:
	recorder.stop()
	best = {}; _best_score = 0; allowed = true
	_hide_end()

func _on_ready() -> void:
	if Net.is_dedicated(): return
	allowed = true
	recorder.allow = true
	recorder.start(Game.world)
	Net.to_server(ReplayMsg.QUERY)

func _cl_settings(d: Array) -> void:
	allowed = bool(d[0])
	recorder.allow = allowed
	if not allowed: recorder.stop(); best = {}; _hide_end()

# --- F9 ------------------------------------------------------------------------------------------------------------------
func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.is_action_pressed("clip"): save_clip()

## Remembers the finished video in the clip's file and tells the player when the editor is closed.
func _render_done(ok: bool, file: String, msg: String) -> void:
	if not ok:
		if not _editor_open(): toast(msg, 6.0, BYTheme.RED)
		return
	ClipStore.set_output(render.id, file)
	if _menu != null and _menu.has_method("refresh"): _menu.refresh()
	if not _editor_open(): toast("Your video is ready: %s" % file.get_file(), 7.0, BYTheme.GREEN)

func _editor_open() -> bool:
	return _menu != null and _menu.has_method("editor_open") and _menu.editor_open()

## Saves the last 30 s. Returns false when nothing could be saved.
func save_clip(seconds := ReplayMsg.CLIP_SECONDS) -> bool:
	if not Net.active or Game.world == null:
		toast("Clips are saved while you are in a game."); return false
	if not allowed:
		toast("This server does not allow recording clips.", 5.0, BYTheme.RED); return false
	var d := recorder.extract(seconds)
	if d == null:
		toast("Nothing recorded yet, try again in a moment."); return false
	_saving += 1
	var task := WorkerThreadPool.add_task(func() -> void:
		var id := ClipStore.save_replay(d)
		_saved.call_deferred(id, d))
	return task >= 0

func _saved(id: String, d: ReplayData) -> void:
	_saving -= 1
	if id == "": toast("Could not save the clip (disk full?).", 6.0, BYTheme.RED); return
	last_saved = id
	var key := KeyNames.key(int(Config.setting("bind_clip", KEY_F9)))
	toast("Clip saved: %d s.  Edit and export it from Clips in the pause menu." % roundi(float(d.meta.t_out) - float(d.meta.t_in)), 6.0, BYTheme.GREEN)
	if _menu != null and _menu.has_method("refresh"): _menu.refresh()
	print("[clip] saved ", id, " (", key, ")")

# --- highlights ----------------------------------------------------------------------------------------------------------
func _cl_highlight(d: Array) -> void:
	if not recorder.running or not allowed: return
	var kind: String = d[0]; var score: int = d[1]; var text: String = d[2]; var pos: Vector3 = d[3]; var peers: Array = d[4]
	recorder.mark(kind, score, text, pos)
	if Net.my_id() in peers:
		toast("%s  -  %s saves that" % [text, KeyNames.key(int(Config.setting("bind_clip", KEY_F9)))], 6.0, BYTheme.AMBER)
	if score >= _best_score:
		_best_score = score
		var te := recorder.now()
		get_tree().create_timer(4.0).timeout.connect(_capture.bind(kind, score, text, pos, peers, te))

func _capture(kind: String, score: int, text: String, pos: Vector3, peers: Array, te: float) -> void:
	if score != _best_score or not recorder.running: return
	var d := recorder.extract(12.0, te + 4.0)
	if d == null: return
	best = {"score": score, "kind": kind, "text": text, "pos": pos, "peers": peers, "t": te, "data": d}

func _on_state(s: Dictionary) -> void:
	var end: bool = int(s.get("phase", 0)) == GameMode.Phase.END and str(s.get("mode", "")) != "sandbox"
	if not end: _hide_end(); return
	if end_view != null or not allowed or not recorder.running: return
	if best.is_empty() and _best_score > 0: _capture_now()
	if best.is_empty(): return
	end_view = EndView.new()
	add_child(end_view)
	end_view.show_highlight(best)

func _capture_now() -> void:
	var d := recorder.extract(12.0)
	if d != null and not recorder.highlights().is_empty():
		var h: Array = recorder.highlights().back()
		best = {"score": h[2], "kind": h[1], "text": h[3], "pos": h[4], "peers": [], "t": h[0], "data": d}

func _hide_end() -> void:
	if end_view != null:
		end_view.queue_free(); end_view = null

# --- menus ---------------------------------------------------------------------------------------------------------------
func open_clips() -> void:
	if _menu != null: return
	var m := ClipMenu.new()
	m.hub = self
	m.theme = BYTheme.build()   # this layer is outside the interface root, which carries the theme
	_menu = m
	_layer.add_child(m)
	Engine.set_meta("ui_modal", true)
	m.closed.connect(func() -> void:
		_menu = null
		Engine.set_meta("ui_modal", false)
		m.queue_free())

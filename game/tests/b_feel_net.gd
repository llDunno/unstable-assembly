extends Node
## A client answers a click before the server does. Run through tests/b_feel_net.sh: dedicated server (its aim and tool
## messages arrive 30 ms late) and one client (server messages to it arrive 30 ms late), i.e. 60 ms added round trip.
## The client presses the physgun button with a real mouse event over a prop and over nothing, and counts rendered
## frames until the gun reacts and until the server's answer (the prop is held) arrives.
const T := preload("res://tests/b_util.gd")
var lag := 0.06
var w: World
var l: LocalController

func _ready() -> void:
	lag = float(Config.args.get("lag", 60)) * 0.001
	if Config.is_dedicated():
		w = Game.world
		var f := StaticBody3D.new(); f.collision_layer = Layers.WORLD; f.collision_mask = 0; f.set_meta("kind", "decor")
		var cs := CollisionShape3D.new(); var s := BoxShape3D.new(); s.size = Vector3(300, 2, 300); cs.shape = s; cs.position = Vector3(0, -1, 0); f.add_child(cs); w.add_child(f)
		for msg in [PropNet.TOOL_AIM, PropNet.TOOL_REQ]:
			var h: Array = Net._server_h[msg]
			var orig: Callable = h[0]
			h[0] = func(peer: int, d: Array) -> void:
				await get_tree().create_timer(lag * 0.5).timeout
				if orig.is_valid(): orig.call(peer, d)
		return
	get_tree().create_timer(60.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "b_feel_net"))
	Game.session_ready.connect(_go, CONNECT_ONE_SHOT)

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _mouse(down: bool) -> void:
	var e := InputEventMouseButton.new(); e.button_index = MOUSE_BUTTON_LEFT; e.pressed = down; e.position = Vector2(100, 100); Input.parse_input_event(e)

func _gun() -> float:
	var v := w.tools.current_view()
	if v == null or v.gun == null or v.gun.tool_anim == null: return 0.0
	var a: ToolGunAnim = v.gun.tool_anim
	return a._trig + a._claw + a.glow + a._screen + v.gun._kick

func _go() -> void:
	await _wait(1.5)
	w = Game.world; l = w.players.local
	var f := StaticBody3D.new(); f.collision_layer = Layers.WORLD; f.collision_mask = 0; f.set_meta("kind", "decor")
	var cs := CollisionShape3D.new(); var s := BoxShape3D.new(); s.size = Vector3(300, 2, 300); cs.shape = s; cs.position = Vector3(0, -1, 0); f.add_child(cs); w.add_child(f)
	await _wait(2.0)
	for msg: int in Net._client_h.keys():
		if msg < 40 or msg > 79: continue
		var orig: Callable = Net._client_h[msg]
		Net._client_h[msg] = func(d: Array) -> void:
			await get_tree().create_timer(lag * 0.5).timeout
			if orig.is_valid(): orig.call(d)
	Game.set_slot(0, "tool:physgun"); Game.select(0)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Engine.max_fps = 60
	await _wait(0.5)
	var eye := l.eye_pos()
	w.props.request_spawn("proto_box_a", eye + Vector3(0, 0, -5), 0.0, true)
	var prop: Prop = null
	for i in 30:
		await _wait(0.1)
		for p: Prop in w.props.props.values(): prop = p
		if prop != null: break
	T.ok(prop != null, "a prop to aim at")
	await _wait(1.0)
	var d := (prop.global_position - l.eye_pos()).normalized()
	l.yaw = atan2(-d.x, -d.z); l.pitch = asin(d.y)
	await _wait(0.6)
	# over the prop
	var f0 := Engine.get_process_frames(); var g0 := _gun(); var t0 := Time.get_ticks_usec()
	_mouse(true)
	var react := -1; var reply := -1; var react_ms := 0.0; var reply_ms := 0.0
	for i in 60:
		await get_tree().process_frame
		var n := Engine.get_process_frames() - f0
		if react < 0 and (absf(_gun() - g0) > 0.01 or w.tools.feedback.clicked >= 0 and n >= 1): react = n; react_ms = (Time.get_ticks_usec() - t0) / 1000.0
		if reply < 0 and prop.held_by == Net.my_id(): reply = n; reply_ms = (Time.get_ticks_usec() - t0) / 1000.0
		if react >= 0 and reply >= 0: break
	_mouse(false)
	print("[b] click over a prop: the gun reacted %d frames (%.0f ms) after the click, the server's answer arrived %d frames (%.0f ms) after it" % [react, react_ms, reply, reply_ms])
	T.ok(react >= 0 and react <= 2 and reply > react + 2, "the client answers first (frame +%d against frame +%d with 60 ms added round trip)" % [react, reply])
	T.ok(w.tools.feedback.clicked == ToolFeedback.Outcome.HIT, "and the answer is HIT")
	await _wait(1.0)
	# over nothing
	l.pitch = 0.9; await _wait(0.5)
	var g1 := _gun(); var f1 := Engine.get_process_frames()
	_mouse(true)
	var r2 := -1
	for i in 10:
		await get_tree().process_frame
		if absf(_gun() - g1) > 0.01: r2 = Engine.get_process_frames() - f1; break
	_mouse(false)
	T.ok(r2 >= 0 and r2 <= 2 and w.tools.feedback.clicked == ToolFeedback.Outcome.NONE, "a click over nothing is answered too (NONE in frame +%d)" % r2)
	T.finish(get_tree(), "b_feel_net")

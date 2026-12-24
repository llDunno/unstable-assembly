extends Node
## Team V6: pictures of the replay table. ./gd shot 60 -- --host --map=meadow --port=33774 --no-ui --no-save --test=res://tests/v6_holo_shot.gd
## A tower of crates falls over; the last seconds are put on a table; the camera looks at the table at two moments of the loop.
func _ready() -> void:
	get_tree().create_timer(55.0).timeout.connect(func() -> void: print("[test] FAIL shot timeout"); get_tree().quit(1))
	_run()

func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../shot_holo_%s.png" % name)
	print("[shot] saved ", name)

func _run() -> void:
	await get_tree().create_timer(2.5).timeout
	var w := Game.world
	var me: PlayerInfo = Game.players[1]
	var ctl: LocalController = w.players.local
	var at := me.position
	var tower := at + Vector3(10, 0, -3)
	var ground: float = at.y
	var rec := ReplayRecorder.new(); add_child(rec); rec.allow = true; rec.start(w)
	var h: HoloHub = w.logic.holo
	h.recorder_override = rec
	await get_tree().create_timer(1.0).timeout
	for lv in 5:
		for k in 3:
			w.props.spawn("city_box_a", Transform3D(Basis(Vector3.UP, 0.2 * lv), Vector3(tower.x + (k - 1) * 1.3, ground + 0.7 + lv * 1.3, tower.z)), 0, false)
	await get_tree().create_timer(1.5).timeout
	var ball := w.props.spawn("city_box_b", Transform3D(Basis(), Vector3(tower.x + 9, ground + 2.0, tower.z)), 0, false)
	ball.linear_velocity = Vector3(-16, 3, 0)
	await get_tree().create_timer(4.0).timeout
	var table := w.props.spawn("gadget_holotable", Transform3D(Basis(Vector3.UP, 0.0), Vector3(at.x, at.y - 0.15, at.z - 3.4)), 0, true)
	h.put_from_recorder(table.pid, 7.0, true, tower + Vector3(0, 3, 0))
	var ok := false
	for i in 80:
		await get_tree().create_timer(0.1).timeout
		if h.views.has(table.pid): ok = true; break
	if not ok: print("[test] FAIL no view"); get_tree().quit(1); return
	ctl.yaw = 0.0; ctl.pitch = -0.5
	await get_tree().create_timer(1.0).timeout
	await _snap("a")
	h.control(table.pid, "restart")
	await get_tree().create_timer(3.2).timeout
	await _snap("b")
	h.panel.open_table(table.pid, true, me.name)
	await get_tree().create_timer(0.3).timeout
	await _snap("panel")
	h.panel.open_table(table.pid, true, "Another player", false)
	await get_tree().create_timer(0.3).timeout
	await _snap("panel_locked")
	get_tree().quit(0)

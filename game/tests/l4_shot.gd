extends Node
## Pictures of AI access: ./gd shot 60 -- --host --map=meadow --port=31330 --no-save --allow_ai=all --test=res://tests/l4_shot.gd
## Writes shot_l4_<name>.png next to the work folder.
var ui: CanvasLayer

func _ready() -> void:
	get_tree().create_timer(55.0).timeout.connect(func(): print("[l4shot] timeout"); get_tree().quit(1))
	for c in get_parent().get_children(): if c is CanvasLayer and c.has_method("enter_game_view"): ui = c
	_go.call_deferred()

func _snap(name: String, frames := 8) -> void:
	for _i in frames: await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("res://../shot_l4_%s.png" % name)
	print("[l4shot] saved ", name)

func _go() -> void:
	for _i in 8: await get_tree().process_frame
	while Game.me() == null or not Game.me().ready or ui.state != "game": await get_tree().process_frame
	await get_tree().create_timer(1.5).timeout
	var a := AiAccess.instance
	var token := a.regenerate_token()
	a.set_port(31331)
	a.set_area("build", true); a.set_area("chips", true)
	a.set_on(true)
	await get_tree().create_timer(1.0).timeout
	# the settings page, with a fresh token shown once
	ui.settings.visible = true
	ui.settings._page("ai")
	await get_tree().process_frame
	for n in ui.settings.find_children("*", "LineEdit", true, false): if (n as LineEdit).placeholder_text.begins_with("The token"): (n as LineEdit).text = token
	await _snap("settings")
	ui.settings.visible = false
	# the game with the AI badge, a marked player and AI-made props
	var w := Game.world
	var me := w.players.local.global_position
	var fake := PlayerInfo.new(); fake.id = 77; fake.name = "Ada"; fake.ready = true; fake.alive = true
	Game.players[77] = fake
	var rp := RemotePlayer.new(77)
	w.add_child(rp)
	rp.reset(me + Vector3(2.5, 0, -4), PI)
	w.players._remotes[77] = rp
	a.marks[77] = true
	var props: Array = []
	for def in ["gadget_button", "gadget_chip", "gadget_door"]:
		var p := w.props.spawn(def, Transform3D(Basis(), me + Vector3(-1.5 + props.size() * 1.6, 0.6, -3)), 1, true)
		props.append(p.pid); a.ai_objects[p.pid] = true
	w.players.local.yaw = 0.0; w.players.local.pitch = -0.12
	await get_tree().create_timer(1.0).timeout
	var c := L4Client.new(get_tree(), 31331, token)
	var r := await c.sc("world_look", {"radius": 12})
	print("[l4shot] world_look ok=", r.ok)
	await _snap("badge", 20)
	var sh := await c.tool("screenshot", {"width": 800})
	var img_ok := false
	for part in sh.get("content", []):
		if part.type == "image":
			var png := Marshalls.base64_to_raw(part.data)
			var img := Image.new()
			img_ok = img.load_png_from_buffer(png) == OK and img.get_width() == 800
			img.save_png("res://../shot_l4_ai_view.png")
	print("[l4shot] screenshot tool returned an image: ", img_ok, " hidden layers restored: ", ui.visible)
	var target := w.props.get_prop(props[1]).global_position
	var dir := (target - w.players.local.eye_pos()).normalized()
	w.players.local.yaw = atan2(-dir.x, -dir.z); w.players.local.pitch = asin(dir.y)
	await _snap("aim", 25)
	w.players.local.pitch = -0.12
	# the confirmation prompt
	a.ask("Remove objects", "The AI wants to remove 25 objects. Allow it?")
	await _snap("confirm", 10)
	a.ui.press(false)
	await get_tree().process_frame
	# scoreboard and pause menu
	a.marks[1] = true
	ui.scoreboard.refresh(); ui.scoreboard.visible = true
	await _snap("scoreboard", 8)
	ui.scoreboard.visible = false
	ui.pause.visible = true
	ui.pause.refresh()
	await _snap("pause", 8)
	get_tree().quit(0)

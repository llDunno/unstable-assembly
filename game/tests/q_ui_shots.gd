extends Node
## Q: pictures and checks of the screens this wave touched. Needs a listen host:
## ./gd shot 70 -- --host --port=26060 --no-save --map=yard --test=res://tests/q_ui_shots.gd
## Saves shots/q_*.png and prints [q] ok / FAIL lines.
var ui: CanvasLayer
var _fails := 0

func _check(ok: bool, what: String) -> void:
	print("[q] ", "ok   " if ok else "FAIL ", what)
	if not ok: _fails += 1

func _snap(name: String, frames := 8) -> void:
	for _i in frames: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../shots/q_%s.png" % name)

func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func(): print("[q] FAIL timeout"); get_tree().quit(1))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://").path_join("../shots"))
	for c in get_parent().get_children(): if c is CanvasLayer: ui = c
	while Game.me() == null or not Game.me().ready or ui.state != "game": await get_tree().process_frame
	await get_tree().create_timer(2.0).timeout
	_fake()
	await _scoreboard()
	await _announce()
	await _vote()
	await _yard_hud()
	print("[q] ", "PASS" if _fails == 0 else "FAIL")
	get_tree().quit(1 if _fails else 0)

func _fake() -> void:
	Game.me().name = "Robin"; Game.me().score = 4; Game.me().kills = 3
	var names := ["Ada", "Bolt", "Cleo", "Dax"]
	for i in names.size():
		var p := PlayerInfo.new()
		p.id = 101 + i; p.name = names[i]; p.score = 5 - i; p.kills = i + 1; p.deaths = i; p.ping = 20 + i * 40; p.alive = true; p.ready = true
		p.alias = "alias%d" % i; p.admin = i == 0
		Game.players[p.id] = p
	var rec := Game.services.records
	rec.view = {"yard|sandbox|height": {"name": "Ada", "value": 14.2, "date": "2026-12-20"}, "yard|brawl|kill_run": {"name": "Robin", "value": 6.0, "date": "2026-12-21"}}
	rec.tonight = {"alias0": [2, 1], "alias1": [0, 3], "alias2": [1, 1]}
	rec.changed.emit()
	Game.services.social.entries = {"alias1": {"name": "Bolt", "mute": true, "block": false}, "alias2": {"name": "Cleo", "mute": false, "block": true}}

func _scoreboard() -> void:
	ui.scoreboard.refresh(); ui.scoreboard.visible = true
	await _snap("scoreboard")
	var cells: Dictionary = ui.scoreboard._cells
	_check(cells.size() == 5, "five rows (%d)" % cells.size())
	var bolt: Dictionary = cells[102]; var cleo: Dictionary = cells[103]; var ada: Dictionary = cells[101]
	_check(str(bolt.name.text).contains("[muted]") and bolt.mute.text == "Unmute", "Bolt shows as muted")
	_check(str(cleo.name.text).contains("[blocked]") and cleo.block.text == "Unblock", "Cleo shows as blocked")
	_check(ada.kick.disabled and not bolt.kick.disabled, "an admin cannot be vote-kicked, others can")
	_check(str(ada.tonight.text) == "2-1" and ui.scoreboard._tonight.visible, "Tonight column and line")
	_check(not (cells[Net.my_id()] as Dictionary).has("mute"), "no buttons on my own row")
	# a plain tap on the buttons, no keys
	var before: int = ui.scoreboard._rows.get_child_count()
	(ada.mute as Button).pressed.emit()
	_check(Game.services.social.is_muted("alias0"), "tapping Mute mutes Ada (stored by alias)")
	_check(ui.scoreboard._rows.get_child_count() == before, "the rows were not rebuilt under the finger")
	(ada.mute as Button).pressed.emit()
	ui.scoreboard.visible = false

func _announce() -> void:
	Game.announced.emit("FIGHT!", Color(1, 0.8, 0.2), 30.0)
	await get_tree().create_timer(0.8).timeout
	_check(ui.hud._announce.visible and ui.hud._announce.modulate.a > 0.5, "the announcement shows with no menu open")
	ui.spawn.visible = true
	await _snap("spawn_announce", 10)
	_check(not ui.hud._announce.visible, "the announcement is hidden while the spawn menu is open")
	ui.spawn.visible = false
	for _i in 4: await get_tree().process_frame
	_check(ui.hud._announce.visible, "and comes back when it closes")

func _vote() -> void:
	Game.mode_state = {"mode": "brawl", "title": "Blaster Brawl", "phase": 3, "time": 10.0, "teams": [0, 0, 0], "objective": "", "uses_teams": false,
		"result": {"title": "Ada wins!", "text": "15 kills", "winners": [101]},
		"vote": {"options": [["arena", "brawl", "Rematch: Blaster Brawl on Arena"], ["town", "brawl", "Blaster Brawl on Town"], ["town", "prophunt", "Prop Hunt on Town"]], "counts": [3, 1, 0]}}
	Game.mode_state_changed.emit(Game.mode_state)
	await _snap("vote")
	var first: Button = ui.round_panel._opts.find_children("*", "Button", true, false)[0]
	_check(str(first.text).begins_with("> Rematch"), "the Rematch is the pre-selected first option (%s)" % first.text)
	ui.round_panel.visible = false

func _yard_hud() -> void:
	ui.yard._on_state([JSON.stringify({"done": [true, false, false], "goals": YardGuide.GOALS}).to_utf8_buffer()])
	Game.mode_state = {"mode": "sandbox", "title": "Sandbox", "phase": 2, "time": -1.0, "teams": [0, 0, 0], "objective": "", "uses_teams": false, "result": {}}
	Game.mode_state_changed.emit(Game.mode_state)
	await _snap("yard_hud", 12)
	_check(ui.yard.visible, "the Yard goals are visible")

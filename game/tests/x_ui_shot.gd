extends Node
## Screenshots of the HUD (goal box, toasts, health), the Settings player page and the Clips screen.
## ./gd shot 100 -- --host --port=28354 --no-save --map=yard --mode=sandbox --test=res://tests/x_ui_shot.gd --out=after
var ui: Node
func _wait(s: float) -> void: await get_tree().create_timer(s).timeout
func _shot(n: String) -> void:
	await get_tree().process_frame; await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../shots/%s_%s.png" % [str(Config.args.get("out", "x")), n])

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://").path_join("../shots"))
	get_tree().create_timer(95.0).timeout.connect(func(): print("[x] TIMEOUT"); get_tree().quit(1))
	for ch in get_parent().get_children(): if ch.get("hud") != null: ui = ch
	_run.call_deferred()

func _run() -> void:
	while Game.me() == null or not Game.me().ready or ui.state != "game": await get_tree().process_frame
	await _wait(3.0)
	ui.hud.toasts.toast("Done: Fire the catapult", 9.0, BYTheme.GREEN)
	await _wait(0.6)
	await _shot("hud_full")
	Game.me().health = 55
	await _wait(0.3)
	await _shot("hud_55")
	ui.settings.visible = true
	ui.settings._page("player")
	await _wait(1.0)
	await _shot("settings_player")
	ui.settings.visible = false
	ReplayHub.instance.open_clips()
	await _wait(1.0)
	await _shot("clips")
	print("[x] DONE")
	get_tree().quit(0)

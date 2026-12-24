extends Node
## Screenshots for the join-code relay: the host dialog with the option, the joining screen with a status line, and the Tab screen with the code.
##   ./gd shot 50 -- --no-save --relay-address=127.0.0.1:31294 --test=res://tests/l3_shot.gd --shots=host,joining
##   ./gd shot 60 -- --no-save --host --relay-address=127.0.0.1:31294 --relay-enabled=true --test=res://tests/l3_shot.gd --shots=tab   (relay running)
var ui: CanvasLayer

func _ready() -> void:
	get_tree().create_timer(45.0).timeout.connect(func(): print("[shot] timeout"); get_tree().quit(1))
	for c in get_parent().get_children(): if c is CanvasLayer: ui = c
	for _i in 8: await get_tree().process_frame
	for name in str(Config.args.get("shots", "host")).split(","): await call("_s_" + name)
	get_tree().quit(0)

func _snap(name: String) -> void:
	for _i in 12: await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("res://../deliver/l3_%s.png" % name)
	print("[shot] saved ", name)

func _s_host() -> void:
	ui.main.host.emit()
	await _snap("host_dialog")

func _s_joining() -> void:
	ui._set_state("loading")
	ui.loading.begin("Joining", "A direct link did not work. Going through the relay...")
	await _snap("joining")
	ui._set_state("menu")

func _s_tab() -> void:
	while Game.me() == null or not Game.me().ready or ui.state != "game": await get_tree().process_frame
	while not (Game.services.relay_host != null and Game.services.relay_host.is_ready()): await get_tree().process_frame
	ui.scoreboard.refresh(); ui.scoreboard.visible = true
	await _snap("tab_code")

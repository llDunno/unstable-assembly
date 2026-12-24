extends Node
## T: end screen with the highlight behind result panel and vote. ./gd shot 90 -- --host --map=arena --mode=brawl --port=28220 --test=res://tests/t_end_shot.gd --out=end
func _ready() -> void:
	get_tree().create_timer(80.0).timeout.connect(func(): print("[t] TIMEOUT"); get_tree().quit(1))
	if Game.me() != null and Game.me().ready: _go.call_deferred()
	else: Game.session_ready.connect(_go)
func _shot(n: String) -> void:
	await get_tree().process_frame; await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("res://../shots/%s_%s.png" % [str(Config.args.get("out", "end")), n])
	print("[t] shot ", n)
func _go() -> void:
	await get_tree().create_timer(3.0).timeout
	var w := Game.world
	var me: PlayerInfo = Game.me()
	var base := w.players.local.global_position
	for i in 3:
		me.kills += 1
		await get_tree().create_timer(0.3).timeout
	for i in 8: w.props.spawn("proto_box_a", Transform3D(Basis(), base + Vector3(3 + i * 0.3, 2.0 + i, 5)))
	await get_tree().create_timer(2.0).timeout
	var hud = get_tree().get_first_node_in_group("ui_root").hud   # the kill feed rows: names must have width (they were 1 px wide)
	hud._on_kill("Ada", "Bolt", "Blaster"); hud._on_kill("Bolt", "Player", "Repeater"); hud._on_kill("", "Cleo", "Fall")
	await get_tree().create_timer(0.5).timeout
	await _shot("play")
	w.mode.end_round({"title": "Brawl over", "text": "Host wins", "winners": [1]}, 60.0)
	await get_tree().create_timer(2.0).timeout
	print("[t] hub end_view=", ReplayHub.instance.end_view, " best=", ReplayHub.instance.best.get("kind", "none"), " phase=", w.mode.phase)
	await _shot("end1")
	# the highlight plate sits clear of the You win chip and of the end panel (it once lay half behind the chip)
	var ev: EndView = ReplayHub.instance.end_view
	var chip: Control = RoundResult._chip
	if ev != null and ev._label != null and chip != null and is_instance_valid(chip):
		var lr := ev._label.get_global_rect(); var cr := chip.get_global_rect()
		print("[t] highlight plate ", lr, " chip ", cr, " overlap ", lr.intersects(cr))
		if lr.intersects(cr): print("[t] FAIL highlight plate overlaps the chip"); get_tree().quit(1); return
	await get_tree().create_timer(7.0).timeout
	await _shot("end2")
	print("[t] hub end_view=", ReplayHub.instance.end_view)
	get_tree().quit(0)

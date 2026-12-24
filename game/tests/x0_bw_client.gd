extends Node
## One of sixteen bots (x0_bw.sh): a different build, clothes, colours, sliders and accessories; every fourth one also wears an item
## it made itself. It stays about 25 seconds, then leaves.
const U := preload("res://tests/x0_util.gd")

func _ready() -> void:
	get_tree().create_timer(90.0).timeout.connect(func(): print("[bw] FAIL timeout"); get_tree().quit(1))
	var n := int(Config.args.get("idx", 0))
	var t := 0.0
	while (Game.me() == null or not Game.me().ready) and t < 30.0:
		await get_tree().create_timer(0.2).timeout; t += 0.2
	if Game.me() == null: get_tree().quit(1); return
	var o := U.look(n)
	await get_tree().create_timer(0.5 + n * 0.25).timeout
	while WardrobeHub.seconds_until_change() > 0.0: await get_tree().create_timer(0.2).timeout
	WardrobeHub.wear(o)
	print("[bw] bot %d wears %d pieces%s" % [n, o.acc.size(), " with a made item" if o.custom_keys().size() > 0 else ""])
	await get_tree().create_timer(28.0).timeout
	get_tree().quit(0)

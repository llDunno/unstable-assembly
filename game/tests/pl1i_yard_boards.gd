extends Node
## Review fix: the Yard's own signs were not in the group "label_boards", so the green "running" chip label of the lamp counter was drawn over the text of its sign
## ("Press the button" read "ess the button"). Every sign of the Yard now tells the world labels where its text is.
##   APPDATA=<fresh folder> ./gd run -- --host --map=yard --mode=sandbox --port=34439 --no-save --test=res://tests/pl1i_yard_boards.gd
func _ready() -> void:
	get_tree().create_timer(40.0).timeout.connect(func(): print("[pl1i_yard] FAIL timeout"); get_tree().quit(1))
	while Game.world == null or Game.me() == null or not Game.me().ready: await get_tree().process_frame
	await get_tree().create_timer(1.0).timeout
	var boards := get_tree().get_nodes_in_group("label_boards")
	var sized := boards.filter(func(b: Node) -> bool: return b.has_meta("label_board") and (b.get_meta("label_board") as Vector2).x > 0.2)
	var want := 6   # maps/yard.gd _signs(): welcome, door, catapult, lamp counter, ramp, target range
	var ok: bool = sized.size() >= want
	print("[pl1i_yard] ", "PASS" if ok else "FAIL", " %d signs in the Yard, %d of them keep the world labels off their text" % [want, sized.size()])
	get_tree().quit(0 if ok else 1)

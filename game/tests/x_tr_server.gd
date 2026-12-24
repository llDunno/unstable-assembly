extends Node
## Regression (Turncoat): a saboteur kills a crew member; no client may learn the killer from the wire. Server half.
func _ready() -> void:
	get_tree().create_timer(100.0).timeout.connect(func() -> void: print("[x] server timeout"); get_tree().quit(1))
	_run()

func _until(pred: Callable, timeout: float) -> bool:
	var t := Time.get_ticks_msec()
	while not pred.call() and Time.get_ticks_msec() - t < timeout * 1000.0: await get_tree().create_timer(0.1).timeout
	return pred.call()

func _run() -> void:
	await _until(func() -> bool: return Game.players.values().filter(func(p: PlayerInfo) -> bool: return p.ready).size() >= 3, 50.0)
	var m = Game.world.mode
	await _until(func() -> bool: return m.phase == GameMode.Phase.PLAY and Game.players.values().all(func(p: PlayerInfo) -> bool: return m.role_of(p) != ""), 60.0)
	await get_tree().create_timer(2.0).timeout
	var sab: PlayerInfo = null; var crew: PlayerInfo = null
	for p: PlayerInfo in Game.players.values():
		if m.role_of(p) == "saboteur" and sab == null: sab = p
	for p: PlayerInfo in Game.players.values():
		if p != sab and p.name != "Obs" and crew == null: crew = p
	if sab == null or crew == null: print("[x] FAIL could not pick roles"); get_tree().quit(1); return
	print("[x] saboteur ", sab.name, " kills ", crew.name)
	Game.world.combat.damage(crew, 500, sab, "blaster", Vector3.ZERO)
	await get_tree().create_timer(1.0).timeout
	print("[x] server: saboteur kills=", sab.kills, " score=", sab.score)
	print("[x] ", "PASS server credit hidden" if sab.kills == 0 and sab.score == 0 else "FAIL server credited the kill")
	await get_tree().create_timer(3.0).timeout
	get_tree().quit(0)

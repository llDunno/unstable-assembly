extends Node
## Regression: in a mode without ammo only the weapons the server handed out in the loadout can be fired; Sandbox allows all.
## ./gd run -- --host --no-ui --map=arena --mode=gungame --no-save --rule-scale=0.05 --port=28595 --test=res://tests/r_weapon_ids.gd
var _fails := 0
func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func() -> void: print("[r] FAIL timeout"); get_tree().quit(1))
	_run()
func _check(c: bool, t: String) -> void:
	print("[r] ", "ok   " if c else "FAIL ", t); if not c: _fails += 1
func _fires(w: World, p: PlayerInfo, wid: int) -> bool:
	var sp := w.players.server_player(p.id)
	sp.fire_ready = 0.0
	w.combat.weapons.fire(p.id, w.players.eye(p), Vector3.FORWARD, wid)
	return sp.fire_ready > 0.0
func _run() -> void:
	while Game.world == null or Game.world.mode == null or not Game.players.has(1) or not Game.players[1].alive: await get_tree().create_timer(0.2).timeout
	var w := Game.world
	var p: PlayerInfo = Game.players[1]
	while not w.mode.can_use_weapon(p): await get_tree().create_timer(0.3).timeout
	await get_tree().create_timer(1.0).timeout
	var own: Array = p.meta.get("loadout_w", [])
	print("[r] mode ", w.mode.title(), " loadout weapons ", own)
	var free := w.mode.weapons_free()
	var own_id := -1; var other_id := -1
	for k: String in Registry.weapons:
		var id := int(Registry.weapons[k].id)
		if k in own and own_id < 0: own_id = id
		elif not (k in own) and other_id < 0 and Registry.weapons[k].type == "gun": other_id = id
	_check(own_id > 0, "the loadout holds a weapon")
	_check(_fires(w, p, own_id), "the loadout weapon fires")
	_check(_fires(w, p, other_id) == free, "a weapon that was never handed out %s" % ("fires in this mode" if free else "does not fire"))
	print("[r] ", "PASS" if _fails == 0 else "FAIL")
	get_tree().quit(0 if _fails == 0 else 1)

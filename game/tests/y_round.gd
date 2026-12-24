extends Node
## Full matches of Last Zone and Deadlands on a dedicated server with fake players (real managers, real world).
## ./gd run -- --server --port=26420 --no-save --rule-scale=0.05 --map=wasteland --mode=lastzone [--solo=1] --test=res://tests/y_round.gd
## Exit code 0 = pass. Phases run 20 times faster than in the game.
var world: World
var mode
var ps: Array[PlayerInfo] = []
var failures := 0
var mode_id := ""
var solo := false

func _ready() -> void:
	mode_id = str(Config.args.get("mode", "lastzone")); solo = Config.args.has("solo")
	get_tree().create_timer(58.0).timeout.connect(func(): _fail("timeout (phase %s)" % str(mode.phase if mode else "?")); _finish())
	_run.call_deferred()

func _fail(msg: String) -> void:
	failures += 1; print("[y_round] FAIL ", msg)

func _check(ok: bool, msg: String) -> void:
	print("[y_round] ", "ok   " if ok else "FAIL ", msg)
	if not ok: failures += 1

func _finish() -> void:
	print("[y_round] ", "PASS" if failures == 0 else "FAIL", " ", mode_id, " solo=", solo)
	get_tree().quit(0 if failures == 0 else 1)

func _until(cond: Callable, seconds := 20.0) -> bool:
	var t := Time.get_ticks_msec()
	while not cond.call():
		await get_tree().process_frame
		if Time.get_ticks_msec() - t > seconds * 1000.0: return cond.call()   # (one frame can take seconds: the end of a round makes the vote and builds every map)
	return true

func _wait(seconds: float) -> void: await get_tree().create_timer(seconds).timeout

func _join(n: int, base := 3001) -> void:
	for i in n:
		var p := PlayerInfo.new()
		p.id = base + i; p.name = "Bot%d" % (base + i); p.uid = "u%d" % (base + i)
		Game.players[p.id] = p
		Game._enter(p)
		ps.append(p)

func _loot() -> int: return world.items.loot_count()

func _run() -> void:
	await _until(func(): return Game.world != null and Game.world.mode != null and Game.world.mode.started == false, 10.0)
	world = Game.world; mode = world.mode
	await _wait(0.5)
	if mode_id == "lastzone": await _lastzone()
	else: await _deadlands()
	_finish()

# =============================================================================================== Last Zone
func _lastzone() -> void:
	_check(mode.phase == GameMode.Phase.WARMUP, "starts in warmup")
	_join(1 if solo else 4)
	_check(await _until(func(): return mode.phase == GameMode.Phase.PLAY and mode.started, 12.0), "reaches play")
	if solo: await _lz_solo(); return
	_check(mode.squads.size() == 2 and mode.squad_of.size() == 4, "4 players make 2 duos (%d squads)" % mode.squads.size())
	var a: PlayerInfo = ps[0]
	var mates: Array = mode.squads[mode.squad_of[a.id]]
	_check(mates.size() == 2, "a duo has two players")
	var mate: PlayerInfo = Game.players[mates[0] if mates[0] != a.id else mates[1]]
	var foe: PlayerInfo = null
	for p: PlayerInfo in ps: if mode.squad_of[p.id] != mode.squad_of[a.id]: foe = p
	_check(a.alive and mode.common.glide.has(a.id), "players start gliding")
	_check(not mode.can_damage(null, a) and mode.common.fall_safe(a), "a gliding player takes no fall damage")
	_check(not mode.can_damage(a, mate) and mode.can_damage(a, foe), "no friendly fire, enemies hurt")
	_check(_loot() > 60, "loot is scattered (%d items)" % _loot())
	var stash := 0; var veh := 0
	for pid: int in mode.crates: stash += 1
	for pr: Prop in world.props.props.values(): if pr.def.get("vehicle", false): veh += 1
	_check(stash >= 14 and veh >= 6, "%d stash crates, %d vehicles" % [stash, veh])
	# zone timeline
	_check(await _until(func(): return mode.stage >= 0, 8.0) and mode.next_r < mode.zone_r, "zone 1 is announced with a smaller circle (next r %.0f)" % mode.next_r)
	_check(await _until(func(): return mode.shrink_at >= 0.0, 8.0), "the shrink starts after the wait")
	var r1: float = mode.zone_r
	await _wait(0.4)
	_check(mode.zone_r < r1, "the zone gets smaller (%.1f -> %.1f)" % [r1, mode.zone_r])
	# zone damage
	mode.zone_dmg = 5
	var hp: int = mate.health
	mate.position = Vector3(mode.zone_c.x - mode.zone_r - 4.0, 25, mode.zone_c.y)
	a.position = Vector3(mode.zone_c.x, 25, mode.zone_c.y)
	var ha: int = a.health
	await _wait(0.5)
	_check(mate.health < hp, "outside the zone hurts (%d -> %d)" % [hp, mate.health])
	_check(a.health == ha, "inside the zone does not")
	mode.zone_dmg = 0
	# comeback: a player falls early, rides the next drop
	mode.clock = 30.0
	var fallen: PlayerInfo = foe
	world.players.kill(fallen, a, "test")
	_check(mode.comeback == [fallen.id] and not fallen.alive, "the first fall queues a comeback")
	var crates_before: int = mode.crates.size()
	mode._supply_done = 0; mode.clock = 38.0
	_check(await _until(func(): return fallen.alive, 3.0), "the fallen player returns with the supply drop")
	_check(fallen.health == 60 and mode.common.glide.has(fallen.id) and mode.comeback.is_empty(), "revenant comes back hurt and gliding")
	var supply_pid := 0
	for pid: int in mode.crates: if mode.crates[pid].supply: supply_pid = pid
	_check(supply_pid != 0 and mode.crates.size() == crates_before + 1, "a physical supply crate fell")
	var pr: Prop = world.props.get_prop(supply_pid)
	var y0: float = pr.global_position.y
	await _wait(0.6)
	_check(pr.global_position.y < y0 - 1.0, "the crate is falling (%.1f -> %.1f)" % [y0, pr.global_position.y])
	var second: int = mode.squad_of[fallen.id]
	world.players.kill(fallen, a, "test")
	_check(mode.comeback.is_empty() and fallen.meta.used_comeback, "a second fall is final")
	# open the crate once it landed
	pr.global_position = Vector3(pr.global_position.x, world.map.surface_y(pr.global_position.x, pr.global_position.z) + 3.0, pr.global_position.z)
	_check(await _until(func(): return mode.crates.has(supply_pid) and mode.crates[supply_pid].landed, 6.0), "the crate lands")
	var l0 := _loot()
	_check(not mode.on_use(a, {"kind": "prop", "ref": 999999}) and mode.on_use(a, {"kind": "prop", "ref": supply_pid}), "E opens the crate")
	await _wait(0.3)
	_check(_loot() >= l0 + 5 and not mode.crates.has(supply_pid), "it spilled loot (%d -> %d)" % [l0, _loot()])
	# a stash crate breaks when shot
	var sp := 0
	for pid: int in mode.crates: if not mode.crates[pid].supply: sp = pid
	var l1 := _loot()
	world.props.damage(world.props.get_prop(sp), 9999.0, a.id)
	await _wait(0.3)
	_check(_loot() > l1 and not mode.crates.has(sp), "a broken stash crate spills loot (%d -> %d)" % [l1, _loot()])
	# a plank wall: paid for and refunded
	world.items.give(a, "mat:plank", 3)
	var cell := Vector3i(60, 40, 60)
	_check(mode.can_edit_block(a, cell, Registry.block_id("planks")) and world.items.count_of(a, "mat:plank") == 2, "placing a plank block costs a plank")
	_check(not mode.can_edit_block(a, Vector3i(60, 41, 60), Registry.block_id("stone")) and not mode.can_edit_block(a, Vector3i(10, 10, 10), 0), "only planks, only your own blocks come back")
	_check(mode.can_edit_block(a, cell, 0) and world.items.count_of(a, "mat:plank") == 3, "taking it back refunds it")
	# doors toggle
	var d: Vector3 = world.map.points("doors")[0]
	var dc := Vector3i(d)
	_check(world.voxels.get_block(dc) != 0, "doors start closed")
	mode.on_use(a, {"kind": "block", "cell": dc})
	_check(world.voxels.get_block(dc) == 0 and world.voxels.get_block(dc + Vector3i.UP) == 0, "E opens a door")
	a.position = Vector3(dc) + Vector3(0.5, 0.0, 0.5)
	mode.on_use(a, {"kind": "block", "cell": dc})
	_check(world.voxels.get_block(dc) == 0, "a door will not close on a player standing in it")
	a.position = Vector3(dc) + Vector3(3.5, 0.0, 0.5)
	mode.on_use(a, {"kind": "block", "cell": dc})
	_check(world.voxels.get_block(dc) != 0, "and closes again once they step out")
	# leaving and rejoining
	var leaver: PlayerInfo = mate
	Game._on_peer_left(leaver.id)
	_check(not mode.squad_of.has(leaver.id) and not (mode.squads[mode.squad_of[a.id]] as Array).has(leaver.id), "a leaver is removed from the squad")
	var back := PlayerInfo.new(); back.id = leaver.id; back.name = "Back"; back.uid = "back"
	Game.players[back.id] = back; Game._enter(back)
	_check(back.ready and not back.alive and back.meta.get("out", false), "a late rejoiner can only watch")
	_check(mode.phase == GameMode.Phase.PLAY, "the match goes on")
	# the last squad wins
	for p: PlayerInfo in ps:
		if p.alive and mode.squad_of.get(p.id, 0) == second: world.players.kill(p, a, "test")
	_check(await _until(func(): return mode.phase == GameMode.Phase.END, 5.0), "the match ends when one squad is left")
	var win: Array = mode.result.winners
	_check(a.id in win and not (foe.id in win), "winners are the last squad (%s)" % [mode.result])
	_check(String(mode.result.text) != "", "the result tells the top eliminator")

func _lz_solo() -> void:
	var a: PlayerInfo = ps[0]
	_check(mode.solo and mode.raiders.size() >= 6 and world.npcs.count() >= 6, "solo practice spawns raiders (%d)" % mode.raiders.size())
	var left: int = mode.raiders.size()
	for n: Npc in world.npcs.list(): n.take_damage(9999.0, a.id)
	_check(await _until(func(): return mode.phase == GameMode.Phase.END, 5.0), "clearing the raiders ends practice")
	_check(a.id in mode.result.winners, "and counts as a win")

# =============================================================================================== Deadlands
func _scenario(name_: String) -> void:
	_join(2)
	_check(await _until(func(): return mode.phase == GameMode.Phase.PLAY and mode.started, 12.0), "reaches play")
	var a: PlayerInfo = ps[0]; var b: PlayerInfo = ps[1]
	await _wait(0.3)
	match name_:
		"radio":
			var radio: Vector3 = world.map.points("radio")[0]
			a.position = radio + Vector3(1.5, 0, 0)
			world.items.give(a, "key:radio_crystal", 1)
			_check(mode.on_use(a, {"kind": "block", "cell": Vector3i(radio)}) and mode.radio_have.size() == 1 and mode.radio_left < 0.0, "the console takes the crystal and wants more")
			world.items.give(a, "key:coax_cable", 1)
			var keg: Prop = world.props.get_prop(mode._kegs.keys()[0])
			keg.global_position = radio + Vector3(0, 1.5, 2.0)
			_check(await _until(func(): return mode.radio_fuel, 3.0), "a keg next to the console fuels the generator")
			mode.on_use(a, {"kind": "block", "cell": Vector3i(radio)})
			_check(mode.radio_ready() and mode.radio_left > 40.0, "all parts in: the broadcast starts (%.0f s)" % mode.radio_left)
			var zs: int = world.npcs.count()
			await _wait(1.5)
			_check(world.npcs.count() > zs, "the broadcast draws a horde (%d -> %d)" % [zs, world.npcs.count()])
			a.position = Vector3(10, 30, 10); b.position = Vector3(12, 30, 10)
			mode._radio_away = 13.0
			_check(await _until(func(): return mode.radio_left < 0.0, 3.0), "leaving the tower loses the signal")
			a.position = radio + Vector3(2, 0, 0)
			mode.on_use(a, {"kind": "block", "cell": Vector3i(radio)})
			_check(mode.radio_left > 40.0, "going back and pressing E starts it again")
			mode.radio_left = 0.6
			_check(await _until(func(): return mode.phase == GameMode.Phase.END, 4.0) and a.id in mode.result.winners and mode.result.title == "Rescued!", "holding the tower wins (%s)" % mode.result.title)
		"overrun":
			mode.reserves = 0
			for p: PlayerInfo in ps: world.players.kill(p, null, "test")
			_check(await _until(func(): return mode.phase == GameMode.Phase.END, 4.0) and mode.result.title == "Overrun" and mode.result.winners.is_empty(), "everyone dead with no respawns left ends the run")
		"survive":
			mode.clock = 950.0
			mode.time_left = 0.2
			_check(await _until(func(): return mode.phase == GameMode.Phase.END, 4.0) and a.id in mode.result.winners and mode.result.title == "Survivors", "living to the end of the last night is a win (%s)" % mode.result.title)
		"days":
			_check(mode.days == 2 and mode.play_seconds() == 1920.0, "host option: two days make a 32 minute run")
			mode.clock = 1000.0
			_check(await _until(func(): return mode.day == 2 and not mode.night, 3.0), "the second day follows the first night")
			mode.clock = 1700.0
			_check(await _until(func(): return mode.night, 2.0) and mode.phase == GameMode.Phase.PLAY, "and a second night, still playing")
		"pvp":
			_check(mode.pvp and mode.can_damage(b, a), "host option: player damage on")
	_finish()

func _deadlands() -> void:
	var sc: String = str(Config.args.get("scenario", ""))
	if sc != "":
		await _scenario(sc); return
	_join(2)
	_check(await _until(func(): return mode.phase == GameMode.Phase.PLAY and mode.started, 12.0), "reaches play")
	var a: PlayerInfo = ps[0]; var b: PlayerInfo = ps[1]
	await _wait(0.4)
	_check(_loot() > 60, "loot is scattered (%d items)" % _loot())
	_check(world.npcs.count() >= 16, "the dead wander by day (%d)" % world.npcs.count())
	var idle := 0
	for n: Npc in world.npcs.list(): if n.idle: idle += 1
	_check(idle == world.npcs.count(), "all of them idle until they hear you")
	_check(world.items.count_of(a, "weapon:bat") == 1 and world.items.count_of(a, "tool:gravgun") == 1 and world.items.count_of(a, "heal:bandage") == 2, "the starting kit")
	_check(mode.truck_pid != 0 and mode._kegs.size() == 2, "a truck and two kegs of fuel")
	var parts := 0
	for l: Dictionary in world.items.ground(): if String(l.item).begins_with("key:"): parts += 1
	_check(parts == 4, "four parts lie around (%d)" % parts)
	_check(world.voxels.get_block(Vector3i(world.map.points("doors")[0])) != 0, "doors start closed")
	_check(not mode.can_damage(b, a) and mode.can_damage(null, a), "no player damage unless the host allows it")
	# hunger and thirst
	var f0: float = mode.surv[a.id].food
	await _wait(1.0)
	_check(mode.surv[a.id].food < f0, "food drops over time (%.1f -> %.1f)" % [f0, mode.surv[a.id].food])
	world.items.give(a, "food:can", 1)
	mode.surv[a.id].food = 10.0
	mode._on_used(a, "food:can")
	_check(mode.surv[a.id].food > 40.0, "a can feeds")
	# crafting
	world.items.give(a, "mat:plank", 4); world.items.give(a, "mat:scrap", 8)
	_check(mode.craft(a, "campfire") and mode._fires.size() == 1 and world.items.count_of(a, "mat:plank") == 0, "campfire costs 4 planks")
	var bandages := world.items.count_of(a, "heal:bandage")
	_check(mode.craft(a, "bandage") and world.items.count_of(a, "heal:bandage") == bandages + 2, "2 scrap make 2 bandages")
	_check(mode.craft(a, "weld") and world.items.count_of(a, "tool:weld") == 1, "3 scrap make a weld tool")
	_check(not mode.craft(a, "campfire"), "crafting without materials fails")
	# noise wakes the dead
	var n0: Npc = world.npcs.list()[0]
	n0.pos = a.position + Vector3(10, 0, 0)
	world.npcs.noise(a.position, 30.0)
	_check(not n0.idle, "noise wakes zombies in range")
	# night, a horde, dawn
	mode.clock = 721.0
	_check(await _until(func(): return mode.night, 2.0), "the night begins at 12 minutes")
	var before: int = world.npcs.count()
	_check(await _until(func(): return world.npcs.count() >= before + 2, 8.0), "a horde spawns at night (%d -> %d)" % [before, world.npcs.count()])
	var breakers := 0
	for n: Npc in world.npcs.list(): if n.breaks: breakers += 1
	_check(breakers >= 2, "horde zombies bash barricades")
	mode.clock = 960.5
	_check(await _until(func(): return not mode.night and mode.day == 2, 2.0), "dawn of day 2")
	_check(await _until(func(): return world.npcs.list().all(func(n: Npc) -> bool: return not n.breaks), 6.0), "the horde burns away at dawn")
	# death and respawn
	var l0 := _loot()
	world.items.give(b, "mat:scrap", 5)
	var res0: int = mode.reserves
	world.players.kill(b, null, "test")
	await _wait(0.1)
	_check(mode.reserves == res0 - 1 and _loot() > l0, "death spends a respawn and drops the gear (%d items on the ground)" % (_loot() - l0))
	_check(await _until(func(): return b.alive, 5.0), "the player comes back at camp")
	_check(world.items.count_of(b, "weapon:bat") == 1 and world.items.count_of(b, "tool:gravgun") == 0, "with a poorer kit")
	# truck escape
	world.items.give(a, "key:car_battery", 1); world.items.give(a, "key:spark_plugs", 1)
	var truck: Prop = world.props.get_prop(mode.truck_pid)
	a.position = truck.global_position + Vector3(2, 0, 0)
	_check(mode.on_use(a, {"kind": "prop", "ref": mode.truck_pid}) and mode.truck_have.size() == 2 and not mode.truck_ready(), "the truck takes both parts and wants fuel")
	var keg: Prop = world.props.get_prop(mode._kegs.keys()[0])
	keg.global_position = truck.global_position + Vector3(0, 1.5, 3)
	_check(await _until(func(): return mode.truck_fuel and mode.truck_ready(), 3.0), "a keg carried to the truck fuels it")
	truck.global_position = Vector3(world.map.points("exit")[0]) + Vector3(-1.5, 0.5, 0)
	a.vehicle = mode.truck_pid
	_check(await _until(func(): return mode.phase == GameMode.Phase.END, 3.0), "driving the truck out wins")
	_check(a.id in mode.result.winners and String(mode.result.title) == "Escaped!", "winner is the driver (%s)" % mode.result.title)

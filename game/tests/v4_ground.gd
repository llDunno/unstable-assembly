extends Node
## Last Zone variant "The Ground Leaves" (idea 137), dedicated server with fake players on the Wasteland: no gas, the ground outside the
## zone leaves column by column, a player standing there falls into the void and is out, a player inside is untouched, the last
## squad wins, and the cost per step stays bounded.
## ./gd run -- --server --port=33690 --no-save --rule-scale=0.12 --map=wasteland --mode=lastzone --lastzone_variant=1 --test=res://tests/v4_ground.gd
var world: World
var mode
var ps: Array[PlayerInfo] = []
var failures := 0

func _ready() -> void:
	get_tree().create_timer(58.0).timeout.connect(func(): _check(false, "timeout (phase %s stage %s)" % [str(mode.phase if mode else "?"), str(mode.stage if mode else "?")]); _finish())
	_run.call_deferred()

func _check(ok: bool, msg: String) -> void:
	print("[v4_ground] ", "ok   " if ok else "FAIL ", msg)
	if not ok: failures += 1

func _finish() -> void:
	print("[v4_ground] ", "PASS" if failures == 0 else "FAIL")
	get_tree().quit(0 if failures == 0 else 1)

func _until(cond: Callable, seconds := 20.0) -> bool:
	var t := Time.get_ticks_msec()
	while not cond.call():
		await get_tree().process_frame
		if Time.get_ticks_msec() - t > seconds * 1000.0: return false
	return true

func _join(n: int, base := 3001) -> void:
	for i in n:
		var p := PlayerInfo.new()
		p.id = base + i; p.name = "Bot%d" % (base + i); p.uid = "u%d" % (base + i)
		Game.players[p.id] = p; Game._enter(p); ps.append(p)

func _column_empty(x: int, z: int) -> bool:
	for y in range(0, world.voxels.size.y): if world.voxels.get_block(Vector3i(x, y, z)) != 0: return false
	return true

func _run() -> void:
	await _until(func(): return Game.world != null and Game.world.mode != null, 10.0)
	world = Game.world; mode = world.mode
	await get_tree().create_timer(0.5).timeout
	_check(mode.variant_on, "the variant is on (host option lastzone_variant=1 on the Wasteland)")
	_check(V4Variants.active("lastzone", "wasteland") and not V4Variants.active("barricade", "meadow"), "the option is read by V4Variants")
	_join(4)
	_check(await _until(func(): return mode.phase == GameMode.Phase.PLAY and mode.started, 12.0), "the match starts")
	_check(mode.ground != null and mode.ground.columns_left() == 128 * 128, "the ground controller holds every column (%d)" % mode.ground.columns_left())
	_check(await _until(func(): return mode.stage >= 0, 8.0), "ring 1 is announced")
	_check(mode.zone_dmg == 0, "no gas: the zone does no damage")
	_check(await _until(func(): return mode.shrink_at >= 0.0, 10.0), "the ring starts to leave")
	# put the glide aside: everybody stands on solid ground, two inside and two beyond the edge
	for p: PlayerInfo in ps: mode.common.glide.erase(p.id)
	await _until(func(): return mode.zone_r < 80.0, 10.0)
	_check(await _until(func(): return mode.ground.removed > 200, 15.0), "columns are being removed (%d so far)" % mode.ground.removed)
	var gone := 0; var kept := 0
	for z in range(0, 128, 8):
		for x in range(0, 128, 8):
			var d := Vector2(x + 0.5, z + 0.5).distance_to(mode.zone_c)
			if d > mode.zone_r + 8.0 and _column_empty(x, z): gone += 1
			elif d < mode.zone_r - 8.0 and not _column_empty(x, z): kept += 1
	_check(gone > 0 and kept > 100, "far outside the edge the column is empty, inside it still stands (%d sampled gone, %d kept)" % [gone, kept])
	var inside: PlayerInfo = ps[0]; var outside: PlayerInfo = ps[1]
	var c: Vector2 = mode.zone_c
	inside.position = Vector3(c.x, world.map.surface_y(c.x, c.y) + 1.0, c.y); inside.health = 100
	_check(await _until(func(): return mode.ground.queued() > 20, 10.0), "columns beyond the edge are queued (%d)" % mode.ground.queued())
	var next_col: int = mode.ground.next_queued()   # the one that goes next
	var ox := float(next_col & 0xffff) + 0.5; var oz := float(next_col >> 16) + 0.5
	outside.position = Vector3(ox, world.map.surface_y(ox, oz) + 1.0, oz); outside.health = 100
	var hp0: int = inside.health
	print("[v4_ground] outside player at %.1f m from the centre, radius %.1f" % [Vector2(ox, oz).distance_to(mode.zone_c), mode.zone_r])
	var ocx := int(outside.position.x); var ocz := int(outside.position.z)
	_check(await _until(func(): return _column_empty(ocx, ocz), 12.0), "the column under the player leaves (%d blocks gone so far)" % mode.ground.cells)
	outside.position.y = PMsg.VOID_Y - 5.0   # fake players do not run client physics: this is where a real one ends up after the fall
	_check(await _until(func(): return not outside.alive, 3.0), "the player on the leaving ground falls into the void and is out")
	_check(inside.alive and inside.health == hp0, "the player inside the zone is untouched (%d)" % inside.health)
	_check(mode.ground.slow * 50 < mode.ground.steps and mode.ground.average_us() < 3000.0, "steps stay inside the budget: mean %.2f ms, peak %.2f ms, %d of %d over %.0f ms" % [mode.ground.average_us() / 1000.0, mode.ground.peak_us / 1000.0, mode.ground.slow, mode.ground.steps, V4Ground.SLOW_US / 1000.0])
	_check(mode.ground.cells > 1000, "%d blocks were removed in %d steps" % [mode.ground.cells, mode.ground.steps])
	# the end: the other squad falls, the last one wins
	for p: PlayerInfo in mode.members():   # on a listen host the host is a player too
		if p.alive and mode.squad_of.get(p.id, 0) != mode.squad_of[inside.id]: world.players.kill(p, inside, "test")
	_check(await _until(func(): return mode.phase == GameMode.Phase.END, 6.0), "the match ends when one squad is left")
	_check(inside.id in mode.result.winners, "the squad on the island wins (%s)" % mode.result.title)
	for i in 10: await get_tree().process_frame
	_check(world.voxels._out_w.is_empty(), "every block edit was sent (%d waiting after ten frames)" % world.voxels._out_w.size())
	print("[v4_ground] removed %d columns, %d blocks, peak %.2f ms" % [mode.ground.removed, mode.ground.cells, mode.ground.peak_us / 1000.0])
	_finish()

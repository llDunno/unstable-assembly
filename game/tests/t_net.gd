extends Node
## The matter layer over the network: a dedicated server builds lit lamps and candles, a burning chest, a floating barrel
## and wreckage; a client and a late joiner must see the same flags, definitions, flames and sleeping floater.
## Run through tests/t_net.sh. --role=server | client | late
var role := "server"
var _done := false
var _spawned := false
var _left := 0
var _ok_count := 0

func _ready() -> void:
	role = str(Config.args.get("role", "server"))
	get_tree().create_timer(55.0).timeout.connect(func(): _finish(false, "timeout"))
	if role == "server":
		Game.player_changed.connect(_on_player)
		Game.player_removed.connect(func(_p): _left += 1; if _left >= 2 and not _done: _finish(true, "both clients left"))
	else:
		Game.session_ready.connect(func(): _client.call_deferred())
		Game.session_ended.connect(func(r): _finish(false, "session ended: " + r))

func _on_player(p: PlayerInfo) -> void:
	if not p.ready or _spawned: return
	_spawned = true
	var w := Game.world
	for x in range(10, 31): for z in range(10, 31): w.voxels.set_block(Vector3i(x, 0, z), Registry.block_id("stone"))
	var water := Registry.block_id("water")
	for x in range(16, 23): for z in range(16, 23): for y in range(1, 3): w.voxels.set_block(Vector3i(x, y, z), water)
	Config.set_rule("fire", "on")
	var m := w.matter
	var lamp := w.props.spawn("furniture_lamp_standing", Transform3D(Basis(), Vector3(12.5, 1.95, 12.5)), p.id, true)
	var candle := w.props.spawn("dungeon_candle", Transform3D(Basis(), Vector3(14.5, 1.4, 12.5)), p.id, true)
	var table := w.props.spawn("dungeon_table_long", Transform3D(Basis(), Vector3(26.5, 1.4, 12.5)), p.id, false)
	var bottle := w.props.spawn("dungeon_bottle_a_green", Transform3D(Basis(), Vector3(12.5, 1.4, 26.5)), p.id, false)
	var chest := w.props.spawn("dungeon_chest", Transform3D(Basis(), Vector3(26.5, 1.4, 26.5)), p.id, true)
	var barrel := w.props.spawn("proto_barrel_a", Transform3D(Basis(), Vector3(19.5, 5.0, 19.5)), p.id)
	print("[t_net] server built the scene for ", p.name)
	get_tree().create_timer(2.0).timeout.connect(func():
		m.event(lamp, "use", p.id); m.event(candle, "use", p.id)
		w.props.damage(table, 5000.0, p.id); w.props.damage(bottle, 500.0, p.id))
	get_tree().create_timer(6.0).timeout.connect(func(): print("[t_net] server ignites the chest: ", m.ignite(chest, 0)))

func _wait(cond: Callable, secs: float) -> bool:
	var t := 0.0
	while t < secs:
		if cond.call(): return true
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	return false

func _check(ok: bool, what: String) -> void:
	print("[t_net:", role, "] ", "ok   " if ok else "FAIL ", what)
	if not ok: _finish(false, what)
	else: _ok_count += 1

func _find(w: World, def: String) -> Prop:
	for p: Prop in w.props.props.values(): if p.def_id == def: return p
	return null

func _client() -> void:
	var w := Game.world
	var m := w.matter
	if not await _wait(func(): return w.props.props.size() >= 5, 20.0): _finish(false, "props never arrived"); return
	if not await _wait(func(): return _find(w, "dungeon_candle_lit") != null and _find(w, "dungeon_table_long_broken") != null, 20.0): _finish(false, "swaps never arrived"); return
	var lamp := _find(w, "furniture_lamp_standing")
	_check(lamp != null and await _wait(func(): return m.is_lit(lamp), 10.0), "the lamp is lit on this client")
	_check(m.view._fix.has(lamp.pid) and m.view._fix.has(_find(w, "dungeon_candle_lit").pid), "flames and halos exist for the lamp and the lit candle")
	_check(_find(w, "dungeon_bottle_a_green") == null, "the bottle is gone")
	var chest := _find(w, "dungeon_chest")
	_check(await _wait(func(): return m.is_burning(chest), 20.0), "the chest burns on this client")
	_check(m.view._burn.has(chest.pid) and chest.get_node_or_null("Burning") != null, "with fire nodes on it")
	var barrel := _find(w, "proto_barrel_a")
	_check(await _wait(func(): return absf(barrel.global_position.y - 3.0) < 0.3, 25.0), "the barrel floats at the surface (y %.2f)" % barrel.global_position.y)
	var y0 := barrel.global_position
	await get_tree().create_timer(1.0).timeout
	_check(barrel.global_position.distance_to(y0) < 0.02, "and is still: a slept floater sends nothing more")
	_finish(true, "all checks passed on " + role)

func _finish(ok: bool, why: String) -> void:
	if _done: return
	_done = true
	print("[t_net:", role, "] ", "PASS " if ok else "FAIL ", why, " (", _ok_count, " checks)")
	get_tree().quit(0 if ok else 1)

extends Node
## Depth foundation over the network: a swap reaches clients and late joiners, water and ladder cells replicate and
## are not solid on the client, a ladder is aimable. Run through tests/k_net.sh (server, client, late client).
## --role=server | client | late
const CELL_W := Vector3i(30, 1, 30)
const CELL_L := Vector3i(31, 1, 30)
var role := "server"
var _done := false
var _spawned := false
var _swapped_at := -1.0
var _left := 0
var _tint_pid := 0

func _ready() -> void:
	role = str(Config.args.get("role", "server"))
	get_tree().create_timer(55.0).timeout.connect(func(): _finish(false, "timeout"))
	if role == "server":
		Game.player_changed.connect(_on_player)
		Game.player_removed.connect(func(_p): _left += 1; if _left >= 2 and not _done: _finish(_swapped_at >= 0.0, "both clients left, swapped=%s" % (_swapped_at >= 0.0)))
	else:
		Game.session_ready.connect(func(): _client.call_deferred())
		Game.session_ended.connect(func(r): _finish(false, "session ended: " + r))

# --- server ---------------------------------------------------------------------------------------------

func _on_player(p: PlayerInfo) -> void:
	if not p.ready: return
	var w := Game.world
	if not _spawned:
		_spawned = true
		for x in range(28, 34): for z in range(28, 34): w.voxels.set_block(Vector3i(x, 0, z), Registry.block_id("stone"))
		w.voxels.set_block(CELL_W, Registry.block_id("water"))
		w.voxels.set_block(CELL_L, Registry.block_id("ladder"))
		var c := w.props.spawn("dungeon_candle", Transform3D(Basis(), Vector3(20, 5, 20)), p.id, true)
		w.props.set_tint(c, 4)
		_tint_pid = c.pid
		print("[k_net] server built the scene for ", p.name)
		get_tree().create_timer(9.0).timeout.connect(_swap)

func _swap() -> void:
	var r := Game.world.props.swap(_tint_pid, "dungeon_candle_lit")
	_swapped_at = Time.get_ticks_msec() / 1000.0 if r != null else -1.0
	print("[k_net] server swapped: ", r != null)

# --- clients ----------------------------------------------------------------------------------------------

func _wait(cond: Callable, secs: float) -> bool:
	var t := 0.0
	while t < secs:
		if cond.call(): return true
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	return false

func _check(ok: bool, what: String) -> bool:
	print("[k_net:", role, "] ", "ok   " if ok else "FAIL ", what)
	if not ok: _finish(false, what)
	return ok

func _client() -> void:
	var w := Game.world
	var v := w.voxels
	if not await _wait(func(): return v.get_block(CELL_W) == Registry.block_id("water") and w.props.props.size() > 0, 20.0): _finish(false, "scene never arrived"); return
	var candle: Prop = w.props.props.values()[0]
	_check(v.is_fluid(CELL_W) and not v.is_solid(CELL_W) and not v.is_solid(CELL_L) and v.is_solid(Vector3i(30, 0, 30)), "client sees water, ladder and stone with the right solidity")
	await _wait(func(): return v.is_idle(), 20.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var down := PhysicsRayQueryParameters3D.create(Vector3(30.5, 20, 30.5), Vector3(30.5, -5, 30.5), Layers.WORLD)
	var h := w.get_world_3d().direct_space_state.intersect_ray(down)
	_check(not h.is_empty() and absf(h.position.y - 1.0) < 0.01, "client collision: the ray passes through water and lands on the stone below")
	var aim := w.aim(Vector3(31.5, 20, 30.5), Vector3.DOWN, 30.0)
	_check(aim.get("kind", "") == "block" and aim.cell == CELL_L, "client aim hits the ladder")
	if role == "client":
		_check(candle.def_id == "dungeon_candle" and candle.tint == 4, "before the swap: candle, tint 4")
		var pid := candle.pid
		if not await _wait(func(): return w.props.get_prop(pid) != null and w.props.get_prop(pid).def_id == "dungeon_candle_lit", 25.0): _finish(false, "swap never arrived"); return
	else:
		if not await _wait(func(): return w.props.props.values()[0].def_id == "dungeon_candle_lit", 25.0): _finish(false, "late joiner never saw the swapped candle"); return
		candle = w.props.props.values()[0]
	candle = w.props.props.values()[0]
	_check(candle.def_id == "dungeon_candle_lit" and candle.tint == 4 and candle.global_position.distance_to(Vector3(20, 5, 20)) < 0.2, "after the swap: lit candle, tint 4 and pose kept")
	_check(candle.get_children().filter(func(n): return n is CollisionShape3D).size() == Registry.prop_shapes("dungeon_candle_lit").size(), "mirror shapes match the new definition")
	_finish(true, "all checks")

func _finish(ok: bool, why: String) -> void:
	if _done: return
	_done = true
	print("[k_net:", role, "] ", "PASS " if ok else "FAIL ", why)
	get_tree().quit(0 if ok else 1)

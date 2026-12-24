extends Node
## Server half of the voxel network test (see tests/a_net.sh). Run as a dedicated server on meadow:
##   ./gd run -- --server --port=P --no-save --test=res://tests/a_net_server.gd
## It answers probes from the clients, records explosions, runs an edit storm while the "Late" client syncs,
## checks that waking sleeping props works, and passes when three clients came and went without trouble.
const MSG_PROBE_R := 36
const MSG_HASH := 37
const MSG_TP := 38
const MSG_PROBE := 39

class RecCombat extends Combat:
	var calls: Array = []
	func explode(pos: Vector3, radius: float, dmg: float, by := 0) -> void:
		calls.append([Time.get_ticks_msec(), pos, radius, dmg, by])

var _fails := 0
var _joined := 0
var _applied := 0
var _combat := RecCombat.new()
var _break_ms := 0
var _storm_end := 0.0
var _ready_late: Array[int] = []

func _check(ok: bool, what: String) -> void:
	print("[a_net_server] ", "ok   " if ok else "FAIL ", what)
	if not ok: _fails += 1

func _ready() -> void:
	get_tree().create_timer(80.0).timeout.connect(func() -> void: print("[a_net_server] FAIL timeout"); get_tree().quit(1))
	Net.on_server(MSG_TP, func(peer: int, d: Array) -> void: Game.players[peer].position = d[0], [Proto.V3], 20.0)
	Net.on_server(MSG_PROBE, _probe, [Proto.V3I], 60.0)
	Game.player_added.connect(_on_added)
	Game.player_changed.connect(_on_changed)
	Game.player_removed.connect(_on_removed)
	var w := Game.world
	w.combat = _combat
	w.voxels.block_changed.connect(func(_c: Vector3i, o: int, n: int, by: int) -> void:
		if by != 0: _applied += 1
		if o == Registry.block_id("tnt") and n == 0: _break_ms = Time.get_ticks_msec())
	_wake_test.call_deferred()

func _probe(peer: int, d: Array) -> void:
	var c: Vector3i = d[0]
	var v := Game.world.voxels
	var r := 0
	match c:
		Vector3i(-1, -1, -1): r = _applied; _applied = 0
		Vector3i(-2, -2, -2): r = _combat.calls.size()
		Vector3i(-3, -3, -3): r = v.content_hash()
		_: r = v.get_block(c)
	Net.send(peer, MSG_PROBE_R, [c, r])
	if c == Vector3i(-2, -2, -2) and not _combat.calls.is_empty():
		var call: Array = _combat.calls[0]
		_check(call[2] == 4.0 and call[3] == 60.0 and call[4] == peer, "explode(radius 4, damage 60, by peer)")
		_check(absf(call[1].x - 63.5) < 0.01 and absf(call[1].z - 63.5) < 0.01, "explosion at the TNT cell centre")
		var delay: int = call[0] - _break_ms
		_check(delay >= 1450 and delay <= 1900, "explosion %d ms after the TNT was broken" % delay)

func _on_added(p: PlayerInfo) -> void:
	_joined += 1
	print("[a_net_server] player joined: ", p.name)
	if p.name.begins_with("Late"): _storm(p.id)

func _on_changed(p: PlayerInfo) -> void:
	if not p.ready or p.name.begins_with("Late"): return
	if p.id not in _ready_late: _ready_late.append(p.id)
	Net.send(p.id, MSG_HASH, [Game.world.voxels.content_hash()])

func _on_removed(p: PlayerInfo) -> void:
	print("[a_net_server] player left: ", p.name)
	if _joined >= 3 and Game.players.is_empty(): _finish()

func _finish() -> void:
	await get_tree().create_timer(0.5).timeout
	print("[a_net_server] ", "PASS" if _fails == 0 else "FAIL (%d)" % _fails)
	get_tree().quit(_fails)

## Edit storm: random edits at 30/s for 3 s while the Late client downloads, then tell it the final hash.
func _storm(peer: int) -> void:
	var v := Game.world.voxels
	var rng := RandomNumberGenerator.new(); rng.seed = 5
	var ids := [Registry.block_id("glass"), Registry.block_id("lamp"), Registry.block_id("stone"), 0]
	for i in 90:
		var c := Vector3i(rng.randi_range(0, 127), rng.randi_range(8, 40), rng.randi_range(0, 127))
		v.set_block(c, ids[rng.randi() % ids.size()], 0)
		await get_tree().create_timer(0.033).timeout
	await get_tree().create_timer(0.5).timeout
	if Game.players.has(peer) and Game.players[peer].ready:
		Net.send(peer, MSG_HASH, [v.content_hash()])
	else:
		while Game.players.has(peer) and not Game.players[peer].ready: await get_tree().process_frame
		if Game.players.has(peer): Net.send(peer, MSG_HASH, [v.content_hash()])

## A resting prop must wake up when the block under it disappears.
func _wake_test() -> void:
	var v := Game.world.voxels
	var h := v.height_at(58, 58)
	var body := RigidBody3D.new()
	var cs := CollisionShape3D.new(); var box := BoxShape3D.new(); box.size = Vector3.ONE * 0.8; cs.shape = box; body.add_child(cs)
	body.collision_layer = Layers.PROPS; body.collision_mask = Layers.WORLD | Layers.PROPS
	body.position = Vector3(58.5, h + 0.45, 58.5)
	Game.world.add_child(body)
	var t0 := Time.get_ticks_msec()
	while not body.sleeping and Time.get_ticks_msec() - t0 < 8000: await get_tree().physics_frame
	_check(body.sleeping, "prop fell asleep on the ground (%d ms)" % (Time.get_ticks_msec() - t0))
	var y0 := body.global_position.y
	v.set_block(Vector3i(58, h - 1, 58), 0)
	var woke := false
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 1500:
		await get_tree().physics_frame
		if not body.sleeping: woke = true; break
	_check(woke, "prop woke up after its block was removed (%d ms)" % (Time.get_ticks_msec() - t0))
	await get_tree().create_timer(0.8).timeout
	_check(body.global_position.y < y0 - 0.5, "prop fell into the hole (%.2f -> %.2f)" % [y0, body.global_position.y])
	body.queue_free()

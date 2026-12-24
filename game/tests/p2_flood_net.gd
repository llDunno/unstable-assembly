extends Node
## Team P2: the flood over the network. A dedicated server on Tidewater raises the sea; a client sees the level, the same
## water cells, a floating pallet and the crews in the mode state; a late joiner gets the same level at once.
## Run through tests/p2_flood_net.sh. --role=server | client | late
var role := "server"
var _done := false
var _spawned := false
var _left := 0

func _ready() -> void:
	role = str(Config.args.get("role", "server"))
	get_tree().create_timer(58.0).timeout.connect(func(): _finish(false, "timeout"))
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
	var m := w.mode as FloodMode
	m.force_phase(GameMode.Phase.PLAY)
	m.round_stage_t = 1e9
	var pad := m.pads[m.crew_of(p)]
	for pr: Prop in w.props.props.values(): pr.freeze = true
	w.props.spawn("proto_pallet_small", Transform3D(Basis(), pad + Vector3(-4, 0.3, -4)), p.id)
	var keep := Timer.new(); keep.wait_time = 0.5; keep.autostart = true; add_child(keep)
	keep.timeout.connect(func(): m._air.clear(); m._cold.clear())   # the test players stand under the sea on purpose
	get_tree().create_timer(1.5).timeout.connect(func(): m.sea.snap(12); print("[p2net] server: sea 12"))
	get_tree().create_timer(17.0).timeout.connect(func(): m.sea.rise_to(14, 0.2); print("[p2net] server: rising to 14"))

func _wait(cond: Callable, secs: float) -> bool:
	var t := 0.0
	while t < secs:
		if cond.call(): return true
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	return false

func _check(ok: bool, what: String) -> void:
	print("[p2net:", role, "] ", "ok   " if ok else "FAIL ", what)
	if not ok: _finish(false, what)

func _client() -> void:
	var w := Game.world
	var m := w.mode as FloodMode
	_check(m != null and m.sea != null and w.get_node_or_null("FloodHud") != null or Net.is_dedicated(), "the client has the sea and the HUD")
	_check(await _wait(func(): return w.voxels.sea == 12, 25.0), "the client's world knows sea level 12")
	var me := Game.me()
	_check(await _wait(func(): return m.crew_of_peer(me.id) >= 0 and m.cs.get("crews", []).size() == 4, 10.0), "the mode state names my crew (%d) and four crews" % m.crew_of_peer(me.id))
	var pad: Vector3 = m.pads[m.crew_of_peer(me.id)]
	_check(w.voxels.is_fluid(Vector3i(int(pad.x), 9, int(pad.z))) and not w.voxels.is_fluid(Vector3i(int(pad.x), 12, int(pad.z))), "the client counts the same cells as water")
	var pallet: Prop = null
	for p: Prop in w.props.props.values(): if p.def_id == "proto_pallet_small" and p.owner_peer == me.id and p.global_position.distance_to(pad) < 8.0: pallet = p
	if role == "client":
		_check(pallet != null and await _wait(func(): return pallet.global_position.y > 11.0, 25.0), "the pallet floats on the client (y %.1f)" % (pallet.global_position.y if pallet else -1.0))
		_check(await _wait(func(): return w.voxels.sea == 14, 30.0), "the client follows the next rise to 14")
		_check(w.get_node("Sea").get("level") == 14, "and the sea node agrees")
		await get_tree().create_timer(2.0).timeout
	_finish(true, "all checks passed on " + role)

func _finish(ok: bool, why: String) -> void:
	if _done: return
	_done = true
	print("[p2net:", role, "] ", "DONE ok" if ok else "DONE FAIL", " - ", why)
	get_tree().create_timer(0.3).timeout.connect(func(): get_tree().quit(0 if ok else 1))

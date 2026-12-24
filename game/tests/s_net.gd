extends Node
## The simulation over the network: a dedicated server builds a pond, a burning plank line and a sand column; a client and
## a late joiner must see the same water, the same burning cells (the late one through sync_to), the fallen sand, the
## load figures and /freeze. Run through tests/s_net.sh (server, client, late client). --role=server | client | late
const BASIN := Vector3i(12, 1, 12)
const LINE := Vector3i(20, 1, 20)
var role := "server"
var _done := false
var _built := false
var _left := 0
var _server_hash := ""

func _ready() -> void:
	role = str(Config.args.get("role", "server"))
	get_tree().create_timer(58.0).timeout.connect(func(): _finish(false, "timeout"))
	if role == "server":
		Game.player_changed.connect(_on_player)
		Game.player_removed.connect(func(_p): _left += 1; if _left >= 2 and not _done: _finish(_server_hash != "", "both clients left"))
	else:
		Game.session_ready.connect(func(): _client.call_deferred())
		Game.session_ended.connect(func(r): _finish(false, "session ended: " + r))

func _say(msg: String) -> void: print("[s_net:", role, "] ", msg)

func _wait(cond: Callable, secs: float) -> bool:
	var t := 0.0
	while t < secs:
		if cond.call(): return true
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	return false

## One string for what is burning and what is water around the scene, comparable between processes.
func _fingerprint(w: World) -> String:
	var fire := []
	var sim := w.sim
	if Net.is_server():
		for c: Vector3i in sim.fire.cells: fire.append(c)
	else:
		for c: Vector3i in sim.view.fire._cells: fire.append(c)
	fire.sort()
	var water := 0
	var wid := Registry.block_id("water")
	var sand := 0
	for x in range(8, 20): for y in range(0, 4): for z in range(8, 20): if w.voxels.get_block(Vector3i(x, y, z)) == wid: water += 1
	for y in range(0, 12): if w.voxels.get_block(Vector3i(30, y, 30)) == Registry.block_id("sand"): sand += 1
	return "fire=%d:%d water=%d sand=%d" % [fire.size(), hash(fire), water, sand]

# --- server ---------------------------------------------------------------------------------------------

func _on_player(p: PlayerInfo) -> void:
	if not p.ready or _built: return
	_built = true
	var w := Game.world
	var v := w.voxels
	var sim := w.sim
	var stone := Registry.block_id("stone")
	for x in range(0, 40): for z in range(0, 40): v.set_block(Vector3i(x, 0, z), stone)
	for x in range(10, 15): for z in range(10, 15):
		if x == 10 or x == 14 or z == 10 or z == 14: for y in range(1, 3): v.set_block(Vector3i(x, y, z), stone)
	sim.pour(BASIN, 0)
	for x in range(20, 30): v.set_block(Vector3i(x, 1, 20), Registry.block_id("planks"))
	v.set_block(Vector3i(30, 1, 30), stone)
	for y in range(2, 8): v.set_block(Vector3i(30, y, 30), Registry.block_id("sand"))
	for x in range(20, 30, 2): sim.ignite(Vector3i(x, 1, 20), 0)
	for x in range(20, 30): v.set_block(Vector3i(x, 1, 21), Registry.block_id("planks"))
	_say("built the scene for " + p.name)
	get_tree().create_timer(7.0).timeout.connect(func() -> void:
		v.set_block(Vector3i(30, 1, 30), 0)   # the sand column drops
		get_tree().create_timer(4.0).timeout.connect(_freeze))

func _freeze() -> void:
	var w := Game.world
	w.sim.fire._flush()
	w.sim.set_frozen(true, "ServerTest")
	_server_hash = _fingerprint(w)
	_say("frozen, fingerprint " + _server_hash)
	print("[s_net:server] FINGERPRINT ", _server_hash)

# --- clients -------------------------------------------------------------------------------------------------

func _client() -> void:
	var w := Game.world
	var v := w.voxels
	var sim := w.sim
	if not await _wait(func(): return v.get_block(Vector3i(14, 1, 14)) == Registry.block_id("stone") and v.is_fluid(BASIN), 25.0): _finish(false, "scene never arrived"); return
	_say("scene arrived")
	if role == "client":
		if not await _wait(func(): return sim.view != null and sim.view.fire.has(LINE), 25.0): _finish(false, "never saw the fire at the start of the line"); return
		_say("sees the first flames")
		if not await _wait(func(): return v.get_block(Vector3i(30, 1, 30)) == 0 and v.get_block(Vector3i(30, 2, 30)) == Registry.block_id("sand"), 25.0): _finish(false, "never saw the sand column fall"); return
		_say("saw the column drop")
	if not await _wait(func(): return sim.frozen, 30.0): _finish(false, "never learned about /freeze"); return
	await get_tree().create_timer(1.5).timeout
	var fp := _fingerprint(w)
	print("[s_net:", role, "] FINGERPRINT ", fp)
	if not await _wait(func(): return sim.load_now.get("fire", 0) > 0, 10.0): _finish(false, "no load figures arrived"); return
	_say("load figures: " + sim.load_text().replace("\n", " | "))
	_finish(true, "all checks (" + fp + ")")

func _finish(ok: bool, why: String) -> void:
	if _done: return
	_done = true
	print("[s_net:", role, "] ", "PASS " if ok else "FAIL ", why)
	get_tree().quit(0 if ok else 1)

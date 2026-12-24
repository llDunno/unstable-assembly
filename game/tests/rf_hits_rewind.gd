extends Node
## The position history of the undead (NpcManager._rewind, ray(back)): exact, bounded, and no way through a wall that is closed now. Host, no window:
##   ./gd run -- --host --map=flatgrass --port=P --no-ui --no-save --test=res://tests/rf_hits_rewind.gd
## One walker is moved by this test along a line at 8 m/s (the manager is switched off and sampled by hand every 0.04 s, so nothing else moves it).
var w: World
var n: Npc
var bad := 0
var _x0 := 0.0
var _t0 := 0.0
var _acc := 0.0
var _z := 0.0
var _y := 0.0

func _w(s: float) -> void: await get_tree().create_timer(s).timeout

func _check(ok: bool, t: String) -> void:
	print("[rf] ", "ok   " if ok else "FAIL ", t)
	if not ok: bad += 1

func _now() -> float: return Time.get_ticks_msec() / 1000.0

func _at(t: float) -> Vector3: return Vector3(_x0 + 8.0 * (t - _t0), _y, _z)

func _ready() -> void:
	process_priority = 1000
	await _w(4.0)
	w = Game.world
	var c := Game.me().position
	_x0 = c.x - 20.0; _z = c.z + 10.0; _y = c.y
	n = w.npcs.spawn("walker", Vector3(_x0, _y, _z), {"hp": 1.0e9, "idle": true})
	w.npcs.process_mode = Node.PROCESS_MODE_DISABLED
	_t0 = _now()
	await _w(1.0)   # about 1 s of history is taken in this time (only 0.43 s of it is ever used)
	var eye := w.players.eye(Game.me())
	for back: float in [0.0, 0.1, 0.25, 0.4]:
		var tt := _now() - back
		var aim := _at(tt) + Vector3.UP * 1.0
		var dir := (aim - eye).normalized()
		var hit: Dictionary = w.npcs.ray(eye, dir, 60.0, back)
		_check(not hit.is_empty() and hit.npc == n, "back %.2f s: a ray at the place %.2f s ago hits" % [back, back])
		if back >= 0.1:
			var now_aim := _at(_now()) + Vector3.UP * 1.0
			var miss: Dictionary = w.npcs.ray(eye, (now_aim - eye).normalized(), 60.0, back)
			_check(miss.is_empty(), "back %.2f s: a ray at the place it is now (%.1f m ahead) misses" % [back, 8.0 * back])
	# bounded: asking for 5 s ago gives no more than the history holds (0.43 s), not an invented older place
	var old := _at(_now() - 5.0) + Vector3.UP * 1.0
	_check(w.npcs.ray(eye, (old - eye).normalized(), 60.0, 5.0).is_empty(), "back 5 s: the place 5 s ago is not hit (the look-back is bounded)")
	var lim := _at(_now() - NpcManager.HIST_N * NpcManager.HIST_DT * 0.9 + 0.03) + Vector3.UP * 1.0
	_check(not w.npcs.ray(eye, (lim - eye).normalized(), 60.0, 5.0).is_empty(), "back 5 s: the oldest kept place (0.43 s) is what a long claim gets")
	# a wall closed now stops a shot at where the npc was: a brick wall between the shooter and the lane
	var brick := Registry.block_id("brick")
	var wz := int(floorf(c.z)) + 5
	var gy := int(floorf(c.y))
	for x in range(int(c.x) - 30, int(c.x) + 30): for y in range(gy, gy + 4): w.voxels.set_block(Vector3i(x, y, wz), brick)
	await _w(0.3)
	var aim2 := _at(_now() - 0.15) + Vector3.UP * 1.0
	var res := Hitscan.trace(w, Game.me(), eye, (aim2 - eye).normalized(), 0.15, 60.0)
	_check(res.kind == "world", "a wall that is closed now stops a shot at the place the npc was before it closed (the shot meets %s)" % res.kind)
	# a fresh npc has no past: a look-back reaches the place where it appeared
	var f := w.npcs.spawn("walker", Vector3(_x0 + 5.0, _y, _z + 3.0), {"hp": 1.0e9, "idle": true})
	var aim3 := Vector3(_x0 + 5.0, _y, _z + 3.0) + Vector3.UP * 1.0
	for x in range(int(c.x) - 30, int(c.x) + 30): for y in range(gy, gy + 4): w.voxels.set_block(Vector3i(x, y, wz), 0)
	await _w(0.2)
	var hf: Dictionary = w.npcs.ray(eye, (aim3 - eye).normalized(), 60.0, 0.25)
	_check(not hf.is_empty() and hf.npc == f, "an npc born 0 s ago is where it appeared for any look-back")
	print("[rf] ", "RESULT PASS" if bad == 0 else "RESULT FAIL")
	get_tree().quit(bad)

func _physics_process(dt: float) -> void:
	if n == null or not is_instance_valid(n) or _t0 == 0.0: return
	n.pos = _at(_now()); n.position = n.pos
	_acc += dt
	if _acc >= NpcManager.HIST_DT: _acc = 0.0; w.npcs._sample()

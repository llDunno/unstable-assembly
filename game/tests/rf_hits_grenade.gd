extends Node
## The grenade explodes where its drawn ball is, also after bounces (docs/finish/guns_combat.md, "Missed fault, grenade"). Host, no window:
##   ./gd run -- --host --map=flatgrass --port=P --no-ui --no-save --test=res://tests/rf_hits_grenade.gd
## Three throws (flat ground, a flight of stairs, a wall hit at a slant), each with at least three bounces. After every physics step (this node runs after WeaponNet) the
## server's grenade and the ball the client draws are compared. The blast goes off at the server's place (0.15 m above it): "blast to ball" is the distance from that
## point to the drawn ball in the last step. Pass: under 0.3 m in all three, and 3 or more bounces in each.
var w: World
var wn: WeaponNet
var bad := 0
var _id := 0
var _max := 0.0
var _last := 0.0
var _bounces := 0
var _prev_v := Vector3.ZERO
var _active := false

func _w(s: float) -> void: await get_tree().create_timer(s).timeout

func _check(ok: bool, t: String) -> void:
	print("[rf] ", "ok   " if ok else "FAIL ", t)
	if not ok: bad += 1

func _ready() -> void:
	process_priority = 1000
	await _w(4.0)
	w = Game.world; wn = w.combat.weapons
	var c := Game.me().position
	var brick := Registry.block_id("brick")
	var gy := int(floorf(c.y))
	# stairs along +x from 8 m, 1 m rise and 1 m run, 3 wide; a wall on the -z side at 7 m
	for i in 5:
		for y in range(gy, gy + i + 1): for z in range(-2, 2): w.voxels.set_block(Vector3i(int(c.x) + 8 + i, y, int(c.z) + 20 + z), brick)
	for y in range(gy, gy + 7): for z in range(-8, 9): w.voxels.set_block(Vector3i(int(c.x) + 9, y, int(c.z) - 20 + z), brick)
	await _w(1.0)
	await _throw("flat ground", Vector3(0, 0, 0), Vector3(1.0, 0.3, 0.0))
	await _throw("stairs", Vector3(0, 0, 20), Vector3(1.0, 0.05, 0.0))
	await _throw("wall at a slant", Vector3(0, 0, -20), Vector3(1.0, 0.18, 0.45))
	print("[rf] ", "RESULT PASS" if bad == 0 else "RESULT FAIL")
	get_tree().quit(bad)

func _throw(what: String, off: Vector3, dir: Vector3) -> void:
	var p := Game.me()
	var sp := w.players.server_player(1)
	p.position += off; sp.reset_motion(p.position)
	await _w(0.5)
	var eye := w.players.eye(p)
	_max = 0.0; _last = 0.0; _bounces = 0; _prev_v = Vector3.ZERO; _id = 0
	var before := wn._proj.keys()
	wn.fire(1, eye, dir.normalized(), 8)
	for id in wn._proj.keys(): if not (id in before): _id = id
	_active = true
	var t0 := Time.get_ticks_msec()
	while _active and Time.get_ticks_msec() - t0 < 6000: await get_tree().process_frame
	p.position -= off; sp.reset_motion(p.position)
	print("[rf] ", what, ": bounces ", _bounces, ", farthest apart ", snappedf(_max, 0.01), " m, blast to drawn ball ", snappedf(_last, 0.01), " m")
	_check(_bounces >= 3 and _last < 0.3, "%s: the blast starts within 0.3 m of the drawn ball after %d bounces" % [what, _bounces])
	await _w(1.0)

func _physics_process(_dt: float) -> void:
	if not _active: return
	if not wn._proj.has(_id) or not wn._views.has(_id):
		_active = false; return
	var s: Dictionary = wn._proj[_id]
	var v: Dictionary = wn._views[_id]
	var node: Node3D = v.node
	var d: float = ((s.pos as Vector3) - node.global_position).length()
	_max = maxf(_max, d)
	_last = ((s.pos as Vector3) + Vector3.UP * 0.15 - node.global_position).length() if float(s.age) + 0.05 >= float(s.def.get("fuse", 2.5)) else d
	if ((s.vel as Vector3) - _prev_v).length() > 1.5 and _prev_v != Vector3.ZERO and s.age > 0.1: _bounces += 1
	_prev_v = s.vel

extends Node
## The movement check forgives lag spikes and still stops teleports and speed hacks.
## ./gd run -- --host --port=33052 --no-ui --no-save --map=void --test=res://tests/h1_lag.gd
const T := preload("res://tests/b_util.gd")
var w: World
var p: PlayerInfo
var sp: ServerPlayer
var bad := 0

func _ready() -> void:
	await get_tree().process_frame
	w = Game.world
	T.add_floor(w)
	T.player(1, Vector3(0, 0, 0))
	p = Game.players[1]; p.noclip = false; sp = ServerPlayer.new(77, w)
	for _i in 3: await get_tree().physics_frame
	for gap: float in [0.4, 1.0, 2.5]: _check(_walk([gap], 7.8) == 0, "a %.1f s gap while sprinting is forgiven" % gap)
	_check(_walk([1.0, 0.002, 0.002, 0.002, 0.002], 7.8, 0.25) == 0, "states that waited for a stalled server are all accepted")
	_check(_walk([0.05], 7.8, 12.0) > 0, "a 12 m teleport is refused")
	var fast := []
	for _i in 100: fast.append(0.05)
	_check(_walk(fast, 16.0) > 20, "double speed is refused")
	_check(_walk(fast, 7.9) == 0, "five seconds of plain sprinting pass")
	sp.free_proxy()
	print("[test] ", "PASS" if bad == 0 else "FAIL"); get_tree().quit(bad)

func _check(ok: bool, t: String) -> void:
	print("[test] ", "ok   " if ok else "FAIL ", t)
	if not ok: bad += 1

## Walks along x with the given gaps; `step` > 0 replaces the distance speed * gap. Returns how many states were refused.
func _walk(gaps: Array, speed: float, step := 0.0) -> int:
	p.position = Vector3(20, 0.0, 20); sp.reset_motion(p.position)
	var x := p.position.x; var n := 0
	for g: float in gaps:
		x += step if step > 0.0 else speed * g
		var to := Vector3(x, 0.0, 20)
		if sp.validate(w, p, to, true, false, true, g) == "": p.position = to
		else: n += 1; x = p.position.x
	return n

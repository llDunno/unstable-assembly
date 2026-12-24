extends Node
## The movement check after the merge of the moving ground (G1: player/platform.gd widens the budget), the lag allowance (MAX_GAP, h1_lag) and the
## world bounds that follow the size of the world (G3, streamed worlds): all three hold together.
## ./gd run -- --host --port=33501 --no-ui --no-save --map=void --test=res://tests/gaps_move.gd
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
	# lag alone
	for gap: float in [0.4, 1.0, 2.5]: _check(_walk([gap], 7.8) == 0, "a %.1f s gap while sprinting is forgiven" % gap)
	var fast := []
	for _i in 100: fast.append(0.05)
	_check(_walk(fast, 16.0) > 20, "double speed is refused")
	# the ground moves: 12 m/s on a truck bed, walking
	var ride := []
	for _i in 40: ride.append(0.05)
	_check(_walk(ride, 12.0, 0.0, false) > 10, "12 m/s on foot is refused without moving ground")
	_check(_walk(ride, 12.0, 0.0, false, Vector3(12, 0, 0)) == 0, "the same on a platform that moves at 12 m/s passes")
	_check(_walk([2.5], 12.0, 0.0, false, Vector3(12, 0, 0), 0.5) == 0, "a 2.5 s lag spike on the platform passes (the ride goes on meanwhile)")
	_check(_walk(ride, 30.0, 0.0, false, Vector3(12, 0, 0)) > 10, "and a speed hack on top of the ride is still refused")
	_check(_walk([0.05], 7.8, 12.0, false, Vector3(12, 0, 0)) > 0, "a 12 m teleport is refused on the ride too")
	sp.ride_until = 0.0
	_check(_walk(ride, 12.0, 0.0, false) > 10, "when the ride has ended the allowance is gone")
	# the bounds follow the size of the world: run once on a plain map and once with --map=frontier --world-size=1024x128x1024 --world-dir=<abs dir>
	var sz := w.voxels.size
	_check(_at(Vector3(sz.x - 3.0, 0.0, 20.0)) == "", "x %d is inside a world %d m wide" % [sz.x - 3, sz.x])
	_check(_at(Vector3(sz.x + 20.0, 0.0, 20.0)) == "out of bounds", "x %d is outside it" % (sz.x + 20))
	_check(_at(Vector3(20.0, 0.0, sz.z + 20.0)) == "out of bounds", "so is z %d" % (sz.z + 20))
	_check(_at(Vector3(20.0, sz.y + 100.0, 20.0)) == "out of bounds", "and y %d above a %d m high world" % [sz.y + 100, sz.y])
	if sz.x >= 1000:
		_check(_at(Vector3(900.0, 70.0, 700.0)) == "", "x 900 z 700 is inside a 1024 m world")
		_check(_walk([1.0, 0.002, 0.002], 7.8, 0.0, true, Vector3.ZERO, 0.0, Vector3(900.0, 70.0, 700.0)) == 0, "and a lag spike on its far side is forgiven")
	# the state flags are 32 bits in replays and in snapshot records (streamed worlds write the same ones)
	var fl := PMsg.F_ALIVE | PMsg.F_GROUND | PMsg.F_SURF | PMsg.F_CARRY | PMsg.F_DRIVER | (14 << PMsg.EMOTE_SHIFT) | PMsg.F_CLIMB | PMsg.F_LIE | PMsg.F_MANTLE
	var back := ReplayData.decode_frame(ReplayData.encode_frame(null, 80.0, [{"id": 1, "pos": Vector3(3, 4, 5), "vel": Vector3.ZERO, "yaw": 0.0, "pitch": 0.0, "flags": fl}], PackedByteArray(), 0, []))
	_check(back.players.size() == 1 and back.players[0].flags == fl, "a replay frame keeps all 23 flag bits (%x)" % back.players[0].flags)
	var real: ServerPlayer = w.players.server_player(1)
	var buf := StreamPeerBuffer.new()
	real.climbing = true; real.extra = PMsg.F_MANTLE | (14 << PMsg.EMOTE_SHIFT); p.alive = true; p.vehicle = 0
	w.players._put_player(buf, real, p)
	buf.seek(0)
	var rid := buf.get_u32(); Proto.get_pos(buf)
	for _i in 3: buf.get_16()
	buf.get_u16(); buf.get_8()
	var got := buf.get_u32()
	_check(rid == p.id and got & PMsg.F_CLIMB != 0 and got & PMsg.F_MANTLE != 0 and Emotes.of_flags(got) == 14 and got & PMsg.F_ALIVE != 0, "a snapshot record keeps climb, mantle and the emote (%x)" % got)
	real.climbing = false; real.extra = 0
	sp.free_proxy()
	print("[test] ", "PASS" if bad == 0 else "FAIL"); get_tree().quit(bad)

func _check(ok: bool, t: String) -> void:
	print("[test] ", "ok   " if ok else "FAIL ", t)
	if not ok: bad += 1

## One state at `at` (from a standstill, after a pause of 0.2 s): "" or the reason.
func _at(at: Vector3) -> String:
	p.position = at - Vector3(0.1, 0, 0); sp.reset_motion(p.position)
	return sp.validate(w, p, at, true, false, false, 0.2)

## Walks along x with the given gaps; `step` > 0 replaces the distance speed * gap. `ride` is the velocity of the ground, `lead` seconds of earlier ride
## before the first state. Returns how many states were refused.
func _walk(gaps: Array, speed: float, step := 0.0, sprint := true, ride := Vector3.ZERO, lead := 0.0, from := Vector3(20, 0.0, 20)) -> int:
	p.position = from; sp.reset_motion(p.position)
	if ride != Vector3.ZERO: sp.ride_vel = ride; sp.ride_until = Time.get_ticks_msec() / 1000.0 + 60.0
	var x := p.position.x; var n := 0
	for g: float in gaps:
		x += step if step > 0.0 else speed * g
		var to := Vector3(x, from.y, from.z)
		if sp.validate(w, p, to, true, false, sprint, g) == "": p.position = to
		else: n += 1; x = p.position.x
	return n

extends Node
## P3 arcade: the three example games play through their chips (inputs set on control seats, pictures read back).
## ./gd run -- --host --map=void --port=32601 --no-ui --no-save --test=res://tests/p3_games.gd
const T := preload("res://tests/b_util.gd")
var w: World
var lm: LogicManager

func _ready() -> void:
	get_tree().create_timer(55.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "p3_games"))
	await get_tree().process_frame
	w = Game.world; lm = w.logic
	T.add_floor(w)
	T.player(1, Vector3(0, 0.05, 0))
	Engine.time_scale = 3.0
	await _pong()
	await _snake()
	await _breaker()
	Engine.time_scale = 1.0
	T.finish(get_tree(), "p3_games")

func wait(s: float) -> void:
	for i in maxi(1, roundi(s * 60.0 / Engine.time_scale)): await get_tree().physics_frame

func _spawn(id: String, pos: Vector3) -> Prop:
	return w.props.spawn(id, Transform3D(Basis(), pos), 1, true)

## A cabinet: screen, chip, seat and speaker, wired as the example chips expect. Returns {chip, screen, seat, seat2, speaker}.
func _cabinet(code: String, big: bool, x: float, two_seats := false) -> Dictionary:
	var scr := _spawn("gadget_pixelscreen_big" if big else "gadget_pixelscreen", Vector3(x, 1, -6))
	var chip := _spawn("gadget_chip", Vector3(x, 0.1, -4))
	var seat := _spawn("gadget_controlseat", Vector3(x, 0.5, -2))
	var seat2 := _spawn("gadget_controlseat", Vector3(x + 1, 0.5, -2)) if two_seats else null
	var spk := _spawn("gadget_speaker", Vector3(x - 1, 0.4, -6))
	var g: Gadget = lm.gadgets[chip.pid]
	var e := lm.upload_code(g, code)
	T.ok(e == "", "chip uploads: %s" % e)
	for pair in [[chip, "Screen", scr, "Link"], [chip, "Beep", spk, "Play"], [chip, "Sound", spk, "Sound"]]: lm.add_wire(pair[0].pid, pair[1], pair[2].pid, pair[3])
	for k in ["X", "Y", "Fire", "Seated"]:
		if g.in_type(k) != "": lm.add_wire(seat.pid, k, chip.pid, k)
	if two_seats:
		for k in ["Y", "Fire", "Seated"]: lm.add_wire(seat2.pid, k, chip.pid, k + "2")
	return {"chip": g, "screen": scr, "seat": lm.gadgets[seat.pid], "seat2": lm.gadgets[seat2.pid] if two_seats else null, "pid": scr.pid}

func _st(c: Dictionary, key: String) -> Variant: return (c.chip as Gadget).state_t.hash.get(key)

func _fire(g: Gadget) -> void:
	lm.set_out(g, "Seated", 1.0); lm.set_out(g, "Fire", 1.0)
	await wait(0.12)
	lm.set_out(g, "Fire", 0.0)
	await wait(0.08)

func _lit(c: Dictionary, color: int) -> int:
	var n := 0
	for v in lm.arcade.picture(c.pid).px: if v == color: n += 1
	return n

func _pong() -> void:
	var c := _cabinet(ArcadeGames.PONG, false, 0.0, true)
	await wait(0.5)
	T.ok(_st(c, "mode") == "title" and _lit(c, 10) > 10, "Pong shows its title")
	await _fire(c.seat)
	T.ok(_st(c, "mode") == "play", "Fire starts a game")
	var p1: float = _st(c, "p1")
	lm.set_out(c.seat, "Y", 1.0)
	await wait(0.4)
	T.ok(float(_st(c, "p1")) < p1 - 3.0, "forward moves the left paddle up (%.1f to %.1f)" % [p1, _st(c, "p1")])
	lm.set_out(c.seat, "Y", 0.0)
	var bx: float = _st(c, "bx")
	await wait(1.0)
	T.ok(absf(float(_st(c, "bx")) - bx) > 3.0, "the ball moves")
	T.ok(_lit(c, 12) > 5 and _lit(c, 9) > 5 and _lit(c, 7) >= 4, "paddles and ball are drawn")
	var g: Gadget = c.chip
	T.ok(g.ops_last < 3000, "a Pong tick costs %d instructions" % g.ops_last)
	(g.state_t.hash as Dictionary)["s2"] = 4.0
	for i in 14:
		await wait(2.0)
		if _st(c, "mode") == "over": break
	T.ok(_st(c, "mode") == "over" and float(_st(c, "s2")) >= 5.0, "the right player wins at five points")
	T.ok(lm.arcade.picture(c.pid).px.has(10), "the winner banner is drawn")
	await wait(2.0)
	await _fire(c.seat)
	T.ok(_st(c, "mode") == "play" and float(_st(c, "s1")) == 0.0, "Fire after the end starts a new game")
	lm.set_out(c.seat, "Seated", 0.0)
	lm.set_out(c.seat2, "Seated", 1.0); lm.set_out(c.seat2, "Y", -1.0)
	var p2: float = _st(c, "p2")
	await wait(0.4)
	T.ok(float(_st(c, "p2")) > p2 + 3.0, "a second seat moves the right paddle")

func _snake() -> void:
	var c := _cabinet(ArcadeGames.SNAKE, false, 6.0)
	await wait(0.5)
	T.ok(_st(c, "mode") == "title", "Snake shows its title")
	await _fire(c.seat)
	T.ok(_st(c, "mode") == "play", "Snake starts")
	var sx: BLTable = _st(c, "sx"); var sy: BLTable = _st(c, "sy")
	var x0: float = sx.arr[0]
	await wait(0.45)
	T.ok(float(sx.arr[0]) > x0, "the snake moves right")
	var len0: int = sx.arr.size()
	var hash: Dictionary = (c.chip as Gadget).state_t.hash
	hash["fx"] = float(sx.arr[0]) + 2.0; hash["fy"] = float(sy.arr[0])
	await wait(0.6)
	T.ok(sx.arr.size() == len0 + 1 and float(_st(c, "score")) == 1.0, "eating a dot grows the snake and scores")
	lm.set_out(c.seat, "Y", -1.0)   # down
	await wait(0.4)
	lm.set_out(c.seat, "Y", 0.0)
	T.ok(float(_st(c, "dy")) == 1.0 and float(_st(c, "dx")) == 0.0, "steering turns it")
	lm.set_out(c.seat, "Y", 1.0)    # straight back up: that is a 180 degree turn, so it must be refused
	await wait(0.05)
	var dy: float = _st(c, "dy")
	lm.set_out(c.seat, "Y", 0.0)
	T.ok(dy == 1.0, "it cannot turn back on itself")
	await wait(4.0)
	T.ok(_st(c, "mode") == "over" and float(_st(c, "hi")) >= 1.0, "hitting a wall ends the game and keeps the best score")
	var ops0 := (c.chip as Gadget).ops_total
	await wait(2.0)
	T.ok((c.chip as Gadget).ops_total - ops0 < 20 * 4000 * 2, "Snake costs %d instructions a tick" % ((c.chip as Gadget).ops_total - ops0) if false else "Snake stays cheap (%d instructions in 2 s)" % ((c.chip as Gadget).ops_total - ops0))

func _breaker() -> void:
	var c := _cabinet(ArcadeGames.BREAKER, true, 12.0)
	await wait(0.5)
	T.ok(_st(c, "mode") == "title" and lm.arcade.picture(c.pid).w == 64, "Brick Breaker shows its title on the big screen")
	await _fire(c.seat)
	T.ok(_st(c, "mode") == "play" and _st(c, "stuck") == true, "the ball waits on the bat")
	lm.set_out(c.seat, "X", 1.0)
	await wait(0.3)
	lm.set_out(c.seat, "X", 0.0)
	T.ok(float(_st(c, "bx")) > 40.0, "the ball follows the bat while it waits")
	await _fire(c.seat)
	T.ok(_st(c, "stuck") == false and float(_st(c, "by")) < 43.0, "Fire launches the ball")
	var hash: Dictionary = (c.chip as Gadget).state_t.hash
	hash["bx"] = 5.0; hash["by"] = 26.0; hash["vx"] = 0.0; hash["vy"] = -22.0
	var left0: float = _st(c, "left")
	await wait(1.0)
	T.ok(float(_st(c, "left")) < left0 and float(_st(c, "score")) >= 10.0, "the ball breaks a brick and scores")
	T.ok((c.chip as Gadget).ops_last < 6000, "a Brick Breaker tick costs %d instructions" % (c.chip as Gadget).ops_last)
	T.ok(lm.arcade.picture(c.pid).px.has(8) and lm.arcade.picture(c.pid).px.has(12), "the wall is drawn in colour")
	hash["by"] = 60.0; hash["vy"] = 5.0
	await wait(0.4)
	T.ok(float(_st(c, "lives")) == 2.0 and _st(c, "stuck") == true, "a lost ball costs a life")

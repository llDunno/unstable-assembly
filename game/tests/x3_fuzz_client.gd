extends Node
## X3 fuzz test, client half. role=junk sends random, mostly wrongly typed payloads to every wardrobe message id;
## role=witness joins afterwards and shares an ordinary item. --no-ui --no-save --role=junk|witness --connect=127.0.0.1:P
const U := preload("res://tests/x3_util.gd")
var _fails := 0
var _ended: Array[String] = []
var _rng := RandomNumberGenerator.new()

func _check(ok: bool, what: String) -> void:
	print("[test] ", "ok   " if ok else "FAIL ", what)
	if not ok: _fails += 1

func _until(pred: Callable, timeout := 20.0) -> bool:
	var t := 0.0
	while not pred.call() and t < timeout:
		await get_tree().create_timer(0.1).timeout; t += 0.1
	return pred.call()

func _value(depth := 0) -> Variant:
	match _rng.randi() % 12:
		0: return _rng.randi()
		1: return NAN
		2: return "x".repeat(_rng.randi_range(0, 700))
		3: return PackedByteArray(range(_rng.randi_range(0, 40)))
		4: return _rng.randf()
		5: return null
		6: return Vector3(1, 2, 3)
		7:
			var a: Array = []
			if depth < 3: for i in _rng.randi_range(0, 70): a.append(_value(depth + 1))
			return a
		8: return {"a": 1}
		9: return true
		10:
			var b := PackedByteArray(); b.resize(_rng.randi_range(4000, 9000)); return b
		_: return -_rng.randi_range(0, 100)

func _ready() -> void:
	get_tree().create_timer(70.0).timeout.connect(func(): print("[test] FAIL timeout"); get_tree().quit(1))
	Game.session_ended.connect(func(r): _ended.append(r))
	_rng.seed = int(Config.args.get("seed", 7))
	_check(await _until(func(): return Game.me() != null and Game.me().ready and Game.world != null, 20.0), "in the game")
	if Config.args.get("role", "junk") == "junk":
		for i in 400:
			if not _ended.is_empty(): break
			var d: Array = []
			for k in _rng.randi_range(0, 5): d.append(_value())
			Net.to_server(380 + _rng.randi() % 20, d)
			await get_tree().create_timer(0.02).timeout
		_check(await _until(func(): return not _ended.is_empty(), 5.0), "the sender of garbage was removed (%s)" % str(_ended))
	else:
		await get_tree().create_timer(3.0).timeout
		var r := U.res(U.hat1())
		Game.share.store.keep(r, "made")
		var acked := [false]
		Game.share.client.answered.connect(func(id, ok): if id == r.id and ok: acked[0] = true)
		Game.share.client.offer(r.id)
		_check(await _until(func(): return acked[0], 15.0), "the witness could share an item after the fuzz")
	print("[test] ", "PASS" if _fails == 0 else "FAIL", " x3_fuzz ", Config.args.get("role", ""))
	get_tree().quit(1 if _fails else 0)

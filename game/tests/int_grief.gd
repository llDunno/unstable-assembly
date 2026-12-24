extends Node
## A griefer with a modified client (tests/int_grief.sh). It joins a server, then for `--dur` seconds sends every message the
## server understands with hostile payloads: right types but extreme values, real prop ids and peer ids, far away vectors,
## huge strings, nested arrays. It stays just under each message's rate limit, so what it tests is the handlers and not the rate
## guard; at the end it floods one message to prove the guard kicks. Prints what the server answered; the shell script
## fails on any error line in the server log.
var dur := 30.0
var t := 0.0
var _clock := {}
var rng := RandomNumberGenerator.new()
var sent := 0
var kicked := false
var _flood_done := false
var _ids: Array[int] = []


const SKIP := [Proto.HELLO, Proto.CHALLENGE]

func _ready() -> void:
	if Config.is_dedicated(): return
	dur = float(Config.args.get("dur", 30))
	rng.seed = int(Config.args.get("seed", 77))
	Game.session_ended.connect(func(r: String): kicked = true; print("[grief] session ended: ", r); _end())

func _physics_process(dt: float) -> void:
	if Config.is_dedicated() or Game.me() == null or not Game.me().ready or Game.world == null or Game.world.players.local == null: return
	t += dt
	if kicked: return
	if t < 2.0: return
	if _ids.is_empty() and t < 3.0: _setup()
	if t < 6.0: return
	if t < dur: _fuzz(dt)
	elif not _flood_done:
		_flood_done = true
		_flood()
	elif t > dur + 4.0: _end()

## Props of every kind that matter to the handlers: a chest, a chair, a candle, a barrel, a car, a door.
func _setup() -> void:
	_ids.append(1)
	var w := Game.world
	var at := w.players.local.global_position
	for id in ["dungeon_chest", "furniture_chair_a", "dungeon_candle", "proto_barrel_a", "kitchen_fridge_a", "kitchen_door_a", "kitchen_stove_single", "furniture_couch", "dungeon_torch"]:
		if Registry.props.has(id): w.props.request_spawn(id, at + Vector3(rng.randf_range(-3, 3), 2, rng.randf_range(-3, 3)), 0.0)
	w.props.request_spawn("vehicle_car_sedan", at + Vector3(4, 2, 0), 0.0)

func _fuzz(dt: float) -> void:
	var peers := Game.players.keys()
	var pids: Array = Game.world.props.props.keys()
	for msg: int in Net._server_h:
		if msg in SKIP: continue
		var h: Array = Net._server_h[msg]
		var rate: float = float(h[2])
		_clock[msg] = float(_clock.get(msg, 0.0)) + dt
		if _clock[msg] < 1.0 / minf(rate, 3.0) + 0.05: continue
		_clock[msg] = 0.0
		var data: Array = []
		for ty: int in h[1]: data.append(_value(ty, pids, peers))
		Net.to_server(msg, data, Proto.CH_CTRL if rng.randf() < 0.6 else Proto.CH_INPUT)
		sent += 1

func _value(ty: int, pids: Array, peers: Array) -> Variant:
	var pick := rng.randi() % 7
	match ty:
		Proto.I:
			match pick:
				0: return 0
				1: return -1
				2: return 9223372036854775807
				3: return -9223372036854775807
				4: return 2147483648
				_:
					if pids.is_empty() or rng.randf() < 0.3: return peers[rng.randi() % peers.size()]
					return pids[rng.randi() % pids.size()]
		Proto.F:
			return [0.0, 1e30, -1e30, 1e-30, 0.5, 100000.0, -3.0][pick]
		Proto.S:
			return ["", "x".repeat(500), "[b]x[/b][url=evil]", "../../../etc", "%s%d%n", "\u202ea", "/rule fire on", "tool:bucket"][pick]
		Proto.V3:
			return [Vector3.ZERO, Vector3(1e30, 1e30, 1e30), Vector3(-5000, 0, 5000), Vector3(0, -1e9, 0), Vector3(1, 1, 1), Vector3(0.0001, 0, 0), Game.world.players.local.global_position + Vector3(0, 2, 0)][pick]
		Proto.V3I:
			return [Vector3i.ZERO, Vector3i(2147483647, 0, 0), Vector3i(-1, -1, -1), Vector3i(100000, 100000, 100000), Vector3i(64, 4, 64), Vector3i(1, 100, 1), Vector3i.ZERO][pick]
		Proto.B:
			return pick % 2 == 0
		Proto.ARR:
			match pick:
				0: return []
				1: return [null, null]
				2: return [[], [[]], {}]
				3: var a := []; for i in 64: a.append(i * 99999999)
				4: return ["a", 1, 2.5, Vector3.ONE, null]
				5: return [-1, -1, -1, -1]
				_: return [pids.size(), "x", 7]
			var big := []
			for i in 64: big.append(-i)
			return big
		Proto.DICT:
			return [{}, {"a": null}, {"pid": -1}, {"x": {"y": {"z": 1}}}, {1: 2}, {"text": "x".repeat(400)}, {"mode": 9999}][pick]
		Proto.BYTES:
			var b := PackedByteArray()
			b.resize([0, 1, 7, 4096, 100, 3, 12][pick])
			for i in b.size(): b[i] = rng.randi() % 256
			return b
	return null

## One reliable message far above its rate: the rate guard must drop it and kick after 20 violations.
func _flood() -> void:
	for i in 80: Net.to_server(PropNet.UNDO_REQ, [])
	print("[grief] flood sent")

func _end() -> void:
	if _flood_done and not kicked: print("[grief] WARNING flood did not end the session")
	print("[grief] sent ", sent, " hostile messages; kicked: ", kicked)
	get_tree().quit(0)

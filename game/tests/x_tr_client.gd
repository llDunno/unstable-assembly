extends Node
## Regression (Turncoat), client half: logs what the wire and a replay recording say about a kill.
var _rec: ReplayRecorder
var _info := {}
func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func() -> void: get_tree().quit(0))
	while not (Game.me() != null and Game.me().ready and Game.world != null): await get_tree().create_timer(0.1).timeout
	for msg: int in [PMsg.DEATH, Proto.PLAYER_INFO]:
		var cur: Callable = Net._client_h.get(msg)
		if not cur.is_valid(): continue
		var m := msg
		Net._client_h[msg] = func(d: Array) -> void:
			_see(m, d); cur.call(d)
	_rec = ReplayRecorder.new(); add_child(_rec); _rec.start(Game.world)
	await get_tree().create_timer(float(Config.args.get("wait", 28.0))).timeout
	var rd := _rec.extract(30.0)
	if rd != null:
		for e: Array in rd.events:
			if e[1] == "death": print("[x] REPLAY death victim=", e[2], " attacker=", e[3])
	get_tree().quit(0)

func _see(msg: int, d: Array) -> void:
	if msg == PMsg.DEATH: print("[x] WIRE DEATH victim=", d[0], " attacker=", d[1])
	else:
		var prev: Array = _info.get(d[0], [])
		if not prev.is_empty() and (prev[5] != d[5] or prev[4] != d[4]): print("[x] WIRE KILLS peer=", d[0], " kills ", prev[5], "->", d[5], " score ", prev[4], "->", d[4])
		_info[d[0]] = d

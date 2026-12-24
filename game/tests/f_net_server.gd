extends Node
## Dedicated server half of the network test. Spawns gadget props (fakes) when a client is ready, presses the button once
## the client built its contraption, and passes when the client left after seeing the lamp light up.
## Run: ./gd run -- --server --port=25611 --no-save --test=res://tests/f_net_server.gd   (+ f_net_client.gd processes)
var lm: LogicManager
var w: World
var _spawned := false
var _pressed_at := -1.0
var _seen_ready := 0
var _t := 0.0
var _done := false
var _left := 0

func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func(): _finish(false, "timeout"))
	w = Game.world; lm = w.logic
	FFakes.install(w)
	Game.player_changed.connect(_on_player)
	Game.player_removed.connect(_on_removed)

func _on_player(p: PlayerInfo) -> void:
	if not p.ready or _spawned: return
	_spawned = true
	p.position = Vector3(10, 5, 10)
	_seen_ready += 1
	for def in [["button", Vector3(10, 5, 10)], ["lamp", Vector3(12, 5, 10)], ["chip", Vector3(11, 5, 12)], ["screen", Vector3(14, 5, 10)]]:
		FFakes.spawn(w, "gadget_" + def[0], def[1], p.id)
	print("[net_server] props spawned for ", p.name)

func _process(dt: float) -> void:
	_t += dt
	if not _spawned or _done: return
	var chip: Gadget = lm.gadgets.get(3)
	if _pressed_at < 0.0 and chip != null and chip.state == Gadget.S_RUN and lm.wires.size() >= 2:
		_pressed_at = _t
		var p: PlayerInfo = Game.players.values()[0]
		print("[net_server] client built it: pressing the button; chip code: ", chip.code.length(), " chars")
		lm.on_use(p, {"kind": "prop", "ref": 1})

func _on_removed(p: PlayerInfo) -> void:
	_left += 1
	if _left < int(Config.args.get("expect", 1)): return
	var chip: Gadget = lm.gadgets.get(3)
	var ok := _pressed_at >= 0.0 and chip != null and chip.state == Gadget.S_RUN and lm.wires.size() >= 2 and chip.owner != 0
	_finish(ok, "client left; pressed=%s chip=%s wires=%d" % [_pressed_at >= 0.0, chip.state_name() if chip else "none", lm.wires.size()])

func _finish(ok: bool, why: String) -> void:
	if _done: return
	_done = true
	print("[net_server] ", "PASS " if ok else "FAIL ", why)
	get_tree().quit(0 if ok else 1)

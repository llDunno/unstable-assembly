extends Node
## Listen host for tests/l3_relay_e2e.sh: registers with the relay, prints its code, waits for a friend, checks the friend's identity is
## bound (the relay name was accepted as one of the host's own addresses), and passes when the friend has left again.
var _printed := false
var _bound := false
var _seen := false

func _ready() -> void:
	get_tree().create_timer(90.0).timeout.connect(func(): _done(false, "timeout"))

func _process(_dt: float) -> void:
	var rh := Game.services.relay_host
	if rh == null: return
	if rh.is_ready() and not _printed:
		_printed = true
		print("[test] CODE ", Game.services.join_code())
	if not _printed: return
	if Game.players.size() >= 2:
		_seen = true
		for p: PlayerInfo in Game.players.values(): if p.id != 1: _bound = p.bound
	elif _seen:
		_done(_bound, "friend came through the relay and left again, identity bound: %s" % _bound)

func _done(ok: bool, why: String) -> void:
	print("[test] ", "PASS " if ok else "FAIL ", why)
	get_tree().quit(0 if ok else 1)

extends Node
## Q 0.1 server half: records every joining identity, checks stability across addresses and the unbound rule.
## ./gd run -- --server --port=P --no-save --admin_password=secret --test=res://tests/q_id_server.gd
var _joined: Array = []   ## [name, uid, bound]
var _fails := 0

func _check(ok: bool, what: String) -> void:
	print("[test] ", "ok   " if ok else "FAIL ", what)
	if not ok: _fails += 1

func _ready() -> void:
	get_tree().create_timer(70.0).timeout.connect(func(): _finish("timeout"))
	Game.player_added.connect(func(p: PlayerInfo):
		_joined.append([p.name, p.uid, p.bound]); print("[q] joined ", p.name, " ", p.uid, " bound=", p.bound))
	Game.player_removed.connect(func(p: PlayerInfo): if p.name == "Done": _finish("done"))

func _finish(why: String) -> void:
	var seq := _joined.filter(func(j): return j[0].begins_with("Seq"))
	var other := _joined.filter(func(j): return j[0].begins_with("Other"))
	_check(seq.size() >= 4, "Seq joined %d times (wanted 4: 127.0.0.1, localhost, LAN, relayed-address)" % seq.size())
	var uids := {}
	for j in seq: uids[j[1]] = true
	_check(uids.size() == 1 and not seq.is_empty() and seq[0][1].length() == 32, "same uid from every address")
	_check(other.size() == 1 and not uids.has(other[0][1]), "a different key is a different uid")
	_check(seq.size() >= 3 and seq[0][2] and seq[1][2] and seq[2][2], "own addresses are bound")
	_check(seq.size() >= 4 and not seq[3][2], "a dialled address that is not ours is unbound")
	print("[test] ", "PASS" if _fails == 0 else "FAIL", " q_id_server (", why, ")")
	get_tree().quit(1 if _fails else 0)

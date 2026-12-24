extends Node
## Server half of x4_policy.sh: dedicated server that stays until --expect players have come and gone, then checks that nothing
## of them is left behind.
var _fails := 0
var _checks := 0
var _joined := {}
var _seen_max := 0

func _check(ok: bool, what: String, detail := "") -> void:
	_checks += 1
	print("[x4] ", "ok   " if ok else "FAIL ", what, "" if ok or detail == "" else "  " + detail)
	if not ok: _fails += 1

func _ready() -> void:
	get_tree().create_timer(170.0).timeout.connect(func(): print("[x4] FAIL server timeout"); get_tree().quit(1))
	Game.player_added.connect(func(p: PlayerInfo): _joined[p.id] = p.name)
	await get_tree().process_frame
	var expect := int(Config.args.get("expect", 3))
	while true:
		await get_tree().create_timer(0.3).timeout
		_seen_max = maxi(_seen_max, Game.players.size())
		if _seen_max >= expect and Game.players.is_empty(): break
	await get_tree().create_timer(0.5).timeout
	var sv := Game.share.server
	for id: int in _joined.keys():
		var left := not sv.worn.has(id) and not sv.offered_to.has(id) and not sv._incoming.has(id) and not sv._outgoing.has(id) and not sv._budget.has(id)
		left = left and not WardrobeHub.looks.has(id) and not WardrobeHub._sv.has(id) and not WardrobeHub._refused.has(id)
		_check(left, "server: nothing is kept for %s after they left" % _joined[id])
	_check(sv.items.size() <= ShareServer.MAX_CACHE, "server: the item table stays within its cap (%d)" % sv.items.size())
	_check(sv.lists.block_items.is_empty(), "server: the unblock removed the block (%d)" % sv.lists.block_items.size())
	print("[x4] ", "PASS" if _fails == 0 else "FAIL", " x4 server: %d checks, %d failed" % [_checks, _fails])
	get_tree().quit(1 if _fails else 0)

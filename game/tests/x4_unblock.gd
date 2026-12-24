extends Node
## Unblocking an item really frees it: its shape no longer catches copies (also after a restart), the copies already caught are shown again.
##   ./gd run -- --no-ui --no-save --test=res://tests/x4_unblock.gd
const C := preload("res://tests/x2_util.gd")
var _fails := 0

func _check(ok: bool, what: String) -> void:
	print("[test] ", "ok   " if ok else "FAIL ", what)
	if not ok: _fails += 1

func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func(): print("[test] FAIL timeout"); get_tree().quit(1))
	var sv: ShareServer = Game.share.server
	sv.lists = ShareLists.new()
	sv.lists.path = "user://x4_unblock/lists.json"
	var a := ItemCodec.from_variant(WardrobeItem.sanitize(C.sample_item("Loud hat", "head_top", 1.0)))
	var b := ItemCodec.from_variant(WardrobeItem.sanitize(C.sample_item("Loud hat copy", "head_top", 1.03)))
	_check(a.ok and b.ok and a.id != b.id, "two near-identical items")
	sv._store(a); sv._store(b)
	sv._block_item(a.id, "blocked by test", 1)
	_check(sv.lists.block_items.has(a.id) and sv.lists.block_shapes.size() == 1, "the host blocks the first: its shape is on the list")
	var hit := sv.lists.shape_hit(sv._sig_of(b.id))
	_check(not hit.is_empty() and hit.id == a.id, "the near copy is recognised as that shape")
	sv._after_shape(0, b.id, 0)
	_check(sv.lists.auto_blocked.has(b.id), "so it was hidden by its shape")
	# a restart keeps the link between the shape and the item it came from
	sv.lists.save()
	var again := ShareLists.new()
	again.path = sv.lists.path
	again.load_file()
	_check(again.block_shapes.size() == 1 and again.block_shapes[0].id == a.id and again.auto_via.get(b.id, "") == a.id, "the link survives a restart")
	_check(sv.unblock_item(a.id), "the host unblocks the first")
	_check(not sv.lists.block_items.has(a.id) and sv.lists.block_shapes.is_empty() and not sv.lists.auto_blocked.has(b.id), "its shape is gone and the copy it caught is free again")
	_check(sv.lists.shape_match(sv._sig_of(b.id)) == "", "a copy sent after a restart is no longer refused")
	_check(not sv.unblock_item(a.id), "unblocking twice does nothing")
	# strikes: only the player who brought the item, not everyone who tried it on
	var up := PlayerInfo.new(); up.id = 5; up.uid = "a".repeat(32)
	var tr := PlayerInfo.new(); tr.id = 6; tr.uid = "b".repeat(32)
	Game.players[5] = up; Game.players[6] = tr
	var c := ItemCodec.from_variant(WardrobeItem.sanitize(C.sample_item("Rude hat", "head_top", 0.7)))
	sv._store(c)
	sv.items[c.id]["from_uid"] = up.uid
	sv.worn[5] = {c.id: true}; sv.worn[6] = {c.id: true}
	sv._block_item(c.id, "blocked by test", 1)
	_check(int(sv.lists.strikes.get(up.uid, 0)) == 1 and not sv.lists.strikes.has(tr.uid), "only the player who brought a blocked item gets the strike")
	Game.players.erase(5); Game.players.erase(6)
	DirAccess.remove_absolute("user://x4_unblock/lists.json")
	print("[test] ", "PASS" if _fails == 0 else "FAIL", " x4_unblock")
	get_tree().quit(1 if _fails else 0)

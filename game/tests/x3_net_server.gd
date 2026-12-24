extends Node
## X3 network test, server half. --server --test=res://tests/x3_net_server.gd --srole=s1 --expect=3 --share-dir=scratch/x3_s1 --no-save
const U := preload("res://tests/x3_util.gd")
var _fails := 0
var _joined := {}
var _validated: Array = []
var _seen_max := 0

func _check(ok: bool, what: String) -> void:
	print("[test] ", "ok   " if ok else "FAIL ", what)
	if not ok: _fails += 1

func _ready() -> void:
	get_tree().create_timer(85.0).timeout.connect(func(): print("[test] FAIL server timeout"); get_tree().quit(1))
	Game.player_added.connect(func(p: PlayerInfo): _joined[p.name] = p.uid)
	await get_tree().process_frame
	Game.share.server.item_validated.connect(func(peer, id, ok, why): _validated.append([peer, id, ok, why]))
	var expect := int(Config.args.get("expect", 3))
	while true:
		await get_tree().create_timer(0.3).timeout
		_seen_max = maxi(_seen_max, Game.players.size())
		if _seen_max >= expect and Game.players.is_empty(): break
	await get_tree().create_timer(0.5).timeout
	var sv := Game.share.server
	var hat := ItemCodec.id_of(U.res(U.hat1()).item)
	var loud := ItemCodec.id_of(U.res(U.loud()).item)
	match str(Config.args.get("srole", "s1")):
		"s1":
			_check(sv.lists.pinned == [hat], "s1: the hat is pinned")
			_check(sv.lists.block_items.has(loud), "s1: the loud hat is on the block list")
			_check(sv.lists.block_shapes.size() >= 1, "s1: its shape is on the block list")
			_check(sv.items.has(hat) and sv.items[hat].tag.length() == 4, "s1: the server holds the signed hat with a maker tag")
			var near := ItemCodec.id_of(U.res(U.loud(0.602)).item)
			_check(sv.lists.auto_blocked.has(near) and not sv.lists.block_items.has(near), "s1: the near copy is hidden by its shape, by id only")
			_check(sv.lists.block_shapes.size() == 1, "s1: the copy did not add a shape of its own (%d)" % sv.lists.block_shapes.size())
			_check(int(sv.lists.strikes.get(_joined.get("Ada", ""), 0)) == 1, "s1: ada has one strike (for wearing the blocked hat), the copy gave none (%s)" % str(sv.lists.strikes))
			_check(FileAccess.get_file_as_string(str(Config.args["share-dir"]).path_join("lists.json")).contains(near), "s1: the hidden copy is saved in lists.json")
			var exp := FileAccess.get_file_as_string(str(Config.args["share-dir"]).path_join("share_export.json"))
			_check(loud in exp and hat in exp and "restricted" not in exp, "s1: the exported lists hold ids and no player ids")
			_check(FileAccess.file_exists(str(Config.args["share-dir"]).path_join("items/%s.wear" % hat)), "s1: the pinned item is saved on disk")
		"s2":
			var evil := ItemCodec.id_of(U.res(U.evil()).item)
			_check(sv.hidden.has(evil), "s2: the reported hat is hidden for everyone")
			var saved := FileAccess.get_file_as_string(str(Config.args["share-dir"]).path_join("lists.json"))
			_check(saved.contains("\"hidden\"") and saved.contains(evil) and saved.contains("\"reports\""), "s2: hidden items and reports are saved, so a restart keeps them")
			var again := ShareLists.new(); again.merge_text(saved, true)
			_check(again.hidden.has(evil) and again.reports.has(evil) and again.reports[evil].by.size() == 3, "s2: a restart would load them back (%d reporters)" % again.reports.get(evil, {"by": {}}).by.size())
			_check(_validated.filter(func(v): return not v[2]).size() >= 3, "s2: three refusals (limit, bomb, wrong id): %d" % _validated.filter(func(v): return not v[2]).size())
		"s3":
			_check(sv.lists.pinned == [hat] and sv.items.has(hat), "s3: the pinned hat was loaded from disk")
			_check(_validated.filter(func(v): return not v[2]).is_empty(), "s3: no data was even asked for the refused item")
		"s4":
			_check(_validated.filter(func(v): return v[2]).size() == 1, "s4: exactly one item accepted after settling")
			_check(sv.lists.strikes.is_empty() and sv.lists.restricted.is_empty(), "s4: the early refusal was no strike (%s)" % str(sv.lists.strikes))
		"s5":
			_check(_validated.filter(func(v): return not v[2]).size() == 5, "s5: five unseen items were uploaded and refused by the shelf policy (%d)" % _validated.filter(func(v): return not v[2]).size())
			_check(sv.lists.strikes.is_empty() and sv.lists.restricted.is_empty(), "s5: five policy refusals gave no strike and no restriction (%s)" % str(sv.lists.strikes))
		"s6":
			_check(_validated.filter(func(v): return v[2]).size() == 10, "s6: all ten worn items were taken (%d)" % _validated.filter(func(v): return v[2]).size())
	print("[test] ", "PASS" if _fails == 0 else "FAIL", " x3_net server ", Config.args.get("srole", ""))
	get_tree().quit(1 if _fails else 0)

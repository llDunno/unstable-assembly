extends Node
## Wardrobe end to end, server half (x0_e2e.sh). Dedicated server with a share folder; it stays until --expect players came and left.
##   --server --test=res://tests/x0_e2e_server.gd --srole=s1|s2 --expect=N --share-dir=scratch/x0_s1 --no-save
const C := preload("res://tests/x2_util.gd")
var _fails := 0
var _checks := 0
var _joined := {}
var _seen_max := 0
var _validated: Array = []

func _check(ok: bool, what: String, detail := "") -> void:
	_checks += 1
	print("[e2e] ", "ok   " if ok else "FAIL ", what, "" if ok or detail == "" else "  " + detail)
	if not ok: _fails += 1

func _ready() -> void:
	get_tree().create_timer(170.0).timeout.connect(func(): print("[e2e] FAIL server timeout"); get_tree().quit(1))
	Game.player_added.connect(func(p: PlayerInfo): _joined[p.name] = p.id)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = Layers.WORLD; floor_body.collision_mask = 0; floor_body.set_meta("kind", "decor")
	var cs := CollisionShape3D.new(); var sh := BoxShape3D.new(); sh.size = Vector3(200, 2, 200); cs.shape = sh; cs.position = Vector3(0, -1, 0)
	floor_body.add_child(cs); Game.world.add_child(floor_body)
	await get_tree().process_frame
	Game.share.server.item_validated.connect(func(peer, id, ok, why): _validated.append([peer, id, ok, why]))
	var expect := int(Config.args.get("expect", 4))
	while true:
		await get_tree().create_timer(0.3).timeout
		for p: PlayerInfo in Game.players.values(): p.alive = true; p.position = Vector3(float(p.id % 6) * 1.5, 0.1, 0.0)
		_seen_max = maxi(_seen_max, Game.players.size())
		if _seen_max >= expect and Game.players.is_empty(): break
	await get_tree().create_timer(0.5).timeout
	var sv := Game.share.server
	var cap := ItemCodec.id_of(ItemCodec.from_variant(C.sample_item("Ada Cap")).item)
	match str(Config.args.get("srole", "s1")):
		"s1":
			var made := sv.items.keys().filter(func(h: String): return sv.items[h].name == "Ada Cap")
			_check(made.size() == 1, "server: holds Ada's cap once (%d)" % made.size())
			if not made.is_empty():
				var id: String = made[0]
				_check(sv.items[id].signed and sv.items[id].tag.length() == 4, "server: the cap carries its maker's tag")
				_check(sv.lists.block_items.has(id), "server: the host's block is on the list")
				var saved := FileAccess.get_file_as_string(str(Config.args["share-dir"]).path_join("lists.json"))
				_check(saved.contains(id), "server: the block is saved in lists.json")
			var accepted := _validated.filter(func(v): return v[2])
			_check(accepted.size() >= 1, "server: the made item was taken (%d)" % accepted.size())
		"s2":
			_check(sv.lists.block_items.size() == 1, "server after restart: the block list was loaded (%d)" % sv.lists.block_items.size())
			_check(not sv.items.has(cap) or sv.lists.block_items.has(cap), "server after restart: the blocked cap is not taken again")
			_check(_validated.filter(func(v): return v[2]).is_empty(), "server after restart: nothing was accepted from Eve")
	print("[e2e] ", "PASS" if _fails == 0 else "FAIL", " x0_e2e server %s: %d checks, %d failed" % [Config.args.get("srole", ""), _checks, _fails])
	get_tree().quit(1 if _fails else 0)

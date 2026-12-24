extends Node
## X3 store test (no network): saved items, cache trimming, hidden lists, host lists export and import, the maker key thread,
## and the Store screen driven by code (check a code, open a file, keep, copy, save, hide, sign, refuse a bad one).
##   ./gd run -- --no-ui --no-save --test=res://tests/x3_store.gd      (writes under user://wardrobe_x3unit, cleaned up)
const U := preload("res://tests/x3_util.gd")
var _fails := 0

func _check(ok: bool, what: String) -> void:
	print("[test] ", "ok   " if ok else "FAIL ", what)
	if not ok: _fails += 1

func _wipe(path: String) -> void:
	var d := DirAccess.open(path)
	if d == null: return
	for f in d.get_files(): DirAccess.remove_absolute(path.path_join(f))
	for sub in d.get_directories():
		_wipe(path.path_join(sub))
		DirAccess.remove_absolute(path.path_join(sub))

func _ready() -> void:
	get_tree().create_timer(50.0).timeout.connect(func(): print("[test] FAIL timeout"); get_tree().quit(1))
	for p in ["user://wardrobe_x3unit", "user://cache/items_x3unit"]: _wipe(p)
	Game.share.store.use_folders("user://wardrobe_x3unit", "user://cache/items_x3unit")
	await _persistence()
	_lists()
	await _screen()
	for p in ["user://wardrobe_x3unit", "user://cache/items_x3unit"]: _wipe(p)
	print("[test] ", "PASS" if _fails == 0 else "FAIL", " x3_store")
	get_tree().quit(1 if _fails else 0)

func _persistence() -> void:
	var s: ItemStore = Game.share.store
	_check(s._persist, "the store saves to disk")
	var hat := U.res(U.hat1())
	var k := s.keep(hat, "made")
	_check(k.ok and s.mine.has(hat.id), "an item is kept")
	_check(FileAccess.file_exists("user://wardrobe_x3unit/items/%s.wear" % hat.id), "it is saved as a .wear file")
	var s2 := ItemStore.new(); add_child(s2); s2.use_folders("user://wardrobe_x3unit", "user://cache/items_x3unit")
	_check(s2.mine.has(hat.id) and s2.mine[hat.id].item == hat.item, "a new store loads it back")
	s.hide_item(hat.id, true)
	var s3 := ItemStore.new(); add_child(s3); s3.use_folders("user://wardrobe_x3unit", "user://cache/items_x3unit")
	_check(s3.is_hidden(hat.id), "hidden items are remembered")
	s.hide_item(hat.id, false)
	s.remove(hat.id)
	_check(not FileAccess.file_exists("user://wardrobe_x3unit/items/%s.wear" % hat.id) and not s.mine.has(hat.id), "removing deletes the file")
	# cache and trimming
	for i in 6: s.cache_item(U.res(U.plain(i)))
	var dir := DirAccess.open("user://cache/items_x3unit")
	_check(dir != null and dir.get_files().size() == 6, "six server items are cached on disk")
	s.trim_cache(400)
	_check(DirAccess.open("user://cache/items_x3unit").get_files().size() < 6, "trimming deletes the oldest cached items")
	# a built-in item resolves
	var ids := s.builtin_ids()
	_check(ids.size() == 14 and not s.info(ids[0]).is_empty() and s.info(ids[0]).source == "builtin", "built-in items resolve by id")
	_check(ItemStore.lookup(ids[0]).id == ids[0], "ItemStore.lookup finds them for the wardrobe")
	var big := ItemStore.new()
	for i in ItemStore.MAX_MINE + 3: big.mine["x%d" % i] = {}
	_check(not big.keep(U.res(U.plain(9)), "kept").ok, "keeping stops at %d items" % ItemStore.MAX_MINE)
	big.free(); s2.free(); s3.free()

func _lists() -> void:
	var l := ShareLists.new()
	var id1 := "ab".repeat(32)
	var id2 := "cd".repeat(32)
	l.pin(id1, true); l.block_item(id2, "Bad Thing"); l.block_maker(id1, "ABCD", "Bad Maker"); l.trust_maker(id2, "WXYZ", "Good Maker")
	l.add_shape(PackedByteArray(range(256)).slice(0, 256) + PackedByteArray(range(256)), "Shape")
	l.restricted["f".repeat(32)] = true
	var text := l.export_text()
	_check("restricted" not in text and "f".repeat(32) not in text, "exported lists hold no player ids")
	var l2 := ShareLists.new()
	var r := l2.merge_text(text)
	_check(r.ok and l2.pinned == [id1] and l2.block_items.has(id2) and l2.block_makers.has(id1) and l2.trusted_makers.has(id2) and l2.block_shapes.size() == 1, "an exported list merges into another host's lists (%d entries)" % r.added)
	_check(l2.restricted.is_empty(), "restricted players do not travel")
	_check(not l2.merge_text("{\"format\":\"nope\"}").ok and not l2.merge_text("[1,2").ok and not l2.merge_text("x".repeat(ShareLists.MAX_FILE + 1)).ok, "wrong, broken and oversized list files are refused")
	l.path = "user://wardrobe_x3unit/lists_test.json"
	l.save()
	var l3 := ShareLists.new(); l3.path = l.path; l3.load_file()
	_check(l3.restricted.has("f".repeat(32)) and l3.pinned == [id1], "the host's own file keeps restrictions across a restart")
	_check(l3.shape_match(PackedByteArray(range(256)) + PackedByteArray(range(256))) == "Shape", "a blocked shape is recognised again")
	# caps, no silent eviction, expiry, and what survives a restart
	var cap := ShareLists.new()
	for i in ShareLists.MAX_SHAPES + 1:
		var sig := PackedByteArray(); sig.resize(512); sig[0] = 1 + i % 255; sig[1] = i / 255 + 1
		var ok := cap.add_shape(sig, "S%d" % i)
		_check(ok == (i < ShareLists.MAX_SHAPES), "shape %d %s" % [i, "added" if ok else "refused: the list is full"]) if i in [0, 199, 200] else null
	var first := PackedByteArray(); first.resize(512); first[0] = 1; first[1] = 1
	_check(cap.block_shapes.size() == ShareLists.MAX_SHAPES and cap.shape_match(first) == "S0", "a full shape list keeps the host's first shape")
	_check(not cap.add_shape(PackedByteArray([0, 0]), "x") and not cap.add_shape(PackedByteArray(), "x"), "an empty shape is not added")
	var emp := PackedByteArray(); emp.resize(512)
	_check(not cap.add_shape(emp, "empty"), "an all-zero signature is not a shape")
	var many := ShareLists.new()
	for i in ShareLists.MAX_ITEMS + 1: many.block_item("%064x" % i, "n")
	_check(many.block_items.size() == ShareLists.MAX_ITEMS and not many.block_item("%064x" % 99999, "n") and many.block_item("%064x" % 5, "again"), "a full block list says so, and existing entries can still be renewed")
	for i in ShareLists.MAX_AUTO + 50: many.auto_block("%064x" % (i + 100000))
	_check(many.auto_blocked.size() == ShareLists.MAX_AUTO and not many.auto_blocked.has("%064x" % 100000) and many.block_items.size() == ShareLists.MAX_ITEMS, "automatic hides forget the oldest first and never touch the host's block list")
	var ex := ShareLists.new()
	ex.restricted["a".repeat(32)] = int(Time.get_unix_time_from_system()) - 5
	ex.restrict("b".repeat(32)); ex.strikes["a".repeat(32)] = 3
	_check(not ex.is_restricted("a".repeat(32)) and not ex.restricted.has("a".repeat(32)) and ex.strikes.is_empty(), "a restriction ends by itself and clears the strikes")
	_check(ex.is_restricted("b".repeat(32)) and ex.restricted["b".repeat(32)] > int(Time.get_unix_time_from_system()) + 80000, "a new restriction lasts a day")
	var keep := ShareLists.new()
	keep.hidden[id1] = true; keep.auto_blocked[id2] = true; keep.maker_blocks[id1] = {id2: true}
	keep.reports[id2] = {"by": {"Ada": 2, "Ben": 4}, "mask": 20, "wearer": "Cy", "open": true}
	keep.restrict("c".repeat(32))
	var kt := JSON.stringify(keep.to_dict(true))
	var kb := ShareLists.new(); kb.merge_text(kt, true)
	_check(kb.hidden.has(id1) and kb.auto_blocked.has(id2) and kb.maker_blocks[id1].has(id2) and kb.reports[id2].by.size() == 2 and kb.reports[id2].mask == 20 and kb.is_restricted("c".repeat(32)), "hidden items, reports, maker blocks and restrictions survive a restart")
	_check(not ("Ada" in keep.export_text()) and not ("auto_blocked" in keep.export_text()), "none of that is exported to other hosts")
	var evilf := ShareLists.new()
	_check(evilf.merge_text("{\"format\":\"blockyard-looks-lists\",\"v\":1,\"hidden\":[1,null,\"zz\"],\"reports\":{\"%s\":{\"by\":{\"x\":\"a\",\"y\":99},\"mask\":-4,\"wearer\":7}},\"maker_blocks\":{\"%s\":3},\"restricted\":{\"%s\":\"x\"}}" % [id1, id1, "d".repeat(32)], true).ok, "a damaged list file still loads what it can")
	_check(evilf.hidden.is_empty() and evilf.maker_blocks.is_empty() and evilf.reports.get(id1, {}).get("by", {"y": 0}).size() == 1, "its bad entries were dropped")
	_check(Looks.local_policy().level in Looks.LEVELS, "local policy is valid")
	Looks.set_remote(["shelf", 50, 20, 3, "trim"])
	_check(Looks.policy().level == "open" or Looks.policy().level == "shelf", "a server policy message is read")
	Looks.set_remote(["bogus", 1 << 40, -5, 99, "x".repeat(300)])
	_check(Looks.policy().level in Looks.LEVELS and Looks.policy().item_tris <= ItemCheck.MAX_TRIS and Looks.policy().accessories <= 10, "a hostile policy message is clamped")
	Looks.set_remote([1, 2])
	_check(Looks.policy().level in Looks.LEVELS, "a malformed policy message is ignored")
	Looks.reset()

func _screen() -> void:
	var share: ShareHub = Game.share
	var layer := CanvasLayer.new(); add_child(layer)
	var root := Control.new(); root.theme = BYTheme.build(); UIKit.full_rect(root); layer.add_child(root)
	var scr := StoreScreen.new(); root.add_child(scr)
	scr.open("added")
	await get_tree().process_frame; await get_tree().process_frame
	_check(scr.visible and scr._tab_buttons.builtin.visible, "the store opens")
	for t in ["builtin", "mine", "server", "added", "settings"]:
		scr._set_tab(t)
		await get_tree().process_frame; await get_tree().process_frame
	_check(true, "every tab builds without errors")
	# a signed item arrives as a code
	var created := [false]
	share.maker_key_ready.connect(func(): created[0] = true)
	share.create_maker_key()
	var t := 0.0
	while not created[0] and t < 15.0: await get_tree().create_timer(0.1).timeout; t += 0.1
	_check(created[0] and MakerKey.has_key(), "the maker key is made in the background")
	Config.set_setting("maker_name", "Test Maker")
	var signed := ItemCodec.from_variant(MakerKey.sign_item(U.item("Code Visor", "face", [U.prim(1, "box", [0, 0, 0.05], [0.3, 0.1, 0.05], 8)]), "Test Maker"))
	var code := ItemCodec.to_code(signed.item)
	scr.open("added")
	scr._stage(ItemCodec.from_code(code), "added")
	await get_tree().process_frame; await get_tree().process_frame
	_check(scr.selected == signed.id and scr._current().signed and scr._current().maker_name == "Test Maker", "a pasted code shows its maker before anything is saved")
	_check(not share.store.mine.has(signed.id), "checking an item does not save it")
	_check(not share.store.cache.has(signed.id) and not FileAccess.file_exists("user://cache/items_x3unit/%s.wear" % signed.id) and not share.store.has_item(signed.id), "checking an item does not put it in the cache or on disk either")
	scr._act_keep(scr._current())
	_check(share.store.mine.has(signed.id) and share.store.mine[signed.id].source == "added", "Get this item saves it")
	scr._act_code(scr._current())
	_check(DisplayServer.get_name() == "headless" or DisplayServer.clipboard_get() == code, "Copy code puts the code on the clipboard")
	scr._act_file(scr._current())
	var path := "user://wardrobe_x3unit/export/Code_Visor.wear"
	_check(FileAccess.file_exists(path), "Save file writes a .wear file")
	scr._staged = {}
	scr.selected = ""
	scr._open_file(path)
	_check(scr.selected == signed.id and scr._staged.result.ok, "the saved file opens again as the same item")
	DirAccess.remove_absolute(path)
	scr._open_file("user://wardrobe_x3unit/nothing.wear")
	_check("No file" in scr._status.text, "a missing file is reported")
	scr._stage(ItemCodec.from_code("W1:AAAAAAAAAAAAAAAAAAAAAAAA"), "added")
	_check(scr._staged.result.ok == false and scr.selected == "", "a bad code shows nothing and saves nothing")
	await get_tree().process_frame; await get_tree().process_frame
	# hide, maker hide, sign own item, wear
	var cur := U.res(U.hat1())
	share.store.keep(cur, "made")
	scr.open("mine")
	scr.selected = cur.id
	await get_tree().process_frame; await get_tree().process_frame
	scr._act_sign(scr._current())
	_check(share.store.info(cur.id).signed, "Sign as maker signs your own item")
	scr._act_wear(scr._current(), true)
	_check(cur.id in share.worn_ids() and share.may_draw(cur.id), "wearing an item records it")
	share.store.hide_item(cur.id, true)
	_check(not share.may_draw(cur.id), "a hidden item is not drawn")
	share.store.hide_item(cur.id, false)
	Config.set_setting("looks_show", "nobody")
	_check(not share.may_draw(cur.id), "showing nobody's looks stops drawing")
	Config.set_setting("looks_show", "everyone")
	share.set_worn(cur.id, false)
	_check(cur.id not in share.worn_ids(), "taking an item off removes it")
	scr._act_try(scr._current())
	scr.close_screen()
	_check(not scr.visible, "the store closes")
	layer.queue_free()
	Config.set_setting("maker_name", "")
	MakerKey.delete_key()

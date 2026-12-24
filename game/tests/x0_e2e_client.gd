extends Node
## Wardrobe end to end, client half (x0_e2e.sh). Roles:
##   ada   customises, makes a signed wearable from a sample Forge recipe, wears it, exports it as a file and as a text code
##   ben   is in the game when Ada wears it, sees it, gets it with one call, wears it too
##   dan   joins late and must see both
##   boss  is the host's admin and blocks the item
##   cy    was never on this server: imports the file and the code and wears them (no network)
##   eve   joins the restarted server wearing the blocked item
## --no-ui --no-save --identity=R --name=N --role=R --flags=DIR --connect=127.0.0.1:P --wardrobe-dir=user://x0_R --test=res://tests/x0_e2e_client.gd
const C := preload("res://tests/x2_util.gd")
var _fails := 0
var _checks := 0
var _denied: Array = []
var _lines: Array[String] = []
var _dir := ""

func _check(ok: bool, what: String, detail := "") -> void:
	_checks += 1
	print("[e2e] ", "ok   " if ok else "FAIL ", Config.args.get("role", ""), ": ", what, "" if ok or detail == "" else "  " + detail)
	if not ok: _fails += 1

func _until(pred: Callable, timeout := 20.0) -> bool:
	var t := 0.0
	while not pred.call() and t < timeout:
		await get_tree().create_timer(0.1).timeout; t += 0.1
	return pred.call()

func _in_game() -> bool: return Game.me() != null and Game.me().ready and Game.world != null
func _mark(flag: String) -> void:
	var f := FileAccess.open(_dir.path_join(flag), FileAccess.WRITE)
	f.store_string("1")
func _marked(flag: String) -> bool: return FileAccess.file_exists(_dir.path_join(flag))
func _peer(n: String) -> int:
	for p: PlayerInfo in Game.players.values():
		if p.name == n: return p.id
	return 0
func _look(peer: int) -> Outfit: return WardrobeHub.looks[peer].outfit if WardrobeHub.looks.has(peer) else null
func _made(peer: int) -> Array[String]:
	var o := _look(peer)
	var out: Array[String] = []
	if o != null: out.assign(o.custom_keys())
	return out

## Ids the character of `peer` is drawn with (what its avatar was built from).
func _drawn(peer: int) -> Array:
	var n: Node = Game.world.players.node_of(peer) if Game.world != null and Game.world.players != null else null
	if n == null or not ("avatar" in n): return []
	var av: Avatar = n.avatar
	if av == null: return []
	return (av._x1.get("acc", []) as Array).map(func(a): return str(a.id))

func _draws(peer: int, hex: String) -> bool: return ("w:" + hex) in _drawn(peer)

func _finish() -> void:
	print("[e2e] ", "PASS" if _fails == 0 else "FAIL", " x0_e2e %s: %d checks, %d failed" % [Config.args.get("role", ""), _checks, _fails])
	get_tree().quit(1 if _fails else 0)

func _ready() -> void:
	_dir = str(Config.args.get("flags", "scratch/x0"))
	get_tree().create_timer(float(Config.args.get("deadline", 150.0))).timeout.connect(func(): print("[e2e] FAIL timeout ", Config.args.get("role", "")); get_tree().quit(1))
	WardrobeHub.denied.connect(func(r: Array): _denied.append_array(r.map(func(x): return str(x))))
	Game.services.chat_received.connect(func(_f, t, _c): _lines.append(t))
	var role := str(Config.args.get("role", "ada"))
	if role != "cy":
		_check(await _until(_in_game, 25.0), "in the game")
		if not _in_game(): get_tree().quit(1); return
	call("_role_" + role)

# --- ada --------------------------------------------------------------------------------------------------------
func _role_ada() -> void:
	MakerKey.create()
	var share := Game.share
	var item := MakerKey.sign_item(WardrobeItem.sanitize(C.sample_item("Ada Cap")), "Ada Works")
	var key := Wardrobe.keep(item)
	_check(key.size() == 32, "the cap made from a sample Forge recipe is kept and has an id")
	var hex := Wardrobe.hex(key)
	_check(share.store.mine.has(hex) and share.store.mine[hex].signed, "it is signed with Ada's maker key")
	# customise: adult build A, colours, sliders, clothes, a built-in accessory and the made cap
	var o := Outfit.default_for(Wardrobe.CLASSIC)
	o.colours = [5, 13, 49, 24, 26, 56]
	o.sliders = [10, 6, 8, 12, 9]
	for pair in [["top", "top_hoodie"], ["bottom", "bot_cargo"], ["shoes", "shoe_boots"], ["hair", "hair_ponytail"], ["face", "face_grin"]]:
		o.parts[Wardrobe.SLOTS.find(pair[0])].id = WardrobeSource.number_of(pair[1])
	var scarf := Outfit.Acc.new(); scarf.id = WardrobeSource.number_of("neck_scarf"); scarf.point = Wardrobe.point_index("neck")
	o.acc.append(scarf)
	var cap := Outfit.Acc.new(); cap.key = key; cap.point = Wardrobe.point_index("head_top")
	o.acc.append(cap)
	await _until(func(): return WardrobeHub.seconds_until_change() <= 0.0, 5.0)
	_check(WardrobeHub.wear(o), "Ada wears her look")
	# files and codes
	var wear_bytes := ItemCodec.encode(share.store.mine[hex].item)
	var f := FileAccess.open(_dir.path_join("ada.wear"), FileAccess.WRITE)
	f.store_buffer(wear_bytes)
	f.close()
	var code := ItemCodec.to_code(share.store.mine[hex].item)
	_check(code.begins_with("W1:") and code.length() < ItemCodec.CODE_ADVISE, "the text code holds the whole item (%d characters)" % code.length())
	var f2 := FileAccess.open(_dir.path_join("ada.code"), FileAccess.WRITE)
	f2.store_string(code)
	f2.close()
	_mark("ada_worn")
	_check(await _until(func(): return _marked("ben_saw"), 60.0), "Ben saw the cap")
	_check(await _until(func(): return _marked("blocked"), 90.0), "the host blocked the cap")
	_check(await _until(func(): return _made(Net.my_id()).is_empty(), 20.0), "after the block the cap is gone from Ada's own look")
	_check(_denied.any(func(d): return "blocked" in d), "Ada was told why", str(_denied))
	var mine := _look(Net.my_id())
	_check(mine != null and mine.acc.size() == 1 and mine.parts[2].id == WardrobeSource.number_of("top_hoodie"), "the rest of her look is still there")
	_mark("ada_done")
	_finish()

# --- ben --------------------------------------------------------------------------------------------------------
func _role_ben() -> void:
	_check(await _until(func(): return _peer("Ada") != 0 and _made(_peer("Ada")).size() == 1, 60.0), "Ben sees Ada's look with a made item")
	var ada := _peer("Ada")
	var hex: String = (_made(ada) + [""])[0]
	var got := await _until(func(): return not WardrobeStore.item_of(hex).is_empty(), 30.0)
	_check(got, "the item came from the server, not from Ada", "hex %s cache %s info %s" % [hex.left(8), str(Game.share.store.cache.keys()), str(Game.share.store.info(hex).keys())])
	_check(await _until(func(): return _draws(ada, hex), 20.0), "Ada's cap is drawn on her character")
	var info := Game.share.store.info(hex)
	_check(str(info.get("tag", "")).length() == 4 and info.get("maker_name", "") == "Ada Works", "the item page has the maker's name and tag (%s)" % str(info.get("tag", "")))
	_mark("ben_saw")
	var kept := Wardrobe.keep(WardrobeStore.item_of(hex))
	_check(kept.size() == 32 and Wardrobe.hex(kept) == hex and Game.share.store.mine.has(hex), "Ben keeps it")
	await _until(func(): return WardrobeHub.seconds_until_change() <= 0.0, 5.0)
	_check(WardrobeHub.set_item_worn(hex, true), "Ben wears it")
	var me := Net.my_id()
	_check(await _until(func(): return _made(me) == [hex], 20.0), "the server published Ben's look with the item")
	_mark("ben_worn")
	_check(await _until(func(): return _marked("dan_saw"), 60.0), "Dan saw both")
	_check(await _until(func(): return _marked("blocked"), 90.0), "the host blocked the cap")
	_check(await _until(func(): return _made(me).is_empty() and _made(_peer("Ada")).is_empty(), 20.0), "the cap is gone from every look")
	_check(await _until(func(): return not _draws(_peer("Ada"), hex) and not _draws(me, hex), 10.0), "and from every character")
	_check(Game.share.client.server_hidden.has(hex), "the client knows the server hides it")
	await _until(func(): return _marked("ada_done"), 30.0)
	_finish()

# --- dan --------------------------------------------------------------------------------------------------------
func _role_dan() -> void:
	_check(await _until(func(): return _peer("Ada") != 0 and _peer("Ben") != 0 and _made(_peer("Ada")).size() == 1 and _made(_peer("Ben")).size() == 1, 60.0), "the late joiner gets both looks")
	var ada := _peer("Ada")
	var ben := _peer("Ben")
	var hex: String = (_made(ada) + [""])[0]
	_check(await _until(func(): return not WardrobeStore.item_of(hex).is_empty(), 30.0), "and fetches the item once")
	_check(await _until(func(): return _draws(ada, hex) and _draws(ben, hex), 20.0), "both characters are drawn with the cap")
	_check(WardrobeHub.items_received == 1, "one transfer served both (%d)" % WardrobeHub.items_received)
	_mark("dan_saw")
	_check(await _until(func(): return _marked("blocked"), 90.0), "the host blocked the cap")
	_check(await _until(func(): return _made(ada).is_empty() and _made(ben).is_empty(), 20.0), "it disappears for the late joiner too")
	await _until(func(): return _marked("ada_done"), 30.0)
	_finish()

# --- boss -------------------------------------------------------------------------------------------------------
func _role_boss() -> void:
	Game.services.say("/admin secret")
	_check(await _until(func(): return Game.me().admin, 8.0), "the host's admin is recognised")
	_check(await _until(func(): return _marked("dan_saw"), 120.0), "everyone has seen the cap")
	var hex: String = (_made(_peer("Ada")) + [""])[0]
	Game.share.client.mod(ShareServer.A_BLOCK_ITEM, hex)
	_check(await _until(func(): return Game.share.client.server_hidden.has(hex), 10.0), "the block took effect")
	_mark("blocked")
	await _until(func(): return _marked("ada_done"), 60.0)
	await get_tree().create_timer(2.0).timeout
	_finish()

# --- cy: never on the server ---------------------------------------------------------------------------------------
func _role_cy() -> void:
	await get_tree().process_frame
	_check(await _until(func(): return _marked("ada_worn"), 60.0), "the files are there")
	var share := Game.share
	var bytes := FileAccess.get_file_as_bytes(_dir.path_join("ada.wear"))
	var r1 := ItemCodec.decode(bytes)
	_check(r1.ok and r1.signed, "Cy opens the file (%s)" % r1.reason)
	var code := FileAccess.get_file_as_string(_dir.path_join("ada.code"))
	var r2 := ItemCodec.from_code(code)
	_check(r2.ok and r2.id == r1.id, "Cy pastes the code and gets the same item")
	_check(r1.item.maker_name == "Ada Works", "the maker's name travelled with it")
	var tampered := bytes.duplicate()
	tampered[tampered.size() / 2] ^= 0x10
	_check(not ItemCodec.decode(tampered).ok, "a damaged file is refused")
	var k1 := share.store.keep(r1, "added")
	_check(k1.ok and share.store.mine.has(r1.id), "Cy keeps it")
	_check(WardrobeHub.set_item_worn(r1.id, true), "Cy wears it")
	var o := WardrobeHub.mine()
	_check(o.custom_keys() == [r1.id], "the look in use holds it")
	var av := Avatar.new()
	add_child(av)
	av.set_view({"outfit": o, "team_color": Color(0, 0, 0, 0), "key": "cy"}, 0)
	await get_tree().process_frame
	_check(("w:" + r1.id) in (av._x1.acc as Array).map(func(a): return str(a.id)), "and it is drawn on Cy's character")
	_mark("cy_done")
	_finish()

# --- eve: the restarted server ---------------------------------------------------------------------------------------
func _role_eve() -> void:
	var r := ItemCodec.decode(FileAccess.get_file_as_bytes(_dir.path_join("ada.wear")))
	_check(r.ok, "Eve has the file")
	Game.share.store.keep(r, "added")
	var o := Outfit.default_for(1)
	var a := Outfit.Acc.new()
	a.key = (r.id as String).hex_decode(); a.point = Wardrobe.point_index("head_top")
	o.acc.append(a)
	var me := Net.my_id()
	await _until(func(): return WardrobeHub.seconds_until_change() <= 0.0, 5.0)
	_check(WardrobeHub.wear(o), "Eve wears it")
	_check(await _until(func(): return _denied.any(func(d): return "blocked" in d), 30.0), "the restarted server still refuses it, with the reason", str(_denied))
	_check(_made(me).is_empty(), "so her published look has no cap")
	_finish()

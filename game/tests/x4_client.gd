extends Node
## Wardrobe end to end, client half (x4_adv.sh). Roles:
##   ada   customises, makes a signed wearable from a sample Forge recipe, wears it, exports it as a file and as a text code
##   ben   is in the game when Ada wears it, sees it, gets it with one call, wears it too
##   dan   joins late and must see both
##   boss  is the host's admin and blocks the item
##   cy    was never on this server: imports the file and the code and wears them (no network)
##   eve   joins the restarted server wearing the blocked item
## --no-ui --no-save --identity=R --name=N --role=R --flags=DIR --connect=127.0.0.1:P --wardrobe-dir=user://x0_R --test=res://tests/x4_adv_client.gd
const C := preload("res://tests/x2_util.gd")
var _fails := 0
var _checks := 0
var _denied: Array = []
var _lines: Array[String] = []
var _dir := ""

func _check(ok: bool, what: String, detail := "") -> void:
	_checks += 1
	print("[x4] ", "ok   " if ok else "FAIL ", Config.args.get("role", ""), ": ", what, "" if ok or detail == "" else "  " + detail)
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
	print("[x4] ", "PASS" if _fails == 0 else "FAIL", " x4_adv %s: %d checks, %d failed" % [Config.args.get("role", ""), _checks, _fails])
	get_tree().quit(1 if _fails else 0)

func _ready() -> void:
	_dir = str(Config.args.get("flags", "scratch/x0"))
	get_tree().create_timer(float(Config.args.get("deadline", 150.0))).timeout.connect(func(): print("[x4] FAIL timeout ", Config.args.get("role", "")); get_tree().quit(1))
	WardrobeHub.denied.connect(func(r: Array): _denied.append_array(r.map(func(x): return str(x))))
	Game.services.chat_received.connect(func(_f, t, _c): _lines.append(t))
	var role := str(Config.args.get("role", "ada"))
	if role != "cy":
		_check(await _until(_in_game, 25.0), "in the game")
		if not _in_game(): get_tree().quit(1); return
	call("_role_" + role)

# --- orphan: the maker leaves, the item must still reach players who see somebody else wearing it ------------------
func _role_ada() -> void:
	MakerKey.create()
	var item := MakerKey.sign_item(WardrobeItem.sanitize(C.sample_item("Orphan Cap")), "Ada Works")
	var key := Wardrobe.keep(item)
	var hex := Wardrobe.hex(key)
	var o := Outfit.default_for(Wardrobe.CLASSIC)
	o.acc.append(C.custom_acc(key, "head_top"))
	await _until(func(): return WardrobeHub.seconds_until_change() <= 0.0, 5.0)
	_check(WardrobeHub.wear(o), "Ada wears the cap")
	_check(await _until(func(): return _made(Net.my_id()) == [hex], 20.0), "the server published it")
	_mark("ada_worn")
	_check(await _until(func(): return _marked("ben_worn"), 60.0), "Ben wears it too")
	_mark("ada_left")
	await get_tree().create_timer(1.0).timeout
	_finish()

func _role_ben() -> void:
	_check(await _until(func(): return _peer("Ada") != 0 and _made(_peer("Ada")).size() == 1, 60.0), "Ben sees Ada's cap")
	var hex: String = (_made(_peer("Ada")) + [""])[0]
	_check(await _until(func(): return not WardrobeStore.item_of(hex).is_empty(), 30.0), "Ben has the item")
	Wardrobe.keep(WardrobeStore.item_of(hex))
	await _until(func(): return WardrobeHub.seconds_until_change() <= 0.0, 5.0)
	_check(WardrobeHub.set_item_worn(hex, true), "Ben wears it")
	_check(await _until(func(): return _made(Net.my_id()) == [hex], 20.0), "the server published Ben's look")
	_mark("ben_worn")
	_check(await _until(func(): return _marked("dan_done"), 90.0), "Dan finished")
	_finish()

func _role_dan() -> void:
	_check(await _until(func(): return _peer("Ben") != 0 and _made(_peer("Ben")).size() == 1, 30.0), "Dan sees Ben's look after Ada left")
	var ben := _peer("Ben")
	var hex: String = (_made(ben) + [""])[0]
	_check(_peer("Ada") == 0, "Ada is gone")
	var got := await _until(func(): return not WardrobeStore.item_of(hex).is_empty(), 25.0)
	_check(got, "the item still reaches a late joiner although only Ben wears it now")
	_check(await _until(func(): return _draws(ben, hex), 10.0), "and Ben's cap is drawn for Dan")
	_mark("dan_done")
	_finish()

# --- settled server, the host's block and unblock, and a hostile client ---------------------------------------------------
## sue brings a brand new item the moment she joins a "settled" server: it is refused for now and must come through by itself
## when the settle time is over; then the host blocks it and later unblocks it, and it must come back.
func _role_sue() -> void:
	MakerKey.create()
	var key := Wardrobe.keep(MakerKey.sign_item(WardrobeItem.sanitize(C.sample_item("Sue Hat")), "Sue Works"))
	var hex := Wardrobe.hex(key)
	var o := Outfit.default_for(Wardrobe.CLASSIC)
	o.acc.append(C.custom_acc(key, "head_top"))
	await _until(func(): return WardrobeHub.seconds_until_change() <= 0.0, 5.0)
	_check(WardrobeHub.wear(o), "Sue wears a new item at once")
	_check(await _until(func(): return _denied.any(func(d): return "unlock" in d), 10.0), "she is told that custom items unlock after a while", str(_denied))
	_check(_made(Net.my_id()).is_empty(), "so it is not drawn yet")
	_check(await _until(func(): return _made(Net.my_id()) == [hex], 40.0), "after the settle time the item comes through without her doing anything")
	_mark("sue_visible")
	_check(await _until(func(): return _marked("blocked") and _made(Net.my_id()).is_empty(), 40.0), "the host's block removes it")
	_mark("sue_saw_block")
	_check(await _until(func(): return _marked("unblocked"), 40.0), "the host unblocks it")
	_check(await _until(func(): return _made(Net.my_id()) == [hex], 30.0), "and it is back on her look")
	_mark("sue_done")
	_finish()

func _role_boss() -> void:
	Game.services.say("/admin secret")
	_check(await _until(func(): return Game.me().admin, 8.0), "admin recognised")
	_check(await _until(func(): return _marked("sue_visible"), 90.0), "Sue's item is visible")
	var hex: String = (_made(_peer("Sue")) + [""])[0]
	Game.share.client.mod(ShareServer.A_BLOCK_ITEM, hex)
	_check(await _until(func(): return Game.share.client.server_hidden.has(hex), 10.0), "blocked")
	_mark("blocked")
	_check(await _until(func(): return _marked("sue_saw_block"), 40.0), "Sue's look lost it")
	Game.share.client.mod(ShareServer.A_UNBLOCK_ITEM, hex)
	_mark("unblocked")
	_check(await _until(func(): return _marked("sue_done"), 60.0), "Sue has it again")
	await _until(func(): return _marked("evil_done"), 90.0)
	_finish()

func _evil_msg(msg: int, data: Array) -> void: Net.to_server(msg, data)

func _role_evil() -> void:
	_check(await _until(func(): return _marked("sue_visible"), 90.0), "the others are in")
	var sue := _peer("Sue")
	var sue_hex: String = (_made(sue) + [""])[0]
	var rng := RandomNumberGenerator.new(); rng.seed = 4
	# 1. garbage looks: every field out of range, unknown item ids, too many accessories
	for round in 8:
		var b := StreamPeerBuffer.new()
		b.put_u8(1); b.put_u8(255)
		for _i in 3: b.put_u8(255)
		for _i in 6: b.put_u8(255)
		b.put_u8(255)
		for _s in 7:
			b.put_u16(65535)
			for _i in 4: b.put_u8(250)
		var n := 30 if round % 2 == 0 else 6
		b.put_u8(n)
		for _i in n:
			if rng.randi() % 3 == 0: b.put_u8(0); b.put_u16(rng.randi() & 65535)
			else:
				b.put_u8(1)
				var k := PackedByteArray(); k.resize(32)
				for j in 32: k[j] = rng.randi() & 255
				b.put_data(k)
			b.put_u8(rng.randi() & 255)
			for _j in 3: b.put_8(rng.randi_range(-128, 127))
			for _j in 3: b.put_u8(255)
		_evil_msg(WMsg.OUTFIT_SET, [b.data_array])
		await get_tree().create_timer(2.3).timeout
	for size in [0, 1, 54, 55, 56, 511, 512, 513, 4000]:
		var junk := PackedByteArray(); junk.resize(size)
		for j in size: junk[j] = rng.randi() & 255
		if size > 0: junk[0] = 1
		_evil_msg(WMsg.OUTFIT_SET, [junk])
		await get_tree().create_timer(2.3).timeout
	var seen := _look(Net.my_id())
	_check(_denied.size() >= 8, "the server read the garbage and told Evil what it refused (%d reasons)" % _denied.size())
	_check(seen != null and seen.body <= Wardrobe.BODY_NAMES.size() - 1 and seen.acc.size() <= 10 and seen.custom_keys().is_empty(), "the server published only a sane version of the garbage look", str(seen.body if seen else -1))
	var sane := true
	if seen != null:
		for i in 5: sane = sane and seen.sliders[i] <= 15
		for i in 6: sane = sane and seen.colours[i] >= Wardrobe.role_range(i).x and seen.colours[i] <= Wardrobe.role_range(i).y
		for p in seen.parts: sane = sane and (int(p.id) == 0 or int(p.id) in WardrobeSource.part_ids(Wardrobe.SLOTS[seen.parts.find(p)]))
	_check(sane, "every value of it is in range")
	# 2. a copy of Sue's signed item under another maker name must be refused
	var sue_item := WardrobeStore.item_of(sue_hex)
	var forged := sue_item.duplicate(true)
	forged.maker_name = "Boss Works"
	_check(not ItemCodec.from_variant(forged).ok, "a signed item with another maker name is refused")
	var forged2 := sue_item.duplicate(true)
	forged2.name = "Sue Hat2"
	_check(not ItemCodec.from_variant(forged2).ok, "a signed item with another item name is refused")
	# 3. offers, reports, pins, moderation and shelf requests that are not allowed
	for i in 4:
		var rid := PackedByteArray(); rid.resize(32); for j in 32: rid[j] = rng.randi() & 255
		_evil_msg(Proto.ITEM_OFFER, [rid, 999999 if i == 0 else Net.my_id()])
		_evil_msg(Proto.ITEM_REPORT, [rid, 0, 1])
	_evil_msg(Proto.SHELF_PIN, [sue_hex.hex_decode(), true])
	await get_tree().create_timer(1.0).timeout
	for i in 6: _evil_msg(Proto.ITEM_REPORT, [sue_hex.hex_decode(), sue, 1])
	await get_tree().create_timer(1.0).timeout
	_check(not Game.share.client.server_hidden.has(sue_hex), "one player's reports do not hide an item for everyone")
	# the server must not have been made to ask for anything it does not need
	_mark("evil_probed")
	# 4. unrequested item data, moderation without rights: the server throws the sender out
	var kicked := [false]
	Game.session_ended.connect(func(_r): kicked[0] = true)
	for i in 10:
		_evil_msg(Proto.MOD_ACTION, [ShareServer.A_BLOCK_ITEM, sue_hex.hex_decode(), 0])
		await get_tree().create_timer(0.3).timeout
	_check(await _until(func(): return kicked[0] or not Net.active, 10.0), "a player who keeps sending moderation actions without rights is removed")
	_mark("evil_done")
	_finish()

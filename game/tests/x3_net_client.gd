extends Node
## X3 network test, client half. Roles: ada ben boss (server s1), a2 b2 c2 (server s2), ben3 ada3 (server s3), dan (server s4).
##   --no-ui --no-save --name=X --role=ada --connect=127.0.0.1:P --test=res://tests/x3_net_client.gd
const U := preload("res://tests/x3_util.gd")
var _fails := 0
var _acks := {}
var _lines: Array[String] = []
var _ended: Array[String] = []

func _check(ok: bool, what: String) -> void:
	print("[test] ", "ok   " if ok else "FAIL ", what)
	if not ok: _fails += 1

func _until(pred: Callable, timeout := 20.0) -> bool:
	var t := 0.0
	while not pred.call() and t < timeout:
		await get_tree().create_timer(0.1).timeout; t += 0.1
	return pred.call()

func _in_game() -> bool: return Game.me() != null and Game.me().ready and Game.world != null
func _cl() -> ShareClient: return Game.share.client
func _store() -> ItemStore: return Game.share.store
func _said(s: String) -> bool: return _lines.any(func(l): return s in l)

func _make(d: Dictionary, signed_as := "") -> String:
	if signed_as != "": d = MakerKey.sign_item(d, signed_as)
	var r := ItemCodec.from_variant(d)
	_store().keep(r, "made")
	return r.id

func _offer_and_wait(id: String, want := true, timeout := 20.0) -> bool:
	_acks.erase(id)
	_cl().offer(id)
	var got := await _until(func(): return _acks.has(id), timeout)
	return got and _acks[id] == want

func _ready() -> void:
	get_tree().create_timer(75.0).timeout.connect(func(): print("[test] FAIL timeout"); get_tree().quit(1))
	Game.services.chat_received.connect(func(_f, t, _c): _lines.append(t))
	Game.session_ended.connect(func(r): _ended.append(r))
	_check(await _until(_in_game, 20.0), "in the game")
	if not _in_game(): get_tree().quit(1); return
	_cl().answered.connect(func(id, ok): _acks[id] = ok)
	var role: String = Config.args.get("role", "ada")
	call("_role_" + role)
	await get_tree().create_timer(0.1).timeout

func _finish() -> void:
	print("[test] ", "PASS" if _fails == 0 else "FAIL", " x3_net ", Config.args.get("role", ""))
	get_tree().quit(1 if _fails else 0)

# --- server s1: open, with an admin ------------------------------------------------------------------------
func _role_ada() -> void:
	MakerKey.create()
	var hat := _make(U.hat1(), "Ada Works")
	_check(await _offer_and_wait(hat), "ada: the server took a signed hat")
	var loud := _make(U.loud())
	_check(await _offer_and_wait(loud), "ada: the server took the loud hat")
	_check(await _until(func(): return _cl().server_hidden.has(loud), 45.0), "ada: the loud hat was hidden for everyone after the host blocked it")
	_check(await _offer_and_wait(loud, false), "ada: offering the blocked hat again is refused")
	_check(_said("blocked"), "ada: the refusal said why (%s)" % str(_lines.slice(-2)))
	var near := _make(U.loud(0.602))
	_check(await _offer_and_wait(near, false), "ada: a one-number edit of the blocked hat is refused by its shape")
	_check(_said("too close"), "ada: the shape refusal said why")
	var moved := U.loud(0.6); moved.recipe.features[0].p.pos = [0.05, 0.0, 0.0]; moved.name = "Moved Hat"
	var moved_id := _make(moved)
	_check(await _offer_and_wait(moved_id, false), "ada: the blocked hat moved by 5 cm is refused by its shape too")
	var scaled := U.loud(0.66); scaled.recipe.features[0].p.size = [0.66, 0.55, 0.66]; scaled.name = "Bigger Hat"
	_check(await _offer_and_wait(_make(scaled), false), "ada: the blocked hat 10 percent bigger is refused by its shape too")
	_check(await _offer_and_wait(_make(U.plain(7)), true), "ada: an unrelated item is still welcome")
	await get_tree().create_timer(1.0).timeout
	_finish()

func _role_ben() -> void:
	var hat := ItemCodec.id_of(U.res(U.hat1()).item)
	var loud := ItemCodec.id_of(U.res(U.loud()).item)
	_check(await _poll([0, 1], func(): return _has_head(hat), 30.0), "ben: ada's hat shows on the shelf or in worn now")
	_check(await _until(func(): return _store().cache.has(hat), 10.0), "ben: the hat data arrived")
	var info := _store().info(hat)
	_check(info.get("signed", false) and info.maker_name == "Ada Works" and info.tag.length() == 4, "ben: the hat carries Ada's maker name and tag (%s)" % str(info.get("tag", "")))
	_check(await _poll([0, 1], func(): return _has_head(loud), 30.0), "ben: the loud hat is listed")
	_check(await _until(func(): return _store().cache.has(loud), 10.0), "ben: the loud hat data arrived")
	_cl().report(loud, 0, 2)
	_check(_store().is_hidden(loud), "ben: the reported hat is hidden for the reporter at once")
	_check(await _until(func(): return _cl().server_hidden.has(loud), 45.0), "ben: the hat is hidden for everyone after the host blocked it")
	_check(await _poll([0], func(): return _pinned(hat), 30.0), "ben: the hat is on the host's shelf")
	# hostile messages: four strikes, still connected
	var junk := PackedByteArray(); junk.resize(40); junk.fill(7)
	Net.to_server(Proto.ITEM_DATA, [PackedByteArray(range(32)), 0, 1, junk])
	Net.to_server(Proto.ITEM_NEED, [PackedByteArray(range(31))])
	Net.to_server(Proto.ITEM_OFFER, [PackedByteArray(range(5)), 0])
	Net.to_server(Proto.MOD_ACTION, [1, hat.hex_decode(), 0])
	await get_tree().create_timer(1.0).timeout
	_check(Game.me() != null and Net.active and _ended.is_empty(), "ben: four bad messages did not disconnect him")
	for i in 8:
		Net.to_server(Proto.ITEM_OFFER, [PackedByteArray(range(3)), 0])
		await get_tree().create_timer(0.2).timeout
	_check(await _until(func(): return not _ended.is_empty(), 6.0), "ben: a flood of bad messages ends the session")
	_check(_ended.size() > 0 and "invalid item" in _ended[0], "ben: the reason names the problem (%s)" % str(_ended))
	_finish()

func _has_head(id: String) -> bool:
	for f in [0, 1]: for h in _cl().shelf[f].heads: if h.id == id: return true
	return false

func _pinned(id: String) -> bool:
	return _cl().shelf[0].heads.any(func(h): return h.id == id and h.pinned)

func _role_boss() -> void:
	var hat := ItemCodec.id_of(U.res(U.hat1()).item)
	var loud := ItemCodec.id_of(U.res(U.loud()).item)
	Game.services.say("/admin secret")
	_check(await _until(func(): return Game.me().admin, 8.0), "boss: became admin")
	_check(await _poll([0, 1], func(): return _has_head(hat), 30.0), "boss: sees ada's hat")
	_cl().pin(hat, true)
	_check(await _poll([0], func(): return _pinned(hat), 8.0), "boss: pinned the hat")
	_check(await _poll([3], func(): return _cl().queue.any(func(q): return q.id == loud and q.count >= 1), 40.0), "boss: the report queue lists the loud hat")
	_cl().mod(ShareServer.A_BLOCK_ITEM, loud)
	_check(await _until(func(): return _cl().server_hidden.has(loud), 8.0), "boss: the blocked hat is hidden")
	_cl().mod(ShareServer.A_EXPORT)
	_check(await _until(func(): return _said("Lists written"), 8.0), "boss: lists exported (%s)" % str(_lines.slice(-1)))
	await get_tree().create_timer(14.0).timeout   # stay while ada and ben finish: an admin online keeps the auto-hide rule off
	_finish()

# --- server s2: open, no admin, item limit 100 -------------------------------------------------------------------
func _role_a2() -> void:
	var evil := _make(U.evil())
	_check(await _offer_and_wait(evil), "a2: the server took the evil hat")
	_check(await _until(func(): return _cl().server_hidden.has(evil), 40.0), "a2: three reports hide the hat for everyone, no admin needed")
	var heavy := _make(U.heavy())
	_check(await _offer_and_wait(heavy, false), "a2: a 224 triangle item is refused by this server's limit of 100")
	_check(_said("allows 100"), "a2: the refusal names the limit (%s)" % str(_lines.slice(-1)))
	# an item the server asks for but a client answers with rubbish
	var fake_id := PackedByteArray(range(100, 132))
	Net.on_client(Proto.ITEM_NEED, func(_d): pass)
	Net.to_server(Proto.ITEM_OFFER, [fake_id, 0])
	await get_tree().create_timer(0.8).timeout
	var bomb := PackedByteArray(); bomb.resize(200000)
	var packed := bomb.compress(FileAccess.COMPRESSION_ZSTD)
	var file := PackedByteArray("WEAR".to_ascii_buffer()); file.append(1); file.resize(9); file.encode_u32(5, 200000); file.append_array(packed)
	Net.to_server(Proto.ITEM_DATA, [fake_id, 0, 1, file.slice(0, 3000)], Proto.CH_WORLD)
	_check(await _until(func(): return _said("Item refused"), 8.0), "a2: a decompression bomb is refused (%s)" % str(_lines.slice(-1)))
	# a valid item sent under someone else's id
	_lines.clear()
	var other := PackedByteArray(range(40, 72))
	Net.to_server(Proto.ITEM_OFFER, [other, 0])
	await get_tree().create_timer(0.8).timeout
	var good := ItemCodec.encode(U.res(U.hat1()).item)
	Net.to_server(Proto.ITEM_DATA, [other, 0, 1, good], Proto.CH_WORLD)
	_check(await _until(func(): return _said("does not match"), 8.0), "a2: a valid item under the wrong id is refused (%s)" % str(_lines.slice(-1)))
	await get_tree().create_timer(2.0).timeout
	_finish()

func _role_b2() -> void:
	var evil := ItemCodec.id_of(U.res(U.evil()).item)
	_check(await _poll([1], func(): return _has_head(evil), 30.0), "b2: sees the evil hat")
	await get_tree().create_timer(1.5).timeout
	_cl().report(evil, 0, 1)
	_check(await _until(func(): return _cl().server_hidden.has(evil), 40.0), "b2: the hat is hidden for everyone")
	await get_tree().create_timer(4.0).timeout
	_finish()

func _role_d2() -> void:
	var evil := ItemCodec.id_of(U.res(U.evil()).item)
	_check(await _poll([1], func(): return _has_head(evil), 30.0), "d2: sees the evil hat")
	await get_tree().create_timer(6.0).timeout
	_check(not _cl().server_hidden.has(evil), "d2: two reports are not enough to hide it for everyone")
	_cl().report(evil, 0, 2)
	_check(await _until(func(): return _cl().server_hidden.has(evil), 40.0), "d2: the third report hides the hat for everyone")
	await get_tree().create_timer(3.0).timeout
	_finish()

func _role_c2() -> void:
	var evil := ItemCodec.id_of(U.res(U.evil()).item)
	_check(await _poll([1], func(): return _has_head(evil), 30.0), "c2: sees the evil hat")
	_check(await _until(func(): return _store().cache.has(evil), 10.0), "c2: has its data")
	await get_tree().create_timer(3.0).timeout
	_cl().report(evil, 0, 4)
	_check(await _until(func(): return _cl().server_hidden.has(evil), 40.0), "c2: the hat is hidden for everyone")
	await get_tree().create_timer(3.0).timeout
	_finish()

# --- server s3: restarted with the shelf policy ---------------------------------------------------------------------
func _role_ben3() -> void:
	var hat := ItemCodec.id_of(U.res(U.hat1()).item)
	_check(await _poll([0], func(): return _pinned(hat), 20.0), "ben3: the pinned hat survived the server restart")
	_check(await _until(func(): return _store().cache.has(hat), 10.0), "ben3: late joiner received the pinned hat")
	_check(Looks.policy().level == "shelf", "ben3: the client knows the policy is shelf (%s)" % Looks.policy().level)
	var plain := _make(U.plain(3))
	_check(await _offer_and_wait(plain, false), "ben3: an item that is not on the shelf is refused")
	_check(_said("shelf"), "ben3: the refusal says why (%s)" % str(_lines.slice(-1)))
	_check(await _offer_and_wait(hat, true), "ben3: wearing the shelf item is allowed")
	_finish()

# --- server s5: shelf policy with a trusted maker: policy refusals are no strikes -------------------------------------
func _role_eve() -> void:
	for i in 4:
		var plain := _make(U.plain(i + 1))
		_check(await _offer_and_wait(plain, false), "eve: item %d is refused by the shelf policy" % i)
	_check(_said("shelf"), "eve: the refusal says why (%s)" % str(_lines.slice(-1)))
	_lines.clear()
	_check(await _offer_and_wait(_make(U.plain(9)), false), "eve: a fifth item is still refused for the policy, not for strikes")
	_check(not _said("built-in looks"), "eve: she was not put on built-in looks (%s)" % str(_lines.slice(-1)))
	await get_tree().create_timer(1.0).timeout
	_finish()

# --- server s6: a full outfit of ten worn items is taken at join --------------------------------------------------------
func _role_ten() -> void:
	var ids: Array = []
	for i in 10: ids.append(_make(U.plain(20 + i)))
	Config.set_setting("worn_items", ids)
	ShareHooks.worn_ids = Callable()      ## this role has no wardrobe look: the plain list of worn items is the thing under test
	var t0 := Time.get_ticks_msec()
	_cl()._on_ready()
	_check(await _until(func(): return ids.all(func(id): return _acks.get(id, false)), 20.0), "ten: all ten worn items were taken by the server (%d of 10)" % ids.filter(func(id): return _acks.get(id, false)).size())
	_check(Net.active and _ended.is_empty(), "ten: still connected")
	_finish()

# --- server s4: settled, 0.1 minutes ----------------------------------------------------------------------------------
func _role_dan() -> void:
	var plain := _make(U.plain(5))
	_check(await _offer_and_wait(plain, false), "dan: a new player cannot share yet")
	_check(_said("unlock"), "dan: the refusal says when (%s)" % str(_lines.slice(-1)))
	await get_tree().create_timer(6.5).timeout
	_check(await _offer_and_wait(plain, true), "dan: after the settling time the same item is accepted")
	_finish()

## Waits for `pred`, asking the server for the given shelf filters twice a second meanwhile.
func _poll(filters: Array, pred: Callable, timeout := 20.0) -> bool:
	var t := 0.0
	while not pred.call() and t < timeout:
		for f: int in filters: _cl().request_shelf(0, f)
		await get_tree().create_timer(0.5).timeout; t += 0.5
	return pred.call()

func _role_ada3() -> void:
	await get_tree().create_timer(9.0).timeout
	_finish()

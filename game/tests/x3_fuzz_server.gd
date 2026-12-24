extends Node
## X3 fuzz test, part 2, server half: thousands of schema-valid but hostile messages go straight into the share server's
## handlers for fake players (an admin and two ordinary players), then real clients check that the server still works.
##   --server --no-save --expect=2 --test=res://tests/x3_fuzz_server.gd [--seed=N] [--rounds=N]
const U := preload("res://tests/x3_util.gd")
var _fails := 0
var _rng := RandomNumberGenerator.new()
var _ids: Array[String] = []

func _check(ok: bool, what: String) -> void:
	print("[test] ", "ok   " if ok else "FAIL ", what)
	if not ok: _fails += 1

func _ready() -> void:
	get_tree().create_timer(85.0).timeout.connect(func(): print("[test] FAIL server timeout"); get_tree().quit(1))
	await get_tree().process_frame
	await get_tree().process_frame
	var seed_value := int(Config.args.get("seed", Time.get_ticks_usec() % 1000000))
	_rng.seed = seed_value
	print("[test] seed ", seed_value)
	var sv := Game.share.server
	var fakes: Array[PlayerInfo] = []
	for i in 3:
		var p := PlayerInfo.new(); p.id = 2 + i; p.name = "Fake%d" % i; p.uid = ("%032x" % (i + 1)); p.alias = "alias%d" % i; p.ready = true; p.admin = i == 0
		Game.players[p.id] = p; fakes.append(p); sv._player_added(p)
	var files: Array[PackedByteArray] = []
	for d in [U.hat1(), U.loud(), U.evil(), U.plain(1), U.plain(2)]:
		var r := U.res(d); files.append(ItemCodec.encode(r.item)); _ids.append(r.id)
	for i in files.size():
		sv._start_incoming(2 + (i % 3), _ids[i], 0)
		sv._ingest(2 + (i % 3), _ids[i], files[i], 0)
	_check(sv.items.size() == 5, "five valid items stored (%d)" % sv.items.size())
	var rounds := int(Config.args.get("rounds", 12000))
	var t0 := Time.get_ticks_msec()
	for i in rounds:
		var peer := 2 + _rng.randi() % 3
		match _rng.randi() % 8:
			0: sv._sv_need(peer, [_bytes(true)])
			1:
				var hex := _pick_hex()
				if _rng.randf() < 0.6 and hex != "": sv._start_incoming(peer, hex, _rng.randi_range(0, 5))
				sv._sv_data(peer, [_id(), _rng.randi_range(-3, 9), _rng.randi_range(-3, 9), _chunk(files)])
			2: sv._sv_shelf(peer, [_rng.randi_range(-5, 1100), _rng.randi_range(-2, 5)])
			3: sv._sv_pin(peer, [_id(), _rng.randf() < 0.5])
			4: sv._sv_offer(peer, [_id(), _rng.randi_range(-5, 200000) if _rng.randf() < 0.3 else _rng.randi_range(0, 6)])
			5: sv._sv_report(peer, [_id(), _rng.randi_range(-5, 9), _rng.randi_range(-3, 9)])
			6: sv._sv_mod(peer, [_rng.randi_range(-2, 14), _id(), _rng.randi_range(-3, 6)])
			_:
				var h := _pick_hex()
				if h != "": sv._ingest(peer, h, _mutate(files[_rng.randi() % files.size()]), _rng.randi_range(0, 5))
		if i % 500 == 0: await get_tree().process_frame
		if i % 3000 == 0:
			for p in fakes: sv._strikes.erase(p.id)
	print("[test] ", rounds, " hostile messages in ", Time.get_ticks_msec() - t0, " ms")
	_check(sv.items.size() <= ShareServer.MAX_CACHE, "item cache within its cap (%d)" % sv.items.size())
	_check(sv.lists.pinned.size() <= ShareLists.MAX_PINNED, "shelf within its cap (%d)" % sv.lists.pinned.size())
	_check(sv.lists.block_items.size() <= ShareLists.MAX_ITEMS and sv.lists.block_shapes.size() <= ShareLists.MAX_SHAPES, "block lists within their caps")
	for peer: int in sv.worn.keys(): if sv.worn[peer].size() > ShareServer.MAX_WORN: _check(false, "a player wears more than %d items" % ShareServer.MAX_WORN)
	for peer: int in sv._incoming.keys(): if sv._incoming[peer].size() > ShareServer.MAX_INCOMING: _check(false, "too many transfers in flight")
	for id: String in sv.items.keys(): if not ItemCheck.is_hex_id(id) or ItemCodec.id_of(sv.items[id].item) != id: _check(false, "the server holds an item under the wrong id")
	for id in sv.lists.pinned: if not sv.items.has(id): _check(false, "a pinned item is missing")
	for p in fakes: Game.players.erase(p.id); sv._peer_left(p.id)
	sv.lists = ShareLists.new()
	sv.hidden.clear(); sv.reports.clear(); sv.worn.clear()
	await get_tree().create_timer(0.2).timeout
	# real clients now: a garbage sender and a witness
	var expect := int(Config.args.get("expect", 2))
	var seen := 0
	var joined := {}
	Game.player_added.connect(func(p: PlayerInfo): joined[p.id] = true)
	while true:
		await get_tree().create_timer(0.3).timeout
		seen = maxi(seen, joined.size())
		if seen >= expect and Game.players.is_empty(): break
	_check(sv.items.has(ItemCodec.id_of(U.res(U.hat1()).item)), "after the fuzz, a real client could still share an item")
	print("[test] ", "PASS" if _fails == 0 else "FAIL", " x3_fuzz server")
	get_tree().quit(1 if _fails else 0)

func _pick_hex() -> String: return _ids[_rng.randi() % _ids.size()]

func _id() -> PackedByteArray:
	var r := _rng.randf()
	if r < 0.6: return _pick_hex().hex_decode()
	if r < 0.8: return PackedByteArray(range(_rng.randi_range(0, 40)))
	var b := PackedByteArray(); b.resize(32)
	for i in 32: b[i] = _rng.randi() & 255
	return b

func _bytes(multiple: bool) -> PackedByteArray:
	var b := PackedByteArray()
	var n := _rng.randi_range(0, 12) * 32 if multiple and _rng.randf() < 0.8 else _rng.randi_range(0, 300)
	for i in n: b.append(_rng.randi() & 255)
	if multiple and n >= 32 and _rng.randf() < 0.6: b = _pick_hex().hex_decode() + b.slice(32)
	return b

func _chunk(files: Array[PackedByteArray]) -> PackedByteArray:
	var f := files[_rng.randi() % files.size()]
	match _rng.randi() % 3:
		0: return f.slice(0, mini(f.size(), ShareServer.CHUNK))
		1: return _mutate(f).slice(0, 3000)
		_: return _bytes(false)

func _mutate(src: PackedByteArray) -> PackedByteArray:
	var b := src.duplicate()
	if b.is_empty(): return b
	for k in _rng.randi_range(0, 3): b[_rng.randi() % b.size()] = _rng.randi() & 255
	if _rng.randf() < 0.3: b = b.slice(0, _rng.randi() % b.size())
	return b

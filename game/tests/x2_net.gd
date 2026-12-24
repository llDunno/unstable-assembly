extends Node
## Wardrobe over the network, one dedicated server and two bots (run through x2_net.sh).
##   Bot1 joins first and wears a look that breaks many rules; Bot2 joins late; the server checks what it published.
## Every process prints "[x2] ok ..." / "[x2] FAIL ..." lines; a check that never happens before the deadline fails.
const C := preload("res://tests/x2_util.gd")
var role := ""
var scenario := ""
var _done := {}
var _want: Array[String] = []
var _t := 0.0
var _sent_second := false
var _phase := 0
var _deny: Array = []
var _hostile_sent := false
var _disguise_t := -1.0
var _cap_key := PackedByteArray()
var _since := 0.0
var _p2_ready := -1.0
var _server_gone := false

func _ready() -> void:
	role = "server" if Config.is_dedicated() else str(Config.args.get("name", "Bot"))
	scenario = str(Config.args.get("scenario", "open"))
	get_tree().create_timer(float(Config.args.get("deadline", 50.0))).timeout.connect(_deadline)
	_expect()
	if role == "server":
		var floor_body := StaticBody3D.new()
		floor_body.collision_layer = Layers.WORLD; floor_body.collision_mask = 0; floor_body.set_meta("kind", "decor")
		var cs := CollisionShape3D.new(); var sh := BoxShape3D.new(); sh.size = Vector3(200, 2, 200); cs.shape = sh; cs.position = Vector3(0, -1, 0)
		floor_body.add_child(cs); Game.world.add_child(floor_body)
	else:
		WardrobeHub.denied.connect(func(r: Array): _deny.append_array(r); print("[x2] ", role, " was told: ", "; ".join(r.map(func(x): return str(x)))))
		Game.session_ready.connect(func(): _phase = 1)
		Game.session_ended.connect(func(_r: String): _server_gone = true; _finish_if_done())
		WardrobeHub.kit_offered.connect(func(_n: String): WardrobeHub.answer_kit(role == "Bot1"))

func _expect() -> void:
	match role:
		"server":
			_want = ["bot1 look has the four allowed pieces", "bot1 made item validated by the server", "server dropped what broke the rules",
				"bot2 look dropped the item that was not sent", "bot2 oversized item refused with a reason", "everyone's outfit was published", "a change refused for the cooldown arrives later"]
			if scenario == "off": _want = ["custom looks off: no made items in any look"]
			if scenario == "teams": _want = ["policy says trim in a team mode", "accepted kit replaces bot1's look", "declined kit leaves bot2's look", "kit is dropped when the session changes"]
		"Bot1":
			_want = ["bot1 was told which pieces were replaced", "bot1 cooldown refused a second change", "bot1 draws its own look", "bot1 sees bot2 as a plain look"]
			if scenario == "off": _want = ["bot1 told the server shows built-in looks only"]
			if scenario == "teams": _want = ["bot1 view carries a team colour", "bot1 wears the kit after accepting"]
		"Bot2":
			_want = ["late join: bot2 got bot1's look", "late join: bot2 fetched the item from the server", "bot2 draws bot1's four accessories", "disguise hides bot1's accessories",
				"leaving the disguise shows them again", "bot2 was told its oversized item is too big"]
			if scenario == "off": _want = ["bot2 gets the policy off"]
			if scenario == "teams": _want = ["bot2 sees the team colour on bot1", "bot2 keeps its own look after declining", "bot2 sees bot1 in the kit"]

func _got(name: String, ok := true, detail := "") -> void:
	if _done.has(name): return
	_done[name] = true
	C.check(role + ": " + name, ok, detail)

func _deadline() -> void:
	for w in _want: if not _done.has(w): C.check(role + ": " + w, false, "never happened")
	C.finish(get_tree(), role)

func _finish_if_done() -> void:
	for w in _want: if not _done.has(w): return
	if role == "Bot1" and _t < 36.0: return
	if role != "server" and scenario == "teams" and not _server_gone: return
	if role == "server" and scenario == "off" and _t < 34.0: return
	if role == "server" and scenario == "open" and (_disguise_t < 0.0 or _disguise_t < 8.0): return
	await get_tree().create_timer(1.0).timeout
	C.finish(get_tree(), role)

func _peer_named(n: String) -> int:
	for p: PlayerInfo in Game.players.values(): if p.name == n: return p.id
	return 0

func _process(dt: float) -> void:
	_t += dt
	if role == "server": _server(dt)
	elif _phase == 1: _bot(dt)

# ---------------------------------------------------------------- server
func _server(dt: float) -> void:
	for p: PlayerInfo in Game.players.values(): p.alive = true; p.position = Vector3(float(p.id % 5), 0.1, 0.0)
	var p1 := _peer_named("Bot1"); var p2 := _peer_named("Bot2")
	if scenario == "teams":
		if p1 != 0 and not _done.has("policy says trim in a team mode") and WardrobeHub.uniform_now() == "trim": _got("policy says trim in a team mode")
		if p2 != 0 and Game.is_ready(p2) and Game.is_ready(p1) and _p2_ready < 0.0: _p2_ready = _t
		if _p2_ready >= 0.0 and _t > _p2_ready + 4.0 and _disguise_t < 0.0:
			_disguise_t = 0.0
			var kit := Outfit.new(); kit.colours[2] = 33; kit.acc.append(C.acc(_find(WardrobeSource.accessory_ids(), "head_top"), "head_top"))
			var n := WardrobeHub.offer_kit(Game.players[p1].team, kit, "Host") + (WardrobeHub.offer_kit(Game.players[p2].team, kit, "Host") if Game.players[p2].team != Game.players[p1].team else 0)
			print("[x2] server offered the kit to ", n)
		if _disguise_t >= 0.0:
			_disguise_t += dt
			if _disguise_t > 3.0 and WardrobeHub.looks.has(p1) and WardrobeHub.looks.has(p2):
				var k1: Outfit = WardrobeHub.looks[p1].outfit; var k2: Outfit = WardrobeHub.looks[p2].outfit
				_got("accepted kit replaces bot1's look", k1.colours[2] == 33 and k1.acc.size() == 1 and k1.custom_keys().is_empty(), str([k1.colours[2], k1.acc.size()]))
				_got("declined kit leaves bot2's look", k2.colours[2] != 33 and k2.acc.size() != 1 or k2.acc.size() == 0 and k2.colours[2] != 33, str([k2.colours[2], k2.acc.size()]))
				if not _sent_second:
					_sent_second = true
					Game.change_session(Game.map_id, Game.mode_id)
			if _sent_second and WardrobeHub._sv.has(p1) and WardrobeHub._sv[p1].synced == Game.session_number() and WardrobeHub.looks.has(p1):
				var k1: Outfit = WardrobeHub.looks[p1].outfit
				_got("kit is dropped when the session changes", k1.colours[2] != 33, str(k1.colours[2]))
		_finish_if_done()
		return
	if scenario == "off":
		if p1 != 0 and WardrobeHub.looks.has(p1) and _t > 6.0:
			var any := false
			for o: int in WardrobeHub.looks: if (WardrobeHub.looks[o].outfit as Outfit).custom_keys().size() > 0: any = true
			_got("custom looks off: no made items in any look", not any); _finish_if_done()
		return
	if p1 != 0 and WardrobeHub.looks.has(p1):
		var o: Outfit = WardrobeHub.looks[p1].outfit
		if o.acc.size() == 4 and o.custom_keys().size() == 1 and not _done.has("bot1 look has the four allowed pieces"):
			_got("bot1 look has the four allowed pieces", o.custom_keys().size() == 1 and o.acc_at(Wardrobe.point_index("head_top")).size() == 3, str(o.acc.size()))
			_got("server dropped what broke the rules", o.acc_at(Wardrobe.point_index("hand_l")).is_empty() and o.acc_at(Wardrobe.point_index("back")).is_empty())
			_got("bot1 made item validated by the server", Game.share.server.items.has(o.custom_keys()[0]))
	if p2 != 0 and WardrobeHub.looks.has(p2) and _t > 10.0:
		var o2: Outfit = WardrobeHub.looks[p2].outfit
		_got("bot2 look dropped the item that was not sent", o2.custom_keys().is_empty())
	var refused: Array = []
	for peer: int in WardrobeHub._refused: refused.append_array((WardrobeHub._refused[peer] as Dictionary).values())
	if refused.size() >= 1 and _t > 8.0:
		_got("bot2 oversized item refused with a reason", "box" in str(refused[0]) or "too big" in str(refused[0]), str(refused))
	if p1 != 0 and p2 != 0 and WardrobeHub.looks.has(p1) and WardrobeHub.looks.has(p2): _got("everyone's outfit was published")
	if p1 != 0 and WardrobeHub.looks.has(p1) and _t > 12.0 and (WardrobeHub.looks[p1].outfit as Outfit).colours[2] == 41: _got("a change refused for the cooldown arrives later")
	if p2 != 0 and Game.is_ready(p2) and _p2_ready < 0.0: _p2_ready = _t
	if p1 != 0 and _p2_ready >= 0.0 and _t > _p2_ready + 7.0 and _done.has("bot1 look has the four allowed pieces") and _disguise_t < 0.0:
		_disguise_t = 0.0
		Game.world.players.set_disguise(Game.players[p1], "proto_box_a")
		print("[x2] server: bot1 disguised")
	if _disguise_t >= 0.0:
		_disguise_t += dt
		if _disguise_t > 5.0 and Game.players.has(p1) and Game.players[p1].disguise != "":
			Game.world.players.set_disguise(Game.players[p1], "")
			print("[x2] server: bot1 back to normal")
	_finish_if_done()

# ---------------------------------------------------------------- bots
func _bot(dt: float) -> void:
	_since += dt
	var me := Net.my_id()
	if role == "Bot1":
		if not _hostile_sent and _since > 2.5:
			_hostile_sent = true
			_cap_key = Wardrobe.keep(C.sample_item("Courier cap"))
			var o := Outfit.new(); o.body = 3
			var ids := WardrobeSource.accessory_ids()
			var hat := _find(ids, "head_top")
			for _i in 2: o.acc.append(C.acc(hat, "head_top"))        # hat, hat: two of the three allowed
			o.acc.append(C.custom_acc(_cap_key, "head_top"))          # the made item: third head piece
			o.acc.append(C.acc(hat, "head_top"))                      # a fourth on the head: dropped
			o.acc.append(C.acc(_find(ids, "face"), "face"))           # goggles stay
			o.acc.append(C.acc(hat, "hand_l"))                        # hands hold tools: dropped
			o.acc.append(C.acc(60000, "back"))                        # unknown piece: dropped
			o.acc.append(C.acc(_find(ids, "back"), "chest"))          # wrong point: dropped
			WardrobeHub.my_bytes = o.to_bytes()
			WardrobeHub._send_mine()
			print("[x2] Bot1 sent a look with %d pieces" % o.acc.size())
		if _deny.size() >= 3: _got("bot1 was told which pieces were replaced")
		if _since > 7.0 and not _sent_second:
			_sent_second = true
			var o2 := WardrobeHub.mine(); o2.colours[2] = 40
			Net.to_server(WMsg.OUTFIT_SET, [o2.to_bytes()])
			var o3 := WardrobeHub.mine(); o3.colours[2] = 41
			Net.to_server(WMsg.OUTFIT_SET, [o3.to_bytes()])
			WardrobeHub.my_bytes = o3.to_bytes()       # as if wear() had sent it: the refused change must be sent again by itself
		if _sent_second and _deny.any(func(r): return "one every" in str(r)): _got("bot1 cooldown refused a second change")
		var p2 := _peer_named("Bot2")
		var local: LocalController = Game.world.players.local if Game.world != null else null
		if local != null and WardrobeHub.looks.has(me) and (WardrobeHub.looks[me].outfit as Outfit).acc.size() == 4:
			local.avatar.set_view(WardrobeHub.view(me), 0)
			_got("bot1 draws its own look", local.avatar.accessories_drawn() == 4, str(local.avatar.accessories_drawn()))
		if p2 != 0 and WardrobeHub.looks.has(p2) and Game.world.players.node_of(p2) is RemotePlayer:
			var rp := Game.world.players.node_of(p2) as RemotePlayer
			rp._refresh_info()
			_got("bot1 sees bot2 as a plain look", rp.avatar.accessories_drawn() == 0)
		if scenario == "off" and _deny.any(func(r): return "are off on this server" in str(r)): _got("bot1 told the server shows built-in looks only")
		if scenario == "teams" and Game.me() != null and Game.me().team > 0 and WardrobeHub.view(me).team_color.a > 0.0:
			_got("bot1 view carries a team colour", WardrobeHub.view(me).team_color.is_equal_approx(PlayerInfo.TEAM_COLORS[Game.me().team]))
		if scenario == "teams" and WardrobeHub.looks.has(me) and (WardrobeHub.looks[me].outfit as Outfit).colours[2] == 33:
			_got("bot1 wears the kit after accepting")
		_finish_if_done()
	else:
		_bot2()

func _find(ids: Array[int], point: String) -> int:
	for i in ids: if str(WardrobeSource.item(i).point) == point: return i
	return ids[0]

func _bot2() -> void:
	var p1 := _peer_named("Bot1")
	if scenario == "off":
		if WardrobeHub.policy.level == "off": _got("bot2 gets the policy off"); _finish_if_done()
		return
	if scenario == "teams":
		if p1 != 0 and Game.players.has(p1) and Game.players[p1].team > 0 and str(WardrobeHub.policy.uniform) == "trim":
			var v := WardrobeHub.view(p1)
			_got("bot2 sees the team colour on bot1", v.team_color.is_equal_approx(PlayerInfo.TEAM_COLORS[Game.players[p1].team]) and str(WardrobeHub.policy.uniform) == "trim")
		if WardrobeHub.looks.has(p1) and (WardrobeHub.looks[p1].outfit as Outfit).colours[2] == 33: _got("bot2 sees bot1 in the kit")
		if _done.has("bot2 sees bot1 in the kit") and WardrobeHub.looks.has(Net.my_id()): _got("bot2 keeps its own look after declining", (WardrobeHub.looks[Net.my_id()].outfit as Outfit).colours[2] != 33)
		_finish_if_done()
		return
	if not _hostile_sent and Game.me() != null and _since > 2.5:
		_hostile_sent = true
		# an oversized made item, and a made item id nobody can deliver (forged data follows)
		# a hostile client skips the checks this build makes before keeping an item: it files the oversized item by hand
		var huge_item := WardrobeItem.sanitize(C.sample_item("Huge", "head_top", 3.0))
		var huge := WardrobeItem.id_of(huge_item)
		Game.share.store.mine[Wardrobe.hex(huge)] = {"item": huge_item, "bytes": ItemCodec.encode(huge_item), "tris": 100, "signed": false, "source": "kept", "time": 0.0}
		var o := Outfit.new()
		o.acc.append(C.custom_acc(huge, "head_top"))
		var ghost := PackedByteArray(); ghost.resize(32); ghost.fill(7)
		o.acc.append(C.custom_acc(ghost, "face"))
		WardrobeHub.my_bytes = o.to_bytes()
		WardrobeHub._send_mine()
		get_tree().create_timer(1.0).timeout.connect(func():
			var junk := WardrobeItem.to_bytes(WardrobeItem.sanitize(C.sample_item("Forged")))
			Net.to_server(WMsg.ITEM_DATA, [ghost, 0, 1, junk], Proto.CH_WORLD))
	if p1 != 0 and WardrobeHub.looks.has(p1):
		var o1: Outfit = WardrobeHub.looks[p1].outfit
		if o1.acc.size() == 4: _got("late join: bot2 got bot1's look")
		if o1.custom_keys().size() == 1 and not WardrobeStore.item_of(o1.custom_keys()[0]).is_empty(): _got("late join: bot2 fetched the item from the server", WardrobeHub.items_received >= 1)
		var rp := Game.world.players.node_of(p1) as RemotePlayer
		if rp != null:
			rp._refresh_info()
			var n := rp.avatar.accessories_drawn()
			if n == 4: _got("bot2 draws bot1's four accessories")
			var disguised: bool = Game.players[p1].disguise != ""
			if disguised and _done.has("bot2 draws bot1's four accessories"): _got("disguise hides bot1's accessories", n == 0, str(n))
			if not disguised and _done.has("disguise hides bot1's accessories"): _got("leaving the disguise shows them again", n == 4, str(n))
	if _deny.any(func(r): return "too big" in str(r)): _got("bot2 was told its oversized item is too big")
	_finish_if_done()

extends Node
## Autoload "WardrobeHub": replicates looks and decides how each one is drawn.
## Server: receives OUTFIT_SET, checks it piece by piece (OutfitCheck), gets unknown player-made items from the wearer through the
## sharing code (Game.share.server.require: one transfer, one check, the host's lists and policy), publishes OUTFIT to everyone and
## the whole set to a player who becomes ready (late join). Client: keeps the validated look of every player, asks the server (never
## another player) for items it is missing through Game.share.client, and builds the view each avatar draws from the look, the team,
## the mode's uniform and the player's own hide settings. Item transfer, the looks policy and the block lists belong to share/.
signal looks_changed(peer: int)
signal bakes_changed                  ## a made item finished baking: every drawing of it is redone
signal denied(reasons: Array)
signal policy_changed
signal kit_offered(from_name: String)   ## the host offered the team a kit for this round

const MAX_WANT := 24                  ## made items a single outfit may ask for
const MAX_REFUSED := 256              ## refusals the server remembers per player
const MAX_LOOKS := 512                ## looks a client keeps (players on one server are far fewer)
const REAPPLY_DELAY := 0.25           ## seconds to wait after the lists changed before looks are checked again

var looks := {}                       ## peer -> {bytes, outfit}
## What the server you are on allows (Looks): {level, max_acc, max_tris, uniform}. Hosting, it is your own setting.
var policy: Dictionary:
	get:
		var p := Looks.policy()
		var uni := str(p.get("uniform", "none"))
		return {"level": p.level, "max_acc": int(p.accessories), "max_tris": int(p.player_tris), "uniform": uni if uni in Wardrobe.UNIFORMS else "none"}
var my_bytes := PackedByteArray()
var items_received := 0               ## player-made items fetched from the server (statistics, tests)
var _sv := {}                         ## server: peer -> {raw: Outfit, last: float, joined: float, synced: int}
var _refused := {}                    ## server: peer -> {hex: reason} for items the sharing code refused
var _reapply_in := -1.0               ## server: seconds until every look is checked again (lists or policy changed), -1 for never
var _retry_at := -1.0                 ## client: when to send my look again after the server refused it for the cooldown
var _gc_clock := 0.0
var _dist := {}
var _last_policy := ""
var _share_wired := false
var _offers := {}                     ## server: peer -> kit bytes offered and not yet answered
var _kit_from := ""                  ## client: who made the open offer

func _ready() -> void:
	ItemBaker.install()
	Net.on_server(WMsg.OUTFIT_SET, _sv_set, [Proto.BYTES], 0.5, false)
	Net.on_client(WMsg.OUTFIT, _cl_outfit)
	Net.on_client(WMsg.OUTFIT_DENY, func(d: Array): _cl_deny(d))
	Net.on_server(WMsg.KIT_ANSWER, _sv_kit_answer, [Proto.B], 1.0, true)
	Net.on_client(WMsg.KIT_OFFER, _cl_kit_offer)
	Game.player_added.connect(_on_added)
	Game.player_removed.connect(_on_removed)
	Game.session_started.connect(_on_session)
	Game.session_ended.connect(func(_r: String): looks.clear(); _dist.clear(); _refused.clear())
	WardrobeStore.load_all()
	_wire_share.call_deferred()

## Hooks the sharing code in once it exists (it is created by Game, after the autoloads).
func _wire_share() -> void:
	if _share_wired or ShareHub.instance == null: return
	_share_wired = true
	var sh := ShareHub.instance
	sh.server.item_validated.connect(_on_item_validated)
	sh.server.lists_changed.connect(func(): _reapply_in = REAPPLY_DELAY)
	sh.store.item_ready.connect(func(_id: String): _items_changed())
	sh.store.changed.connect(_items_changed)
	if sh.client != null:
		sh.client.shelf_changed.connect(func(f: int): if f == -1: _items_changed())
		sh.client.policy_changed.connect(func(): policy_changed.emit(); _items_changed())
	sh.store.item_ready.connect(func(_id: String): items_received += 1)
	ForgeEdit.install()
	ShareHooks.try_on = Callable(Wardrobe, "try_on")
	ShareHooks.set_worn = Callable(self, "set_item_worn")
	ShareHooks.worn_ids = func() -> Array: return mine().custom_keys()

## A baked item arrived from its worker thread (or from the server): drawn looks and the wardrobe preview are made again.
func refresh_looks() -> void:
	_items_changed()
	bakes_changed.emit()

## Something about the known items changed (one arrived, was hidden or kept): looks that use them are drawn again.
func _items_changed() -> void:
	WardrobeStore.rev += 1
	for peer: int in looks.keys(): looks_changed.emit(peer)

# --- the local player's own look -----------------------------------------------------------------------------------
func mine() -> Outfit:
	var o := Outfit.from_bytes(my_bytes) if not my_bytes.is_empty() else null
	return o if o != null else WardrobeStore.current()

## Wear: remembers `o` as the look in use, saves it, and sends it. Returns false when the cooldown still runs.
func wear(o: Outfit) -> bool:
	var b := o.to_bytes()
	if b == my_bytes: return true
	if Net.active and Net.is_client() and Time.get_ticks_msec() / 1000.0 - _last_sent < Wardrobe.CHANGE_COOLDOWN: return false
	my_bytes = b
	WardrobeStore.save_current(o)
	_send_mine()
	return true

## The Store's Wear and Take off: puts the made item `hex` on (or off) the look in use, at its own point, and sends the look.
## Returns false when the item is unknown or the change cooldown still runs.
func set_item_worn(hex: String, on: bool) -> bool:
	var o := mine().copy()
	var key := hex.hex_decode()
	for i in range(o.acc.size() - 1, -1, -1): if o.acc[i].key == key: o.acc.remove_at(i)
	if on:
		var item := WardrobeStore.item_of(hex)
		if item.is_empty(): return false
		var pt := Wardrobe.point_index(str(item.point))
		if pt < 0: return false
		while o.acc_at(pt).size() >= Wardrobe.per_point(pt): o.acc.erase(o.acc_at(pt)[0])   # a new hat replaces the hat on the head
		while o.acc.size() >= Wardrobe.MAX_ACC: o.acc.pop_front()
		var a := Outfit.Acc.new(); a.key = key; a.point = pt
		o.acc.append(a)
	var ok := wear(o)
	if not ok: _queued = o
	if ok:
		var s := WardrobeScreen.current()
		if s != null and s.visible: s.worn = o.copy(); s.draft = o.copy(); s.changed()
	return ok

var _last_sent := -10.0
var _queued: Outfit = null           ## a look the Store asked for during the change cooldown, sent when it ends

## A look the wardrobe window asked for during the change cooldown: it is sent when the cooldown ends.
func queue_wear(o: Outfit) -> void: _queued = o.copy()

func seconds_until_change() -> float:
	return maxf(0.0, Wardrobe.CHANGE_COOLDOWN - (Time.get_ticks_msec() / 1000.0 - _last_sent))

func _send_mine() -> void:
	if my_bytes.is_empty(): my_bytes = WardrobeStore.current().to_bytes()
	_last_sent = Time.get_ticks_msec() / 1000.0
	_retry_at = -1.0
	if ShareHub.instance != null and ShareHub.instance.client != null: ShareHub.instance.client.allow(Outfit.from_bytes(my_bytes).custom_keys())
	var me := Net.my_id()
	if me == 0: return
	looks[me] = {"bytes": my_bytes, "outfit": Outfit.from_bytes(my_bytes)}
	looks_changed.emit(me)
	Net.to_server(WMsg.OUTFIT_SET, [my_bytes])

func _on_session() -> void:
	if Net.is_dedicated() or not Net.active: return
	if my_bytes.is_empty(): my_bytes = WardrobeStore.current().to_bytes()
	if not Net.is_server(): _send_mine()

func _on_added(p: PlayerInfo) -> void:
	if Net.is_server():
		_sv[p.id] = {"items": 0, "raw": null, "kit": null, "kit_session": -1, "last": -10.0, "joined": Time.get_ticks_msec() / 1000.0, "synced": -1}
		if p.id == 1 and not Net.is_dedicated():
			if my_bytes.is_empty(): my_bytes = WardrobeStore.current().to_bytes()
			_sv[1].raw = Outfit.from_bytes(my_bytes)
			_sv_apply(1, _sv[1].raw, true)
	else:
		p.outfit = looks[p.id].bytes if looks.has(p.id) else PackedByteArray()

func _on_removed(p: PlayerInfo) -> void:
	_offers.erase(p.id)
	looks.erase(p.id); _sv.erase(p.id); _dist.erase(p.id)
	_refused.erase(p.id)

# --- server --------------------------------------------------------------------------------------------------------------
func _level() -> String: return str(Looks.local_policy().level)

func uniform_now() -> String:
	if Game.world != null and Game.world.mode != null:
		var m: Object = Game.world.mode
		if m.has_method("uniform"): return str(m.call("uniform"))
		if m.has_method("uses_teams") and m.call("uses_teams"): return "trim"
	return "none"

## Sends the server's looks policy (level, limits, the mode's uniform) to one player or to everyone.
func _publish_policy(peer := 0) -> void:
	var d := Looks.to_message(Looks.local_policy())
	if peer == 0: Net.broadcast(WMsg.LOOKS_POLICY, d)
	else: Net.send(peer, WMsg.LOOKS_POLICY, d)
	policy_changed.emit()

func _process(dt: float) -> void:
	if ItemBaker.busy(): ItemBaker.poll()
	var now := Time.get_ticks_msec() / 1000.0
	if _retry_at > 0.0 and now >= _retry_at:
		_retry_at = -1.0
		_send_mine()
	if Net.is_server():
		for id: int in _sv.keys():
			var rt: float = _sv[id].get("retry", -1.0)
			if rt > 0.0 and now >= rt:
				_sv[id]["retry"] = -1.0
				if _sv[id].raw != null: _sv_apply(id, _shown(id), id == 1)
	if _queued != null and seconds_until_change() <= 0.0:
		var q := _queued
		_queued = null
		wear(q)
	if _reapply_in >= 0.0:
		_reapply_in -= dt
		if _reapply_in < 0.0 and Net.is_server(): _reapply_all()
	if not Net.is_server(): return
	_sv_tick(now)
	for id: int in _sv.keys():
		var st: Dictionary = _sv[id]
		if st.synced == Game.session_number() or not Game.is_ready(id): continue
		st.synced = Game.session_number()
		if st.kit != null and st.kit_session != Game.session_number():
			st.kit = null
			_sv_apply(id, st.raw, false)
		if id != 1: _publish_policy(id)
		for o: int in looks.keys():
			if id != 1 and o != id: Net.send(id, WMsg.OUTFIT, [o, looks[o].bytes])
		if looks.has(id): Net.broadcast(WMsg.OUTFIT, [id, looks[id].bytes])

## Server, once a frame: publishes a changed policy and re-checks looks when the level or the mode's uniform changed. (The "settled"
## timer and the host's lists are the sharing code's; it tells us through lists_changed when a look must be checked again.)
func _sv_tick(now: float) -> void:
	var sig := "%s|%s" % [_level(), uniform_now()]
	if sig != _last_policy:
		var first := _last_policy == ""
		_last_policy = sig
		_publish_policy()
		if not first: _reapply_all()
	for id: int in _sv.keys():
		var j: float = _sv[id].joined
		if not _sv[id].get("settle_done", false) and now - j >= float(Looks.local_policy().settle) * 60.0:
			_sv[id]["settle_done"] = true
			if _level() == "settled" and _sv[id].raw != null: _sv_apply(id, _shown(id), id == 1)

## Runs every player's own look through the checks again (the host changed the looks level, the mode's uniform or a block list).
func _reapply_all() -> void:
	for id: int in _sv.keys():
		if _sv[id].raw != null: _sv_apply(id, _shown(id), id == 1)

func _sv_set(peer: int, d: Array) -> void:
	var st: Dictionary = _sv.get(peer, {})
	if st.is_empty() or not Game.players.has(peer): return
	var o := Outfit.from_bytes(d[0])
	if o == null:
		Net.send(peer, WMsg.OUTFIT_DENY, [["Your look could not be read"]]); return
	var now := Time.get_ticks_msec() / 1000.0
	if st.get("sent") == d[0]: return
	if now - float(st.last) < Wardrobe.CHANGE_COOLDOWN - Wardrobe.COOLDOWN_SLACK and peer != 1:
		Net.send(peer, WMsg.OUTFIT_DENY, [["Changes are limited to one every %d seconds; yours is sent again by itself" % int(Wardrobe.CHANGE_COOLDOWN)], true]); return
	st.last = now
	st.sent = d[0]
	st.raw = o
	_sv_apply(peer, _shown(peer), false)

## Checks `o` for `peer`, gets made items the server does not know through the sharing code, publishes what passes.
func _sv_apply(peer: int, o: Outfit, local: bool) -> void:
	var st: Dictionary = _sv.get(peer, {})
	if st.is_empty(): return
	var share := ShareHub.instance
	var pol := Looks.local_policy()
	var waiting: Array[String] = []
	var keys := o.custom_keys()
	for k in keys.slice(0, MAX_WANT):
		if (_refused.get(peer, {}) as Dictionary).has(k): continue
		# an item the server already holds is still noted as worn by this player: otherwise, once the first wearer has left,
		# nobody "wears" it any more and late joiners are never sent it
		if local and peer == 1 and not Net.is_dedicated():
			var why := _take_local(k)
			if why != "": _refuse(peer, k, why)
			continue
		var r := share.server.require(peer, k)
		if r.state == "pending": waiting.append(k)
		elif r.state == "retry": waiting.append(k); st["retry"] = Time.get_ticks_msec() / 1000.0 + 1.5
		elif r.state == "denied" and not r.get("policy", false): _refuse(peer, k, str(r.reason))
	var shown := o.copy()
	shown.acc = shown.acc.filter(func(a: Outfit.Acc): return not (a.is_custom() and Wardrobe.hex(a.key) in waiting))
	var ctx := {"max_acc": int(pol.accessories), "max_tris": int(pol.player_tris),
		"custom": func(hex: String) -> String: return _custom_reason(peer, hex)}
	var r := OutfitCheck.sanitize(shown, ctx)
	var clean: Outfit = r.outfit
	var bytes := clean.to_bytes()
	looks[peer] = {"bytes": bytes, "outfit": clean}
	var p: PlayerInfo = Game.players.get(peer)
	if p: p.outfit = bytes
	Net.broadcast(WMsg.OUTFIT, [peer, bytes])
	looks_changed.emit(peer)
	if not r.denials.is_empty() and not local: Net.send(peer, WMsg.OUTFIT_DENY, [r.denials])
	elif not r.denials.is_empty(): denied.emit(r.denials)

## The host wears its own items without any transfer: they go straight into the server's item table.
func _take_local(hex: String) -> String:
	var item := WardrobeStore.item_of(hex)
	if item.is_empty(): return "the item is not on this computer"
	var res := ItemCodec.from_variant(item)
	if not res.ok: return str(res.reason)
	return ShareHub.instance.server.take_local(1, res)

func _refuse(peer: int, hex: String, reason: String) -> void:
	var d: Dictionary = _refused.get_or_add(peer, {})
	if d.size() >= MAX_REFUSED: d.erase(d.keys()[0])
	d[hex] = reason

## The sharing code finished with an item a wearer sent: the look is checked again with it (or without it, with the reason).
func _on_item_validated(peer: int, id: String, ok: bool, reason: String) -> void:
	if not Net.is_server() or not _sv.has(peer): return
	# a refusal that comes from the host's rules or lists is worked out again each time (they change); only a bad item is remembered
	if not ok and (not ShareHub.instance.server.items.has(id) or ShareHub.instance.server.check_reason(peer, id) == ""): _refuse(peer, id, reason)
	if _sv[peer].raw != null: _sv_apply(peer, _shown(peer), peer == 1)

## What the server draws for `peer`: the team kit accepted for this session, else the player's own look.
func _shown(peer: int) -> Outfit:
	var st: Dictionary = _sv[peer]
	if st.kit != null and st.kit_session == Game.session_number(): return st.kit
	return st.raw

# --- team kits -----------------------------------------------------------------------------------------------------
## Server (the host): offers `kit` to every ready player of `team`. Each answers with one press; accepting wears it for this
## map and mode only. Returns how many players were asked.
func offer_kit(team: int, kit: Outfit, by: String) -> int:
	if not Net.is_server() or team <= 0: return 0
	var n := 0
	for p: PlayerInfo in Game.players.values():
		if p.team != team or not p.ready or p.id == 1: continue
		_offers[p.id] = kit.to_bytes()
		Net.send(p.id, WMsg.KIT_OFFER, [_offers[p.id], by])
		n += 1
	var me := Game.me()
	if me != null and not Net.is_dedicated() and me.team == team:
		_offers[1] = kit.to_bytes(); _kit_from = by; kit_offered.emit(by); n += 1
	return n

func _cl_kit_offer(d: Array) -> void:
	if d.size() != 2 or not d[1] is String: return
	_kit_from = str(d[1])
	kit_offered.emit(_kit_from)

## Client: answers the open kit offer.
func answer_kit(accept: bool) -> void:
	_kit_from = ""
	Net.to_server(WMsg.KIT_ANSWER, [accept])

func _sv_kit_answer(peer: int, d: Array) -> void:
	var bytes: PackedByteArray = _offers.get(peer, PackedByteArray())
	_offers.erase(peer)
	var st: Dictionary = _sv.get(peer, {})
	if st.is_empty() or bytes.is_empty() or not d[0]: return
	var kit := Outfit.from_bytes(bytes)
	if kit == null: return
	st.kit = kit; st.kit_session = Game.session_number()
	_sv_apply(peer, kit, peer == 1)

## "" when `peer` may wear the made item `hex` here, else the reason (the host's level, lists and the item's own check).
func _custom_reason(peer: int, hex: String) -> String:
	var why: Variant = (_refused.get(peer, {}) as Dictionary).get(hex)
	if why != null: return str(why)
	var share := ShareHub.instance
	var chk := share.server.check_wear(peer, hex)
	if not chk.ok: return str(chk.reason)
	if not share.server.items.has(hex): return "it has not arrived yet"
	return ""

# --- client ---------------------------------------------------------------------------------------------------------------
func _cl_outfit(d: Array) -> void:
	if d.size() != 2 or not d[0] is int or not d[1] is PackedByteArray: return
	var o := Outfit.from_bytes(d[1])
	if o == null: return
	o = OutfitCheck.for_drawing(o)      # the server checked it, but a dishonest server may not have: nothing out of range reaches the drawing code
	var peer: int = d[0]
	if looks.size() >= MAX_LOOKS and not looks.has(peer): return     # a server cannot make this client keep looks of endless made-up players
	looks[peer] = {"bytes": d[1], "outfit": o}
	var p: PlayerInfo = Game.players.get(peer)
	if p: p.outfit = d[1]
	_fetch(o)
	looks_changed.emit(peer)

## Asks the server for the made items of `o` that this client does not have. Never asks another player.
func _fetch(o: Outfit) -> void:
	if Net.is_server() or ShareHub.instance == null or ShareHub.instance.client == null: return
	var ids: Array = []
	for k in o.custom_keys():
		if WardrobeStore.item_of(k).is_empty() and ids.size() < MAX_WANT: ids.append(k)
	if not ids.is_empty(): ShareHub.instance.client.need(ids)

func _cl_deny(d: Array) -> void:
	if d.is_empty() or not d[0] is Array: return
	if d.size() > 1 and d[1] is bool and d[1]: _retry_at = Time.get_ticks_msec() / 1000.0 + Wardrobe.CHANGE_COOLDOWN + 0.25
	denied.emit(d[0])

# --- how a look is drawn ---------------------------------------------------------------------------------------------------
## What a player wears who has not sent a look (not yet, or hidden by the viewer): one of the eight ready human outfits, picked by the player number
## with its own skin and hair colour. Nobody is ever drawn as an undressed body or as a classic character that nobody chose.
static func default_look(peer: int) -> Outfit:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 * (peer + 3)
	var o := WardrobeSource.from_x1(HumanChar.shuffle(rng))
	return o if o != null else Outfit.default_for(HumanChar.FIRST)

## The look of `peer` as this client draws it: {outfit, team_color, key}. `outfit` is a copy with the viewer's hide settings,
## the mode's uniform and the disguise already applied.
func view(peer: int) -> Dictionary:
	var info: PlayerInfo = Game.players.get(peer)
	var base: Outfit
	if looks.has(peer): base = (looks[peer].outfit as Outfit).copy()
	else: base = default_look(peer)
	var mine_id := Net.my_id()
	var team_color := Color(0, 0, 0, 0)
	if info != null and info.disguise != "": base.acc.clear()
	if peer != mine_id:
		var alias := info.alias if info else ""
		if WardrobeStore.is_player_hidden(alias) or (Game.services != null and Game.services.social.is_blocked(alias)):   # Block hides the look as well as the chat
			base = Outfit.default_for(base.body if base.body >= HumanChar.FIRST else HumanChar.FIRST)    # a hidden player: the plain look of a human body, nothing worn but the default clothes
		if Wardrobe.show_custom() == "nobody": base.acc = base.acc.filter(func(a: Outfit.Acc): return not a.is_custom())
		if Wardrobe.simple_looks(): base.acc.clear()
		base.acc = base.acc.filter(func(a: Outfit.Acc): return not (a.is_custom() and WardrobeStore.is_item_hidden(Wardrobe.hex(a.key))))
	var uni := str(policy.uniform)
	if info != null and uni != "none" and info.team > 0:
		team_color = Palette.team(clampi(info.team, 0, 2))
		if uni == "full":
			base.acc = base.acc.filter(func(a: Outfit.Acc): return Wardrobe.POINTS[a.point] in ["head_top", "hair", "face"])
			for p in base.parts: p.id = 0
	var key := "%s|%s|%d|%s|%s" % [Marshalls.raw_to_base64(base.to_bytes()), team_color.to_html(), WardrobeStore.rev, uni, 0]
	return {"outfit": base, "team_color": team_color, "key": key}

## Detail level for an avatar `dist` metres from the camera: 0 near, 1 mid, 2 far; only the nearest 12 get full looks.
func detail_for(peer: int, dist: float) -> int:
	_dist[peer] = dist
	var rank := 0
	for o: int in _dist.keys(): if o != peer and _dist[o] < dist: rank += 1
	if dist > 35.0 or rank >= 12: return 2
	return 1 if dist > 12.0 else 0

## The other player closest to the middle of the view within 15 m (0 for none). Used by the inspect key.
func inspect_target() -> int:
	if Game.world == null or Game.world.players == null or Game.world.players.local == null: return 0
	var cam := Game.world.players.camera()
	if cam == null: return 0
	var dir := -cam.global_transform.basis.z
	var best := 0
	var best_cos := cos(deg_to_rad(8.0))
	for peer: int in Game.players:
		if peer == Net.my_id(): continue
		var node: Node3D = Game.world.players.node_of(peer)
		if node == null: continue
		var to := (node.global_position + Vector3.UP * 1.0) - cam.global_position
		if to.length() > 15.0: continue
		var c := dir.dot(to.normalized())
		if c > best_cos: best_cos = c; best = peer
	return best

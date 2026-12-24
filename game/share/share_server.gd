class_name ShareServer
extends Node
## The server half of sharing: takes items from the players who wear or offer them, checks everything again under
## this server's own limits, hands them to other players on request at 32 KB/s each, keeps the shelf and the allow and
## block lists, and collects reports for the host. Nothing here talks to anything outside this server.
signal item_validated(peer: int, id: String, ok: bool, reason: String)
signal lists_changed       ## a block, hide, restriction or shelf change: looks that wear affected items must be checked again
const CHUNK := 3000
const MAX_PARTS := 6
const XFER_RATE := 32768.0
const MAX_INCOMING := 3
const MAX_WORN := 10
const MAX_CACHE := 1000
const PAGE := 12
const REASONS := ["", "Rude or inappropriate shape", "Offensive", "Copied without credit", "Too big or in the way", "Pretends to be someone", "Other"]
const NEW_PER_MINUTE := 12          ## new items one player may share in a minute (a full outfit is 10)
const SERVER_NEW_PER_MINUTE := 40   ## new items this whole server takes in a minute, over all players
const HIDE_REPORTERS := 3          ## players who must report an item before it is hidden for everyone while no admin is online

var lists := ShareLists.new()
var items := {}          ## id -> {item, bytes, tris, name, maker_fp, tag, point, signed, time}
var worn := {}           ## peer -> {id: true}
var offered_to := {}     ## peer -> {id: true}: gifts waiting for that player
var reports: Dictionary:       ## id -> {by: {alias: reason}, mask, wearer: String, open: bool}; kept in lists.json
	get: return lists.reports
var hidden: Dictionary:        ## id -> true: hidden for everyone until a host reviews the reports; kept in lists.json
	get: return lists.hidden
var maker_blocks: Dictionary:  ## maker fingerprint -> {id: true}; kept in lists.json
	get: return lists.maker_blocks
var _incoming := {}      ## peer -> {id: {parts, total, bytes, t, to}}
var _outgoing := {}      ## peer -> Array of {id, parts, i}
var _budget := {}        ## peer -> float
var _joined := {}        ## peer -> msec
var _new_window := {}    ## peer -> [count, window start msec]
var _gift_window := {}
var _report_window := {}
var _strikes := {}       ## peer -> [count, window start]
var _dir := ""
var _persist := false
var _slow := 0.0
var _server_new := [0, 0]   ## [count, window start msec]
var _jobs: Array[Dictionary] = []   ## shape signatures being worked out on worker threads

func _ready() -> void:
	Net.on_server(Proto.ITEM_NEED, _sv_need, [Proto.BYTES], 4.0, true)
	Net.on_server(Proto.ITEM_DATA, _sv_data, [Proto.BYTES, Proto.I, Proto.I, Proto.BYTES], 40.0, true)
	Net.on_server(Proto.SHELF_REQ, _sv_shelf, [Proto.I, Proto.I], 4.0, true)
	Net.on_server(Proto.SHELF_PIN, _sv_pin, [Proto.BYTES, Proto.B], 3.0, true)
	Net.on_server(Proto.ITEM_OFFER, _sv_offer, [Proto.BYTES, Proto.I], 4.0, true)
	Net.on_server(Proto.ITEM_REPORT, _sv_report, [Proto.BYTES, Proto.I, Proto.I], 2.0, true)
	Net.on_server(Proto.MOD_ACTION, _sv_mod, [Proto.I, Proto.BYTES, Proto.I], 4.0, true)
	Net.peer_left.connect(_peer_left)
	Game.player_added.connect(_player_added)

## Called by the hub when a listen or dedicated server starts: loads the lists and pinned items.
func start() -> void:
	_persist = Config.args.has("share-dir") or not Config.args.has("no-save")
	_dir = str(Config.args.get("share-dir", Game.services.data_dir().path_join("share")))
	lists = ShareLists.new()
	items.clear(); worn.clear(); offered_to.clear()
	_incoming.clear(); _outgoing.clear()
	if not _persist: return
	lists.path = _dir.path_join("lists.json")
	lists.load_file()
	for id in lists.pinned.duplicate():
		var bytes := FileAccess.get_file_as_bytes(_dir.path_join("items/%s.wear" % id))
		var r := ItemCodec.decode(bytes)
		if r.ok and r.id == id: _store(r)
		else: lists.pinned.erase(id)
	print("[share] policy %s, %d pinned, %d blocked items, %d blocked makers" % [Looks.local_policy().level, lists.pinned.size(), lists.block_items.size(), lists.block_makers.size()])

# --- helpers -----------------------------------------------------------------------------------------
func _hex(b: PackedByteArray) -> String: return b.hex_encode() if b.size() == 32 else ""
func _id_bytes(hex: String) -> PackedByteArray: return hex.hex_decode()

func _player(peer: int) -> PlayerInfo: return Game.players.get(peer)

func is_admin(peer: int) -> bool:
	var p := _player(peer)
	return p != null and (p.admin or (peer == 1 and not Net.is_dedicated()))

func _tell(peer: int, text: String) -> void:
	if Net.is_server(): Net.send(peer, Services.CHAT_MSG, ["", text, Services.SYSTEM])

func _strike(peer: int, why: String) -> void:
	var now := Time.get_ticks_msec()
	var s: Array = _strikes.get_or_add(peer, [0, now])
	if now - s[1] > 60000: s[0] = 0; s[1] = now
	s[0] += 1
	if s[0] >= 6 and peer > 1: Net.kick(peer, "Too many invalid item messages (%s)" % why)

func is_restricted(peer: int) -> bool:
	var p := _player(peer)
	return p != null and lists.is_restricted(p.uid)

func _blocked_reason(hex: String) -> String:
	if lists.block_items.has(hex): return "this item is blocked on this server"
	if lists.auto_blocked.has(hex): return "this shape is too close to an item the host blocked"
	if hidden.has(hex): return "this item is hidden until the host has looked at reports about it"
	var e: Dictionary = items.get(hex, {})
	if not e.is_empty() and e.maker_fp != "" and lists.block_makers.has(e.maker_fp): return "this maker is blocked on this server"
	return ""

func _trusted(hex: String) -> bool:
	var e: Dictionary = items.get(hex, {})
	return not e.is_empty() and e.maker_fp != "" and lists.trusted_makers.has(e.maker_fp)

## "" when the player may wear this item here, otherwise the reason in plain words.
func check_reason(peer: int, hex: String) -> String:
	var pol := Looks.local_policy()
	var admin := is_admin(peer)
	if pol.level == "off" and not admin: return "custom items are off on this server"
	if is_restricted(peer): return "you are on built-in looks on this server"
	var why := _blocked_reason(hex)
	if why != "": return why
	if admin or lists.is_pinned(hex) or _trusted(hex): return ""
	match pol.level:
		"shelf":
			if lists.trusted_makers.is_empty() or items.has(hex): return "this server only allows items from its shelf"
		"settled":
			var mins: float = (Time.get_ticks_msec() - int(_joined.get(peer, 0))) / 60000.0
			if mins < pol.settle: return "custom items unlock after %d minutes on this server (%d to go)" % [int(pol.settle), ceili(pol.settle - mins)]
	return ""

## For the wardrobe: may `peer` wear item `hex` here? {ok, reason}.
func check_wear(peer: int, hex: String) -> Dictionary:
	var why := check_reason(peer, hex)
	return {"ok": why == "", "reason": why}

## For the wardrobe: make sure the server has the item. Returns {state: "ready"|"pending"|"denied", reason}.
func require(peer: int, hex: String) -> Dictionary:
	if not ItemCheck.is_hex_id(hex): return {"state": "denied", "reason": "not an item id"}
	var why := check_reason(peer, hex)
	if why != "": return {"state": "denied", "reason": why, "policy": true}   # the host's rules and lists: they can change, so nobody remembers this
	if items.has(hex):
		_note_worn(peer, hex)
		return {"state": "ready", "reason": ""}
	if _incoming.get(peer, {}).has(hex): return {"state": "pending", "reason": ""}
	why = _start_incoming(peer, hex, 0)
	if why == "": return {"state": "pending", "reason": ""}
	return {"state": "retry" if _transient(why) else "denied", "reason": why}

## Refusals that only mean "not right now": the wardrobe asks again a moment later instead of remembering them.
func _transient(why: String) -> bool:
	return why.begins_with("too many items are already") or why.begins_with("you are sharing new items too fast") or why.begins_with("the server is taking many")

## The host's own item: it never travels, it goes straight into the server's table (checked like any other). Returns a reason or "".
func take_local(peer: int, r: Dictionary) -> String:
	if not r.ok: return str(r.reason)
	if r.tris > int(Looks.local_policy().item_tris): return "%d triangles, this server allows %d" % [r.tris, Looks.local_policy().item_tris]
	_store(r)
	_note_worn(peer, r.id)
	return ""

func is_restricted_alias(alias: String) -> bool:
	for p: PlayerInfo in Game.players.values(): if p.alias == alias: return is_restricted(p.id)
	return false

# --- joining and leaving -----------------------------------------------------------------------------------
func _player_added(p: PlayerInfo) -> void:
	if not Net.is_server(): return
	_joined[p.id] = Time.get_ticks_msec()
	Net.send(p.id, Proto.LOOKS_POLICY, Looks.to_message(Looks.local_policy()))
	var n := 0
	for id: String in items.keys():
		if (hidden.has(id) or lists.block_items.has(id) or lists.auto_blocked.has(id)) and n < 100:
			Net.send(p.id, Proto.ITEM_HIDDEN, [_id_bytes(id), true]); n += 1

func _peer_left(peer: int) -> void:
	for d in [worn, offered_to, _incoming, _outgoing, _budget, _joined, _new_window, _gift_window, _report_window, _strikes]: d.erase(peer)
	for j in _jobs: if j.peer == peer: j.peer = 0

func _process(dt: float) -> void:
	if not Net.is_server(): return
	_poll_jobs()
	for peer: int in _outgoing.keys():
		var q: Array = _outgoing[peer]
		var b: float = minf(float(_budget.get(peer, 0.0)) + XFER_RATE * dt, XFER_RATE * 0.5)
		while not q.is_empty() and b > 0.0:
			var job: Dictionary = q[0]
			var part: PackedByteArray = job.parts[job.i]
			Net.send(peer, Proto.ITEM_DATA, [_id_bytes(job.id), job.i, job.parts.size(), part], Proto.CH_WORLD)
			b -= part.size(); job.i += 1
			if job.i >= job.parts.size(): q.pop_front()
		_budget[peer] = b
		if q.is_empty(): _outgoing.erase(peer); _budget.erase(peer)
	_slow += dt
	if _slow >= 2.0:
		_slow = 0.0
		var now := Time.get_ticks_msec()
		for peer: int in _incoming.keys():
			for id: String in (_incoming[peer] as Dictionary).keys():
				if now - _incoming[peer][id].t > 20000:
					_incoming[peer].erase(id)
					item_validated.emit(peer, id, false, "the item never arrived")

# --- receiving items -----------------------------------------------------------------------------------------
## Asks `peer` for the item's data. Returns a reason when it cannot.
func _start_incoming(peer: int, hex: String, to: int) -> String:
	var now := Time.get_ticks_msec()
	var w: Array = _new_window.get_or_add(peer, [0, now])
	if now - w[1] > 60000: w[0] = 0; w[1] = now
	if w[0] >= NEW_PER_MINUTE: return "you are sharing new items too fast; try again in a minute"
	if now - _server_new[1] > 60000 or _server_new[1] == 0: _server_new = [0, now]
	if _server_new[0] >= SERVER_NEW_PER_MINUTE: return "the server is taking many new items right now; try again in a minute"
	var mine: Dictionary = _incoming.get_or_add(peer, {})
	if mine.size() >= MAX_INCOMING: return "too many items are already on their way from you"
	w[0] += 1; _server_new[0] += 1
	mine[hex] = {"parts": {}, "total": 0, "bytes": 0, "t": now, "to": to}
	Net.send(peer, Proto.ITEM_NEED, [_id_bytes(hex)])
	return ""

func _sv_data(peer: int, d: Array) -> void:
	var hex := _hex(d[0])
	var e: Variant = _incoming.get(peer, {}).get(hex)
	if e == null: _strike(peer, "unrequested item data"); return
	var part: int = d[1]
	var total: int = d[2]
	var chunk: PackedByteArray = d[3]
	if total < 1 or total > MAX_PARTS or part < 0 or part >= total or chunk.is_empty() or chunk.size() > CHUNK or (e.total != 0 and e.total != total):
		_incoming[peer].erase(hex); _strike(peer, "bad item part"); item_validated.emit(peer, hex, false, "damaged transfer"); return
	e.total = total
	if e.parts.has(part): return
	e.bytes += chunk.size()
	if e.bytes > ItemCodec.MAX_PACKED + 16:
		_incoming[peer].erase(hex); _strike(peer, "oversized item"); item_validated.emit(peer, hex, false, "item is larger than %d KB" % (ItemCodec.MAX_PACKED / 1024)); return
	e.parts[part] = chunk
	if e.parts.size() < total: return
	_incoming[peer].erase(hex)
	var all := PackedByteArray()
	for i in total: all.append_array(e.parts[i])
	_ingest(peer, hex, all, int(e.to))

## The item is checked: its structure at once, its shape on a worker thread (ItemBaker), then the rules of this server.
func _ingest(peer: int, hex: String, bytes: PackedByteArray, to: int, tries := 0) -> void:
	ItemBaker.decode_async(bytes, func(r: Dictionary): _ingested(peer, hex, r, to, bytes, tries))

const SLOW_RETRY_S := 1.5
const SLOW_WHY := "this server was too busy to build it in time; try again in a moment, or make the shape lighter (fewer segments, a smaller pattern)"

func _ingested(peer: int, hex: String, r: Dictionary, to: int, bytes := PackedByteArray(), tries := 1) -> void:
	if not Net.active: return
	var why := ""
	if not r.ok and ForgeWear.is_slow(str(r.reason)):
		## Running out of time says something about this server's load, not about the player: one more try a moment later, then a plain
		## message, and never a strike.
		if tries == 0 and not bytes.is_empty() and is_inside_tree():
			ItemBaker.forget_slow()
			get_tree().create_timer(SLOW_RETRY_S).timeout.connect(func(): if Net.active and _player(peer) != null: _ingest(peer, hex, bytes, to, 1))
			return
		_refuse(peer, hex, SLOW_WHY, false); return
	if not r.ok: why = r.reason
	elif r.id != hex: why = "the item does not match the id it was offered under"
	elif r.tris > int(Looks.local_policy().item_tris): why = "%d triangles, this server allows %d" % [r.tris, Looks.local_policy().item_tris]
	if why != "":
		_strike(peer, "bad item")
		_refuse(peer, hex, why, false); return
	_store(r)
	if _player(peer) != null and not items[hex].has("from_uid"): items[hex]["from_uid"] = _player(peer).uid   # who brought it: a later block counts against them, not against everyone who tried it on
	why = check_reason(peer, hex)
	if why != "":
		# only an item the host blocked counts against the player; a policy ("shelf only", "settled") is not their fault
		_refuse(peer, hex, why, lists.block_items.has(hex) or lists.block_makers.has(str(items[hex].maker_fp)))
		return
	if lists.block_shapes.is_empty(): _accept(peer, hex, to); return
	var sig: PackedByteArray = items[hex].get("sig", PackedByteArray())
	if not sig.is_empty(): _after_shape(peer, hex, to); return
	var holder := {}
	var item: Dictionary = items[hex].item
	var task := WorkerThreadPool.add_task(func(): holder["sig"] = ItemMesh.occupancy(item))
	_jobs.append({"task": task, "holder": holder, "peer": peer, "hex": hex, "to": to})

func _poll_jobs() -> void:
	var i := 0
	while i < _jobs.size():
		var j: Dictionary = _jobs[i]
		if not WorkerThreadPool.is_task_completed(j.task): i += 1; continue
		WorkerThreadPool.wait_for_task_completion(j.task)
		_jobs.remove_at(i)
		if items.has(j.hex):
			items[j.hex]["sig"] = j.holder.get("sig", PackedByteArray())
			_after_shape(j.peer, j.hex, j.to)

## The signature is known: refuse a copy of a blocked shape (hidden by id only; the host's own lists are not touched), else accept.
func _after_shape(peer: int, hex: String, to: int) -> void:
	var hit := lists.shape_hit(items[hex].sig)
	var match_name := str(hit.get("name", ""))
	if match_name == "": _accept(peer, hex, to); return
	lists.auto_block(hex, str(hit.get("id", "")))
	lists.save()
	_hide_everywhere(hex)
	print("[share] %s hidden: its shape is close to blocked item %s" % [items[hex].name, match_name])
	_refuse(peer, hex, "this shape is too close to an item the host blocked (%s)" % match_name, false)

func _accept(peer: int, hex: String, to: int) -> void:
	if _player(peer) == null: return
	_note_worn(peer, hex)
	item_validated.emit(peer, hex, true, "")
	print("[share] %s shared %s (%d triangles)" % [_player(peer).name, items[hex].name, items[hex].tris])
	Net.send(peer, Proto.ITEM_HIDDEN, [_id_bytes(hex), false])
	if to > 0 and to != peer: _gift(peer, to, hex)

func _refuse(peer: int, hex: String, why: String, strike: bool) -> void:
	if _player(peer) == null: return
	_tell(peer, "Item refused: %s." % why)
	if strike: _count_strike_for_player(peer)
	Net.send(peer, Proto.ITEM_HIDDEN, [_id_bytes(hex), true])
	item_validated.emit(peer, hex, false, why)

func _store(r: Dictionary) -> void:
	if items.has(r.id): return
	if items.size() >= MAX_CACHE: _evict()
	var maker := ""
	var tag := ""
	if r.signed:
		maker = MakerKey.fingerprint(r.item.maker_key)
		tag = MakerKey.tag_of(r.item.maker_key).text
	items[r.id] = {"item": r.item, "bytes": ItemCodec.encode(r.item), "tris": r.tris, "name": r.item.name, "maker_fp": maker, "tag": tag,
		"point": r.item.point, "signed": r.signed, "time": Time.get_ticks_msec()}

func _evict() -> void:
	var oldest := ""
	var t := 1 << 62
	for id: String in items.keys():
		if lists.is_pinned(id) or _worn_by_anyone(id): continue
		if items[id].time < t: t = items[id].time; oldest = id
	if oldest != "": items.erase(oldest)

func _worn_by_anyone(hex: String) -> bool:
	for peer: int in worn.keys(): if (worn[peer] as Dictionary).has(hex): return true
	return false

func _note_worn(peer: int, hex: String) -> void:
	var w: Dictionary = worn.get_or_add(peer, {})
	if w.size() >= MAX_WORN and not w.has(hex): w.erase(w.keys()[0])
	w[hex] = true

func _gift(from: int, to: int, hex: String) -> void:
	var now := Time.get_ticks_msec()
	var w: Array = _gift_window.get_or_add(from, [0, now])
	if now - w[1] > 30000: w[0] = 0; w[1] = now
	if w[0] >= 3 or not Game.is_ready(to): return
	w[0] += 1
	(offered_to.get_or_add(to, {}) as Dictionary)[hex] = true
	var e: Dictionary = items[hex]
	Net.send(to, Proto.ITEM_OFFER, [_id_bytes(hex), _player(from).name, e.name, e.tris, e.point])

func _sv_offer(peer: int, d: Array) -> void:
	var hex := _hex(d[0])
	if hex == "" or d[1] < 0 or d[1] > 100000: _strike(peer, "bad offer"); return
	var why := check_reason(peer, hex)
	if why == "" and not items.has(hex) and not _incoming.get(peer, {}).has(hex): why = _start_incoming(peer, hex, d[1])
	elif why == "" and items.has(hex):
		_note_worn(peer, hex)
		Net.send(peer, Proto.ITEM_HIDDEN, [d[0], false])
		if d[1] > 0 and d[1] != peer: _gift(peer, d[1], hex)
	if why != "":
		_tell(peer, "Item not shared: %s." % why)
		Net.send(peer, Proto.ITEM_HIDDEN, [d[0], true])

# --- sending items ---------------------------------------------------------------------------------------------
## Items go only to a peer who has a reason to have them: pinned on the shelf, worn by somebody, or offered to this peer.
func _may_receive(peer: int, hex: String) -> bool:
	return lists.is_pinned(hex) or _worn_by_anyone(hex) or (offered_to.get(peer, {}) as Dictionary).has(hex)

## May this peer be given anything about item `hex` (its bytes, or the server's mesh for it)? The same rules as _sv_need.
func may_have(peer: int, hex: String) -> bool:
	return items.has(hex) and _blocked_reason(hex) == "" and not is_restricted(peer) and _may_receive(peer, hex)

func _sv_need(peer: int, d: Array) -> void:
	var raw: PackedByteArray = d[0]
	if raw.size() == 0 or raw.size() % 32 != 0 or raw.size() > 256: _strike(peer, "bad item request"); return
	for i in raw.size() / 32:
		var hex := _hex(raw.slice(i * 32, i * 32 + 32))
		if not items.has(hex): continue
		if _blocked_reason(hex) != "":
			Net.send(peer, Proto.ITEM_HIDDEN, [_id_bytes(hex), true]); continue
		if not _may_receive(peer, hex): continue
		var q: Array = _outgoing.get_or_add(peer, [])
		if q.any(func(j): return j.id == hex): continue
		if q.size() >= 16: break
		var bytes: PackedByteArray = items[hex].bytes
		var parts: Array[PackedByteArray] = []
		var o := 0
		while o < bytes.size():
			parts.append(bytes.slice(o, mini(o + CHUNK, bytes.size()))); o += CHUNK
		q.append({"id": hex, "parts": parts, "i": 0})

# --- shelf ---------------------------------------------------------------------------------------------------------
func _head(hex: String) -> Array:
	var e: Dictionary = items[hex]
	var tag_color: int = MakerKey.tag_of(e.item.maker_key).color.to_rgba32() if e.signed else 0
	return [_id_bytes(hex), e.name, e.item.get("maker_name", ""), e.tag, e.point, e.tris, lists.is_pinned(hex), tag_color, e.signed]

func _visible(hex: String) -> bool: return items.has(hex) and _blocked_reason(hex) == ""

func shelf_ids(filter: int) -> Array[String]:
	var out: Array[String] = []
	if filter == 0:
		for id in lists.pinned: if _visible(id): out.append(id)
	else:
		for peer: int in worn.keys():
			for id: String in worn[peer].keys(): if _visible(id) and id not in out and not lists.is_pinned(id): out.append(id)
	return out

func _sv_shelf(peer: int, d: Array) -> void:
	var filter: int = d[1]
	if filter == 3:
		if is_admin(peer): send_queue(peer)
		return
	if filter < 0 or filter > 1 or d[0] < 0 or d[0] > 1000: _strike(peer, "bad shelf request"); return
	var ids := shelf_ids(filter)
	var page := mini(d[0], maxi(0, (ids.size() - 1) / PAGE))
	var heads: Array = []
	for i in range(page * PAGE, mini(ids.size(), (page + 1) * PAGE)): heads.append(_head(ids[i]))
	Net.send(peer, Proto.SHELF_LIST, [ids.size(), page, filter, heads])

func _sv_pin(peer: int, d: Array) -> void:
	var hex := _hex(d[0])
	if not is_admin(peer) or hex == "": return
	if not items.has(hex): _tell(peer, "The server does not have that item yet; share it here first."); return
	if d[1] and _blocked_reason(hex) != "": _tell(peer, "That item is blocked or hidden."); return
	if not lists.pin(hex, d[1]): _tell(peer, "The shelf is full (%d items)." % ShareLists.MAX_PINNED); return
	if d[1] and _persist:
		DirAccess.make_dir_recursive_absolute(_dir.path_join("items"))
		var f := FileAccess.open(_dir.path_join("items/%s.wear" % hex), FileAccess.WRITE)
		if f: f.store_buffer(items[hex].bytes)
	elif not d[1] and _persist and FileAccess.file_exists(_dir.path_join("items/%s.wear" % hex)): DirAccess.remove_absolute(_dir.path_join("items/%s.wear" % hex))
	lists.save()
	print("[share] %s %s %s" % [_player(peer).name, "pinned" if d[1] else "unpinned", items[hex].name])

# --- reports and moderation -----------------------------------------------------------------------------------------
func _sv_report(peer: int, d: Array) -> void:
	var hex := _hex(d[0])
	var reason: int = d[2]
	if hex == "" or reason < 1 or reason > 6: _strike(peer, "bad report"); return
	if not items.has(hex): return
	var now := Time.get_ticks_msec()
	var w: Array = _report_window.get_or_add(peer, [0, now])
	if now - w[1] > 60000: w[0] = 0; w[1] = now
	if w[0] >= 6: _tell(peer, "Too many reports, slow down."); return
	w[0] += 1
	var p := _player(peer)
	var r: Dictionary = reports.get_or_add(hex, {"by": {}, "mask": 0, "wearer": "", "open": true})
	var wearer := _player(d[1])
	if wearer != null: r.wearer = wearer.name
	r.by[p.alias] = reason
	r.mask |= 1 << reason
	r.open = true
	print("[share] report: %s on %s (%s)" % [p.name, items[hex].name, REASONS[reason]])
	_tell(peer, "Report sent to the host. The item is hidden for you.")
	var admins_online := Game.players.values().any(func(o: PlayerInfo): return is_admin(o.id))
	if not admins_online and r.by.size() >= HIDE_REPORTERS and not hidden.has(hex) and not lists.is_pinned(hex):
		hidden[hex] = true
		Net.broadcast(Proto.ITEM_HIDDEN, [_id_bytes(hex), true])
		print("[share] %s hidden for everyone until reviewed (%d reports, no admin online)" % [items[hex].name, r.by.size()])
	while reports.size() > ShareLists.MAX_REPORTS: reports.erase(reports.keys()[0])
	lists.save()
	for o: PlayerInfo in Game.players.values(): if is_admin(o.id): send_queue(o.id)

func send_queue(peer: int) -> void:
	var rows: Array = []
	for hex: String in reports.keys():
		var r: Dictionary = reports[hex]
		if not r.open or not items.has(hex): continue
		var e: Dictionary = items[hex]
		rows.append([_id_bytes(hex), e.name, e.tag, r.by.size(), r.mask, hidden.has(hex), lists.block_items.has(hex), r.wearer])
		if rows.size() >= 40: break
	Net.send(peer, Proto.REPORT_QUEUE, [rows])

const A_BLOCK_ITEM := 1
const A_BLOCK_MAKER := 2
const A_RESTRICT := 3
const A_DISMISS := 4
const A_TRUST_MAKER := 5
const A_UNBLOCK_ITEM := 6
const A_UNBLOCK_MAKER := 7
const A_UNRESTRICT := 8
const A_UNTRUST_MAKER := 9
const A_EXPORT := 10
const A_IMPORT := 11

func _sv_mod(peer: int, d: Array) -> void:
	if not is_admin(peer): _strike(peer, "moderation without rights"); return
	var hex := _hex(d[1])
	var target := _player(d[2])
	match d[0]:
		A_BLOCK_ITEM: if items.has(hex): _block_item(hex, "blocked by %s" % _player(peer).name, peer)
		A_BLOCK_MAKER:
			var e: Dictionary = items.get(hex, {})
			if not e.is_empty() and e.maker_fp != "":
				lists.block_maker(e.maker_fp, e.tag, str(e.item.get("maker_name", "")))
				for id: String in items.keys(): if items[id].maker_fp == e.maker_fp: _hide_everywhere(id)
				lists.save(); print("[share] maker %s blocked" % e.tag)
		A_RESTRICT:
			if target != null and target.id != 1: _restrict(target)
		A_DISMISS:
			reports.erase(hex)
			if hidden.erase(hex): Net.broadcast(Proto.ITEM_HIDDEN, [_id_bytes(hex), false])
			lists.save()
		A_TRUST_MAKER:
			var e2: Dictionary = items.get(hex, {})
			if not e2.is_empty() and e2.maker_fp != "": lists.trust_maker(e2.maker_fp, e2.tag, str(e2.item.get("maker_name", ""))); lists.save()
		A_UNBLOCK_ITEM:
			if unblock_item(hex): lists.save()
		A_UNBLOCK_MAKER: if lists.block_makers.erase(hex): lists.save()
		A_UNRESTRICT:
			if target != null and lists.restricted.erase(target.uid):
				lists.strikes.erase(target.uid); lists.save(); _tell(target.id, "Your custom looks are allowed again."); _tell(peer, "%s may use custom looks again." % target.name)
		A_UNTRUST_MAKER: if lists.trusted_makers.erase(hex): lists.save()
		A_EXPORT:
			var path := export_lists()
			_tell(peer, "Lists written to %s." % path if path != "" else "Could not write the lists file.")
		A_IMPORT:
			var res := import_lists()
			_tell(peer, "Imported %d entries from share_import.json." % res.added if res.ok else "Import failed: %s." % res.reason)
		_: _strike(peer, "unknown moderation action"); return
	for o: PlayerInfo in Game.players.values(): if is_admin(o.id): send_queue(o.id)
	lists_changed.emit()

## The host takes an item off the block list. Its shape stops catching copies, copies it caught are free again, and it no longer counts toward blocking its maker.
func unblock_item(hex: String) -> bool:
	if not lists.block_items.erase(hex): return false
	for id in [hex] + lists.forget_shapes_of(hex):
		Net.broadcast(Proto.ITEM_HIDDEN, [_id_bytes(id), false])
	for fp: String in maker_blocks.keys(): (maker_blocks[fp] as Dictionary).erase(hex)
	return true

func _hide_everywhere(hex: String) -> void:
	for peer: int in worn.keys(): (worn[peer] as Dictionary).erase(hex)
	for peer: int in offered_to.keys(): (offered_to[peer] as Dictionary).erase(hex)
	Net.broadcast(Proto.ITEM_HIDDEN, [_id_bytes(hex), true])
	lists_changed.emit()

## A host blocks an item: by id, by shape (so a moved or resized copy is caught too) and, after three, its maker.
func _block_item(hex: String, why: String, host: int) -> void:
	var e: Dictionary = items.get(hex, {})
	if e.is_empty(): return
	if not lists.block_item(hex, e.name):
		hidden[hex] = true   # the block list is full: the item stays hidden, and the host is told
		_tell_admins("The block list is full (%d items), so %s is only hidden. Remove old entries." % [ShareLists.MAX_ITEMS, e.name])
	elif not lists.add_shape(_sig_of(hex), e.name, hex):
		_tell_admins("%s is blocked, but its shape was not added (the shape list holds %d, or the item is not made of simple shapes), so edited copies are not caught." % [e.name, ShareLists.MAX_SHAPES])
	reports.erase(hex)
	if lists.block_items.has(hex): hidden.erase(hex)
	var holders: Array[int] = []
	var from_uid := str(e.get("from_uid", ""))
	if from_uid != "": for p: PlayerInfo in Game.players.values(): if p.uid == from_uid: holders.append(p.id)
	_hide_everywhere(hex)
	for peer in holders: _count_strike_for_player(peer)
	if e.maker_fp != "":
		var set: Dictionary = maker_blocks.get_or_add(e.maker_fp, {})
		set[hex] = true
		if set.size() >= 3 and not lists.block_makers.has(e.maker_fp):
			lists.block_maker(e.maker_fp, e.tag, str(e.item.get("maker_name", "")))
			for id: String in items.keys(): if items[id].maker_fp == e.maker_fp: _hide_everywhere(id)
			print("[share] maker %s blocked after three blocked items" % e.tag)
	lists.save()
	print("[share] %s %s" % [e.name, why])

func _sig_of(hex: String) -> PackedByteArray:
	var e: Dictionary = items[hex]
	if not e.has("sig"): e["sig"] = ItemMesh.occupancy(e.item)
	return e.sig

func _tell_admins(text: String) -> void:
	for o: PlayerInfo in Game.players.values(): if is_admin(o.id): _tell(o.id, text)

func _count_strike_for_player(peer: int) -> void:
	var p := _player(peer)
	if p == null or p.id == 1 and not Net.is_dedicated(): return
	lists.strikes[p.uid] = int(lists.strikes.get(p.uid, 0)) + 1
	if lists.strikes[p.uid] >= 3 and not lists.is_restricted(p.uid): _restrict(p)

func _restrict(p: PlayerInfo) -> void:
	lists.restrict(p.uid)
	worn.erase(p.id)
	lists.save()
	_tell(p.id, "Your custom looks are switched off on this server for a day. The host can allow them again sooner.")
	print("[share] %s is on built-in looks" % p.name)

func export_lists() -> String:
	if _dir == "" : return ""
	DirAccess.make_dir_recursive_absolute(_dir)
	var path := _dir.path_join("share_export.json")
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null: return ""
	f.store_string(lists.export_text())
	return path

func import_lists() -> Dictionary:
	var path := _dir.path_join("share_import.json")
	if not FileAccess.file_exists(path): return {"ok": false, "reason": "no share_import.json next to the lists", "added": 0}
	var res := lists.merge_text(FileAccess.get_file_as_string(path))
	lists.save()
	return res

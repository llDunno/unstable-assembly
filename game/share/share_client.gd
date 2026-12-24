class_name ShareClient
extends Node
## The client half of sharing. Asks the server for items it is missing, answers the server when it asks for items
## this player wears, keeps the shelf lists the server sent, and sends reports. Everything a server sends is treated as
## hostile: shapes and sizes are checked, text is cleaned, items are decoded by ItemCodec and must match their id.
signal shelf_changed(filter: int)
signal queue_changed
signal offer_received(offer: Dictionary)
signal notice(text: String)
signal answered(id: String, accepted: bool)   ## the server took (true) or refused (false) an item we offered
signal policy_changed
const WANT_TIMEOUT_MS := 30000
const MAX_OFFERS := 8

var shelf := {0: {"total": 0, "page": 0, "heads": []}, 1: {"total": 0, "page": 0, "heads": []}}
var queue: Array[Dictionary] = []
var offers: Array[Dictionary] = []
var server_hidden := {}
var _wanted := {}          ## id -> msec
var _assembling := {}      ## id -> {parts, total, bytes}
var _given := {}           ## ids this player offered or wears: the only ones a server may ask for
var _tell_ok := true

func _ready() -> void:
	Net.on_client(Proto.ITEM_NEED, _cl_need)
	Net.on_client(Proto.ITEM_DATA, _cl_data)
	Net.on_client(Proto.LOOKS_POLICY, _cl_policy)
	Net.on_client(Proto.SHELF_LIST, _cl_shelf)
	Net.on_client(Proto.REPORT_QUEUE, _cl_queue)
	Net.on_client(Proto.ITEM_OFFER, _cl_offer)
	Net.on_client(Proto.ITEM_HIDDEN, _cl_hidden)
	Game.session_ready.connect(_on_ready)
	Game.session_ended.connect(func(_r): reset())

func reset() -> void:
	shelf = {0: {"total": 0, "page": 0, "heads": []}, 1: {"total": 0, "page": 0, "heads": []}}
	queue.clear(); offers.clear(); server_hidden.clear(); _wanted.clear(); _assembling.clear(); _given.clear()
	Looks.reset()
	queue_changed.emit(); policy_changed.emit()

func _on_ready() -> void:
	request_shelf(0, 0)
	for id in ShareHub.instance.worn_ids():
		offer(id)
		await get_tree().create_timer(0.3).timeout   # the server takes about four offers a second
		if not Net.active: return

func _store() -> ItemStore: return ShareHub.instance.store

# --- asking ------------------------------------------------------------------------------------------------
func request_shelf(page: int, filter: int) -> void:
	if Net.is_remote_client() or Net.is_server(): Net.to_server(Proto.SHELF_REQ, [maxi(page, 0), filter])

## Asks the server for items we do not have (at most 8 per call).
func need(ids: Array) -> void:
	if not Net.active: return
	var raw := PackedByteArray()
	var now := Time.get_ticks_msec()
	var n := 0
	for id: String in ids:
		if not ItemCheck.is_hex_id(id) or _store().has_item(id) or n >= 8: continue
		if now - int(_wanted.get(id, -WANT_TIMEOUT_MS)) < WANT_TIMEOUT_MS: continue
		_wanted[id] = now; raw.append_array(id.hex_decode()); n += 1
	if n > 0: Net.to_server(Proto.ITEM_NEED, [raw])

## Tells the server we wear or show this item; it will ask for the data if it does not have it. `to` is a peer id for a gift, 0 for none.
func offer(id: String, to := 0) -> void:
	if not Net.active or not _store().has_item(id): return
	_given[id] = true
	Net.to_server(Proto.ITEM_OFFER, [id.hex_decode(), to])

## Marks items as ones this player wears, so the server may ask for their data (the wardrobe calls this before it sends a look).
func allow(ids: Array) -> void:
	for id: Variant in ids: if id is String and ItemCheck.is_hex_id(id): _given[id] = true

func report(id: String, wearer: int, reason: int) -> void:
	if Net.active: Net.to_server(Proto.ITEM_REPORT, [id.hex_decode(), wearer, clampi(reason, 1, 6)])
	_store().hide_item(id, true)

func pin(id: String, on: bool) -> void:
	if Net.active: Net.to_server(Proto.SHELF_PIN, [id.hex_decode(), on])

func mod(action: int, id := "", peer := 0) -> void:
	if Net.active: Net.to_server(Proto.MOD_ACTION, [action, id.hex_decode() if id != "" else PackedByteArray(), peer])

func is_known_hidden(id: String) -> bool: return server_hidden.has(id) or _store().is_hidden(id)

# --- the server asks us ---------------------------------------------------------------------------------------
func _cl_need(d: Array) -> void:
	if Net.is_server() and Net.is_dedicated(): return
	if d.size() != 1 or not d[0] is PackedByteArray: return
	var raw: PackedByteArray = d[0]
	if raw.size() == 0 or raw.size() % 32 != 0 or raw.size() > 64: return
	for i in raw.size() / 32:
		var id := raw.slice(i * 32, i * 32 + 32).hex_encode()
		if not _given.has(id): continue
		var bytes := _store().bytes_of(id)
		if bytes.is_empty(): continue
		var total := ceili(float(bytes.size()) / ShareServer.CHUNK)
		for p in total:
			Net.to_server(Proto.ITEM_DATA, [id.hex_decode(), p, total, bytes.slice(p * ShareServer.CHUNK, mini((p + 1) * ShareServer.CHUNK, bytes.size()))], Proto.CH_WORLD)

# --- data from the server ----------------------------------------------------------------------------------------
func _cl_data(d: Array) -> void:
	if Net.is_server() and not Net.is_client(): return
	if d.size() != 4 or not d[0] is PackedByteArray or not d[1] is int or not d[2] is int or not d[3] is PackedByteArray: return
	var id := (d[0] as PackedByteArray).hex_encode() if d[0].size() == 32 else ""
	if id == "" or not _wanted.has(id): return
	var part: int = d[1]
	var total: int = d[2]
	var chunk: PackedByteArray = d[3]
	if total < 1 or total > ShareServer.MAX_PARTS or part < 0 or part >= total or chunk.is_empty() or chunk.size() > ShareServer.CHUNK:
		_wanted.erase(id); _assembling.erase(id); return
	var a: Dictionary = _assembling.get_or_add(id, {"parts": {}, "total": total, "bytes": 0})
	if a.total != total or a.parts.has(part): return
	a.bytes += chunk.size()
	if a.bytes > ItemCodec.MAX_PACKED + 16: _wanted.erase(id); _assembling.erase(id); return
	a.parts[part] = chunk
	if a.parts.size() < total: return
	var all := PackedByteArray()
	for i in total: all.append_array(a.parts[i])
	_assembling.erase(id); _wanted.erase(id)
	ItemBaker.decode_async(all, func(r: Dictionary): _received(id, all, r))

## The item has been checked (its shape built on a worker thread). One that is fine in structure but that this machine could not build
## inside its own limits is taken as the server built it: the server accepted it, and BakeSync fetches the server's mesh.
func _received(id: String, all: PackedByteArray, r: Dictionary) -> void:
	if r.ok and r.id == id:
		_store().cache_item(r)
		ShareHub.instance.bake_sync.verify(id, r.item)
		return
	var s := ItemCodec.decode(all, false)
	if s.ok and s.id == id and ForgeWear.is_forge(s.item.recipe) and Net.is_remote_client():
		ShareHub.instance.bake_sync.verify(id, s.item, func(source: String):
			if source == "":
				notice.emit("An item from the server could not be built here and was ignored."); return
			var again := ItemCodec.decode(all)
			if again.ok and again.id == id: _store().cache_item(again))
		return
	notice.emit("An item from the server was damaged and ignored.")

func _cl_policy(d: Array) -> void:
	if Net.is_server(): policy_changed.emit(); return
	Looks.set_remote(d)
	policy_changed.emit()

func _cl_hidden(d: Array) -> void:
	if d.size() != 2 or not d[0] is PackedByteArray or d[0].size() != 32 or not d[1] is bool: return
	var id := (d[0] as PackedByteArray).hex_encode()
	if d[1]: server_hidden[id] = true
	else: server_hidden.erase(id)
	answered.emit(id, not d[1])
	shelf_changed.emit(-1)

func _head(row: Variant) -> Dictionary:
	if not row is Array or row.size() != 9: return {}
	if not row[0] is PackedByteArray or row[0].size() != 32: return {}
	for i in [1, 2, 3, 4]: if not row[i] is String: return {}
	if not row[5] is int or not row[6] is bool or not row[7] is int or not row[8] is bool: return {}
	if row[4] not in ItemCheck.POINTS: return {}
	return {"id": (row[0] as PackedByteArray).hex_encode(), "name": ItemCheck.safe_text(row[1], 24), "maker_name": ItemCheck.safe_text(row[2], 24),
		"tag": ItemCheck.safe_text(row[3], 4), "point": row[4], "tris": clampi(row[5], 0, ItemCheck.MAX_TRIS), "pinned": row[6],
		"tag_color": Color.from_rgba8((row[7] >> 24) & 255, (row[7] >> 16) & 255, (row[7] >> 8) & 255, 255), "signed": row[8]}

func _cl_shelf(d: Array) -> void:
	if d.size() != 4 or not d[0] is int or not d[1] is int or not d[2] is int or not d[3] is Array: return
	var filter: int = d[2]
	if filter != 0 and filter != 1: return
	var heads: Array = []
	for row in (d[3] as Array).slice(0, ShareServer.PAGE):
		var h := _head(row)
		if not h.is_empty(): heads.append(h)
	shelf[filter] = {"total": clampi(d[0], 0, 100000), "page": clampi(d[1], 0, 10000), "heads": heads}
	shelf_changed.emit(filter)
	need(heads.map(func(h): return h.id))

func _cl_queue(d: Array) -> void:
	queue.clear()
	if d.size() == 1 and d[0] is Array:
		for row in (d[0] as Array).slice(0, 40):
			if not row is Array or row.size() != 8 or not row[0] is PackedByteArray or row[0].size() != 32: continue
			if not row[1] is String or not row[2] is String or not row[3] is int or not row[4] is int or not row[5] is bool or not row[6] is bool or not row[7] is String: continue
			queue.append({"id": (row[0] as PackedByteArray).hex_encode(), "name": ItemCheck.safe_text(row[1], 24), "tag": ItemCheck.safe_text(row[2], 4),
				"count": clampi(row[3], 0, 1000), "mask": clampi(row[4], 0, 255), "hidden": row[5], "blocked": row[6], "wearer": ItemCheck.safe_text(row[7], 16)})
	queue_changed.emit()
	need(queue.map(func(q): return q.id))

func _cl_offer(d: Array) -> void:
	if ItemStore.accept_offers() == "nobody": return
	if d.size() != 5 or not d[0] is PackedByteArray or d[0].size() != 32 or not d[1] is String or not d[2] is String or not d[3] is int or not d[4] is String: return
	if d[4] not in ItemCheck.POINTS: return
	var o := {"id": (d[0] as PackedByteArray).hex_encode(), "from": ItemCheck.safe_text(d[1], 16), "name": ItemCheck.safe_text(d[2], 24), "tris": clampi(d[3], 0, ItemCheck.MAX_TRIS), "point": d[4]}
	if offers.size() >= MAX_OFFERS: offers.pop_front()
	offers.append(o)
	need([o.id])
	offer_received.emit(o)

class_name BakeSync
extends Node
## Equal results across machines (docs/MODELER.md section 13). A made item is baked by the server and by every client that draws it,
## each from the recipe alone. The server's bake is the truth. After a client has built an item it fetched from the server it sends its
## bake hash (ForgeWear.hash_of); the server answers whether it matches. When it does not match, or the client could not build the
## item at all (its time budget ran out), the server sends its own mesh in a compact form (ForgeWear.pack) and the client uses that,
## after the same size, box and triangle checks every item gets. Nothing here is ever sent in the other direction.
signal verified(id: String, source: String)      ## source: "own" (hashes matched), "server" (the server's mesh was taken)
signal failed(id: String, reason: String)
const CHUNK := ShareServer.CHUNK
const MAX_PARTS := 12
const RATE := ShareServer.XFER_RATE
const WAIT_MS := 20000
const MAX_QUEUE := 6            ## meshes waiting to go to one peer; a seventh is answered "not now" and asked for again when the queue has drained
const RETRY_MS := 1500
const MAX_RETRIES := 40
const BUSY := "busy"

var results := {}                       ## id -> "own" | "server": what each item on this client is built from
var counts := {"checked": 0, "same": 0, "differs": 0, "meshes_sent": 0, "meshes_taken": 0}
var _wait := {}                         ## client: id -> {item, done, t}
var _asm := {}                          ## client: id -> {parts, total, bytes}
var _queue := {}                        ## server: peer -> Array of {id, parts, i}
var _budget := {}
var _out := Callable()                 ## tests only (see _reply)

func _ready() -> void:
	Net.on_server(Proto.BAKE_CHECK, _sv_check, [Proto.BYTES, Proto.S, Proto.B], 6.0, true)
	if not Net.is_dedicated():
		Net.on_client(Proto.BAKE_ANSWER, _cl_answer)
		Net.on_client(Proto.BAKE_MESH, _cl_mesh)
	Net.peer_left.connect(func(p: int): _queue.erase(p); _budget.erase(p))
	Game.session_ended.connect(func(_r): _wait.clear(); _asm.clear(); results.clear())

# --- client ------------------------------------------------------------------------------------------------------------------
## Compares this machine's bake of `item` with the server's. `done(source)` is called when it is settled ("own", "server", or "" if it failed).
func verify(id: String, item: Dictionary, done := Callable()) -> void:
	if not Net.is_remote_client() or not ForgeWear.is_forge(item.recipe): _settle(id, "own", done); return
	var own := ItemBaker.cached(item.recipe, {"max_tris": Wardrobe.ITEM_TRIS})
	var h: String = str(own.get("hash", "")) if own.get("ok", false) else ""
	_wait[id] = {"item": item, "done": done, "t": Time.get_ticks_msec(), "h": h, "tries": 0, "retry_at": 0}
	Net.to_server(Proto.BAKE_CHECK, [id.hex_decode(), h, h == ""])

func _cl_answer(d: Array) -> void:
	if d.size() != 4 or not d[0] is PackedByteArray or d[0].size() != 32 or not d[1] is bool or not d[2] is String or not d[3] is bool: return
	var id := (d[0] as PackedByteArray).hex_encode()
	if not _wait.has(id): return
	if d[1]:
		counts.same += 1
		var w: Dictionary = _wait[id]
		_wait.erase(id); _settle(id, "own", w.done)
	elif d[2] == BUSY and not d[3]:
		var wb: Dictionary = _wait[id]
		wb.tries = int(wb.tries) + 1
		wb.t = Time.get_ticks_msec()
		wb.retry_at = Time.get_ticks_msec() + RETRY_MS
		if int(wb.tries) > MAX_RETRIES:
			_wait.erase(id)
			failed.emit(id, "the server stayed too busy to send its mesh")
			if (wb.done as Callable).is_valid(): (wb.done as Callable).call("")
	elif not d[3]:
		var w2: Dictionary = _wait[id]
		_wait.erase(id)
		failed.emit(id, "the server could not give its mesh")
		if (w2.done as Callable).is_valid(): (w2.done as Callable).call("")
	else:
		counts.differs += 1
		_wait[id]["server_hash"] = d[2]
		_take_mesh(id)

func _cl_mesh(d: Array) -> void:
	if d.size() != 4 or not d[0] is PackedByteArray or d[0].size() != 32 or not d[1] is int or not d[2] is int or not d[3] is PackedByteArray: return
	var id := (d[0] as PackedByteArray).hex_encode()
	if not _wait.has(id): return
	var part: int = d[1]
	var total: int = d[2]
	var chunk: PackedByteArray = d[3]
	if total < 1 or total > MAX_PARTS or part < 0 or part >= total or chunk.is_empty() or chunk.size() > CHUNK:
		_wait.erase(id); _asm.erase(id); return
	var a: Dictionary = _asm.get_or_add(id, {"parts": {}, "total": total, "bytes": 0})
	if a.total != total or a.parts.has(part): return
	a.bytes += chunk.size()
	if a.bytes > MAX_PARTS * CHUNK: _wait.erase(id); _asm.erase(id); return
	a.parts[part] = chunk
	if a.parts.size() < total: return
	var all := PackedByteArray()
	for i in total: all.append_array(a.parts[i])
	_asm.erase(id)
	var r := ForgeWear.unpack(all, Wardrobe.ITEM_TRIS)
	if not r.ok:
		var w: Dictionary = _wait[id]
		_wait.erase(id)
		failed.emit(id, str(r.reason))
		if (w.done as Callable).is_valid(): (w.done as Callable).call("")
		return
	_wait[id]["mesh"] = r
	_take_mesh(id)

## The server's mesh and its hash have both arrived (in either order): the mesh replaces this machine's own bake.
func _take_mesh(id: String) -> void:
	var w: Dictionary = _wait.get(id, {})
	if w.is_empty() or not w.has("mesh") or not w.has("server_hash"): return
	_wait.erase(id)
	var r: Dictionary = w.mesh
	r["hash"] = w.server_hash
	ItemBaker.adopt(w.item.recipe, {"max_tris": Wardrobe.ITEM_TRIS}, r)
	counts.meshes_taken += 1
	## What is drawn comes from the catalogue entry made from this machine's own bake: drop it, so the server's mesh is used instead.
	WardrobeCatalog.remove_runtime("w:" + id)
	WardrobeStore.drop_baked(id)
	WardrobeHub.refresh_looks()
	_settle(id, "server", w.done)

func _settle(id: String, source: String, done: Callable) -> void:
	results[id] = source
	verified.emit(id, source)
	if done.is_valid(): done.call(source)

# --- server ------------------------------------------------------------------------------------------------------------------
func _sv_check(peer: int, d: Array) -> void:
	var raw: PackedByteArray = d[0]
	var h: String = d[1]
	if raw.size() != 32 or h.length() > 40: return
	var id := raw.hex_encode()
	var e: Variant = ShareHub.instance.server.items.get(id)
	if e == null or not ShareHub.instance.server.may_have(peer, id): Net.send(peer, Proto.BAKE_ANSWER, [raw, false, "", false]); return
	var item: Dictionary = e.item
	counts.checked += 1
	ItemBaker.request(item.recipe, {"max_tris": Wardrobe.ITEM_TRIS}, func(r: Dictionary): _answer(peer, raw, h, bool(d[2]), r))

## Where the server's answers go: Net.send, or `_out` when a test stands in for the network.
func _reply(peer: int, d: Array) -> void:
	if _out.is_valid(): _out.call(peer, d)
	else: Net.send(peer, Proto.BAKE_ANSWER, d)

func _answer(peer: int, raw: PackedByteArray, h: String, wants: bool, r: Dictionary) -> void:
	if not _out.is_valid() and (not Net.is_server() or not Game.players.has(peer)): return
	if not r.get("ok", false): _reply(peer, [raw, false, "", false]); return
	var same := h != "" and h == str(r.get("hash", ""))
	var pack: PackedByteArray = r.get("pack", PackedByteArray())
	var can := not same and (wants or h != "") and not pack.is_empty() and pack.size() <= MAX_PARTS * CHUNK
	var q: Array = _queue.get(peer, [])
	if can and q.size() >= MAX_QUEUE:
		_reply(peer, [raw, false, BUSY, false])      ## not now: the client asks again once the queue has drained
		counts.busy = int(counts.get("busy", 0)) + 1
		return
	var send := can
	_reply(peer, [raw, same, str(r.get("hash", "")), send])
	if send:
		var parts: Array[PackedByteArray] = []
		var o := 0
		while o < pack.size(): parts.append(pack.slice(o, mini(o + CHUNK, pack.size()))); o += CHUNK
		q = _queue.get_or_add(peer, [])
		q.append({"id": raw, "parts": parts, "i": 0})
		counts.meshes_sent += 1

func _process(dt: float) -> void:
	var now := Time.get_ticks_msec()
	for id: String in _wait.keys():
		var wr: Dictionary = _wait[id]
		if int(wr.retry_at) > 0 and now >= int(wr.retry_at):
			wr.retry_at = 0
			Net.to_server(Proto.BAKE_CHECK, [id.hex_decode(), wr.h, wr.h == ""])
		if int(wr.retry_at) == 0 and now - int(wr.t) > WAIT_MS:
			var w: Dictionary = _wait[id]
			_wait.erase(id); _asm.erase(id)
			failed.emit(id, "the server did not answer")
			if (w.done as Callable).is_valid(): (w.done as Callable).call("")
	if not Net.is_server(): return
	for peer: int in _queue.keys():
		var q: Array = _queue[peer]
		var b: float = minf(float(_budget.get(peer, 0.0)) + RATE * dt, RATE * 0.5)
		while not q.is_empty() and b > 0.0:
			var job: Dictionary = q[0]
			var part: PackedByteArray = job.parts[job.i]
			Net.send(peer, Proto.BAKE_MESH, [job.id, job.i, job.parts.size(), part], Proto.CH_WORLD)
			b -= part.size(); job.i += 1
			if job.i >= job.parts.size(): q.pop_front()
		_budget[peer] = b
		if q.is_empty(): _queue.erase(peer)

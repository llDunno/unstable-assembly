class_name ItemBaker
extends RefCounted
## Everything that bakes a wearable goes through here: the baker installed with Wardrobe.set_baker, a cache of results, and a
## worker-thread queue so that checking a foreign recipe never stalls the game.
##
## The cache key is the SHA-256 of the canonical recipe plus the triangle limit. An item id commits to its recipe, so equal ids always
## share one entry; refusals are cached too, so a hostile recipe is built once and never again. A dedicated server keeps the compact
## mesh (pack) instead of the geometry. At most THREADS recipes are built at a time; the rest wait their turn in order.
const CACHE_MAX := 320
const THREADS := 2
const SLOW_TTL_MS := 20000      ## a refusal for lack of time is remembered this long, for the budget it was made under, and no longer
const HARD_MS := 25000          ## a build that has not come back after this long is given up on; its result is dropped when it finally ends

static var _cache := {}          ## key -> result
static var _order: Array[String] = []
static var _slow := {}           ## key -> {r, budget, t}: refusals for lack of time (the machine's fault, not the recipe's)
static var _by_id := {}          ## item id (hex) -> key
static var _mutex := Mutex.new()
static var _jobs: Array[Dictionary] = []     ## waiting and running: {key, recipe, limits, cbs, task, holder, start}
static var stats := {"built": 0, "hits": 0, "refused": 0, "timeouts": 0}

## Installs the Forge's baker into the wardrobe. Called once at start-up (WardrobeHub); tests call it too.
static func install() -> void:
	Wardrobe.set_baker(Callable(ItemBaker, "bake"))

static func key_of(recipe: Dictionary, limits: Dictionary) -> String:
	return (ItemCodec.canonical(recipe) + "|" + str(int(limits.get("max_tris", Wardrobe.ITEM_TRIS)))).sha256_text()

static func _limits(limits: Dictionary) -> Dictionary:
	var l := limits.duplicate()
	if not l.has("budget"): l["budget"] = "server" if Net.is_server() else "client"
	return l

## A callback whose owner has been freed (a closed window, a client that left) is skipped instead of raising a script error.
static func _call(cb: Callable, arg: Variant = null, has_arg := true) -> void:
	if not cb.is_valid(): return
	if has_arg: cb.call(arg)
	else: cb.call()

## The baker: cached, built on the calling thread when missing. `limits`: max_tris, roles, mesh (build an ArrayMesh), budget.
static func bake(recipe: Dictionary, limits: Dictionary = {}) -> Dictionary:
	var l := _limits(limits)
	var key := key_of(recipe, l)
	var r: Variant = _find(key, str(l.budget))
	if r == null:
		r = _build(recipe, l)
		_put(key, r, str(l.budget))
	return _with_mesh(r, limits)

## The cached result for a recipe, or an empty dictionary when it was never built here.
static func cached(recipe: Dictionary, limits: Dictionary = {}) -> Dictionary:
	var l := _limits(limits)
	var r: Variant = _find(key_of(recipe, l), str(l.budget))
	return {} if r == null else _with_mesh(r, limits)

static func cached_for_id(id: String) -> Dictionary:
	_mutex.lock()
	var key: String = _by_id.get(id, "")
	var r: Variant = _cache.get(key)
	_mutex.unlock()
	return {} if r == null else (r as Dictionary).duplicate()

## Remembers which item id a recipe belongs to (so cached_for_id works and the entry is found by id).
static func note_id(id: String, recipe: Dictionary, limits: Dictionary = {}) -> void:
	_mutex.lock()
	_by_id[id] = key_of(recipe, _limits(limits))
	_mutex.unlock()

static func has(recipe: Dictionary, limits: Dictionary = {}) -> bool:
	var l := _limits(limits)
	return _find(key_of(recipe, l), str(l.budget)) != null

static func clear() -> void:
	_mutex.lock()
	_cache.clear(); _order.clear(); _by_id.clear(); _slow.clear()
	_mutex.unlock()

## Forgets the refusals for lack of time, so the next ask builds again (the server's one retry).
static func forget_slow() -> void:
	_mutex.lock()
	_slow.clear()
	_mutex.unlock()

static func size() -> int: return _cache.size()

static func _find(key: String, budget := "") -> Variant:
	_mutex.lock()
	var r: Variant = _cache.get(key)
	if r == null and _slow.has(key):
		var s: Dictionary = _slow[key]
		if s.budget == budget and Time.get_ticks_msec() - int(s.t) < SLOW_TTL_MS: stats.hits += 1; _mutex.unlock(); return s.r
		_slow.erase(key)
	if r != null:
		stats.hits += 1
		_order.erase(key); _order.append(key)
	_mutex.unlock()
	return r

static func _put(key: String, r: Dictionary, budget := "") -> void:
	if not r.get("ok", false) and r.get("slow", false):
		_mutex.lock()
		_slow[key] = {"r": r, "budget": budget, "t": Time.get_ticks_msec()}
		stats.refused += 1
		_mutex.unlock()
		return
	var keep := r
	if Config.is_dedicated() and r.get("geo") != null:
		keep = r.duplicate()
		keep["geo"] = null
	_mutex.lock()
	_cache[key] = keep
	_slow.erase(key)
	_order.erase(key); _order.append(key)
	while _order.size() > CACHE_MAX:
		var old: String = _order.pop_front()
		_cache.erase(old)
	if r.get("ok", false): stats.built += 1
	else: stats.refused += 1
	_mutex.unlock()

static func _build(recipe: Dictionary, limits: Dictionary) -> Dictionary:
	var lim := limits.duplicate()
	lim["mesh"] = false      ## meshes are made on the main thread, when somebody asks (_with_mesh)
	var r := ForgeWear.bake(recipe, lim)
	if r.get("ok", false) and ForgeWear.is_forge(recipe):
		r["occupancy"] = ForgeWear.occupancy(r.geo)
		r["pack"] = ForgeWear.pack(r)
	return r

static func _with_mesh(r: Dictionary, limits: Dictionary) -> Dictionary:
	if not limits.get("mesh", not Config.is_dedicated()) or not r.get("ok", false) or r.get("mesh") != null or r.get("geo") == null or Config.is_dedicated(): return r
	var out: Dictionary = r.duplicate()
	out["mesh"] = ForgeWear.mesh_of(out, limits.get("roles", []))
	return out

## Replaces what this machine built with the server's mesh (BakeSync, when the hashes differ). `r` is ForgeWear.unpack's result.
static func adopt(recipe: Dictionary, limits: Dictionary, r: Dictionary) -> void:
	var l := _limits(limits)
	r["pack"] = ForgeWear.pack(r)
	r["occupancy"] = ForgeWear.occupancy(r.geo)
	_put(key_of(recipe, l), r)

# --- the worker threads ------------------------------------------------------------------------------------------------------------
## Builds `recipe` on a worker thread unless it is cached; `done` is called on the main thread (from poll) with the result, or at once
## when the answer is already known. The same recipe asked for twice is built once.
static func request(recipe: Dictionary, limits: Dictionary, done: Callable) -> void:
	var l := _limits(limits)
	var key := key_of(recipe, l)
	var r: Variant = _find(key, str(l.budget))
	if r != null:
		_call(done, _with_mesh(r, limits)); return
	for j in _jobs:
		if j.key == key and j.budget == str(l.budget): (j.cbs as Array).append([done, limits]); return
	_jobs.append({"key": key, "budget": str(l.budget), "recipe": recipe, "limits": l, "cbs": [[done, limits]], "task": -1, "holder": {}, "start": 0})
	_pump()

static func busy() -> bool: return not _jobs.is_empty()

static func _pump() -> void:
	var running := 0
	for j in _jobs: if int(j.task) >= 0: running += 1
	for j in _jobs:
		if running >= THREADS: break
		if int(j.task) >= 0: continue
		var holder: Dictionary = j.holder
		var recipe: Dictionary = j.recipe
		var limits: Dictionary = j.limits
		j["task"] = WorkerThreadPool.add_task(func(): holder["r"] = _build(recipe, limits), false, "wearable bake")
		j["start"] = Time.get_ticks_msec()
		running += 1

## Call every frame while busy() (WardrobeHub does): collects finished builds and answers the waiting callbacks.
static func poll() -> void:
	var finished: Array[Dictionary] = []
	var i := 0
	while i < _jobs.size():
		var j := _jobs[i]
		if int(j.task) < 0: i += 1; continue
		var late: bool = Time.get_ticks_msec() - int(j.start) > HARD_MS
		if WorkerThreadPool.is_task_completed(j.task) or late:
			var r: Dictionary
			if WorkerThreadPool.is_task_completed(j.task):
				WorkerThreadPool.wait_for_task_completion(j.task)
				r = j.holder.get("r", ForgeWear._fail("the build did not finish"))
			else:
				stats.timeouts += 1
				r = ForgeWear._fail("building %s after %d seconds and was given up" % [ForgeWear.SLOW_MARK, HARD_MS / 1000])
			_put(j.key, r, str(j.budget))
			_jobs.remove_at(i)
			finished.append({"job": j, "r": r})
		else: i += 1
	_pump()
	for f in finished:
		for cb: Array in f.job.cbs:
			_call(cb[0], _with_mesh(f.r, cb[1]))

## Waits (polling) until nothing is queued. For scripts and tests that have no frame loop of their own.
static func wait_idle(tree: SceneTree, max_ms := 60000) -> void:
	var t0 := Time.get_ticks_msec()
	while busy() and Time.get_ticks_msec() - t0 < max_ms:
		poll()
		await tree.process_frame

# --- checking items that came from outside ---------------------------------------------------------------------------------
## ItemCodec.decode for bytes of a file, a code or a message, with the shape built on a worker thread. `done` gets the same
## dictionary decode() returns, on the main thread. The structure is checked first (cheap), so a hostile item never reaches a thread.
static func decode_async(bytes: PackedByteArray, done: Callable) -> void:
	var s := ItemCodec.decode(bytes, false)
	if not s.ok: _call(done, s); return
	_then_geometry(s.item, func(): _call(done, ItemCodec.decode(bytes)))

## The same for a text code (ItemCodec.from_code).
static func from_code_async(text: String, done: Callable) -> void:
	var s := ItemCodec.from_code(text, false)
	if not s.ok: _call(done, s); return
	_then_geometry(s.item, func(): _call(done, ItemCodec.from_code(text)))

## The same for a parsed item (ItemCodec.from_variant).
static func from_variant_async(v: Variant, done: Callable) -> void:
	var s := ItemCodec.from_variant(v, false)
	if not s.ok: _call(done, s); return
	_then_geometry(s.item, func(): _call(done, ItemCodec.from_variant(v)))

static func _then_geometry(item: Dictionary, then: Callable) -> void:
	if not ForgeWear.is_forge(item.recipe): _call(then, null, false); return    # primitives are built in microseconds: no thread needed
	request(item.recipe, {"max_tris": Wardrobe.ITEM_TRIS}, func(_r: Dictionary): _call(then, null, false))

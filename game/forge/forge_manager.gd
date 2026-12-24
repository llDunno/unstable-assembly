class_name ForgeManager
extends Node
## OWNER M. The Forge: models on benches, live co-editing, baking into custom props.
## Server: authoritative recipes, validation, limits, worker-thread rebuilds and bakes. Client: a mirror of every model (rebuilt
## locally for display), pending edits layered over the server state, the editor UI. A listen host runs both halves in one process
## with separate dictionaries, so no handler needs the "if server return" guard.
signal model_changed(model_id: int)
signal model_removed(model_id: int)
signal result_changed(model_id: int)
signal def_added(def_id: String)
signal opened(model_id: int)
signal note(text: String)

const LOCK_SECONDS := 5.0
const UNDO_MAX := 200
const DRIP_BYTES_PER_SEC := 32768.0
const BENCH_REACH := 9.0

var world: World
var ui: ForgeClientUi

# ---- server state ----
var models := {}           ## id -> model dictionary (see _new_model)
var defs := {}             ## def id -> {def, mesh, ids, recipe}
var enabled := true
var blocked := {}          ## peer -> true
var hidden := {}           ## def id -> true
var _next_model := 1
var _slot := 0
var _jobs: Array = []      ## running worker jobs {task, kind, model, peer, out}
var _queue: Array = []     ## waiting jobs
var _uploads := {}         ## [peer, model, cid] -> chunk assembler entry
var _drip := {}            ## peer -> {q: Array, tokens: float}
var _pending_models: Array = []   ## saved models waiting for their bench to be spawned
var _stats := {"ops": 0, "rebuilds": 0, "bakes": 0, "rejected": 0}

# ---- client state ----
var cmodels := {}          ## id -> {id, bench, owner, name, seq, recipe, helpers, open, pending: Array, locks, errors, result, cache, dirty, rebuilding, cursors}
var cdefs := {}            ## def id -> true
var _cparts := {}
var _cdef_wait := {}
var _cdef_req := {}
var _crebuild_t := 0.0
var my_pending_open := 0   ## bench pid we asked to open

func setup(w: World) -> void:
	world = w
	Registry.clear_custom(); ForgeStore.clear()
	enabled = bool(Config.sv("forge_enabled", true))
	if Net.is_server() or Net.is_dedicated(): _kernel_self_check()
	Net.on_server(ForgeNet.OPEN_REQ, _sv_open, [Proto.I], 4.0)
	Net.on_server(ForgeNet.OP_REQ, _sv_op, [Proto.I, Proto.I, Proto.BYTES], 40.0)
	Net.on_server(ForgeNet.OP_CHUNK, _sv_chunk, [Proto.I, Proto.I, Proto.I, Proto.I, Proto.BYTES], 60.0)
	Net.on_server(ForgeNet.CLOSE_REQ, _sv_close, [Proto.I], 6.0)
	Net.on_server(ForgeNet.BAKE_REQ, _sv_bake, [Proto.I, Proto.S, Proto.B], 1.0)
	Net.on_server(ForgeNet.LOCK_REQ, _sv_lock, [Proto.I, Proto.I, Proto.B], 20.0)
	Net.on_server(ForgeNet.CURSOR_REQ, _sv_cursor, [Proto.I, Proto.V3, Proto.I], 15.0)
	Net.on_server(ForgeNet.UNDO_REQ, _sv_undo, [Proto.I, Proto.B], 10.0)
	Net.on_server(ForgeNet.HOST_REQ, _sv_host, [Proto.S, Proto.S], 4.0)
	Net.on_server(ForgeNet.DEF_REQ, _sv_def_req, [Proto.S], 6.0)
	Net.on_server(ForgeNet.HELPER_REQ, _sv_helper, [Proto.I, Proto.I, Proto.B], 4.0)
	Net.on_client(ForgeNet.STATE, _cl_state)
	Net.on_client(ForgeNet.OP, _cl_op)
	Net.on_client(ForgeNet.RESULT, _cl_result)
	Net.on_client(ForgeNet.LOCKS, _cl_locks)
	Net.on_client(ForgeNet.CURSOR, _cl_cursor)
	Net.on_client(ForgeNet.DEF, _cl_def)
	Net.on_client(ForgeNet.DEF_DATA, _cl_def_data)
	Net.on_client(ForgeNet.DEF_GONE, _cl_def_gone)
	Net.on_client(ForgeNet.NOTE, _cl_note)
	Net.peer_left.connect(player_left)
	w.props.prop_removed.connect(_on_prop_removed)
	w.props.prop_added.connect(_on_prop_added)
	if Net.is_client() and DisplayServer.get_name() != "headless": ui = ForgeClientUi.new(); ui.name = "ForgeUi"; add_child(ui); ui.setup(self)

# =====================================================================================================================
# server: opening, permissions
# =====================================================================================================================
## One boolean at startup: proves the native library loaded and works on this machine (it shows in server logs).
func _kernel_self_check() -> void:
	var t0 := Time.get_ticks_usec()
	var s := ForgeSolid.box(Vector3.ONE, true).unite(ForgeSolid.sphere(0.6, 24))
	var ok := s.is_valid() and s.tri_count() > 12
	if not ok: enabled = false
	print("[forge] kernel %s: boolean in %.1f ms, %d triangles" % ["ok" if ok else "BROKEN, the Forge is switched off", (Time.get_ticks_usec() - t0) / 1000.0, s.tri_count()])

func _cfg_int(key: String, d: int) -> int: return int(Config.sv(key, d))

func is_bench(p: Prop) -> bool: return p != null and str(Registry.prop(p.def_id).get("forge", "")) == "bench"

## server: E pressed on something. True when it was a bench.
func on_use(p: PlayerInfo, hit: Dictionary) -> bool:
	if not Net.is_server() or hit.get("kind", "") != "prop": return false
	var prop := world.props.get_prop(int(hit.get("ref", 0)))
	if not is_bench(prop): return false
	sv_open(p.id, prop.pid)
	return true

func _may_forge(peer: int) -> String:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null: return "no such player"
	if not enabled: return "The Forge is switched off on this server"
	if blocked.has(peer): return "You are not allowed to use the Forge here"
	if world.mode.has_method("can_forge") and not world.mode.can_forge(p): return "The Forge is not available in this game mode"
	return ""

func _new_model(bench: int, owner: int) -> Dictionary:
	var id := _next_model; _next_model += 1
	var m := {"id": id, "bench": bench, "owner": owner, "name": "Model %d" % id, "seq": 0, "recipe": ForgeRecipe.new_recipe(), "helpers": {}, "open": false,
		"locks": {}, "undo": {}, "redo": {}, "cache": {}, "building": false, "dirty": false, "info": {}, "result": null, "watchers": {}}
	models[id] = m
	return m

func model_for_bench(bench: int) -> Dictionary:
	for m: Dictionary in models.values(): if m.bench == bench: return m
	return {}

## server API: open the bench's model for `peer`. Returns the model id or 0 (and tells the player why).
func sv_open(peer: int, bench_pid: int) -> int:
	var why := _may_forge(peer)
	if why != "": _note(peer, why); return 0
	var prop := world.props.get_prop(bench_pid)
	var p: PlayerInfo = Game.players[peer]
	if not is_bench(prop): return 0
	if prop.global_position.distance_to(p.position + Vector3.UP) > float(Config.sv("forge_bench_reach", BENCH_REACH)): _note(peer, "Too far from the bench"); return 0
	var m := model_for_bench(bench_pid)
	if m.is_empty():
		var owned := 0
		var owner := prop.owner_peer if prop.owner_peer != 0 else peer
		for o: Dictionary in models.values(): if o.owner == owner: owned += 1
		if owned >= _cfg_int("forge_models_per_player", 3): _note(peer, "You already have %d benches in use (server limit)" % owned); return 0
		if models.size() >= _cfg_int("forge_max_models", 24): _note(peer, "This server has no free Forge benches"); return 0
		m = _new_model(bench_pid, owner)
	m.watchers[peer] = true
	_send_state(m, peer, true)
	return m.id

func can_edit(m: Dictionary, peer: int) -> bool:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null or blocked.has(peer) or not enabled: return false
	return peer == m.owner or m.helpers.has(peer) or m.open or p.admin or (peer == 1 and not Net.is_dedicated())

func _sv_open(peer: int, d: Array) -> void: sv_open(peer, d[0])

func _sv_close(peer: int, d: Array) -> void:
	var m: Dictionary = models.get(d[0], {})
	if m.is_empty(): return
	m.watchers.erase(peer)
	for fid in m.locks.keys(): if m.locks[fid].peer == peer: m.locks.erase(fid)
	_send_locks(m)

func _on_prop_removed(p: Prop) -> void:
	if not Net.is_server(): return
	for m: Dictionary in models.values():
		if m.bench == p.pid:
			models.erase(m.id)
			Net.broadcast(ForgeNet.STATE, [m.id, 0, 1, PackedByteArray()])
			return

func _on_prop_added(p: Prop) -> void:
	if not Net.is_server() or _pending_models.is_empty() or not is_bench(p): return
	for i in _pending_models.size():
		var e: Dictionary = _pending_models[i]
		if (p.global_position - Vector3(e.pos[0], e.pos[1], e.pos[2])).length() < 0.05:
			var m := _new_model(p.pid, p.owner_peer)
			m.name = e.name; m.recipe = e.recipe; m.open = e.get("open", false)
			_pending_models.remove_at(i)
			_queue_rebuild(m); _broadcast_state(m)
			return

# =====================================================================================================================
# server: edits
# =====================================================================================================================
func _sv_op(peer: int, d: Array) -> void:
	var op: Variant = ForgeNet.unpack(d[2])
	var m: Dictionary = models.get(d[0], {})
	if m.is_empty() or op == null: return
	if op is Dictionary and op.get("o") == "import":
		var ir := sv_import(peer, m.id, op.get("name", ""), op.get("mesh", PackedByteArray()), int(op.get("mat", 2)))
		if not ir.ok: _note(peer, ir.err, m.id)
		return
	var r := sv_apply(peer, m.id, op, d[1])
	if not r.ok: _stats.rejected += 1; _note(peer, r.err, m.id)

func _sv_chunk(peer: int, d: Array) -> void:
	var whole := ForgeNet.add_part(_uploads, [peer, d[0], d[1]], d[2], d[3], d[4], 24)
	if whole.is_empty(): return
	_sv_op(peer, [d[0], d[1], whole])

## server API (also used by tests and by the AI bridge): apply one op as `peer`. Returns {ok, err, id, seq}.
func sv_apply(peer: int, model_id: int, op: Variant, cid := 0) -> Dictionary:
	var m: Dictionary = models.get(model_id, {})
	if m.is_empty(): return {"ok": false, "err": "no such model"}
	if not can_edit(m, peer): return {"ok": false, "err": "You may watch this model but not change it"}
	if not (op is Dictionary): return {"ok": false, "err": "bad op"}
	var lock_err := _lock_conflict(m, peer, op)
	if lock_err != "": return {"ok": false, "err": lock_err}
	var res := ForgeRecipe.apply(m.recipe, op, _cfg_int("forge_max_features", ForgeSchema.MAX_FEATURES))
	if not res.ok: return {"ok": false, "err": res.err}
	_stats.ops += 1
	m.seq += 1
	if not res.inv.is_empty():
		var st: Array = m.undo.get_or_add(peer, [])
		st.append({"inv": res.inv, "id": res.id}); if st.size() > UNDO_MAX: st.pop_front()
		m.redo[peer] = []
	_after_edit(m, peer, op, cid, res)
	return {"ok": true, "err": "", "id": res.id, "seq": m.seq}

func _after_edit(m: Dictionary, peer: int, op: Dictionary, cid: int, res: Dictionary) -> void:
	var wire := op
	if op.o == "add":
		wire = op.duplicate(); wire["f"] = ForgeRecipe.get_feature(m.recipe, res.id); wire["keep_id"] = true
		wire["at"] = ForgeRecipe.index_of(m.recipe, res.id)
	Net.broadcast(ForgeNet.OP, [m.id, m.seq, peer, cid, ForgeNet.pack(wire)])
	_queue_rebuild(m)

func _lock_conflict(m: Dictionary, peer: int, op: Dictionary) -> String:
	var fid := int(op.get("id", 0))
	if fid == 0 or not m.locks.has(fid): return ""
	var l: Dictionary = m.locks[fid]
	if l.until < Time.get_ticks_msec() / 1000.0: m.locks.erase(fid); return ""
	if l.peer == peer: l.until = Time.get_ticks_msec() / 1000.0 + LOCK_SECONDS; return ""
	var pi: PlayerInfo = Game.players.get(l.peer)
	return "%s is moving that feature right now" % (pi.name if pi else "Someone")

func _sv_lock(peer: int, d: Array) -> void:
	var m: Dictionary = models.get(d[0], {})
	if m.is_empty() or not can_edit(m, peer): return
	if d[2]:
		if m.locks.has(d[1]) and m.locks[d[1]].peer != peer and m.locks[d[1]].until > Time.get_ticks_msec() / 1000.0: return
		m.locks[d[1]] = {"peer": peer, "until": Time.get_ticks_msec() / 1000.0 + LOCK_SECONDS}
	elif m.locks.has(d[1]) and m.locks[d[1]].peer == peer: m.locks.erase(d[1])
	_send_locks(m)

func _send_locks(m: Dictionary, only := 0) -> void:
	var out := {}
	for fid: int in m.locks: out[fid] = m.locks[fid].peer
	if only != 0: Net.send(only, ForgeNet.LOCKS, [m.id, ForgeNet.pack(out)])
	else: Net.broadcast(ForgeNet.LOCKS, [m.id, ForgeNet.pack(out)])

func _sv_cursor(peer: int, d: Array) -> void:
	var m: Dictionary = models.get(d[0], {})
	if m.is_empty() or not m.watchers.has(peer): return
	Net.broadcast(ForgeNet.CURSOR, [m.id, peer, d[1], d[2]], Proto.CH_SNAP, peer)

func _sv_undo(peer: int, d: Array) -> void: sv_undo(peer, d[0], d[1])

func sv_undo(peer: int, model_id: int, redo: bool) -> bool:
	var m: Dictionary = models.get(model_id, {})
	if m.is_empty() or not can_edit(m, peer): return false
	var src: Array = m.redo.get_or_add(peer, []) if redo else m.undo.get_or_add(peer, [])
	var dst: Array = m.undo.get_or_add(peer, []) if redo else m.redo.get_or_add(peer, [])
	while not src.is_empty():
		var e: Dictionary = src.pop_back()
		var res := ForgeRecipe.apply(m.recipe, e.inv)
		if not res.ok: continue
		m.seq += 1
		dst.append({"inv": res.inv, "id": res.id})
		_after_edit(m, peer, e.inv, 0, res)
		return true
	_note(peer, "Nothing to %s" % ("redo" if redo else "undo"), model_id)
	return false

func _sv_helper(peer: int, d: Array) -> void:
	var m: Dictionary = models.get(d[0], {})
	if m.is_empty(): return
	var p: PlayerInfo = Game.players.get(peer)
	if p == null or not (peer == m.owner or p.admin): return
	if d[1] == 0: m.open = d[2]
	elif Game.players.has(d[1]) and d[1] != m.owner:
		if d[2]: m.helpers[d[1]] = true
		else: m.helpers.erase(d[1])
	_broadcast_state(m)

# ---- state ---------------------------------------------------------------------------------------------------------
func _state_dict(m: Dictionary, focus: bool) -> Dictionary:
	return {"id": m.id, "bench": m.bench, "owner": m.owner, "name": m.name, "seq": m.seq, "recipe": m.recipe, "helpers": m.helpers.keys(), "open": m.open, "focus": focus,
		"import": bool(Config.sv("allow_model_import", false))}

func _send_state(m: Dictionary, peer: int, focus := false) -> void:
	var b := ForgeNet.pack(_state_dict(m, focus))
	var parts := ForgeNet.split(b)
	for i in parts.size(): Net.send(peer, ForgeNet.STATE, [m.id, i, parts.size(), parts[i]])
	_send_locks(m, peer)
	if m.result != null: Net.send(peer, ForgeNet.RESULT, [m.id, m.seq, ForgeNet.pack(m.info)])

func _broadcast_state(m: Dictionary) -> void:
	for peer in Net.peers(): _send_state(m, peer)
	if not Net.is_dedicated(): _send_state(m, 1)

func _note(peer: int, text: String, model := 0) -> void:
	Net.send(peer, ForgeNet.NOTE, [text, model])

# ---- rebuilds on worker threads ---------------------------------------------------------------------------------------
func _queue_rebuild(m: Dictionary) -> void:
	if m.building: m.dirty = true; return
	m.building = true; m.dirty = false
	_enqueue({"kind": "build", "model": m.id, "recipe": m.recipe.duplicate(true), "seq": m.seq, "cache": m.cache})

func _enqueue(job: Dictionary) -> void:
	_queue.append(job); _pump()

func _pump() -> void:
	while _jobs.size() < _cfg_int("forge_threads", 2) and not _queue.is_empty():
		var job: Dictionary = _queue.pop_front()
		job.out = {}
		var out: Dictionary = job.out
		if job.kind == "build":
			var recipe: Dictionary = job.recipe; var cache: Dictionary = job.cache
			job.task = WorkerThreadPool.add_task(func(): out.res = ForgeEval.build(recipe, {"cache": cache, "per_feature_ms": _cfg_int("forge_feature_ms", ForgeEval.SERVER.per_feature_ms), "total_ms": _cfg_int("forge_rebuild_ms", ForgeEval.SERVER.total_ms)}), false, "forge build")
		else:
			var recipe2: Dictionary = job.recipe; var opts: Dictionary = job.opts
			var imported: Variant = job.get("solid")
			job.task = WorkerThreadPool.add_task(func(): out.bake = ForgeBake.bake_solid(imported, recipe2, ForgeResult.new(), opts) if imported != null else ForgeBake.bake(recipe2, opts), false, "forge bake")
		_jobs.append(job)

func _finish_jobs() -> void:
	for job in _jobs.duplicate():
		if not WorkerThreadPool.is_task_completed(job.task): continue
		WorkerThreadPool.wait_for_task_completion(job.task)
		_jobs.erase(job)
		if job.kind == "build": _build_done(job)
		else: _bake_done(job)
	_pump()

func _build_done(job: Dictionary) -> void:
	var m: Dictionary = models.get(job.model, {})
	if m.is_empty(): return
	m.building = false
	var res: ForgeResult = job.out.res
	m.result = res
	_stats.rebuilds += 1
	m.info = _info_of(res, job.seq)
	Net.broadcast(ForgeNet.RESULT, [m.id, job.seq, ForgeNet.pack(m.info)])
	if m.dirty: _queue_rebuild(m)

func _info_of(res: ForgeResult, seq: int) -> Dictionary:
	var bb := res.solid.bounds() if res.ok() else AABB()
	return {"seq": seq, "errors": res.errors, "hash": res.recipe_hash, "tris": res.tri_count, "size": bb.size, "volume": res.solid.volume() if res.ok() else 0.0,
		"sh": res.solid.content_hash() if res.ok() else 0, "ms": res.total_ms, "timings": res.timings, "truncated": res.truncated}

## server API: wait until no rebuild is running (tests)
func sv_settle(model_id: int, timeout_ms := 20000) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < timeout_ms:
		_finish_jobs()
		var m: Dictionary = models.get(model_id, {})
		if m.is_empty() or (not m.building and _jobs.is_empty() and _queue.is_empty()): return true
		OS.delay_msec(2)
	return false

# =====================================================================================================================
# server: baking and definitions
# =====================================================================================================================
func _sv_bake(peer: int, d: Array) -> void: sv_bake(peer, d[0], d[1], d[2])

func sv_bake(peer: int, model_id: int, def_name: String, spawn: bool) -> bool:
	var m: Dictionary = models.get(model_id, {})
	if m.is_empty() or not can_edit(m, peer): return false
	var why := _may_forge(peer)
	if why != "": _note(peer, why, model_id); return false
	var mine := 0
	for e: Dictionary in defs.values(): if e.def.author == peer or e.def.author_name == _name_of(peer): mine += 1
	if mine >= _cfg_int("forge_defs_per_player", 20) and not (Game.players[peer].admin): _note(peer, "You have made %d objects already (server limit); delete one first" % mine, model_id); return false
	if defs.size() >= _cfg_int("forge_defs_total", 200): _note(peer, "This server is full of forged objects", model_id); return false
	for j in _jobs + _queue: if j.kind == "bake" and j.peer == peer: _note(peer, "Your last bake is still running", model_id); return false
	var nm := def_name.strip_edges().substr(0, 32)
	if nm.is_empty(): nm = m.name
	_enqueue({"kind": "bake", "model": model_id, "peer": peer, "spawn": spawn, "recipe": m.recipe.duplicate(true),
		"opts": {"name": nm, "author": peer, "author_name": _name_of(peer), "max_tris": _cfg_int("forge_max_tris", ForgeBake.MAX_TRIS), "max_dim": float(Config.sv("forge_max_size", ForgeBake.MAX_DIM)),
			"hull_ms": _cfg_int("forge_hull_ms", 4000), "eval": {"per_feature_ms": _cfg_int("forge_feature_ms", ForgeEval.SERVER.per_feature_ms) * 2, "total_ms": _cfg_int("forge_rebuild_ms", ForgeEval.SERVER.total_ms) * 3}}})
	return true

## server API: an imported mesh (packed by ForgeSolid.pack_mesh) becomes a custom prop. Off unless allow_model_import is set.
func sv_import(peer: int, model_id: int, def_name: String, mesh: PackedByteArray, mat: int) -> Dictionary:
	if not bool(Config.sv("allow_model_import", false)): return {"ok": false, "err": "Importing models is switched off on this server"}
	var m: Dictionary = models.get(model_id, {})
	if m.is_empty() or not can_edit(m, peer): return {"ok": false, "err": "You may not import here"}
	var why := _may_forge(peer)
	if why != "": return {"ok": false, "err": why}
	if mesh.size() < 16 or mesh.size() > ForgeNet.MAX_RAW: return {"ok": false, "err": "The model file is too big"}
	var solid := ForgeSolid.from_packed(mesh)
	if not solid.is_valid() or solid.is_empty(): return {"ok": false, "err": "The model is not a closed solid"}
	if solid.tri_count() > ForgeIO.MAX_TRIS: return {"ok": false, "err": "The model has too many triangles"}
	var nm := def_name.strip_edges().substr(0, 32)
	_enqueue({"kind": "bake", "model": model_id, "peer": peer, "spawn": true, "solid": solid, "mat": clampi(mat, 0, ForgeSchema.MATERIALS.size() - 1),
		"recipe": {"mat": clampi(mat, 0, ForgeSchema.MATERIALS.size() - 1), "coll": "auto", "imported": true, "features": []},
		"opts": {"name": nm if nm != "" else "Imported", "author": peer, "author_name": _name_of(peer), "max_tris": _cfg_int("forge_max_tris", ForgeBake.MAX_TRIS), "max_dim": float(Config.sv("forge_max_size", ForgeBake.MAX_DIM)), "hull_ms": _cfg_int("forge_hull_ms", 4000)}})
	return {"ok": true, "err": ""}

func _name_of(peer: int) -> String:
	var p: PlayerInfo = Game.players.get(peer)
	return p.name if p else "?"

func _bake_done(job: Dictionary) -> void:
	var r: Dictionary = job.out.bake
	if not r.ok: _note(job.peer, "Could not make it real: " + r.err, job.model); return
	_stats.bakes += 1
	var def: Dictionary = r.def
	if defs.has(def.id):
		_note(job.peer, "That exact object already exists", job.model)
	else:
		_add_def(def, r.mesh, r.ids, r.recipe)
		_note(job.peer, "\"%s\" is real: %.1f kg, %d hulls" % [def.name, def.mass, def.hulls.size()], job.model)
	if job.spawn: sv_spawn_near_bench(job.peer, job.model, def.id)

func _add_def(def: Dictionary, mesh_z: PackedByteArray, ids: PackedByteArray, recipe: Dictionary) -> void:
	var slot := _slot; _slot += 1
	Registry.register_custom(def, slot)
	if not Net.is_dedicated(): ForgeBake.store(def, mesh_z, ids)
	defs[def.id] = {"def": def, "mesh": mesh_z, "ids": ids, "recipe": recipe}
	Net.broadcast(ForgeNet.DEF, [ForgeNet.pack(def)])
	def_added.emit(def.id)

func sv_spawn_near_bench(peer: int, model_id: int, def_id: String) -> Prop:
	var m: Dictionary = models.get(model_id, {})
	var bench := world.props.get_prop(m.bench) if not m.is_empty() else null
	if bench == null or not Registry.has_prop(def_id): return null
	if world.props.count_for(peer) >= world.mode.max_props(): _note(peer, "You have too many props", model_id); return null
	var size := Registry.prop_size(def_id)
	var pos := bench.global_position + bench.global_transform.basis.z * (Registry.prop_size(bench.def_id).z * 0.5 + size.length() * 0.5 + 0.6) + Vector3.UP * (size.y * 0.5 + 0.1)
	var prop := world.props.spawn(def_id, Transform3D(Basis(), pos), peer)
	if prop != null: world.props.push_undo(peer, {"k": "spawn", "ids": [prop.pid]})
	return prop

func _sv_def_req(peer: int, d: Array) -> void:
	var e: Dictionary = defs.get(d[0], {})
	if e.is_empty(): return
	var dq: Dictionary = _drip.get_or_add(peer, {"q": [], "tokens": DRIP_BYTES_PER_SEC})
	for item: Array in dq.q: if item[0] == d[0]: return
	var parts := ForgeNet.split(var_to_bytes({"z": e.mesh, "ids": e.ids}))
	for i in parts.size(): dq.q.append([d[0], i, parts.size(), parts[i]])

func _drip_tick(dt: float) -> void:
	for peer: int in _drip.keys():
		var dq: Dictionary = _drip[peer]
		dq.tokens = minf(dq.tokens + DRIP_BYTES_PER_SEC * dt, DRIP_BYTES_PER_SEC)
		while not dq.q.is_empty() and dq.tokens >= dq.q[0][3].size():
			var it: Array = dq.q.pop_front()
			dq.tokens -= it[3].size()
			Net.send(peer, ForgeNet.DEF_DATA, [it[0], it[1], it[2], it[3]])
		if dq.q.is_empty() and dq.tokens >= DRIP_BYTES_PER_SEC: _drip.erase(peer)

func sync_to(peer: int) -> void:
	if not Net.is_server(): return
	for e: Dictionary in defs.values(): Net.send(peer, ForgeNet.DEF, [ForgeNet.pack(e.def)])
	for m: Dictionary in models.values(): _send_state(m, peer)

func player_left(peer: int) -> void:
	for m: Dictionary in models.values():
		m.watchers.erase(peer); m.helpers.erase(peer)
		for fid in m.locks.keys(): if m.locks[fid].peer == peer: m.locks.erase(fid)
	_drip.erase(peer)

# ---- host tools --------------------------------------------------------------------------------------------------------
func _sv_host(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null or not (p.admin or (peer == 1 and not Net.is_dedicated())): _note(peer, "Only the host can do that"); return
	sv_host(d[0], d[1])

## server API. cmd: off | on | hide <def> | show <def> | delete <def> | block <peer> | unblock <peer> | close <model>
func sv_host(cmd: String, arg: String) -> String:
	match cmd:
		"off": enabled = false; Net.broadcast(ForgeNet.NOTE, ["The Forge was switched off by the host", 0]); return "off"
		"on": enabled = true; return "on"
		"hide", "show":
			if not defs.has(arg): return "no such object"
			if cmd == "hide": hidden[arg] = true
			else: hidden.erase(arg)
			defs[arg].def["hidden"] = cmd == "hide"
			Net.broadcast(ForgeNet.DEF, [ForgeNet.pack(defs[arg].def)])
			return "hidden" if cmd == "hide" else "shown"
		"delete":
			if not defs.has(arg): return "no such object"
			for pid in world.props.props.keys(): if world.props.props[pid].def_id == arg: world.props.remove(pid)
			defs.erase(arg); hidden.erase(arg)
			Net.broadcast(ForgeNet.DEF_GONE, [arg]); Registry.remove_custom(arg)
			return "deleted"
		"block": blocked[int(arg)] = true; return "blocked"
		"unblock": blocked.erase(int(arg)); return "unblocked"
		"close":
			var m: Dictionary = models.get(int(arg), {})
			if m.is_empty(): return "no such model"
			models.erase(m.id); Net.broadcast(ForgeNet.STATE, [m.id, 0, 1, PackedByteArray()]); return "closed"
	return "unknown command"

# ---- persistence ----------------------------------------------------------------------------------------------------------
func save_data() -> Array:
	var out := []
	if not Net.is_server(): return out
	var used := {}
	for p: Prop in world.props.props.values(): used[p.def_id] = true
	for id: String in defs:
		var e: Dictionary = defs[id]
		out.append({"t": "forge_def", "def": e.def, "mesh": e.mesh, "ids": e.ids, "recipe": e.recipe})
	for m: Dictionary in models.values():
		var bench := world.props.get_prop(m.bench)
		if bench == null or m.recipe.features.is_empty(): continue
		var o := bench.global_position
		out.append({"t": "forge_model", "pos": [o.x, o.y, o.z], "name": m.name, "recipe": m.recipe, "open": m.open})
	return out

func load_data(d: Array) -> void:
	if not Net.is_server(): return
	for v: Variant in d:
		if not (v is Dictionary): continue   # a hostile or damaged file may hold anything
		var e: Dictionary = v
		match e.get("t", ""):
			"forge_def":
				if defs.has(e.def.id) or defs.size() >= _cfg_int("forge_defs_total", 200): continue
				_add_def(e.def, e.mesh, e.ids, e.get("recipe", {}))
			"forge_model":
				var rc := ForgeSchema.sanitize_recipe(e.get("recipe"))
				if not rc.is_empty(): rc["nid"] = 1 + (rc.features.map(func(f): return int(f.id)).max() if not rc.features.is_empty() else 0); _pending_models.append({"pos": e.pos, "name": str(e.get("name", "Model")), "recipe": rc, "open": e.get("open", false)})

func _process(dt: float) -> void:
	if Net.is_server():
		_finish_jobs()
		_drip_tick(dt)
		var now := Time.get_ticks_msec()
		for k in _uploads.keys(): if now - _uploads[k].t > 15000: _uploads.erase(k)
		for m: Dictionary in models.values():
			var changed := false
			for fid in m.locks.keys(): if m.locks[fid].until < now / 1000.0: m.locks.erase(fid); changed = true
			if changed: _send_locks(m)
	if Net.is_client(): _client_process(dt)

func stats() -> Dictionary: return _stats.duplicate()

# =====================================================================================================================
# client
# =====================================================================================================================
func request_open(bench_pid: int) -> void: Net.to_server(ForgeNet.OPEN_REQ, [bench_pid])

func _cl_state(d: Array) -> void:
	var mid: int = d[0]
	if d[3].is_empty() and d[2] == 1:
		cmodels.erase(mid); model_removed.emit(mid); return
	var whole := ForgeNet.add_part(_cparts, ["s", mid], d[1], d[2], d[3])
	if whole.is_empty(): return
	var s: Variant = ForgeNet.unpack(whole)
	if not (s is Dictionary): return
	var cm: Dictionary = cmodels.get(mid, {})
	if cm.is_empty():
		cm = {"id": mid, "pending": [], "locks": {}, "errors": {}, "info": {}, "result": null, "cache": {}, "dirty": true, "rebuilding": false, "cursors": {}, "next_cid": 1, "view_seq": -1}
		cmodels[mid] = cm
	cm.bench = s.bench; cm["import"] = s.get("import", false); cm.owner = s.owner; cm.name = s.name; cm.seq = s.seq; cm.recipe = s.recipe; cm.helpers = s.helpers; cm.open = s.open
	cm.pending.clear(); cm.dirty = true
	model_changed.emit(mid)
	if s.focus: opened.emit(mid)

func _cl_op(d: Array) -> void:
	var cm: Dictionary = cmodels.get(d[0], {})
	if cm.is_empty(): return
	var op: Variant = ForgeNet.unpack(d[4])
	if not (op is Dictionary): return
	if d[1] != cm.seq + 1:
		Net.to_server(ForgeNet.OPEN_REQ, [cm.bench]); return    # missed an edit: ask for the full state again
	ForgeRecipe.apply(cm.recipe, op, 1000)
	if op.o == "add" and op.get("keep_id", false): cm.recipe.nid = maxi(int(cm.recipe.nid), int(op.f.id) + 1)
	cm.seq = d[1]
	for i in cm.pending.size(): if cm.pending[i].cid == d[3] and d[2] == Net.my_id(): cm.pending.remove_at(i); break
	cm.dirty = true
	model_changed.emit(d[0])

func _cl_result(d: Array) -> void:
	var cm: Dictionary = cmodels.get(d[0], {})
	var info: Variant = ForgeNet.unpack(d[2])
	if cm.is_empty() or not (info is Dictionary): return
	cm.info = info; cm.errors = info.errors
	result_changed.emit(d[0])

func _cl_locks(d: Array) -> void:
	var cm: Dictionary = cmodels.get(d[0], {})
	var l: Variant = ForgeNet.unpack(d[1])
	if cm.is_empty() or not (l is Dictionary): return
	cm.locks = l
	model_changed.emit(d[0])

func _cl_cursor(d: Array) -> void:
	var cm: Dictionary = cmodels.get(d[0], {})
	if cm.is_empty(): return
	cm.cursors[d[1]] = {"pos": d[2], "sel": d[3], "t": Time.get_ticks_msec()}

func _cl_note(d: Array) -> void:
	note.emit(d[0])

func _cl_def(d: Array) -> void:
	var def: Variant = ForgeNet.unpack(d[0])
	if not (def is Dictionary) or not def.has("id") or not def.has("slot"): return
	Registry.register_custom(def, int(def.slot))
	cdefs[def.id] = true
	if def.get("hidden", false): ForgeStore.hidden[def.id] = true
	else: ForgeStore.hidden.erase(def.id)
	for v: Variant in ForgeStore.visuals.get(def.id, []): if is_instance_valid(v): v.call("refresh")
	if not ForgeStore.has_bake(def.id) and not _cdef_req.has(def.id) and not Net.is_dedicated():
		_cdef_req[def.id] = true
		Net.to_server(ForgeNet.DEF_REQ, [def.id])
	def_added.emit(def.id)

func _cl_def_data(d: Array) -> void:
	var whole := ForgeNet.add_part(_cdef_wait, d[0], d[1], d[2], d[3], 200)
	if whole.is_empty(): return
	var v: Variant = bytes_to_var(whole)
	if not (v is Dictionary) or not Registry.props.has(d[0]): return
	ForgeBake.store(Registry.props[d[0]], v.z, v.ids)
	_cdef_req.erase(d[0])

func _cl_def_gone(d: Array) -> void:
	cdefs.erase(d[0]); ForgeStore.bakes.erase(d[0]); ForgeStore.hidden.erase(d[0]); _cdef_req.erase(d[0])
	if not Net.is_server(): Registry.remove_custom(d[0])
	def_added.emit(d[0])

## client: the recipe as the player sees it: the server's state with their pending edits applied on top
func view_recipe(model_id: int) -> Dictionary:
	var cm: Dictionary = cmodels.get(model_id, {})
	if cm.is_empty(): return {}
	if cm.pending.is_empty(): return cm.recipe
	var r: Dictionary = cm.recipe.duplicate(true)
	for p in cm.pending: ForgeRecipe.apply(r, p.op, 1000)
	return r

## client API: send an edit. Returns the client id.
func send_op(model_id: int, op: Dictionary) -> int:
	var cm: Dictionary = cmodels.get(model_id, {})
	if cm.is_empty(): return 0
	var cid: int = cm.next_cid; cm.next_cid += 1
	cm.pending.append({"cid": cid, "op": op})
	if cm.pending.size() > 64: cm.pending.pop_front()
	cm.dirty = true
	var b := ForgeNet.pack(op)
	if b.is_empty(): return 0
	if b.size() <= 4000: Net.to_server(ForgeNet.OP_REQ, [model_id, cid, b])
	else:
		var parts := ForgeNet.split(b)
		for i in parts.size(): Net.to_server(ForgeNet.OP_CHUNK, [model_id, cid, i, parts.size(), parts[i]])
	model_changed.emit(model_id)
	return cid

## client API: send something that is not a recipe edit (an import). No pending entry, no echo expected.
func send_raw(model_id: int, op: Dictionary) -> bool:
	var b := ForgeNet.pack(op)
	if b.is_empty(): return false
	var cid := 1000000 + Time.get_ticks_msec() % 100000
	var parts := ForgeNet.split(b)
	if parts.size() > 24: return false
	for i in parts.size(): Net.to_server(ForgeNet.OP_CHUNK, [model_id, cid, i, parts.size(), parts[i]])
	return true

func _client_process(_dt: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	for mid: int in cmodels:
		var cm: Dictionary = cmodels[mid]
		if cm.dirty and not cm.rebuilding and now - cm.get("t_build", 0.0) >= 0.2:
			_start_client_build(cm)
		elif cm.rebuilding:
			if WorkerThreadPool.is_task_completed(cm.task):
				WorkerThreadPool.wait_for_task_completion(cm.task)
				cm.rebuilding = false
				cm.result = cm.job.res
				cm.view_seq = cm.job_seq
				result_changed.emit(mid)

func _start_client_build(cm: Dictionary) -> void:
	cm.dirty = false; cm.rebuilding = true; cm.t_build = Time.get_ticks_msec() / 1000.0
	var upto: int = cm.get("upto", -1)
	var recipe := view_recipe(cm.id).duplicate(true)
	var cache: Dictionary = cm.cache
	var job := {}
	cm.job = job; cm.job_seq = cm.seq
	cm.task = WorkerThreadPool.add_task(func(): job.res = ForgeEval.build(recipe, {"cache": cache, "upto": upto, "per_feature_ms": ForgeEval.CLIENT.per_feature_ms, "total_ms": ForgeEval.CLIENT.total_ms}), false, "forge view")

## client: wait until the local rebuild caught up (tests)
func cl_settle(model_id: int, timeout_ms := 20000) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < timeout_ms:
		_client_process(0.0)
		var cm: Dictionary = cmodels.get(model_id, {})
		if not cm.is_empty() and not cm.dirty and not cm.rebuilding and cm.result != null and cm.view_seq == cm.seq and cm.pending.is_empty(): return true
		OS.delay_msec(2)
	return false

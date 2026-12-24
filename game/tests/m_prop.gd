extends Node
## M1/M3 server side in one process (listen host): bench, edits, limits, bake, baked props behave like any other prop.
## ./gd run -- --host --port=26210 --no-ui --no-save --map=void --test=res://tests/m_prop.gd
const T := preload("res://tests/b_util.gd")
var w: World
var fg: ForgeManager

func ok(c: bool, m: String) -> void: print("[m] ", "ok   " if c else "FAIL ", m); T.fails += 0 if c else 1

func _ready() -> void:
	get_tree().create_timer(100.0).timeout.connect(func(): ok(false, "timeout"); get_tree().quit(1))
	await get_tree().process_frame
	w = Game.world; fg = w.forge
	T.add_floor(w)
	var me := T.player(1, Vector3(0, 0, 0)); me.admin = true
	await _run()
	print("[m] m_prop RESULT ", "PASS" if T.fails == 0 else "FAIL (%d)" % T.fails)
	get_tree().quit(0 if T.fails == 0 else 1)

func op(model: int, o: Dictionary, peer := 1) -> Dictionary:
	return fg.sv_apply(peer, model, o)

func _run() -> void:
	ok(ClassDB.class_exists("ForgeSolid"), "extension is loaded in the running game")
	var bench := w.props.spawn("forge_bench", Transform3D(Basis(), Vector3(0, 0.45, -1.5)), 1)
	ok(bench != null and fg.is_bench(bench), "bench spawns as a prop with a forge key")
	ok(w.forge.on_use(Game.players[1], {"kind": "prop", "ref": bench.pid}), "E on the bench is handled by the forge")
	ok(not w.forge.on_use(Game.players[1], {"kind": "block", "ref": 0}), "E on anything else is not")
	var m: Dictionary = fg.model_for_bench(bench.pid)
	ok(not m.is_empty() and m.owner == 1, "model created for the bench, owned by the player")
	var mid: int = m.id
	# edits
	var a := op(mid, {"o": "add", "f": ForgeSchema.default_feature("box")})
	ok(a.ok and a.seq == 1, "add box accepted")
	var b := op(mid, {"o": "add", "f": ForgeSchema.default_feature("cylinder")})
	op(mid, {"o": "set", "id": b.id, "p": {"size": [0.2, 1.0, 0.2], "op": "cut"}})
	ok(fg.sv_settle(mid), "rebuild finished")
	ok(m.result != null and m.result.ok() and m.result.errors.is_empty(), "server rebuilt the model: %s" % m.result.summary())
	var info: Dictionary = m.info
	ok(info.tris > 0 and info.sh != 0 and info.hash != "", "result info carries triangle count and hashes")
	# permissions and locks
	var other := PlayerInfo.new(); other.id = 77; other.name = "Visitor"; other.position = Vector3(0, 0, 0); Game.players[77] = other
	ok(not op(mid, {"o": "set", "id": a.id, "p": {"size": [1, 1, 1]}}, 77).ok, "a watcher cannot edit")
	fg._sv_helper(1, [mid, 77, true])
	ok(op(mid, {"o": "set", "id": a.id, "p": {"size": [0.6, 0.6, 0.6]}}, 77).ok, "an invited helper can edit")
	fg._sv_lock(1, [mid, a.id, true])
	var lk := op(mid, {"o": "set", "id": a.id, "p": {"size": [0.7, 0.7, 0.7]}}, 77)
	ok(not lk.ok and "moving" in lk.err, "a locked feature refuses other editors: %s" % lk.err)
	ok(op(mid, {"o": "set", "id": a.id, "p": {"size": [0.8, 0.8, 0.8]}}, 1).ok, "the lock holder can still edit")
	fg._sv_lock(1, [mid, a.id, false])
	ok(op(mid, {"o": "set", "id": a.id, "p": {"size": [0.5, 0.5, 0.5]}}, 77).ok, "after unlock the other editor can edit")
	Game.players.erase(77)
	# undo per player
	var before: Array = m.recipe.features[0].p.size.duplicate()
	op(mid, {"o": "set", "id": a.id, "p": {"size": [0.9, 0.9, 0.9]}})
	ok(fg.sv_undo(1, mid, false) and m.recipe.features[0].p.size == before, "undo restores the previous size")
	ok(fg.sv_undo(1, mid, true) and m.recipe.features[0].p.size == [0.9, 0.9, 0.9], "redo applies it again")
	# limits
	Config.args["forge_max_features"] = "4"
	for i in 5: op(mid, {"o": "add", "f": ForgeSchema.default_feature("sphere")})
	ok(m.recipe.features.size() == 4, "feature limit enforced (%d)" % m.recipe.features.size())
	Config.args.erase("forge_max_features")
	var hundred := []
	for i in 100: hundred.append({"type": "box", "p": {}})
	ok(not op(mid, {"o": "replace", "r": {"features": hundred}}).ok, "a recipe with 100 features is refused")
	fg.sv_settle(mid)
	# bake
	for i in range(m.recipe.features.size() - 1, 1, -1): op(mid, {"o": "del", "id": m.recipe.features[i].id})
	ok(fg.sv_bake(1, mid, "Block with hole", true), "bake accepted")
	var t0 := Time.get_ticks_msec()
	while fg.defs.is_empty() and Time.get_ticks_msec() - t0 < 15000:
		fg._finish_jobs(); await get_tree().process_frame
	ok(fg.defs.size() == 1, "the definition exists after the bake")
	var did: String = fg.defs.keys()[0]
	var def: Dictionary = Registry.prop(did)
	ok(def.get("forge", false) and not Registry.prop_ids.has(did), "custom definition lives in the world, not in the catalogue")
	ok(Registry.id_at(Registry.net_index(did)) == did, "network index round-trips for custom props")
	ok(Registry.id_at(Registry.net_index("proto_box_a")) == "proto_box_a", "catalogue indices unchanged")
	var forged: Array = []
	for p: Prop in w.props.props.values(): if p.def_id == did: forged.append(p)
	ok(forged.size() == 1, "the baked prop was spawned next to the bench")
	var fp: Prop = forged[0]
	ok(absf(fp.mass - def.mass) < 0.01 and fp.get_child_count() >= 1, "the prop has the baked mass %.1f kg and %d children" % [fp.mass, fp.get_child_count()])
	var shapes := 0
	for c in fp.get_children(): if c is CollisionShape3D: shapes += 1
	ok(shapes == def.hulls.size() and shapes >= 1, "collision shapes = hulls (%d)" % shapes)
	var more: Prop = fg.sv_spawn_near_bench(1, mid, did)
	ok(more != null, "a second copy spawns")
	# weld, physgun, undo, frozen like any prop
	await get_tree().create_timer(0.5).timeout
	var cid := w.constraints.add("weld", fp.pid, more.pid, {}, 1)
	ok(cid > 0 and w.constraints.has(cid), "forged props can be welded")
	w.props.set_user_frozen(fp, true)
	ok(fp.user_frozen, "forged props can be frozen")
	Net.to_server(PropNet.TOOL_REQ, ["physgun", "primary", more.pid, more.global_position, Vector3.UP, 1.0])
	ok(more.held_by == 1, "the physgun can grab a forged prop")
	Net.to_server(PropNet.TOOL_REQ, ["physgun", "release", 0, Vector3.ZERO, Vector3.UP, 1.0])
	w.props.request_undo()
	ok(w.props.get_prop(more.pid) == null, "undo removes the last spawned forged prop")
	# save and load
	var saved := w.props.save_data()
	ok(saved.any(func(e): return e.get("t", "") == "forge_def") and saved.any(func(e): return e.get("t", "") == "forge_model"), "world save has the definition once and the bench model")
	var json_size := var_to_bytes(saved).size()
	for p: Prop in w.props.props.values(): w.props.remove(p.pid)
	fg.defs.clear(); Registry.clear_custom(); fg.models.clear()
	ok(not Registry.has_prop(did), "(definitions cleared)")
	w.props.load_data(saved)
	ok(Registry.has_prop(did) and fg.defs.has(did), "load restores the definition")
	var back := 0
	for p: Prop in w.props.props.values(): if p.def_id == did: back += 1
	ok(back >= 1, "forged props are back after load (%d)" % back)
	ok(not fg.model_for_bench(_bench_pid()).is_empty(), "the bench model is back on its bench")
	print("[m] world save is %d KB" % (json_size / 1024))
	# host tools
	ok(fg.sv_host("block", "5") == "blocked" and fg.blocked.has(5), "host can block a player")
	fg.sv_host("unblock", "5")
	ok(fg.sv_host("hide", did) == "hidden" and ForgeStore.hidden.has(did) or fg.hidden.has(did), "host can hide an object")
	fg.sv_host("off", ""); fg.sv_host("on", "")
	ok(fg.sv_host("delete", did) == "deleted" and not Registry.has_prop(did), "host can delete an object everywhere")
	var gone := 0
	for p: Prop in w.props.props.values(): if p.def_id == did: gone += 1
	ok(gone == 0, "deleting an object removes its props")

func _bench_pid() -> int:
	for p: Prop in w.props.props.values(): if fg.is_bench(p): return p.pid
	return 0

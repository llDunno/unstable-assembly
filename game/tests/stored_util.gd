extends RefCounted
## Stored builds (docs/POLISH_PLAN.md section 5.2, wave 0): files made once by the game of their day and kept under tests/stored/.
## load_entry() opens one the way the game does, makes the thing (pastes the blueprint, loads the world, builds the outfit, bakes the model)
## and says what it holds: counts and a content hash. stored_make.gd records those numbers in manifest.json; stored_check.gd compares them
## in every later version. The hashes are over content (block names, prop names and places, the canonical text), never over ids that a
## new catalog may renumber, so only a real change of meaning moves them.
static var dir := "res://tests/stored/"

static func fail(why: String) -> Dictionary: return {"ok": false, "err": why, "counts": {}, "hash": "", "spawn": {}}

static func hash_text(v: Variant) -> String: return ItemCodec.canonical(v).sha256_text()

static func hash_bytes(b: PackedByteArray) -> String: return ItemCodec.sha256(b).hex_encode()

static func version_text() -> String:
	return "%s proto %d" % [ProjectSettings.get_setting("application/config/version", "?"), Proto.VERSION]

## spawn: also make it in world `w` (a listen host on flatgrass); counts and hash are the same either way.
static func load_entry(e: Dictionary, w: World, spawn := true) -> Dictionary:
	var path: String = dir + str(e.file)
	if not FileAccess.file_exists(path): return fail("the file is missing")
	match str(e.kind):
		"blueprint": return _blueprint(path, w, spawn)
		"cartridge": return _cartridge(path, w, spawn)
		"world": return _world(e, w, spawn)
		"outfit": return _outfit(path, spawn)
		"item": return _item(path, w, spawn)
		"forge": return _forge(path, w, spawn)
		"chip": return _chip(path, w, spawn)
		"replay": return _replay(path)
	return fail("unknown kind %s" % e.kind)

## Props, joints, wires and blocks that a test left in the world are taken out again.
static func clear_world(w: World) -> void:
	for pid: int in w.props.props.keys(): w.props.remove(pid)

static func leftovers(w: World) -> int: return w.props.props.size() + w.constraints.cons.size() + w.logic.wires.size()

# --- blueprints and cartridges -------------------------------------------------------------------------
static func bp_counts(bp: Dictionary) -> Dictionary:
	var chips := 0; var gadgets := 0; var compiled := 0
	for e: Dictionary in bp.props:
		if not e.has("l"): continue
		if (e.l as Dictionary).has("code"):
			chips += 1
			var vm := BLVm.new()
			if vm.load_source(str(e.l.code)) == "": compiled += 1
			vm.dispose()
		else: gadgets += 1
	return {"props": (bp.props as Array).size(), "cons": (bp.cons as Array).size(), "wires": (bp.wires as Array).size(), "chips": chips,
		"chips_compile": compiled, "gadgets": gadgets, "blocks": int(bp.box.n) if bp.has("box") else 0}

static func _blueprint(path: String, w: World, spawn: bool) -> Dictionary:
	var bytes := FileAccess.get_file_as_bytes(path)
	if path.ends_with(".txt"): bytes = Blueprint.from_code(bytes.get_string_from_utf8())
	var r := Blueprint.parse(bytes)
	if not r.ok: return fail(str(r.error))
	var bp: Dictionary = r.bp
	var out := {"ok": true, "err": "", "counts": bp_counts(bp), "hash": hash_text(bp), "spawn": {}}
	if spawn and not bool(bp.abs): out.spawn = paste_bp(w, bp, Vector3(64.5, float(w.voxels.height_at(64, 64)), 64.5))
	return out

## Pastes frozen at `origin`, describes what stands there, then takes everything away again.
static func paste_bp(w: World, bp: Dictionary, origin: Vector3) -> Dictionary:
	var res := Blueprint.paste(w, bp, 0, origin, 0.0, true, false)
	if not res.ok: return {"error": str(res.text)}
	var lines: Array[String] = []
	var off := Vector3.ZERO if bool(bp.abs) else origin
	for pid: int in res.pids:
		var p := w.props.get_prop(pid)
		if p == null: lines.append("gone"); continue
		var o := p.global_position - off
		lines.append("%s|%.2f|%.2f|%.2f" % [p.def_id, o.x, o.y, o.z])
	lines.sort()
	var cells: Array = res.cells
	var cell_lines: Array[String] = []
	for c: Array in cells: cell_lines.append("%s|%s" % [str(c[0]), Registry.block(c[1]).key])
	cell_lines.sort()
	var out := {"props": (res.pids as Array).size(), "cons": (res.cids as Array).size(), "wires": int(res.wires), "blocks": int(res.blocks),
		"chips_held": (res.chips as Array).size(), "hash": ("\n".join(lines) + "#" + "\n".join(cell_lines)).sha256_text()}
	clear_world(w)
	for c: Array in cells: w.voxels.set_block(c[0], 0, 0)
	out["leftover"] = leftovers(w)
	return out

static func _cartridge(path: String, w: World, spawn: bool) -> Dictionary:
	var r := Cartridge.parse(FileAccess.get_file_as_bytes(path), path.get_file().get_basename())
	if not r.ok: return fail(str(r.error))
	var c: Cartridge = r.cart
	var counts := bp_counts(c.bp)
	counts.merge({"min": c.min_players, "max": c.max_players, "seconds": int(c.seconds), "loadout": c.loadout.size()})
	var out := {"ok": true, "err": "", "counts": counts, "hash": hash_text({"title": c.title, "map": c.map, "teams": c.teams, "build": c.build, "pvp": c.pvp,
		"loadout": c.loadout, "bp": c.bp}), "spawn": {}}
	if spawn: out.spawn = paste_bp(w, c.bp, Vector3.ZERO)   # absolute: its own places; a cartridge may rebuild the ground, so these run last
	return out

# --- worlds -------------------------------------------------------------------------------------------------
## Block names run by run, per chunk: the same world gives the same text however the catalog numbers its blocks.
static func block_hash(r: Dictionary) -> Array:
	var h := HashingContext.new(); h.start(HashingContext.HASH_SHA256)
	var solid := 0; var used := 0
	for i in (r.chunks as Array).size():
		var data: PackedByteArray = r.chunks[i]
		if data.is_empty(): continue
		var pal: PackedInt32Array = r.pals[i]
		var runs: Array[String] = []
		var last := -1; var n := 0
		for b in data:
			var id: int = pal[b] if not pal.is_empty() else b
			if id != 0: solid += 1
			if id == last: n += 1; continue
			if n > 0: runs.append("%s*%d" % [Registry.block(last).key, n])
			last = id; n = 1
		runs.append("%s*%d" % [Registry.block(last).key, n])
		h.update(("%d:%s;" % [i, ",".join(runs)]).to_utf8_buffer())
		used += 1
	return [h.finish().hex_encode(), solid, used]

static func props_lines(list: Array) -> Array[String]:
	var lines: Array[String] = []
	for e: Variant in list:
		if e is Dictionary and e.get("t", "") == "prop":
			var x: Array = e.x
			lines.append("%s|%.2f|%.2f|%.2f|%d|%d" % [e.def, x[0], x[1], x[2], 1 if e.get("frozen", false) else 0, int(e.get("tint", 0))])
	lines.sort()
	return lines

static func _world(e: Dictionary, w: World, spawn: bool) -> Dictionary:
	var path: String = dir + str(e.file)
	var sz: Array = e.size
	var size := Vector3i(int(sz[0]), int(sz[1]), int(sz[2]))
	var r := VoxelCodec.read_file(path, size)
	if r.has("error"): return fail("blocks: %s" % error_string(int(r.error)))
	var f := FileAccess.open(path, FileAccess.READ); f.get_buffer(4)
	var fmt := f.get_16(); f.close()
	var bh := block_hash(r)
	var counts := {"format": fmt, "solid": bh[1], "chunks_used": bh[2]}
	var out := {"ok": true, "err": "", "counts": counts, "hash": str(bh[0]), "spawn": {}}
	var base: String = (dir + str(e.file)).get_basename()
	var list: Array = []
	if e.has("props"):
		var v: Variant = bytes_to_var(FileAccess.get_file_as_bytes(dir + str(e.props)))
		if not v is Array: return fail("props: not a list")
		list = v
		var kinds := {}
		for x: Variant in list: if x is Dictionary: kinds[x.get("t", "?")] = int(kinds.get(x.get("t", "?"), 0)) + 1
		counts["entries"] = kinds
		var pl := props_lines(list)
		counts["props"] = pl.size()
		counts["props_hash"] = "\n".join(pl).sha256_text()
	if not spawn: return out
	clear_world(w)
	var err := w.voxels.load_from(path)
	if err != OK: return fail("the world does not load into a world of its size: %s" % error_string(err))
	var sp := {"solid": 0}
	if e.has("props"):
		Game.services.apply_props_file(base)   # no .sig next to it: a world from elsewhere, so its chips wait for approval
		sp = {"props": w.props.props.size(), "cons": w.constraints.cons.size(), "wires": w.logic.wires.size(), "chips_held": w.logic.pending_lines().size()}
		var lines: Array[String] = []
		for p: Prop in w.props.props.values(): lines.append("%s|%.2f|%.2f|%.2f|%d|%d" % [p.def_id, p.global_position.x, p.global_position.y, p.global_position.z, 1 if p.user_frozen else 0, p.tint])
		lines.sort()
		sp["loaded_matches_file"] = lines == props_lines(list)
	sp["probe"] = _probe(w, e)
	out.spawn = sp
	clear_world(w)
	return out

## The block names at the probe cells the maker wrote down, read back from the running world.
static func _probe(w: World, e: Dictionary) -> Array:
	var got := []
	for p: Array in e.get("probe", []):
		got.append(Registry.block(w.voxels.get_block(Vector3i(int(p[0]), int(p[1]), int(p[2])))).key)
	return got

# --- outfits and items --------------------------------------------------------------------------------------
static func _outfit(path: String, spawn: bool) -> Dictionary:
	var bytes := FileAccess.get_file_as_bytes(path)
	var o: Outfit = Outfit.from_text(bytes.get_string_from_utf8()) if path.ends_with(".txt") else Outfit.from_bytes(bytes)
	if o == null: return fail("not an outfit of this version")
	var chk := OutfitCheck.sanitize(o, {"custom": func(_hex: String) -> String: return "no made items in this test"})
	var counts := {"body": o.body, "acc": o.acc.size(), "bytes": o.to_bytes().size(), "denials": (chk.denials as Array).size()}
	var out := {"ok": true, "err": "", "counts": counts, "hash": hash_bytes(o.to_bytes()), "spawn": {}}
	if spawn:
		var node := CharBuilder.build(WardrobeSource.to_x1(chk.outfit, Color(0, 0, 0, 0)), 0, false)
		if node == null or not node.has_meta("tris"): return fail("the outfit does not build")
		out.spawn = {"tris": int(node.get_meta("tris"))}
		node.free()
	return out

static func _item(path: String, _w: World, spawn: bool) -> Dictionary:
	var r := ItemCodec.from_code(FileAccess.get_file_as_string(path)) if path.ends_with(".txt") else ItemCodec.decode(FileAccess.get_file_as_bytes(path))
	if not r.ok: return fail(str(r.reason))
	var item: Dictionary = r.item
	var out := {"ok": true, "err": "", "counts": {"features": (item.recipe.features as Array).size(), "tris": int(r.tris)}, "hash": str(r.id), "spawn": {}}
	if spawn:
		var b := WardrobeBake.shapes_of(item.recipe)
		out.spawn = {"shapes": (b.get("shapes", []) as Array).size() if b is Dictionary else -1}
	return out

# --- Forge models ---------------------------------------------------------------------------------------------
static func _forge(path: String, w: World, spawn: bool) -> Dictionary:
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var r := ForgeSchema.sanitize_recipe(j)
	if r.is_empty(): return fail("the recipe is refused")
	var bk := ForgeBake.bake(r, {"name": path.get_file()})
	if not bk.ok: return fail("it does not bake: %s" % bk.err)
	var d: Dictionary = bk.def
	var counts := {"features": (r.features as Array).size(), "tris": int(d.tris), "hulls": (d.hulls as Array).size()}
	var text := "%d|%.3f|%.3f,%.3f,%.3f|%.2f" % [int(d.tris), float(d.volume), d.size[0], d.size[1], d.size[2], float(d.mass)]
	var out := {"ok": true, "err": "", "counts": counts, "hash": text.sha256_text(), "spawn": {}}
	if spawn:
		w.forge._add_def(bk.def, bk.mesh, bk.ids, r)
		var p := w.props.spawn(str(d.id), Transform3D(Basis(), Vector3(64.5, float(w.voxels.height_at(64, 64)) + 1.0, 64.5)), 0, true)
		out.spawn = {"spawned": p != null, "mass": snappedf(float(Registry.prop(str(d.id)).get("mass", 0.0)), 0.01)}
		clear_world(w)
	return out

# --- chips and replays ------------------------------------------------------------------------------------------
static func _chip(path: String, w: World, spawn: bool) -> Dictionary:
	var src := FileAccess.get_file_as_string(path)
	var vm := BLVm.new()
	var err := vm.load_source(src)
	vm.dispose()
	if err != "": return fail("the chip does not compile: %s" % err)
	var ins := 0; var outs := 0
	for line in src.split("\n"):
		if line.begins_with("--@inputs"): ins = line.substr(9).strip_edges().split(" ", false).size()
		elif line.begins_with("--@outputs"): outs = line.substr(10).strip_edges().split(" ", false).size()
	var out := {"ok": true, "err": "", "counts": {"lines": src.count("\n") + 1, "inputs": ins, "outputs": outs}, "hash": src.sha256_text(), "spawn": {}}
	if spawn:   # a chip prop with the code in it, held like any chip that came from elsewhere
		var p := w.props.spawn("gadget_chip", Transform3D(Basis(), Vector3(64.5, float(w.voxels.height_at(64, 64)) + 1.0, 64.5)), 0, true)
		var lm := w.logic
		lm.foreign_load = true
		lm.prop_load(p.pid, {"cfg": {}, "code": src, "running": true})
		lm.foreign_load = false
		var g: Gadget = lm.gadgets.get(p.pid)
		out.spawn = {"chip": g != null, "held": lm.pending_lines().size()}
		clear_world(w)
	return out

static func _replay(path: String) -> Dictionary:
	var r := ReplayData.load_file(path)
	if r == null: return fail("not a replay of this version")
	var all := PackedByteArray()
	for f in r.frames: all.append_array(f)
	var times: Array[String] = []
	for t in r.times: times.append("%.3f" % t)
	return {"ok": true, "err": "", "counts": {"frames": r.frames.size(), "events": r.events.size(), "props": (r.key.get("props", []) as Array).size()},
		"hash": (hash_bytes(all) + "|" + ",".join(times)).sha256_text(), "spawn": {}}

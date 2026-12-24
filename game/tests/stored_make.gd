extends Node
## Makes the stored builds of tests/stored/ with the game of today, from what the game ships (the machine zoo, the house robots, the starter items,
## the example chips, the cartridges, the vehicles) and from small recipes below, and writes manifest.json with what each one holds.
## Run through tests/stored_make.sh, which gives it an empty data folder. Run it again only on purpose (a new format, a new kind of
## build): the old files are the proof that today's files still load tomorrow, so the checker never regenerates anything.
## ./gd run -- --host --map=flatgrass --port=34021 --no-ui --no-save --test=res://tests/stored_make.gd [--commit=abc123]
const U := preload("res://tests/stored_util.gd")
const OUT := "res://tests/stored/"
var w: World
var entries: Array[Dictionary] = []
var fails := 0
var gy := 0.0

func _ready() -> void:
	get_tree().create_timer(120.0).timeout.connect(func(): print("[stored] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _fail(msg: String) -> void: fails += 1; print("[stored] FAIL ", msg)

func _write(file: String, bytes: PackedByteArray) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT + file.get_base_dir()))
	var f := FileAccess.open(OUT + file, FileAccess.WRITE)
	if f == null: _fail("cannot write %s" % file); return
	f.store_buffer(bytes); f.close()

func _text(file: String, s: String) -> void: _write(file, s.to_utf8_buffer())

## Writes nothing; loads the file that was just written the way the checker will and keeps what it found.
func _record(e: Dictionary, note: String) -> void:
	e["note"] = note
	var r := U.load_entry(e, w, true)
	if not r.ok: _fail("%s does not load: %s" % [e.file, r.err]); return
	if r.spawn.has("error") or int(r.spawn.get("leftover", 0)) != 0: _fail("%s: spawn %s" % [e.file, r.spawn]); return
	e["counts"] = r.counts; e["hash"] = r.hash; e["spawn"] = r.spawn
	entries.append(e)
	print("[stored] ", e.file, " ", r.counts, " spawn ", r.spawn)

func _run() -> void:
	await get_tree().create_timer(2.0).timeout
	w = Game.world
	gy = float(w.voxels.height_at(64, 64))
	U.dir = OUT
	_blueprints()
	_chips()
	_outfits_and_items()
	await _worlds()   # before the Forge: its models would be saved into the worlds
	_forge()
	_replay()
	_cartridges()   # last: a cartridge rebuilds the ground where it stands
	var m := {"format": 1, "made_with": U.version_text(), "commit": str(Config.args.get("commit", "")), "files": entries}
	_text("manifest.json", JSON.stringify(m, "\t", true))
	print("[stored] ", "PASS" if fails == 0 else "FAIL", " %d builds" % entries.size())
	get_tree().quit(0 if fails == 0 else 1)

# --- blueprints: zoo machines (several are vehicles), the house robots, three more ways of carrying one ---------
func _blueprints() -> void:
	for id: String in ["switch_lamp", "doorbell", "blinker", "keypad_door", "lift", "counter", "combo_lock", "vending", "pallet_cart", "sofa_car", "tank", "rover_avoider"]:
		var bp := ZooMachines.blueprint(id)
		_write("blueprints/zoo_%s.byb" % id, Blueprint.encode(bp))
		_record({"kind": "blueprint", "file": "blueprints/zoo_%s.byb" % id}, "machine zoo: %s" % ZooMachines.title(id).to_lower())
	for id: String in ["rammer", "hunter"]:
		_write("blueprints/robot_%s.byb" % id, Blueprint.encode(RobotExamples.blueprint(id, 64.5, 48.5)))
		_record({"kind": "blueprint", "file": "blueprints/robot_%s.byb" % id}, "house robot %s with its program" % id)
	var lamp := ZooMachines.blueprint("traffic_light")
	_text("blueprints/zoo_traffic_light_plain.json", JSON.stringify(lamp))
	_record({"kind": "blueprint", "file": "blueprints/zoo_traffic_light_plain.json"}, "the same kind of file as plain JSON, which the game still reads")
	_text("blueprints/zoo_latch_code.txt", Blueprint.to_code(Blueprint.encode(ZooMachines.blueprint("latch"))))
	_record({"kind": "blueprint", "file": "blueprints/zoo_latch_code.txt"}, "the BYB1: text code you paste into chat")
	_write("blueprints/hut_with_blocks.byb", Blueprint.encode(_hut()))
	_record({"kind": "blueprint", "file": "blueprints/hut_with_blocks.byb"}, "a hut of stone, planks and glass with a table inside")

## A 6 x 4 x 6 hut (blocks box) with one prop in it.
func _hut() -> Dictionary:
	var pal := ["stone", "planks", "glass"]
	var data := PackedByteArray(); data.resize(6 * 4 * 6)
	var n := 0
	for y in 4: for z in 6: for x in 6:
		var wall := x == 0 or x == 5 or z == 0 or z == 5
		var v := 0
		if y == 0 and not wall: v = 2                        # floor boards
		elif wall and y < 3 and not (x == 2 and z == 0 and y < 2): v = 3 if (y == 1 and (x == 5 or x == 0) and z in [2, 3]) else 1   # walls, a door gap, two windows
		elif y == 3: v = 2                                    # roof
		data[(y * 6 + z) * 6 + x] = v
		if v != 0: n += 1
	var bp := {"v": Blueprint.FORMAT, "name": "Hut", "author": "House", "abs": false, "cons": [], "wires": [],
		"props": [{"d": "proto_table_medium", "x": [0, 0.4, 0, 0, 0, 0, 1], "f": 0, "t": 0}],
		"box": {"o": [-3, 0, -3], "s": [6, 4, 6], "pal": pal, "d": Marshalls.raw_to_base64(data.compress(FileAccess.COMPRESSION_GZIP)), "n": n}}
	var r := Blueprint.normalize(bp)
	if not r.ok: _fail("hut: %s" % r.error); return bp
	return r.bp

func _cartridges() -> void:
	var koth: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cartridges/koth.json"))
	_write("cartridges/koth.byc", Cartridge.encode(koth))
	_record({"kind": "cartridge", "file": "cartridges/koth.byc"}, "King of the Hill cartridge, gzip form")
	_text("cartridges/hot_potato.json", FileAccess.get_file_as_string("res://data/cartridges/hot_potato.json"))
	_record({"kind": "cartridge", "file": "cartridges/hot_potato.json"}, "Hot Potato cartridge, plain JSON form of the built-in ones")

# --- chips -----------------------------------------------------------------------------------------------------------
func _chips() -> void:
	for n: String in ["Counter", "Door controller", "Traffic light", "Gate logic"]:
		var f := "chips/%s.bl" % n.to_lower().replace(" ", "_")
		_text(f, str(LogicExamples.EXAMPLES[n]))
		_record({"kind": "chip", "file": f}, "BlockLua example: %s" % n)

# --- outfits and made items -----------------------------------------------------------------------------------------
func _acc(o: Outfit, index: int) -> void:
	var ids: Array = WardrobeSource.accessory_ids()
	if ids.is_empty(): return
	var it := WardrobeSource.item(int(ids[index % ids.size()]))
	var pt := Wardrobe.point_index(str(it.get("point", "")))
	if pt < 0 or not Wardrobe.wearable_point(Wardrobe.POINTS[pt]): return
	var a := Outfit.Acc.new(); a.id = int(ids[index % ids.size()]); a.point = pt
	o.acc.append(a)

func _outfits_and_items() -> void:
	var man := Outfit.default_for(7); _acc(man, 0); _acc(man, 3); man.colours[2] = 30
	var woman := Outfit.default_for(8); _acc(woman, 1); woman.colours[2] = 40; woman.sliders[0] = 11
	var knight := Outfit.default_for(0)
	var rng := RandomNumberGenerator.new(); rng.seed = 11
	var r1 := Outfit.random(rng); rng.seed = 29
	var r2 := Outfit.random(rng)
	var list := {"man": man, "woman": woman, "knight": knight, "random_a": r1, "random_b": r2}
	for k: String in list:
		_write("outfits/%s.outfit" % k, (list[k] as Outfit).to_bytes())
		_record({"kind": "outfit", "file": "outfits/%s.outfit" % k}, "outfit, binary form")
	_text("outfits/man_text.txt", man.to_text())
	_record({"kind": "outfit", "file": "outfits/man_text.txt"}, "the same outfit in its base64 text form (what settings keep)")
	var items := BuiltinItems.all()
	for i: int in [0, 7, 10, 12]:
		var it: Dictionary = items[i]
		var f := "items/%s.wear" % str(it.name).to_lower().replace(" ", "_")
		_write(f, ItemCodec.encode(it))
		_record({"kind": "item", "file": f}, "starter item %s as a .wear file" % it.name)
	_text("items/scarf_code.txt", ItemCodec.to_code(items[6]))
	_record({"kind": "item", "file": "items/scarf_code.txt"}, "starter item Scarf as a W1: code")

# --- Forge models ---------------------------------------------------------------------------------------------------
func _face(recipe: Dictionary, dir: Vector3) -> Dictionary:
	var res := ForgeEval.build(recipe)
	var pt := res.solid.patches(ForgeEval.PATCH_DEG)
	for i in pt.normals.size():
		if pt.normals[i].dot(dir) > 0.99 and pt.planar[i] == 1:
			var n: Vector3 = pt.normals[i]; var c: Vector3 = pt.centers[i]
			return {"n": [n.x, n.y, n.z], "c": [c.x, c.y, c.z], "p": true, "ar": maxf(float(pt.areas[i]), 0.0001)}
	return {}

func _forge() -> void:
	var recipes := {}
	var crate := ForgeRecipe.new_recipe(); crate["mat"] = 1
	ForgeRecipe.add_feature(crate, "box", {"size": [0.8, 0.5, 0.6]})
	ForgeRecipe.add_feature(crate, "box", {"size": [0.7, 0.45, 0.5], "pos": [0, 0.1, 0], "op": "cut"})
	recipes["crate"] = crate
	var wheel := ForgeRecipe.new_recipe(); wheel["mat"] = 3
	ForgeRecipe.add_feature(wheel, "cylinder", {"size": [0.6, 0.2, 0.6], "seg": 24})
	ForgeRecipe.add_feature(wheel, "tag", {"face": _face(wheel, Vector3.UP), "kind": "axle"})
	recipes["wheel_axle"] = wheel
	var table := ForgeRecipe.new_recipe(); table["mat"] = 1
	ForgeRecipe.apply(table, {"o": "var", "k": "legh", "v": "0.4"})
	ForgeRecipe.add_feature(table, "box", {"size": [1.2, 0.06, 0.7], "pos": [0, 0.43, 0]})
	var leg := ForgeRecipe.add_feature(table, "box", {"size": [0.06, "legh", 0.06], "pos": [0.55, 0.2, 0.3]})
	ForgeRecipe.add_feature(table, "mirror", {"plane": "x"})
	recipes["table_variable_legs"] = table
	var gear := ForgeRecipe.new_recipe(); gear["mat"] = 7
	ForgeRecipe.add_feature(gear, "cylinder", {"size": [0.6, 0.1, 0.6], "seg": 32})
	var tooth := ForgeRecipe.add_feature(gear, "box", {"size": [0.08, 0.1, 0.12], "pos": [0, 0, 0.33]})
	ForgeRecipe.add_feature(gear, "pattern", {"src": tooth, "kind": "circular", "count": 12, "center": [0, 0, 0], "axis": "y"})
	ForgeRecipe.add_feature(gear, "cylinder", {"size": [0.16, 0.3, 0.16], "op": "cut", "seg": 24})
	recipes["gear_with_hole"] = gear
	var vase := ForgeRecipe.new_recipe(); vase["mat"] = 4
	ForgeRecipe.add_feature(vase, "sphere", {"size": [0.5, 0.6, 0.5], "seg": 24})
	ForgeRecipe.add_feature(vase, "cylinder", {"size": [0.3, 0.3, 0.3], "pos": [0, 0.35, 0], "seg": 24, "op": "cut"})
	recipes["vase"] = vase
	if leg == 0: _fail("forge: the table leg was not added")
	for k: String in recipes:
		var f := "forge/%s.json" % k
		_text(f, JSON.stringify(ForgeSchema.sanitize_recipe(recipes[k]), "\t", true))
		_record({"kind": "forge", "file": f}, "Forge recipe %s" % k.replace("_", " "))

# --- a replay -----------------------------------------------------------------------------------------------------------
## Put together from the format's own fields (the recorder needs a running match): a keyframe with two props and twelve frames.
func _replay() -> void:
	var r := ReplayData.new()
	r.meta = {"map": "flatgrass", "mode": "sandbox", "me": 1, "project": "Unstable Assembly", "version": str(ProjectSettings.get_setting("application/config/version", "")), "duration": 0.4, "created": 1800000000}
	var chunks: Array = []
	for i in ReplayData.CHUNKS: chunks.append(PackedByteArray())
	r.key = {"t": 10.0, "chunks": chunks, "props": [{"id": 1, "def": "proto_table_medium", "x": [60.0, 20.0, 60.0, 0.0, 0.0, 0.0, 1.0]}], "cons": [], "infos": []}
	for i in 12:
		r.times.append(10.0 + i / 30.0)
		var fr := PackedByteArray(); fr.resize(20 + i)
		for j in fr.size(): fr[j] = (i * 7 + j * 3) & 255
		r.frames.append(fr)
	r.events = [[10.1, "say", 1, "hello"], [10.3, "say", 1, "again"]]
	var path := ProjectSettings.globalize_path(OUT + "replays")
	DirAccess.make_dir_recursive_absolute(path)
	if r.save(path.path_join("tiny.byr")) != OK: _fail("replay: not saved"); return
	_record({"kind": "replay", "file": "replays/tiny.byr"}, "a replay file with a keyframe, 12 frames and 2 events")

# --- worlds --------------------------------------------------------------------------------------------------------------
func _paste(id: String, x: float, z: float, frozen := true) -> void:
	var r := Blueprint.paste(w, ZooMachines.blueprint(id), 0, Vector3(x, gy, z), 0.0, frozen, false)
	if not r.ok: _fail("paste %s: %s" % [id, r.text])

## Saves the world the way a host does and copies the two files in.
func _save(slug: String, name_: String) -> void:
	if Game.services.save_world(slug) != OK: _fail("save %s" % slug); return
	var base: String = Game.services.save_dir().path_join(slug)
	_write("worlds/%s.blocks" % name_, FileAccess.get_file_as_bytes(base + ".blocks"))
	_write("worlds/%s.props" % name_, FileAccess.get_file_as_bytes(base + ".props"))

func _probes(cells: Array) -> Array:
	var out := []
	for i in mini(4, cells.size()): out.append([cells[i * 3][0].x, cells[i * 3][0].y, cells[i * 3][0].z])
	out.append([64, int(gy) + 8, 64]); out.append([64, int(gy) - 1, 64])
	return out

func _fresh() -> void:
	U.clear_world(w)
	for x in range(20, 110): for z in range(30, 100):   # the build area down to the flat ground
		for y in range(int(gy), int(gy) + 12): if w.voxels.get_block(Vector3i(x, y, z)) != 0: w.voxels.set_block(Vector3i(x, y, z), 0, 0)

func _world(slug: String, props_too := true, note := "", probe_cells: Array = [], extra := {}) -> void:
	var e := extra.duplicate()
	e.merge({"kind": "world", "file": "worlds/%s.blocks" % slug, "size": [w.voxels.SIZE.x, w.voxels.SIZE.y, w.voxels.SIZE.z], "probe": _probes(probe_cells)})
	if props_too: e["props"] = "worlds/%s.props" % slug
	_record(e, note)

func _worlds() -> void:
	# a workshop: machines with wires and chips, a hut of blocks
	_fresh()
	var hut := _hut()
	var hr := Blueprint.paste(w, hut, 0, Vector3(64.5, gy, 88.5), 0.0, true, false)
	for id: String in ["lift", "counter", "vending", "keypad_door"]: _paste(id, 36.0 + ["lift", "counter", "vending", "keypad_door"].find(id) * 14.0, 44.0)
	_paste("pallet_cart", 60.0, 66.0, false)
	await get_tree().process_frame
	_save("stored_workshop", "workshop")
	_world("workshop", true, "a workshop world as a host saves it: 5 machines, a hut, byte-id block chunks (format 1)", hr.cells)
	# a garage of vehicles
	_fresh()
	var n := 0
	for id: String in Registry.props.keys():
		if not bool(Registry.prop(id).get("vehicle", false)): continue
		if n >= 6: break
		var p := w.props.spawn(id, Transform3D(Basis(Vector3.UP, 0.4 * n), Vector3(24.0 + n * 14.0, gy + 1.3, 50.0)), 0, false)
		if p == null: _fail("vehicle %s did not spawn" % id)
		n += 1
	if n < 4: _fail("only %d vehicles" % n)
	_save("stored_garage", "garage")
	_world("garage", true, "six vehicles standing in a row (props with vehicle data)", [])
	U.clear_world(w)
	# the same blocks with the catalog numbers shuffled, as a file from before blocks were added
	_remap_copy()
	_world("workshop_renumbered", false, "the workshop's blocks written with a reversed block table: the loader must remap by name", hr.cells, {"same_blocks_as": "worlds/workshop.blocks"})
	for e: Dictionary in entries: if e.file == "worlds/workshop.blocks" and e.hash != entries.back().hash: _fail("renumbered blocks differ from the workshop")
	# signal blocks and a palette file (format 2)
	_fresh()
	var cells: Array = []
	for i in 6:
		var c := Vector3i(40 + i * 2, int(gy), 40)
		w.voxels.set_block(c, LbDefs.id_for(LbDefs.SWITCH, 0, true), 0); cells.append([c])
		w.voxels.set_block(c + Vector3i(0, 1, 0), Registry.block_id("stone"), 0)
	for i in 8: w.voxels.set_block(Vector3i(50 + i, int(gy), 60), Registry.block_id("planks"), 0); cells.append([Vector3i(50 + i, int(gy), 60)])
	_paste("switch_lamp", 70.0, 60.0)
	await get_tree().process_frame
	_save("stored_signals", "signals")
	_palettize("worlds/signals.blocks")
	_world("signals", true, "signal blocks and a switch lamp, written with palette chunks (format 2: a chunk holds indexes into its own list of block ids)", cells)
## Writes worlds/workshop_renumbered.blocks: the workshop's chunks, block ids moved by a reversed key table (format 1 only holds ids below 256).
func _remap_copy() -> void:
	var size: Vector3i = w.voxels.SIZE
	var r := VoxelCodec.read_file(ProjectSettings.globalize_path(OUT + "worlds/workshop.blocks"), size)
	if r.has("error"): _fail("renumber: cannot read the workshop"); return
	var keys: Array = []
	for b in Registry.blocks: keys.append(b.key)
	var top := 0
	for i in (r.chunks as Array).size():
		var data: PackedByteArray = r.chunks[i]
		for b in data: top = maxi(top, (r.pals[i][b] if not (r.pals[i] as PackedInt32Array).is_empty() else b))
	var table: Array = keys.slice(0, mini(keys.size(), 120))
	if top >= table.size(): _fail("renumber: the workshop uses ids up to %d" % top); return
	var moved := ["air"] if table[0] == "air" else [table[0]]
	var rest: Array = table.slice(1); rest.reverse(); moved.append_array(rest)   # ids 1 to 119 reversed
	var chunks: Array = []
	for i in (r.chunks as Array).size():
		var data: PackedByteArray = (r.chunks[i] as PackedByteArray).duplicate()
		var pal: PackedInt32Array = r.pals[i]
		for j in data.size():
			var id: int = pal[data[j]] if not pal.is_empty() else data[j]
			data[j] = moved.find(keys[id])
		chunks.append(data)
	VoxelCodec.write_file(ProjectSettings.globalize_path(OUT + "worlds/workshop_renumbered.blocks"), size, moved, chunks, [])

## Rewrites a world file with palette chunks (format 2), the form the game writes once a chunk holds an id of 256 or more; the
## catalog has fewer blocks today, so the game itself writes it only for such worlds, but the reader must keep reading it.
func _palettize(file: String) -> void:
	var path := ProjectSettings.globalize_path(OUT + file)
	var size: Vector3i = w.voxels.SIZE
	var r := VoxelCodec.read_file(path, size)
	if r.has("error"): _fail("palettize: cannot read"); return
	var keys: Array = []
	for b in Registry.blocks: keys.append(b.key)
	var chunks: Array = []; var pals: Array = []
	for i in (r.chunks as Array).size():
		var data: PackedByteArray = (r.chunks[i] as PackedByteArray).duplicate()
		var old: PackedInt32Array = r.pals[i]
		var pal := PackedInt32Array([0]); var index := {0: 0}
		for j in data.size():
			var id: int = old[data[j]] if not old.is_empty() else data[j]
			if not index.has(id): index[id] = pal.size(); pal.append(id)
			data[j] = index[id]
		chunks.append(data); pals.append(pal)
	VoxelCodec.write_file(path, size, keys, chunks, pals)

extends Node
## Forge wearables end to end, client half (j1_e2e.sh). Roles, all on one dedicated server:
##   ada  models a hat in the Forge (a sketch, a revolve and a round, painted), puts it on her own character, wears and shares it
##   ben  sees it on Ada, looks at her (G), keeps it and wears it; his machine bakes differently, so he takes the server's mesh
##   cy   imports Ada's .wear file in the Store, wears it; his machine bakes the same, so he keeps his own bake
##   dee  (no window) cannot build the hat within its time budget, so it takes the server's mesh too
## ./gd shot N -- --no-save --identity=R --name=N --role=R --flags=DIR --connect=127.0.0.1:P --test=res://tests/j1_e2e_client.gd
var ui: CanvasLayer
var _fails := 0
var _checks := 0
var _dir := ""
var _role := ""
var _step := 0
var _denied: Array = []

func _check(ok: bool, what: String, detail := "") -> void:
	_checks += 1
	print("[j1] ", "ok   " if ok else "FAIL ", _role, ": ", what, "" if ok or detail == "" else "  " + detail)
	if not ok: _fails += 1

func _until(pred: Callable, timeout := 30.0) -> bool:
	var t := 0.0
	while not pred.call() and t < timeout:
		await get_tree().create_timer(0.1).timeout; t += 0.1
	return pred.call()

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout
func _mark(flag: String, text := "1") -> void:
	var f := FileAccess.open(_dir.path_join(flag), FileAccess.WRITE)
	f.store_string(text)
func _marked(flag: String) -> bool: return FileAccess.file_exists(_dir.path_join(flag))
func _flag(flag: String) -> String: return FileAccess.get_file_as_string(_dir.path_join(flag))
func _peer(n: String) -> int:
	for p: PlayerInfo in Game.players.values():
		if p.name == n: return p.id
	return 0
func _look(peer: int) -> Outfit: return WardrobeHub.looks[peer].outfit if WardrobeHub.looks.has(peer) else null
func _made(peer: int) -> Array[String]:
	var o := _look(peer)
	var out: Array[String] = []
	if o != null: out.assign(o.custom_keys())
	return out
func _drawn(peer: int) -> Array:
	var n: Node = Game.world.players.node_of(peer) if Game.world != null and Game.world.players != null else null
	if n == null or not ("avatar" in n): return []
	var av: Avatar = n.avatar
	return (av._x1.get("acc", []) as Array).map(func(a): return str(a.id)) if av != null else []
func _draws(peer: int, hex: String) -> bool: return ("w:" + hex) in _drawn(peer)
func _in_game() -> bool: return Game.me() != null and Game.me().ready and Game.world != null and (ui == null or ui.state == "game")

func _snap(shot_name: String, frames := 14) -> void:
	if ui == null: return
	for _i in frames: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_step += 1
	var dir := ProjectSettings.globalize_path("res://../deliver/j1")
	DirAccess.make_dir_recursive_absolute(dir)
	get_viewport().get_texture().get_image().save_png("%s/%s_%02d_%s.png" % [dir, _role, _step, shot_name])
	print("[j1] saved ", _role, " ", shot_name)

func _finish() -> void:
	print("[j1] ", "PASS" if _fails == 0 else "FAIL", " j1_e2e %s: %d checks, %d failed" % [_role, _checks, _fails])
	get_tree().quit(1 if _fails else 0)

func _ready() -> void:
	_dir = str(Config.args.get("flags", "scratch/j1"))
	_role = str(Config.args.get("role", "ada"))
	get_tree().create_timer(float(Config.args.get("deadline", 280.0))).timeout.connect(func(): print("[j1] FAIL timeout ", _role); get_tree().quit(1))
	WardrobeHub.denied.connect(func(r: Array): _denied.append_array(r.map(func(x): return str(x))))
	if not Config.args.has("no-ui"):
		for c in get_parent().get_children(): if c is CanvasLayer: ui = c
	_check(await _until(_in_game, 40.0), "in the game")
	if not _in_game(): get_tree().quit(1); return
	await _wait(1.0)
	call("_role_" + _role)

func _hat_hex() -> String: return _flag("hat_id")

## A look worth a picture: adult build A in plain clothes.
func _dress(body_colour := 4) -> void:
	var presets := WardrobeSource.presets()
	var o: Outfit = presets[2].outfit if presets.size() > 2 else Outfit.default_for(Wardrobe.CLASSIC)
	o.body = Wardrobe.CLASSIC
	o.colours[0] = body_colour
	await _until(func(): return WardrobeHub.seconds_until_change() <= 0.0, 6.0)
	WardrobeHub.wear(o)
	await _wait(0.5)

# --- ada --------------------------------------------------------------------------------------------------------
func _role_ada() -> void:
	MakerKey.create()
	Config.set_setting("maker_name", "Ada Works")
	await _dress(3)
	var fg := Game.world.forge
	var found := {}
	_check(await _until(func():
		for p: Prop in Game.world.props.props.values():
			if str(Registry.prop(p.def_id).get("forge", "")) == "bench": found["bench"] = p
		return found.has("bench"), 30.0), "the bench is there")
	var bench: Prop = found.bench
	await _wait(1.0)
	var cam := Camera3D.new(); Game.world.add_child(cam); cam.fov = 60.0
	cam.global_position = bench.global_position + Vector3(-1.1, 1.5, 2.6)
	cam.look_at(bench.global_position + Vector3(0, 0.95, 0), Vector3.UP)
	cam.current = true
	await _snap("bench_in_the_world")
	cam.queue_free()
	var got := {"mid": 0}
	fg.opened.connect(func(id): got.mid = id)
	var t0 := Time.get_ticks_msec()
	while got.mid == 0 and Time.get_ticks_msec() - t0 < 20000:
		fg.request_open(bench.pid)
		await _wait(1.5)
	_check(got.mid != 0, "the bench opens the Forge")
	var ed: ForgeEditor = fg.ui.editor
	await _until(func(): return ed.visible, 5.0)
	# start in wearable mode: your own head as a guide, with the size box
	ed.act_guide("head_top")
	await _wait(1.0)
	await _snap("guide_head_and_size_box", 20)
	# model the hat: a profile sketch, revolved
	ed.act_set_mode("workshop")
	var sk := ForgeSketch.empty({"k": "xy", "off": 0.0})
	ForgeSketch.add_polygon(sk, [Vector2(0, 0), Vector2(0.17, 0), Vector2(0.17, 0.015), Vector2(0.095, 0.015), Vector2(0.095, 0.12), Vector2(0, 0.12)])
	var sid := ed.act_add_feature("sketch", sk)
	await _wait(0.8)
	ed.sketcher.begin(sid)
	await _wait(0.5)
	await _snap("sketch_of_the_profile")
	ed.sketcher.finish(true)
	ed.act_add_feature("revolve", {"sketch": sid, "axis": "y", "angle": 360.0, "seg": 48})
	await _wait(1.0)
	await _snap("revolved_on_the_guide")
	ed.act_set_var("brim", "0.17")
	ed.act_round(0.01)
	await _wait(0.6)
	var round_id: int = ed.recipe().features.filter(func(f): return f.type == "round")[0].id
	ed.act_set(round_id, "r", "brim / 34")
	ed.act_add_feature("paint", {"face": {"n": [0, 1, 0], "c": [0, 0.12, 0], "p": true}, "c": 1})
	await _wait(1.0)
	fg.cl_settle(ed.model_id)
	_check(ed.result() != null and ed.result().ok() and ed.result().tri_count > 2000, "the hat is built in the Forge: %d triangles, more than an item may have" % ed.result().tri_count)
	await _snap("rounded_and_painted")
	# Wear this: the window with your own character
	_check(ed.act_wear(), "Wear this opens")
	var wp: WWearPanel = ed.wear_dialog.panel
	_check(await _until(func(): return bool(wp._last.get("ok", false)), 20.0), "the shape is checked on a worker thread and fits (%s)" % str(wp._last.get("reason", "")))
	await _wait(0.8)
	await _snap("wear_window_simplified")
	# choose the point on the character: hair first, then the top of the head
	var pv := ed.wear_dialog.preview
	pv._markers["hair"].pressed.emit()
	await _wait(0.6)
	_check(wp.item.point == "hair", "tapping a dot on the character chooses the point")
	await _snap("point_chosen_on_the_character")
	pv._markers["head_top"].pressed.emit()
	await _until(func(): return wp.item.point == "head_top" and bool(wp._last.get("ok", false)), 10.0)
	wp._move("pos", 1, 0.02)
	wp._move("rot", 1, 15.0)
	wp._fit()
	await _until(func(): return bool(wp._last.get("ok", false)), 10.0)
	await _wait(0.6)
	await _snap("placed_turned_fitted")
	wp._roles[1].select(4); wp._roles[1].item_selected.emit(4)
	wp._name.text = "Round Hat"; wp._name.text_changed.emit("Round Hat")
	await _wait(0.8)
	_check(await _until(func(): return bool(wp._last.get("ok", false)), 10.0), "the changed item checks out")
	await _snap("colour_roles_and_name")
	wp._end("saved")
	await _wait(0.5)
	var hat := wp._kept_item()
	var hex := Wardrobe.hex(wp._saved)
	_check(hex.length() == 64 and hat.name == "Round Hat", "the hat is saved to Ada's items")
	_check(hat.has("maker_key") and hat.maker_name == "Ada Works" and hat.recipe.vars.get("brim", "") == "0.17", "signed with her maker name; the recipe keeps its variable")
	var path := wp.exported_path()
	_check(path != "" and FileAccess.file_exists(path), "and saved as a .wear file")
	var code := ItemCodec.to_code(hat)
	_check(code.begins_with("W1:") and code.length() < ItemCodec.CODE_ADVISE, "it has a text code of %d characters (the clipboard is not available on the hidden desktop)" % code.length())
	await _snap("saved_with_code_and_file")
	var info := ItemBaker.cached(hat.recipe, {"max_tris": 2000})
	_check(info.get("ok", false) and info.tris <= 2000 and info.simplified_from > 2000, "baked: %d triangles (from %d)" % [info.get("tris", 0), info.get("simplified_from", 0)])
	DirAccess.copy_absolute(path, _dir.path_join("hat.wear"))
	_mark("hat_id", hex); _mark("hat_hash", str(info.hash)); _mark("hat_code", code)
	_mark("hat_tris", str(info.tris)); _mark("hat_digest", ForgeWear.region_digest(info.geo))
	await _until(func(): return WardrobeHub.seconds_until_change() <= 0.0, 5.0)
	wp._end("worn")
	await _wait(0.5)
	_check(await _until(func(): return _made(Net.my_id()) == [hex], 20.0), "Ada wears the hat and the server published her look")
	_check(_denied.is_empty(), "the server changed nothing", str(_denied))
	_mark("ada_worn")
	ed.close()
	await _wait(0.6)
	ui.wardrobe.open("Accessories")
	await _wait(1.2)
	await _snap("wearing_it_in_the_wardrobe", 20)
	ui.wardrobe.close()
	# edit it again: a new item that says it is based on the old one
	ui.store.open("mine")
	ui.store.selected = hex
	ui.store._mark()
	await _wait(0.8)
	await _snap("store_edit_again", 14)
	var entry: Dictionary = ui.store._current()
	_check(not entry.is_empty() and ForgeEdit.is_mine(entry.item, str(entry.source)), "the Store offers Edit again for her own hat")
	await ui.store._act_forge(entry)
	_check(await _until(func(): return ed.visible and ed.wear_opts.get("own", false), 10.0), "the hat is back on the bench")
	await _wait(1.0)
	await _snap("edit_again_in_the_forge", 20)
	ed.act_set_var("brim", "0.19")
	await _wait(0.6)
	_check(ed.act_wear(), "Wear this again")
	wp = ed.wear_dialog.panel
	_check(await _until(func(): return bool(wp._last.get("ok", false)), 20.0), "the new version checks out")
	wp._name.text = "Round Hat Two"; wp._name.text_changed.emit("Round Hat Two")
	wp._move("scale", -1, 1.05)
	await _wait(1.0)
	await _until(func(): return bool(wp._last.get("ok", false)), 10.0)
	await _snap("new_version_in_the_wear_window", 20)
	wp._end("saved")
	var v2 := wp._kept_item()
	_check(v2.get("based_on", "") == hex and not v2.has("credit") and v2.name == "Round Hat Two" and ShareHub.instance.store.mine.has(hex), "the new version is based on the old one, which is unchanged")
	ed.wear_dialog.close()
	ed.close()
	_mark("ada_edited")
	_check(await _until(func(): return _marked("ben_done") and _marked("cy_done") and _marked("dee_done"), 240.0), "friends kept it, imported it, remixed it and drew it")
	_finish()

# --- ben ----------------------------------------------------------------------------------------------------------
func _role_ben() -> void:
	await _dress(6)
	_check(await _until(func(): return _marked("ada_worn") and _peer("Ada") != 0 and _made(_peer("Ada")).size() == 1, 120.0), "Ben sees Ada wear a made item")
	var ada := _peer("Ada")
	var hex := _made(ada)[0]
	_check(hex == _hat_hex(), "it is Ada's hat")
	var bs := ShareHub.instance.bake_sync
	_check(await _until(func(): return bs.results.has(hex), 40.0), "Ben's machine settled the hat with the server")
	_check(bs.results.get(hex, "") == "server", "his bake differs (he builds with fewer segments), so he took the server's mesh (%s)" % bs.results.get(hex, ""))
	var cached := ItemBaker.cached(WardrobeStore.item_of(hex).recipe, {"max_tris": 2000})
	_check(str(cached.get("hash", "")) == _flag("hat_hash") and _flag("hat_hash") != "", "the mesh he draws has Ada's hash")
	_check(await _until(func(): return _draws(ada, hex), 20.0), "Ada's hat is drawn on her character")
	## What is drawn is the catalogue entry, not the baker's cache: it must hold the server's mesh, not his own differing one.
	_check(WardrobeCatalog.has("w:" + hex), "the hat is in the catalogue")
	var drawn_geo := WardrobeCatalog.rigid_geo("w:" + hex, 0, "")
	_check(str(drawn_geo.tris()) == _flag("hat_tris"), "the mesh drawn on Ben's screen has Ada's %s triangles (it has %d)" % [_flag("hat_tris"), drawn_geo.tris()])
	_check(ForgeWear.region_digest(drawn_geo) == _flag("hat_digest"), "and the same colour regions")
	var node := Game.world.players.node_of(ada) as Node3D
	print("[j1] ben: Ada's node at ", node.global_position, " visible ", node.visible, " info ", Game.players[ada].position, " me ", Game.me().position)
	var cam := Camera3D.new(); Game.world.add_child(cam); cam.fov = 38.0
	cam.global_position = node.global_position + Vector3(0.0, 1.7, -2.4)
	cam.look_at(node.global_position + Vector3(0, 1.62, 0), Vector3.UP)
	cam.current = true
	await _wait(0.8)
	await _snap("ada_with_her_hat_in_the_world")
	cam.queue_free()
	ui.wardrobe.inspect(ada)
	await _wait(1.0)
	await _snap("looking_at_ada_with_G", 20)
	var tab: WTabStore = ui.wardrobe._pages["Store"]
	var o := _look(ada)
	var acc: Outfit.Acc = o.acc.filter(func(a): return a.is_custom())[0]
	var it := WardrobeSource.resolve(acc)
	_check(not it.is_empty() and it.name == "Round Hat", "the card shows the hat")
	tab._act("keep", it, acc)
	await _wait(0.8)
	_check(ShareHub.instance.store.mine.has(hex), "Ben keeps it")
	await _snap("kept_the_hat", 20)
	ui.wardrobe.close()
	await _until(func(): return WardrobeHub.seconds_until_change() <= 0.0, 5.0)
	_check(WardrobeHub.set_item_worn(hex, true), "Ben wears it")
	_check(await _until(func(): return _made(Net.my_id()) == [hex], 20.0), "his look carries the hat")
	# remix it with credit, on his own bench
	ui.store.open("mine")
	ui.store.selected = hex
	ui.store._mark()
	await _wait(0.8)
	var entry: Dictionary = ui.store._current()
	_check(entry.get("signed", false) and entry.maker_name == "Ada Works", "the card names the maker: %s" % str(entry.get("maker_name", "")))
	await _snap("store_remix_with_credit", 14)
	_check(ForgeEdit.may_remix(entry.item, str(entry.source)) and not ForgeEdit.is_mine(entry.item, str(entry.source)), "Ada's hat allows remixes and is not Ben's")
	await ui.store._act_forge(entry)
	var ed: ForgeEditor = Game.world.forge.ui.editor
	_check(await _until(func(): return ed.visible and ed.wear_opts.get("credit", "") == "Ada Works", 10.0), "the hat opens on his bench with Ada's credit")
	await _wait(1.0)
	ed.act_set_var("brim", "0.15")
	await _wait(0.6)
	await _snap("remix_in_the_forge", 20)
	_check(ed.act_wear(), "Wear this")
	var wp: WWearPanel = ed.wear_dialog.panel
	_check(await _until(func(): return bool(wp._last.get("ok", false)), 20.0), "the remix checks out")
	wp._name.text = "Ben Hat"; wp._name.text_changed.emit("Ben Hat")
	wp._move("scale", -1, 0.9)
	await _wait(1.0)
	await _until(func(): return bool(wp._last.get("ok", false)), 10.0)
	_check("Ada Works" in wp._remix_line.text, "the window says whose it was: %s" % wp._remix_line.text)
	await _snap("remix_credit_in_the_wear_window", 20)
	await _until(func(): return WardrobeHub.seconds_until_change() <= 0.0, 5.0)
	wp._end("worn")
	var mine := WardrobeStore.item_of(Wardrobe.hex(wp._saved))
	_check(mine.get("based_on", "") == hex and mine.get("credit", "") == "Ada Works" and mine.name == "Ben Hat", "the remix names the original and its maker")
	var remix_hex := Wardrobe.hex(wp._saved)
	_check(await _until(func(): return remix_hex in _made(Net.my_id()), 20.0), "Ben wears his remix next to the original")
	ed.close()
	_mark("ben_done")
	await _until(func(): return _marked("cy_done") and _marked("dee_done"), 120.0)
	_finish()

# --- cy -----------------------------------------------------------------------------------------------------------
func _role_cy() -> void:
	await _dress(8)
	_check(await _until(func(): return _marked("ada_worn") and _marked("hat_hash"), 120.0), "Cy has the file Ada shared")
	var path := _dir.path_join("hat.wear")
	ui.store.open("added")
	await _wait(0.8)
	await _snap("store_added_tab", 14)
	ui.store._path_edit.text = path
	ui.store._open_file(path)
	_check(await _until(func(): return ui.store._staged.has("entry"), 30.0), "the file is checked and accepted: %s" % str(ui.store._staged.get("result", {}).get("reason", "")))
	await _wait(0.8)
	await _snap("importing_the_file", 20)
	var e: Dictionary = ui.store._staged.entry
	_check(e.id == _hat_hex(), "it is the same item: same id")
	var cached := ItemBaker.cached(e.item.recipe, {"max_tris": 2000})
	_check(str(cached.get("hash", "")) == _flag("hat_hash"), "Cy's machine built the same shape (hash %s)" % str(cached.get("hash", "")).left(8))
	ui.store._act_keep(e)
	await _until(func(): return WardrobeHub.seconds_until_change() <= 0.0, 5.0)
	ui.store._act_wear(e, true)
	_check(await _until(func(): return _made(Net.my_id()) == [e.id], 20.0), "Cy wears the imported hat")
	await _wait(0.8)
	ui.store.close_screen()
	ui.wardrobe.open("Accessories")
	await _wait(1.2)
	await _snap("cy_wearing_the_imported_hat", 20)
	ui.wardrobe.close()
	var ada := _peer("Ada")
	_check(await _until(func(): return _draws(ada, e.id), 20.0), "Ada's hat is on Ada for Cy too")
	_check(_denied.is_empty(), "the server changed nothing", str(_denied))
	_mark("cy_done")
	await _until(func(): return _marked("ben_done") and _marked("dee_done"), 120.0)
	_finish()

# --- dee: no window, a machine that cannot build the hat in time ------------------------------------------------------
func _role_dee() -> void:
	_check(await _until(func(): return _marked("ada_worn") and _peer("Ada") != 0 and _made(_peer("Ada")).size() == 1, 120.0), "Dee sees Ada's hat")
	var hex := _made(_peer("Ada"))[0]
	var bs := ShareHub.instance.bake_sync
	_check(await _until(func(): return bs.results.has(hex), 60.0), "Dee settled the hat with the server")
	_check(bs.results.get(hex, "") == "server", "her time budget is zero, so she took the server's mesh (%s)" % bs.results.get(hex, ""))
	_check(await _until(func(): return not WardrobeStore.item_of(hex).is_empty(), 20.0), "the item is in her store")
	_check(await _until(func(): return _draws(_peer("Ada"), hex), 20.0), "and drawn on Ada")
	var cached := ItemBaker.cached(WardrobeStore.item_of(hex).recipe, {"max_tris": 2000})
	_check(cached.get("ok", false) and str(cached.get("hash", "")) == _flag("hat_hash"), "with Ada's hash")
	_mark("dee_done")
	await _until(func(): return _marked("ben_done") and _marked("cy_done"), 120.0)
	_finish()

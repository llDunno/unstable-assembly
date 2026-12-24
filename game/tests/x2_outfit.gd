extends Node
## Wardrobe data tests: outfit round trip and hostile bytes, server checks piece by piece, item sanitiser and ids, validation,
## local storage, and the rig on a real character. Run: ./gd run -- --no-ui --no-save --wardrobe-dir=user://x2_outfit --test=res://tests/x2_outfit.gd
const C := preload("res://tests/x2_util.gd")

func _ready() -> void:
	await get_tree().process_frame
	_codec()
	_hostile()
	_sanitize()
	_items()
	_storage()
	_hiding()
	_recipe_whitelist()
	_hostile_features()
	_hub_limits()
	_hub_server_rules()
	await _rig()
	C.finish(get_tree(), "x2_outfit")

func _codec() -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 7
	var ok := true
	var biggest := 0
	for i in 300:
		var o := Outfit.random(rng)
		var b := o.to_bytes()
		biggest = maxi(biggest, b.size())
		var back := Outfit.from_bytes(b)
		if back == null or back.to_bytes() != b: ok = false
	C.check("random outfits survive encode and decode (300)", ok)
	var o := Outfit.new()
	for i in 10:
		var k := PackedByteArray(); k.resize(32); k.fill(i + 1)
		o.acc.append(C.custom_acc(k, "back"))
	var full := o.to_bytes()
	C.check("ten player-made accessories fit in 512 bytes", full.size() <= Outfit.MAX_BYTES, str(full.size()))
	C.check("typical look is far below the cap", biggest < 200, str(biggest))
	var again := Outfit.from_bytes(full)
	C.check("custom item ids round trip", again != null and again.acc.size() == 10 and again.acc[3].key == o.acc[3].key)
	var t := Outfit.from_text(o.to_text())
	C.check("text form round trips", t != null and t.same(o))
	var placed := Outfit.Acc.new(); placed.ox = -127; placed.oy = 60; placed.oz = 127; placed.yaw = 200; placed.tilt = 255; placed.sc = 255
	var xf := placed.placement()
	C.check("placement stays within 10 cm and 1.2 scale", xf.origin.length() <= 0.18 and absf(xf.basis.get_scale().x - 1.2) < 0.01, str(xf.origin))

func _hostile() -> void:
	var good := Outfit.new().to_bytes()
	C.check("exact outfit decodes", Outfit.from_bytes(good) != null)
	var shorter := good.slice(0, good.size() - 1)
	C.check("truncated outfit refused", Outfit.from_bytes(shorter) == null)
	var trailing := good.duplicate(); trailing.append(9)
	C.check("trailing byte refused", Outfit.from_bytes(trailing) == null)
	var wrong := good.duplicate(); wrong[0] = 9
	C.check("wrong version refused", Outfit.from_bytes(wrong) == null)
	var huge := PackedByteArray(); huge.resize(600)
	C.check("oversized refused", Outfit.from_bytes(huge) == null)
	var bad_kind := good.duplicate(); bad_kind[Outfit.FIXED_BYTES - 1] = 1; bad_kind.append(7)
	C.check("unknown accessory kind refused", Outfit.from_bytes(bad_kind) == null)
	var rng := RandomNumberGenerator.new(); rng.seed = 3
	var survived := true
	for i in 2000:
		var junk := PackedByteArray(); junk.resize(rng.randi_range(0, 120))
		for j in junk.size(): junk[j] = rng.randi() & 255
		if junk.size() > 0 and rng.randf() < 0.7: junk[0] = 1
		var r := Outfit.from_bytes(junk)
		if r != null: OutfitCheck.sanitize(r, {})
	C.check("2000 random byte strings neither crash nor hang", survived)

func _ctx(allow: Array = []) -> Dictionary:
	return {"max_acc": 10, "max_tris": 12000, "custom": func(hex: String) -> String: return "" if hex in allow else "it has not been checked yet"}

func _sanitize() -> void:
	var ids := WardrobeSource.accessory_ids()
	var hat: int = ids[0]
	var o := Outfit.new()
	o.body = 200; o.sliders = [99, -4, 8, 8, 8]; o.colours = [200, 70, 3, 3, 3, 3]; o.movement = 9
	var r := OutfitCheck.sanitize(o, _ctx())
	var c: Outfit = r.outfit
	C.check("values are clamped into range", c.body == Wardrobe.BODY_NAMES.size() - 1 and c.sliders[0] == 15 and c.sliders[1] == 0 and c.colours[0] == 11 and c.colours[1] == 23 and c.movement == 3, str([c.body, c.sliders, c.colours, c.movement]))
	C.check("each clamped colour is reported", (r.denials as Array).size() >= 2)
	var many := Outfit.new()
	for i in 14: many.acc.append(C.acc(ids[i % ids.size()], str(WardrobeSource.item(ids[i % ids.size()]).point)))
	var rm := OutfitCheck.sanitize(many, _ctx())
	C.check("never more than 10 accessories", (rm.outfit as Outfit).acc.size() <= 10)
	var four := Outfit.new()
	var head_id := 0
	for i in ids: if str(WardrobeSource.item(i).point) == "head_top": head_id = i; break
	for i in 4: four.acc.append(C.acc(head_id, "head_top"))
	var rf := OutfitCheck.sanitize(four, _ctx())
	C.check("three accessories at most on one point", (rf.outfit as Outfit).acc.size() == 3 and (rf.denials as Array).size() == 1, str(rf.denials))
	var hands := Outfit.new(); hands.acc.append(C.acc(head_id, "hand_l"))
	C.check("hand points refuse accessories", (OutfitCheck.sanitize(hands, _ctx()).outfit as Outfit).acc.is_empty())
	var wrong := Outfit.new(); wrong.acc.append(C.acc(head_id, "back"))
	var rw := OutfitCheck.sanitize(wrong, _ctx())
	C.check("a piece on the wrong point is dropped and named", (rw.outfit as Outfit).acc.is_empty() and "cannot be worn" in str(rw.denials[0]), str(rw.denials))
	var ghost := Outfit.new(); ghost.acc.append(C.acc(60000, "head_top")); ghost.acc.append(C.acc(head_id, "head_top"))
	var rg := OutfitCheck.sanitize(ghost, _ctx())
	C.check("an unknown id is replaced piece by piece, the rest stays", (rg.outfit as Outfit).acc.size() == 1 and (rg.denials as Array).size() == 1)
	var parts := Outfit.new(); parts.parts[2].id = 123
	C.check("unknown clothing part is reset", OutfitCheck.sanitize(parts, _ctx()).outfit.parts[2].id == 0)
	var budget := OutfitCheck.sanitize(many, {"max_acc": 10, "max_tris": 400, "custom": Callable()})
	C.check("triangle budget is enforced", OutfitCheck.triangles(budget.outfit) <= 400 and (budget.outfit as Outfit).acc.size() < (rm.outfit as Outfit).acc.size())

func _items() -> void:
	var item := C.sample_item()
	var id1 := WardrobeItem.id_of(WardrobeItem.sanitize(item))
	var reordered := {}
	for k in ["based_on", "wobble", "roles", "recipe", "point", "name", "v"]: reordered[k] = item[k]
	C.check("item id ignores key order", WardrobeItem.id_of(WardrobeItem.sanitize(reordered)) == id1)
	var edited := C.sample_item("Test cap 2")
	C.check("an edit is a new id", WardrobeItem.id_of(WardrobeItem.sanitize(edited)) != id1)
	var why := []
	var extra := item.duplicate(true); extra["script"] = "evil()"
	C.check("unknown field refused", WardrobeItem.sanitize(extra, why).is_empty())
	var imp := item.duplicate(true); imp.recipe.features.append({"id": 9, "type": "mesh_import", "p": {}})
	why = []
	C.check("mesh_import is never wearable", WardrobeItem.sanitize(imp, why).is_empty() and "imported" in str(why[0]))
	var deep := item.duplicate(true); var n: Dictionary = deep.recipe
	for i in 9: var nn := {}; n["x"] = nn; n = nn
	C.check("deep nesting refused", WardrobeItem.sanitize(deep).is_empty())
	var wrong_point := item.duplicate(true); wrong_point.point = "hand_l"
	C.check("hands cannot hold a worn item", WardrobeItem.sanitize(wrong_point).is_empty())
	var inf := item.duplicate(true); inf.recipe.features[0].p.size = [INF, 1, 1]
	C.check("non-finite numbers refused", WardrobeItem.sanitize(inf).is_empty())
	var named := item.duplicate(true); named.name = "<b>Evil</b>\nname [x]"
	C.check("names keep letters, digits and spaces only", WardrobeItem.sanitize(named).name == "bEvilbname x", str(WardrobeItem.sanitize(named).name))
	var rt := WardrobeItem.from_bytes(WardrobeItem.to_bytes(WardrobeItem.sanitize(item)))
	C.check("transfer bytes round trip to the same id", rt.ok and WardrobeItem.id_of(rt.item) == id1)
	C.check("garbage bytes are refused", not WardrobeItem.from_bytes("{not json".to_utf8_buffer()).ok)
	var ok := Wardrobe.validate(item)
	C.check("sample item validates", ok.ok and ok.tris > 0 and ok.tris <= 2000, str(ok.reason))
	var big := Wardrobe.validate(C.sample_item("Big", "head_top", 3.0))
	C.check("an oversized item is refused with the box named", not big.ok and "head top" in str(big.reason), str(big.reason))
	var team := Wardrobe.validate(C.sample_item("Pack", "back", 2.2), 0.6)
	C.check("team modes shrink the back box", not team.ok)
	var heavy := C.sample_item("Heavy")
	for i in 40: heavy.recipe.features.append({"id": 10 + i, "type": "sphere", "p": {"pos": [0, 0, 0], "size": [0.1, 0.1, 0.1]}, "sup": false})
	var hv := Wardrobe.validate(heavy)
	C.check("triangle limit is enforced", not hv.ok and "triangles" in str(hv.reason), str(hv.reason))
	var moved := C.sample_item("Moved")
	moved.recipe.features.append({"id": 20, "type": "move", "p": {"pos": [0.0, 0.1, 0.0], "scale": [0.5, 0.5, 0.5]}, "sup": false})
	var mv := Wardrobe.validate(moved)
	var plain := Wardrobe.validate(C.sample_item())
	C.check("a final move feature scales and shifts the item", mv.ok and (mv.aabb as AABB).size.x < (plain.aabb as AABB).size.x * 0.6, str([mv.aabb, plain.aabb]))
	var forge := C.sample_item("Forge only")
	forge.recipe.features.append({"id": 30, "type": "extrude", "p": {}, "sup": false})
	C.check("features the built-in baker lacks are explained", "Forge" in str(Wardrobe.validate(forge).reason))
	Wardrobe.set_baker(func(_r: Dictionary, _l: Dictionary) -> Dictionary: return {"ok": true, "mesh": null, "tris": 12, "aabb": AABB(Vector3(-0.1, -0.1, -0.1), Vector3(0.2, 0.2, 0.2)), "regions": 1, "reason": ""})
	C.check("an installed baker is used", Wardrobe.validate(forge).ok)
	Wardrobe.set_baker(Callable())

func _storage() -> void:
	WardrobeStore.reset()
	var share := ShareHub.instance
	share.store.use_folders("user://x2_outfit_items", "user://x2_outfit_cache")
	var item := C.sample_item("Stored")
	var id := Wardrobe.keep(item)
	C.check("keep returns the id and writes a file", id.size() == 32 and FileAccess.file_exists("%s/items/%s.wear" % [share.store.root(), Wardrobe.hex(id)]))
	WardrobeStore.reset(); share.store.use_folders("user://x2_outfit_items", "user://x2_outfit_cache")
	C.check("kept items load again", not WardrobeStore.item_of(Wardrobe.hex(id)).is_empty())
	var o := Outfit.new(); o.acc.append(C.custom_acc(id, "head_top")); o.colours[2] = 40
	C.check("saved outfit reports success", WardrobeStore.save_outfit("Work day", o) == "")
	var back := WardrobeStore.load_outfit("Work day")
	C.check("saved outfit comes back identical, custom item included", back != null and back.same(o))
	C.check("outfit list shows it", "Work day" in WardrobeStore.outfit_names())
	for i in 52: WardrobeStore.save_outfit("Look %d" % i, o)
	C.check("at most 50 outfits", WardrobeStore.outfit_names().size() <= Wardrobe.MAX_OUTFITS, str(WardrobeStore.outfit_names().size()))
	WardrobeStore.delete_outfit("Work day")
	C.check("an outfit can be deleted", not "Work day" in WardrobeStore.outfit_names())
	WardrobeStore.set_item_hidden(Wardrobe.hex(id), true); WardrobeStore.set_player_hidden("abc", true)
	WardrobeStore.reset(); WardrobeStore.load_all()
	C.check("hide lists persist", WardrobeStore.is_item_hidden(Wardrobe.hex(id)) and WardrobeStore.is_player_hidden("abc"))
	WardrobeStore.set_item_hidden(Wardrobe.hex(id), false)
	C.check("an item can be shown again", not WardrobeStore.is_item_hidden(Wardrobe.hex(id)))

func _hiding() -> void:
	WardrobeStore.reset()
	var key := Wardrobe.keep(C.sample_item("Hideable"))
	var ids := WardrobeSource.accessory_ids()
	var o := Outfit.new()
	o.acc.append(C.acc(ids[0], str(WardrobeSource.item(ids[0]).point)))
	o.acc.append(C.custom_acc(key, "head_top"))
	WardrobeHub.looks[777] = {"bytes": o.to_bytes(), "outfit": o}
	Looks.reset()
	C.check("another player's made items show by default", (WardrobeHub.view(777).outfit as Outfit).acc.size() == 2)
	WardrobeStore.set_item_hidden(Wardrobe.hex(key), true)
	var v := WardrobeHub.view(777)
	C.check("a hidden item disappears but the rest stays", (v.outfit as Outfit).acc.size() == 1 and not (v.outfit as Outfit).acc[0].is_custom())
	WardrobeStore.set_item_hidden(Wardrobe.hex(key), false)
	Config.set_setting("looks_show", "nobody")
	C.check("'nobody's made items' removes them from every look", (WardrobeHub.view(777).outfit as Outfit).custom_keys().is_empty() and (WardrobeHub.view(777).outfit as Outfit).acc.size() == 1)
	Config.set_setting("looks_show", "everyone")
	Config.set_setting("simple_looks", true)
	C.check("simple looks draw others without accessories", (WardrobeHub.view(777).outfit as Outfit).acc.is_empty())
	Config.set_setting("simple_looks", false)
	var p := PlayerInfo.new(); p.id = 777; p.alias = "zed"; p.disguise = ""
	Game.players[777] = p
	WardrobeStore.set_player_hidden("zed", true)
	C.check("hiding a player shows a plain look with no accessories", (WardrobeHub.view(777).outfit as Outfit).acc.is_empty())
	WardrobeStore.set_player_hidden("zed", false)
	p.disguise = "proto_box_a"
	C.check("a disguised player has no cosmetics in the view", (WardrobeHub.view(777).outfit as Outfit).acc.is_empty())
	p.disguise = ""; p.team = 1
	Looks.set_remote(["open", 2000, 12000, 10, "trim"])
	C.check("trim sets the team colour", WardrobeHub.view(777).team_color.is_equal_approx(PlayerInfo.TEAM_COLORS[1]))
	Looks.set_remote(["open", 2000, 12000, 10, "full"])
	C.check("full keeps head pieces only", (WardrobeHub.view(777).outfit as Outfit).acc.all(func(a: Outfit.Acc): return Wardrobe.POINTS[a.point] in ["head_top", "hair", "face"]))
	Looks.reset()
	Game.players.erase(777); WardrobeHub.looks.erase(777)

func _rig() -> void:
	var holder := Node3D.new(); add_child(holder)
	var av := Avatar.new(); holder.add_child(av)
	var id := Wardrobe.keep(C.sample_item("On body"))
	var ids := WardrobeSource.accessory_ids()
	var o := Outfit.new()
	o.acc.append(C.acc(ids[0], str(WardrobeSource.item(ids[0]).point)))
	o.acc.append(C.custom_acc(id, "head_top"))
	o.sliders = [15, 0, 12, 8, 8]
	var team := Color(0.95, 0.3, 0.28)
	av.set_view({"outfit": o, "team_color": team, "key": "a"}, 0)
	await get_tree().process_frame
	await get_tree().process_frame
	C.check("avatar draws both accessories", av.accessories_drawn() == 2, str(av.accessories_drawn()))
	C.check("sliders change the model scale only", av._model.scale.y > Avatar.SCALE and av._model.scale.x < Avatar.SCALE)
	var tris_near := int(av._model.get_meta("tris"))
	av.set_view({"outfit": o, "team_color": team, "key": "a"}, 2)
	await get_tree().process_frame
	av._lod_since -= 2000   ## the distance has stayed the same for more than a second
	av.set_view({"outfit": o, "team_color": team, "key": "a"}, 2)
	await get_tree().process_frame
	C.check("far detail builds a lighter character", int(av._model.get_meta("tris")) <= tris_near, str([tris_near, av._model.get_meta("tris")]))
	av.set_disguise("proto_box_a")
	C.check("a prop disguise hides every cosmetic", av.accessories_drawn() == 0 and not av._model.visible)
	av.set_disguise("")
	C.check("leaving the disguise shows them again", av.accessories_drawn() == 2)
	var o2 := o.copy(); o2.body = 3; o2.movement = 1
	av.set_view({"outfit": o2, "team_color": Color(0, 0, 0, 0), "key": "b"}, 0)
	await get_tree().process_frame
	await get_tree().process_frame
	C.check("changing the body rebuilds the character and keeps the look", av.skin == 3 and av.accessories_drawn() == 2, str([av.skin, av.accessories_drawn()]))
	C.check("a movement style rebuilds the animation tree", av.style == 1)
	var o3 := Outfit.default_for(Wardrobe.CLASSIC)
	o3.acc = o.acc
	av.set_view({"outfit": o3, "team_color": Color(0, 0, 0, 0), "key": "c"}, 0)
	await get_tree().process_frame
	await get_tree().process_frame
	C.check("an adult build is drawn with clothes and its animations", av.skin == Wardrobe.CLASSIC and av._ap != null and av._ap.has_animation("Walking_A"), str(av.skin))
	var o4 := o3.copy(); o4.colours[2] = 40
	C.check("the whole look is one skinned mesh with one material", av._skel.find_children("*", "MeshInstance3D", false, false).size() == 1)
	var m1 := WardrobeSource.to_x1(o3)
	C.check("the look as the character builder takes it keeps the colours", (WardrobeSource.to_x1(o4).colors as Array)[2] == 40 and (m1.colors as Array)[2] == o3.colours[2])
	holder.queue_free()

func _recipe_whitelist() -> void:
	var item := C.sample_item()
	var note := item.duplicate(true); note.recipe.features[0]["note"] = "free text"
	C.check("an unknown feature field is refused", WardrobeItem.sanitize(note).is_empty())
	var blob := item.duplicate(true); blob.recipe.features[0].p["blob"] = {"a": "x".repeat(8000)}
	C.check("a long string in a recipe is refused", WardrobeItem.sanitize(blob).is_empty())
	var prose := item.duplicate(true); prose.recipe.features[0].p["op"] = "visit my site and buy things"
	C.check("prose in a parameter is refused", WardrobeItem.sanitize(prose).is_empty())
	var odd := item.duplicate(true); odd.recipe.features[0]["type"] = "run_script"
	C.check("an unknown feature type is refused", WardrobeItem.sanitize(odd).is_empty())
	var top := item.duplicate(true); top.recipe["comment"] = "hello"
	var cleaned := WardrobeItem.sanitize(top)
	C.check("unknown recipe fields are dropped, so they never change the id", not cleaned.is_empty() and not cleaned.recipe.has("comment") and WardrobeItem.id_of(cleaned) == C.item_key(item))
	var labelled := item.duplicate(true)
	C.check("feature labels do not travel", not (WardrobeItem.sanitize(labelled).recipe.features[0] as Dictionary).has("name"))
	var wide := item.duplicate(true); wide.recipe.features[0].p["list"] = range(300)
	C.check("a huge list is refused", WardrobeItem.sanitize(wide).is_empty())
	var bytes := WardrobeItem.to_bytes(WardrobeItem.sanitize(item))
	C.check("a clean item stays small", bytes.size() < 1200, str(bytes.size()))

## Wrong types in parameters must come back as a refusal, never as a script error on the server.
func _hostile_features() -> void:
	var cases := {"c is a list": ["c", [1]], "c is a dictionary": ["c", {"a": 1}], "c is null": ["c", null], "c is text": ["c", "two"],
		"op is a list": ["op", [1]], "size is text": ["size", "big"], "pos has text": ["pos", [0, "x", 0]], "rot is a dictionary": ["rot", {"a": 1}]}
	for name: String in cases:
		var it := C.sample_item("Hostile")
		it.recipe.features[0].p[cases[name][0]] = cases[name][1]
		var r := Wardrobe.validate(it)
		C.check("hostile parameter (%s) is handled" % name, r.has("ok") and r.has("reason"), str(r))
	for v in [[1], {"a": 1}, "yes", 1, null]:
		var it := C.sample_item("Hostile")
		it.recipe.features[0]["sup"] = v
		C.check("hostile suppressed flag %s is refused" % str(v), WardrobeItem.sanitize(it).is_empty())
	var direct := C.sample_item("Direct")
	direct.recipe.features[0]["sup"] = [1]
	direct.recipe.features[0].p["c"] = [1]
	C.check("the baker itself survives hostile types", not WardrobeBake.bake_sample(direct.recipe).is_empty())

func _hub_limits() -> void:
	WardrobeStore.reset(); WardrobeStore.load_all()
	var hub := WardrobeHub
	# a client does not take the server's word for sizes
	Looks.set_remote(["bogus", 999, 2000000000, 77, "x"])
	var pol: Dictionary = hub.policy
	C.check("the client clamps a hostile policy", pol.level == "open" and pol.max_acc <= Wardrobe.MAX_ACC and pol.max_tris <= 100000 and pol.uniform == "none", str(pol))
	Looks.reset()
	# a refused look is sent again by itself
	hub._retry_at = -1.0
	hub._cl_deny([["Changes are limited"], true])
	C.check("a cooldown refusal schedules a resend", hub._retry_at > Time.get_ticks_msec() / 1000.0)
	hub._retry_at = -1.0
	hub._cl_deny([["Not allowed"]])
	C.check("another refusal does not", hub._retry_at < 0.0)
	# the refusals the server remembers are capped
	for i in WardrobeHub.MAX_REFUSED + 50: hub._refuse(4, "%064x" % i, "no")
	C.check("remembered refusals are capped", (hub._refused[4] as Dictionary).size() <= WardrobeHub.MAX_REFUSED, str((hub._refused[4] as Dictionary).size()))
	hub._refused.erase(4)
	# hiding an item hides it on others only
	var key := Wardrobe.keep(C.sample_item("Mine to keep"))
	var mine := Outfit.new(); mine.acc.append(C.custom_acc(key, "head_top"))
	var me := Net.my_id()
	hub.looks[me] = {"bytes": mine.to_bytes(), "outfit": mine}
	WardrobeStore.set_item_hidden(Wardrobe.hex(key), true)
	C.check("hiding an item never hides your own", (hub.view(me).outfit as Outfit).acc.size() == 1)
	WardrobeStore.set_item_hidden(Wardrobe.hex(key), false)
	hub.looks.erase(me)

func _hub_server_rules() -> void:
	var hub := WardrobeHub
	var share := ShareHub.instance
	WardrobeStore.reset(); WardrobeStore.load_all()
	var saved_args := Config.args.duplicate()
	Config.args["custom_looks"] = "open"
	hub._last_policy = ""
	hub._sv_tick(100.0)
	var item := WardrobeItem.sanitize(C.sample_item("Rules"))
	var res := ItemCodec.from_variant(item)
	var h: String = res.id
	share.server._store(res)
	var o := Outfit.new(); o.acc.append(C.custom_acc(h.hex_decode(), "head_top"))
	var now := Time.get_ticks_msec() / 1000.0
	hub._sv[5] = {"items": 0, "raw": o, "kit": null, "kit_session": -1, "last": -10.0, "joined": now - 5.0, "synced": -1, "sent": null}
	share.server._joined[5] = Time.get_ticks_msec() - 5000
	share.server._note_worn(5, h)
	hub._sv_apply(5, o, false)
	C.check("open level shows a made item", (hub.looks[5].outfit as Outfit).custom_keys().size() == 1)
	Config.args["custom_looks"] = "off"
	hub._sv_tick(now)
	C.check("switching to off strips it at once", (hub.looks[5].outfit as Outfit).custom_keys().is_empty())
	Config.args["custom_looks"] = "open"
	hub._sv_tick(now)
	C.check("switching back to open puts it back without a new look", (hub.looks[5].outfit as Outfit).custom_keys().size() == 1)
	Config.args["custom_looks"] = "settled"
	hub._sv_tick(now)
	C.check("settled: a new player's items wait", (hub.looks[5].outfit as Outfit).custom_keys().is_empty())
	share.server._joined[5] = Time.get_ticks_msec() - int(Wardrobe.SETTLE_SECONDS * 1000.0) - 2000
	hub._sv[5].joined = now - Wardrobe.SETTLE_SECONDS - 1.0
	hub._sv_tick(now)
	C.check("settled: the items appear by themselves after the wait", (hub.looks[5].outfit as Outfit).custom_keys().size() == 1)
	Config.args["custom_looks"] = "open"
	hub._sv_tick(now)
	share.server.lists.block_item(h, "Rules")
	share.server._hide_everywhere(h)
	hub._reapply_all()
	C.check("a host's block removes the item from the look at once", (hub.looks[5].outfit as Outfit).custom_keys().is_empty())
	share.server.lists.block_items.erase(h)
	Config.args = saved_args
	hub._sv.erase(5); hub.looks.erase(5); hub._last_policy = ""
	hub._publish_policy()

extends Node
## J1 review fixes: the server's mesh reaches the screen, time-budget refusals are not final and cost no strike, freed callbacks are skipped,
## the bake hash covers colour regions, the server's mesh is not handed out for any id, a full queue is answered "not now".
##   ./gd run -- --no-ui --no-save --wardrobe-dir=user://j1_fixes --test=res://tests/j1_fixes.gd
var fails := 0

func check(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print("[j1] ", "ok   " if ok else "FAIL ", what)

class Holder extends Node:
	var got := 0
	func ask(recipe: Dictionary) -> void:
		ItemBaker.request(recipe, {"max_tris": 2000}, func(_r: Dictionary): got += 1)
	func decode(bytes: PackedByteArray) -> void:
		ItemBaker.decode_async(bytes, func(_r: Dictionary): got += 1)

func _ready() -> void:
	ItemBaker.clear()
	_catalog()
	_slow()
	_server_rules()
	_digest()
	await _freed()
	await _bake_queue()
	print("[j1] j1_fixes: %d failed" % fails)
	print("[test] PASS j1_fixes" if fails == 0 else "[test] FAIL j1_fixes")
	get_tree().quit(1 if fails > 0 else 0)

## 1. The catalogue entry (what is drawn) follows the server's mesh.
func _catalog() -> void:
	var item := J1Util.hat_item("Catalog Hat")
	var hex := ItemCodec.id_of(item)
	var own := ItemBaker.bake(item.recipe, {"max_tris": 2000})
	check(own.ok, "the hat bakes")
	WardrobeStore.bank[hex] = item
	var id := WardrobeSource.register_dict(item, hex)
	check(id == "w:" + hex and WardrobeCatalog.rigid_geo(id, 0, "").tris() == own.tris, "registered from this machine's bake (%d triangles)" % own.tris)
	## the server's mesh: the same hat built with fewer segments, as another machine's different bake
	var other := J1Util.item_of(J1Util.hat_recipe(24), "Catalog Hat")
	var theirs := ItemBaker.bake(other.recipe, {"max_tris": 2000})
	check(theirs.ok and theirs.tris != own.tris, "the other machine's mesh has %d triangles" % theirs.tris)
	var un := ForgeWear.unpack(theirs.pack, 2000)
	check(un.ok, "its packed form reads")
	var bs := BakeSync.new()
	add_child(bs)
	bs._wait[hex] = {"item": item, "done": Callable(), "t": Time.get_ticks_msec(), "mesh": un, "server_hash": theirs.hash}
	bs._take_mesh(hex)
	check(ItemBaker.cached(item.recipe, {"max_tris": 2000}).tris == un.tris, "the baker's cache holds the server's mesh")
	var again := WardrobeSource.register_dict(item, hex)
	var drawn := WardrobeCatalog.rigid_geo(again, 0, "")
	check(again == id and drawn.tris() == un.tris and drawn.tris() != own.tris, "and the catalogue draws it too (%d triangles, was %d)" % [drawn.tris(), own.tris])
	bs.queue_free()
	WardrobeStore.bank.erase(hex)

func _heavy() -> Dictionary:
	var r := ForgeRecipe.new_recipe()
	var s := ForgeRecipe.add_feature(r, "sphere", {"size": [0.06, 0.06, 0.06], "seg": 32})
	ForgeRecipe.add_feature(r, "pattern", {"src": s, "kind": "linear", "count": 40, "step": [0.01, 0.0, 0.0]})
	return J1Util.item_of(r, "Spiky").get("recipe", {})

## 2. Time budgets.
func _slow() -> void:
	var rec := _heavy()
	var tight := ItemBaker.bake(rec, {"max_tris": 2000, "budget": "server", "per_feature_ms": 1, "total_ms": 1})
	check(not tight.ok and tight.get("slow", false) and ForgeWear.is_slow(tight.reason), "a starved bake is refused as slow: %s" % str(tight.reason).left(70))
	check(not ("time budget" in str(tight.reason)) and "ran out of time" in str(tight.reason), "the refusal says in plain words that time ran out")
	var fine := ItemBaker.bake(rec, {"max_tris": 2000, "budget": "client", "per_feature_ms": 20000, "total_ms": 20000})
	check(fine.ok, "the same recipe builds with a patient budget (%d triangles in %.0f ms)" % [fine.get("tris", 0), fine.get("ms", 0.0)])
	check(ItemBaker.bake(rec, {"max_tris": 2000, "budget": "client"}).ok, "and is answered from the cache for any budget afterwards")
	ItemBaker.clear()
	var a := ItemBaker.bake(rec, {"max_tris": 2000, "budget": "server", "per_feature_ms": 1, "total_ms": 1})
	var b := ItemBaker.bake(rec, {"max_tris": 2000, "budget": "client", "per_feature_ms": 20000, "total_ms": 20000})
	check(not a.ok and b.ok, "a refusal for lack of time under one budget is not served to another")
	ItemBaker.forget_slow()
	check(ItemBaker.cached(rec, {"max_tris": 2000, "budget": "server"}).is_empty() or ItemBaker.cached(rec, {"max_tris": 2000, "budget": "server"}).ok, "the slow refusal is forgotten on request")
	ItemBaker.clear()
	var empty := ForgeRecipe.new_recipe()
	ForgeRecipe.add_feature(empty, "box", {"size": [0.3, 0.3, 0.3]})
	ForgeRecipe.add_feature(empty, "box", {"size": [0.5, 0.5, 0.5], "op": "cut"})
	var hard := ItemBaker.bake(J1Util.item_of(empty).get("recipe", {}), {"max_tris": 2000})
	check(not hard.ok and not hard.get("slow", false) and ItemBaker.has(J1Util.item_of(empty).get("recipe", {}), {"max_tris": 2000}), "a refusal that is about the recipe is final and cached")

## 5, and the strike: the server's rules.
func _server_rules() -> void:
	var sv := ShareServer.new()
	var item := J1Util.hat_item("Rules Hat")
	var r := ItemCodec.from_variant(item)
	sv._store(r)
	var hex: String = r.id
	check(not sv.may_have(5, hex), "nobody may fetch the server's mesh of an item nobody wears or offered")
	sv._note_worn(5, hex)
	check(sv.may_have(6, hex), "it may once somebody wears it")
	sv.lists.block_items[hex] = true
	check(not sv.may_have(6, hex), "a blocked item's mesh is not handed out")
	sv.lists.block_items.erase(hex)
	check(not sv.may_have(6, "ab".repeat(32)), "nor is one the server does not know")
	var was := Net.active
	Net.active = true
	sv._ingested(7, hex, {"ok": false, "reason": "the pattern feature ran out of time (more than 150 ms for one step)"}, 0, PackedByteArray(), 1)
	check(not sv._strikes.has(7), "running out of time is no strike against the player")
	sv._ingested(7, hex, {"ok": false, "reason": "the shape has no surface"}, 0, PackedByteArray(), 1)
	check(sv._strikes.has(7), "a really bad item still is")
	Net.active = was
	sv.free()

## 4. The hash covers colour regions.
func _digest() -> void:
	var top := J1Util.hat_recipe(48, 0.16)
	var under := J1Util.hat_recipe(48, 0.16)
	for f: Dictionary in under.features:
		if f.type == "paint": f.p = {"face": {"n": [0, -1, 0], "c": [0, 0.0, 0], "p": true}, "c": 1}
	var a := ItemBaker.bake(J1Util.item_of(top).get("recipe", {}), {"max_tris": 2000})
	var b := ItemBaker.bake(J1Util.item_of(under).get("recipe", {}), {"max_tris": 2000})
	check(a.ok and b.ok and a.tris == b.tris and a.regions == b.regions, "two hats painted on different faces have the same triangles and regions")
	check(a.hash != b.hash, "and different hashes (%s, %s)" % [str(a.hash).left(8), str(b.hash).left(8)])
	var again := ItemBaker.bake(J1Util.item_of(top).get("recipe", {}), {"max_tris": 2000})
	ItemBaker.clear()
	var third := ItemBaker.bake(J1Util.item_of(top).get("recipe", {}), {"max_tris": 2000})
	check(again.hash == a.hash and third.hash == a.hash, "a rebuild of the same hat has the same hash")

## 3. A freed owner's callbacks are skipped.
func _freed() -> void:
	ItemBaker.clear()
	var h := Holder.new()
	add_child(h)
	h.ask(J1Util.hat_item("Freed Hat").recipe)
	check(ItemBaker.busy(), "a bake is pending")
	h.free()
	await ItemBaker.wait_idle(get_tree())
	check(not ItemBaker.busy(), "it finished without anyone left to tell (no script error)")
	var h2 := Holder.new()
	add_child(h2)
	h2.ask(J1Util.hat_item("Freed Hat").recipe)
	check(h2.got == 1, "an answer that is already cached still reaches a living owner")
	h2.queue_free()
	var h3 := Holder.new()
	add_child(h3)
	h3.decode(ItemCodec.encode(J1Util.hat_item("Freed Hat Two")))
	h3.free()
	await ItemBaker.wait_idle(get_tree())
	check(not ItemBaker.busy(), "a file being decoded for a window that closed does nothing when it is done")

## 6. The queue.
func _bake_queue() -> void:
	var item := J1Util.hat_item("Queue Hat")
	var other := J1Util.item_of(J1Util.hat_recipe(24), "Queue Hat")
	var theirs := ItemBaker.bake(other.recipe, {"max_tris": 2000})
	var bs := BakeSync.new()
	add_child(bs)
	var sent := []
	bs._out = func(peer: int, d: Array): sent.append([peer, d])
	var raw := ItemCodec.id_of(item).hex_decode()
	for i in BakeSync.MAX_QUEUE + 2: bs._answer(9, raw, "x", false, theirs)
	var busy := sent.filter(func(s): return s[1][2] == BakeSync.BUSY and not s[1][3])
	var sends := sent.filter(func(s): return s[1][3])
	check(sends.size() == BakeSync.MAX_QUEUE and busy.size() == 2 and bs.counts.meshes_sent == BakeSync.MAX_QUEUE, "after %d queued meshes the next ones are answered 'busy', not promised (%d sends, %d busy, counter %d)" % [BakeSync.MAX_QUEUE, sends.size(), busy.size(), bs.counts.meshes_sent])
	## the client side: 'busy' keeps the wait alive and asks again later
	var id := raw.hex_encode()
	var cl := BakeSync.new()
	add_child(cl)
	cl._wait[id] = {"item": item, "done": Callable(), "t": Time.get_ticks_msec(), "h": "x", "tries": 0, "retry_at": 0}
	cl._cl_answer([raw, false, BakeSync.BUSY, false])
	check(cl._wait.has(id) and int(cl._wait[id].retry_at) > 0 and int(cl._wait[id].tries) == 1, "a 'busy' answer keeps the client waiting and schedules a new request")
	bs.queue_free(); cl.queue_free()

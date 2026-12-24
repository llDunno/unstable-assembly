extends Node
## Forge wearables end to end, server half (j1_e2e.sh): a dedicated server with a share folder and a Forge bench for Ada. It stays until
## --expect players came and left, keeps the players on fixed spots, and at the end checks what it holds and what BakeSync did.
var _fails := 0
var _checks := 0
var _seen_max := 0
var _bench := 0
var _validated: Array = []
var _benches := {}     ## name -> bench prop id
var _still := {}       ## name -> [last y, seconds not moving]

func _check(ok: bool, what: String, detail := "") -> void:
	_checks += 1
	print("[j1] ", "ok   " if ok else "FAIL ", what, "" if ok or detail == "" else "  " + detail)
	if not ok: _fails += 1

func _ready() -> void:
	get_tree().create_timer(float(Config.args.get("deadline", 300.0))).timeout.connect(func(): print("[j1] FAIL server timeout"); get_tree().quit(1))
	await get_tree().process_frame
	ShareHub.instance.server.item_validated.connect(func(peer, id, ok, why): _validated.append([peer, id, ok, why]))
	var expect := int(Config.args.get("expect", 4))
	while true:
		await get_tree().create_timer(0.3).timeout
		for p: PlayerInfo in Game.players.values():
			if not (p.name in ["Ada", "Ben"]) or _benches.has(p.name) or not p.ready or not p.alive or Game.world == null: continue
			var st: Array = _still.get_or_add(p.name, [-999.0, 0.0])
			st[1] = st[1] + 0.3 if absf(p.position.y - st[0]) < 0.001 else 0.0
			st[0] = p.position.y
			if st[1] >= 2.0:
				var bench := Game.world.props.spawn("forge_bench", Transform3D(Basis(Vector3.UP, 0.3), p.position + Vector3(1.4, 0.45, -0.6)), p.id, true)
				_benches[p.name] = bench.pid
				print("[j1] server: bench %d placed for %s" % [bench.pid, p.name])
		_seen_max = maxi(_seen_max, Game.players.size())
		if _seen_max >= expect and Game.players.is_empty(): break
	await get_tree().create_timer(0.5).timeout
	var sv := ShareHub.instance.server
	var hats := sv.items.keys().filter(func(h: String): return sv.items[h].name == "Round Hat")
	_check(hats.size() == 1, "server: holds Ada's Round Hat once (%d)" % hats.size())
	if not hats.is_empty():
		var id: String = hats[0]
		var item: Dictionary = sv.items[id].item
		_check(int(sv.items[id].tris) > 100 and int(sv.items[id].tris) <= 2000, "server: the hat has %d triangles, inside the limit" % int(sv.items[id].tris))
		_check(ForgeWear.is_forge(item.recipe) and (item.recipe.features as Array).any(func(f): return f.type == "revolve") and (item.recipe.features as Array).any(func(f): return f.type == "round") and (item.recipe.features as Array).any(func(f): return f.type == "sketch"), "server: its recipe is the Forge's own: sketch, revolve and round")
		var r := ItemBaker.cached(item.recipe, {"max_tris": 2000})
		_check(r.get("ok", false) and not r.get("pack", PackedByteArray()).is_empty(), "server: it baked the hat on a worker thread and kept the compact mesh")
		_check(r.get("simplified_from", 0) > 2000, "server: the model had %d triangles and was simplified to %d" % [r.get("simplified_from", 0), r.get("tris", 0)])
		var flag := FileAccess.open(str(Config.args.get("flags", "scratch/j1")).path_join("server_hash"), FileAccess.WRITE)
		flag.store_string(str(r.get("hash", "")))
	var bs := ShareHub.instance.bake_sync
	print("[j1] server: bake sync ", bs.counts, " baker ", ItemBaker.stats)
	_check(bs.counts.checked >= 3, "server: clients compared their bake with the server's (%d checks)" % bs.counts.checked)
	_check(bs.counts.meshes_sent >= 2, "server: two clients could not match the bake and got the server's mesh (%d)" % bs.counts.meshes_sent)
	_check(_validated.filter(func(v): return v[2]).size() >= 1, "server: the item was accepted")
	_check(_validated.filter(func(v): return not v[2]).is_empty(), "server: nothing was refused", str(_validated.filter(func(v): return not v[2])))
	print("[j1] ", "PASS" if _fails == 0 else "FAIL", " j1_e2e server: %d checks, %d failed" % [_checks, _fails])
	get_tree().quit(1 if _fails else 0)

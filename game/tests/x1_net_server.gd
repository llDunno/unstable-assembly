extends Node
## Server half of tests/x1_net.sh: a dedicated server reads the wardrobe catalog (no Mesh may exist), cleans outfits that
## clients send as bytes and answers with what it kept. Message 396 in, 397 out (test-only ids from the reserved range).
const MSG_OUTFIT := 396
const MSG_RESULT := 397
var fails := 0
var served := 0

func _check(ok: bool, what: String) -> void:
	print("[x1_net_server] ", "ok   " if ok else "FAIL ", what)
	if not ok: fails += 1

func _ready() -> void:
	get_tree().create_timer(70.0).timeout.connect(func() -> void: print("[x1_net_server] FAIL timeout"); get_tree().quit(1))
	_check(Net.is_dedicated(), "running as a dedicated server")
	var meshes := 0
	for id in WardrobeCatalog.all_ids():
		if WardrobeCatalog.item(id)["mesh"] != null: meshes += 1
	_check(meshes == 0, "no item carries a Mesh on the dedicated server")
	_check(WardrobeCatalog.all_ids().size() == 74, "74 items readable")
	print("[x1_net_server] digest ", WardrobeCatalog.digest())
	Net.on_server(MSG_OUTFIT, _on_outfit, [TYPE_PACKED_BYTE_ARRAY], 20.0, false)
	Game.player_removed.connect(func(_p: PlayerInfo) -> void:
		if served >= 4: print("[x1_net_server] served ", served, " outfits, fails ", fails); get_tree().quit(1 if fails > 0 else 0))

func _on_outfit(peer: int, d: Array) -> void:
	var text := (d[0] as PackedByteArray).get_string_from_utf8()
	var js := JSON.new()
	var parsed: Variant = js.data if js.parse(text) == OK else null   # no engine error log for garbage
	var r := OutfitClean.clean(parsed)
	served += 1
	var out := {"tris": r["tris"], "acc": r["acc"], "rej": (r["rejects"] as Array).size(), "digest": WardrobeCatalog.digest(), "body": r["outfit"]["body"]}
	Net.send(peer, MSG_RESULT, [JSON.stringify(out)])

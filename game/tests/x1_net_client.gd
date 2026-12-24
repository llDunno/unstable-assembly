extends Node
## Client half of tests/x1_net.sh: sends a ready outfit and three hostile payloads, checks the dedicated server's answers
## and that the catalog digest equals this machine's.
const MSG_OUTFIT := 396
const MSG_RESULT := 397
var replies: Array = []
var fails := 0

func _check(ok: bool, what: String) -> void:
	print("[x1_net_client] ", "ok   " if ok else "FAIL ", what)
	if not ok: fails += 1

func _ready() -> void:
	get_tree().create_timer(40.0).timeout.connect(func() -> void: print("[x1_net_client] FAIL timeout"); get_tree().quit(1))
	Net.on_client(MSG_RESULT, func(d: Array) -> void: replies.append(JSON.parse_string(d[0])))
	Game.session_ready.connect(_run.call_deferred)

func _send(payload: PackedByteArray) -> Dictionary:
	var n := replies.size()
	Net.to_server(MSG_OUTFIT, [payload])
	var t0 := Time.get_ticks_msec()
	while replies.size() == n and Time.get_ticks_msec() - t0 < 4000: await get_tree().process_frame
	return replies[n] if replies.size() > n else {}

func _run() -> void:
	var lab: Dictionary = CharBuilder.normalize(WardrobeCatalog.outfits()[2])
	var mine := CharBuilder.cost(lab)
	var r := await _send(JSON.stringify(lab).to_utf8_buffer())
	_check(not r.is_empty() and int(r["tris"]) == int(mine["tris"]) and int(r["acc"]) == int(mine["acc"]), "ready outfit: server counts %s triangles, client %s" % [r.get("tris"), mine["tris"]])
	_check(int(r.get("rej", -1)) == 0, "ready outfit loses nothing")
	_check(int(r.get("digest", 0)) == WardrobeCatalog.digest(), "catalog digest equals the server's (%d)" % WardrobeCatalog.digest())
	var many: Array = []
	for i in 30: many.append({"id": "back_pack", "point": "back"})
	r = await _send(JSON.stringify({"body": 77, "acc": many, "parts": {"top": {"id": "../../etc/passwd"}}}).to_utf8_buffer())
	_check(int(r.get("acc", 99)) <= 3 and int(r.get("rej", 0)) >= 20, "hostile accessory flood is cut to the limits (kept %s, rejected %s)" % [r.get("acc"), r.get("rej")])
	r = await _send(JSON.stringify({"acc": [{"id": "head_hardhat", "point": null}, {"id": "head_cap", "point": 5}, {"id": "head_cap", "point": [1]}]}).to_utf8_buffer())
	_check(not r.is_empty() and int(r.get("acc", -1)) >= 1, "non-string accessory points are answered, not fatal (kept %s)" % r.get("acc"))
	r = await _send("}{ not json \u0000".to_utf8_buffer())
	_check(int(r.get("rej", 0)) >= 1 and int(r.get("tris", -1)) == 0, "garbage bytes give the default look")
	var deep := "[".repeat(300) + "]".repeat(300)
	r = await _send(deep.to_utf8_buffer())
	_check(not r.is_empty(), "deeply nested input is answered")
	print("[x1_net_client] ", "PASS" if fails == 0 else "FAIL %d" % fails)
	get_tree().quit(1 if fails > 0 else 0)

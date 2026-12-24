extends Node
## Team P2 tool: what the player reads. Every hint of every item handler goes through ToolKeys.words and says no LMB / RMB / MMB / {action} afterwards (the HUD line,
## the spawn menu tips; none longer than 140 characters but the lab piece tool of another team), the first-run toasts and the wire tool's own hint say the same words, and a rebound key is named.
##   ./gd run -- --host --map=meadow --port=P --no-save --no-ui --test=res://tests/pl2_hints.gd
var fails := 0

func check(name: String, ok: bool, detail := "") -> void:
	if ok: print("[pl2h] ok   ", name, "  ", detail)
	else: fails += 1; print("[pl2h] FAIL ", name, "  ", detail)

func _ready() -> void:
	get_tree().create_timer(120.0).timeout.connect(func() -> void: print("[pl2h] FAIL timeout"); get_tree().quit(2))
	_run.call_deferred()

func _bad(t: String) -> bool: return t.contains("LMB") or t.contains("RMB") or t.contains("MMB") or t.contains("{") or t.contains("}")

func _run() -> void:
	while Game.world == null or Game.me() == null or not Game.me().ready or Game.world.players == null or Game.world.players.local == null: await get_tree().process_frame
	var w: World = Game.world
	await get_tree().create_timer(1.0).timeout
	var items: Array[String] = ["prop:proto_box_a", "block:planks", "vehicle:car"]
	for t: String in Registry.TOOLS: items.append("tool:" + t)
	for k: String in Registry.WEAPONS: items.append("weapon:" + k)
	var seen := 0; var bad := []
	for it: String in items:
		var h := w.handler_for(it)
		if h == null: continue
		var raw := h.hint(it)
		if raw == "": continue
		seen += 1
		var t := ToolKeys.words(raw)
		if _bad(t) or (t.length() > 140 and it != "tool:ramp"): bad.append("%s: %s" % [it, t])
	check("every hint is in words (%d hints)" % seen, bad.is_empty() and seen > 20, str(bad))
	check("the spawn hint says Left click", ToolKeys.words("LMB spawn").begins_with("Left click"), ToolKeys.words("LMB spawn"))
	# the snap key is a comma: named in a sentence
	var ph := w.handler_for("prop:proto_box_a")
	var sh := ToolKeys.words(ph.hint("prop:proto_box_a"))
	check("the snap key reads Comma, not a bare sign", sh.contains("hold Comma to line up") and not sh.contains("hold , "), sh)
	Config.set_setting("bind_snap", KEY_B)
	check("a rebound key is named by its letter", ToolKeys.words("hold {snap} to line up") == "hold B to line up", ToolKeys.words("hold {snap} to line up"))
	Config.set_setting("bind_snap", KEY_COMMA)
	Config.set_setting("bind_reload", KEY_PERIOD)
	check("a rebound key is named by its word", ToolKeys.words("{reload} rotate") == "Period rotate", ToolKeys.words("{reload} rotate"))
	Config.set_setting("bind_reload", KEY_R)
	# the first-run toast and the wire tool's own hints
	var src := FileAccess.get_file_as_string("res://ui/ui_root.gd")
	check("the first-run toast goes through ToolKeys.words", src.contains('ToolKeys.words("LMB break\\nRMB place")'))
	var wsrc := FileAccess.get_file_as_string("res://logic/wire_tool.gd")
	check("the wire tool hints go through ToolKeys.words", wsrc.contains('ToolKeys.words("LMB select') and wsrc.contains('ToolKeys.words("RMB cancel")'))
	print("[pl2h] ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	get_tree().quit(0 if fails == 0 else 1)

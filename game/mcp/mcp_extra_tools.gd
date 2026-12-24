class_name McpExtraTools
extends RefCounted
## Tools of features that belong to other teams. Their schemas are defined here; each is listed only while its feature
## exists in this game: the modeler (World.forge, branch agent/M), blueprints and Game Master actions (providers that the
## feature registers with AiAccess.add_provider, see docs/MCP.md section 9). Nothing here reaches into their internals
## except through the few calls named below.
const V3 := McpTools.V3
static var test_forge: Object   ## tests only: stands in for World.forge

var a: AiAccess

static func register(access: AiAccess) -> void:
	var t := McpExtraTools.new()
	t.a = access
	t._forge_tools(); t._blueprint_tools(); t._gm_tools(); t._cart_tools()

static func forge() -> Object:
	if test_forge != null: return test_forge
	var w := Game.world
	return w.get("forge") if w != null else null

func _provider(id: String) -> Object: return a.reg.providers.get(id)

# --- modeler -------------------------------------------------------------------------------------------------------
func _forge_tools() -> void:
	var needs := func() -> bool: return forge() != null
	var model := {"model": {"type": "integer", "description": "model id of an open Forge model"}}
	a.reg.add({"name": "forge_get", "title": "Read a model recipe", "area": "modeler", "read_only": true, "untrusted": true, "needs": needs, "fn": _forge_get,
		"description": "The recipe (the list of features) of a model the player has open at a Forge bench.",
		"schema": {"type": "object", "properties": model, "required": ["model"], "additionalProperties": false}})
	a.reg.add({"name": "forge_apply", "title": "Edit a model", "area": "modeler", "needs": needs, "fn": _forge_apply,
		"description": "Apply up to 32 recipe operations to an open model (see docs://forge-features). Returns one result per operation and the features the kernel flagged. The model is edited exactly as the player's own editing would.",
		"schema": {"type": "object", "properties": {"model": model.model, "ops": {"type": "array", "items": {"type": "object"}, "minItems": 1, "maxItems": 32}}, "required": ["model", "ops"], "additionalProperties": false}})
	a.reg.add({"name": "forge_measure", "title": "Measure a model", "area": "modeler", "read_only": true, "needs": needs, "fn": _forge_measure,
		"description": "Size, volume, mass, triangle count and hull count as far as the last rebuild knows them, plus flagged features.",
		"schema": {"type": "object", "properties": model, "required": ["model"], "additionalProperties": false}})
	a.reg.add({"name": "forge_bake", "title": "Bake a model into a prop", "area": "modeler", "needs": needs, "fn": _forge_bake,
		"confirm": func(x: Dictionary) -> String: return "The AI wants to bake model %d into a prop named '%s'. Allow it?" % [x.model, McpText.clean(str(x.get("name", "")), 32)],
		"description": "Turn a model into a spawnable physics prop with the given name (the player confirms in the game).",
		"schema": {"type": "object", "properties": {"model": model.model, "name": {"type": "string", "minLength": 1, "maxLength": 32}}, "required": ["model", "name"], "additionalProperties": false}})
	a.reg.add({"name": "forge_features", "title": "Modeler feature list", "area": "modeler", "read_only": true, "needs": needs, "fn": func(_x: Dictionary) -> Dictionary: return {"ok": true, "message": "features", "text": forge_docs()},
		"description": "The kinds of features and operations the modeler accepts (same text as docs://forge-features).", "schema": McpTools.NONE})

func _cm(args: Dictionary) -> Dictionary:
	var f := forge()
	var cm: Variant = f.cmodels.get(int(args.model)) if f != null else null
	return cm if cm is Dictionary else {}

func _permit(tool: String) -> Dictionary: return await a.act("permit", {"tool": tool})

static func script_of(path: String) -> Variant:
	return load(path) if ResourceLoader.exists(path) else null

static func forge_docs() -> String:
	var s: Variant = script_of("res://forge/forge_schema.gd")
	if s == null: return "The modeler is not part of this game."
	var c: Dictionary = (s as Script).get_script_constant_map()
	var lines := PackedStringArray(["# Modeler features", "", "A recipe is a list of features; forge_get shows one. Operations (op field of a solid feature): %s." % ", ".join(c.get("OPS", [])),
		"Primitive kinds: %s." % ", ".join(c.get("PRIM", [])), "Limits: at most %d features, %d bytes of recipe, size %s to %s metres, coordinates within %s." % [c.get("MAX_FEATURES", 0), c.get("MAX_RECIPE_BYTES", 0), c.get("MIN_SIZE", 0), c.get("MAX_SIZE", 0), c.get("MAX_COORD", 0)], "", "Feature types and their parameters:"])
	var specs: Dictionary = c.get("SPECS", {})
	for k in specs: lines.append("- %s: %s" % [k, JSON.stringify(McpJson.safe(specs[k]))])
	return "\n".join(lines)

func _forge_get(args: Dictionary) -> Dictionary:
	var cm := _cm(args)
	if cm.is_empty(): return {"ok": false, "message": "model %d is not open: the player opens it at a Forge bench first" % int(args.model)}
	var p := await _permit("forge_get")
	if not p.get("ok", false): return p
	var f := forge()
	return {"ok": true, "message": "model %d, edit %d" % [int(args.model), int(cm.get("seq", 0))], "name": McpText.untrusted(str(cm.get("name", "")), 32), "seq": cm.get("seq", 0),
		"recipe": McpJson.wrap_names(McpJson.safe(f.view_recipe(int(args.model))))}

func _forge_apply(args: Dictionary) -> Dictionary:
	var cm := _cm(args)
	if cm.is_empty(): return {"ok": false, "message": "model %d is not open: the player opens it at a Forge bench first" % int(args.model)}
	var p := await _permit("forge_apply")
	if not p.get("ok", false): return p
	var f := forge()
	var recipe: Dictionary = f.view_recipe(int(args.model)).duplicate(true)
	var apply_script: Variant = script_of("res://forge/forge_recipe.gd")
	var results: Array = []
	var sent := 0
	for i in args.ops.size():
		var op: Variant = args.ops[i]
		if not op is Dictionary or not op.has("o"): results.append({"index": i, "ok": false, "error": "an operation is an object with an 'o' field"}); continue
		var verdict: Dictionary = {"ok": true}
		if apply_script != null: verdict = apply_script.apply(recipe, op, 1000)
		if not verdict.get("ok", false): results.append({"index": i, "ok": false, "error": McpText.clean(str(verdict.get("err", "refused")), 160)}); continue
		if int(f.send_op(int(args.model), op)) == 0: results.append({"index": i, "ok": false, "error": "could not be sent"}); continue
		sent += 1
		results.append({"index": i, "ok": true, "id": verdict.get("id", 0)})
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 8000 and not (cm.pending.is_empty() and not cm.get("dirty", false) and not cm.get("rebuilding", false)): await a.get_tree().process_frame
	var flagged := {}
	for k in cm.get("errors", {}): flagged[str(k)] = McpText.clean(str(cm.errors[k]), 160)
	return {"ok": sent > 0, "message": "%d of %d operations sent%s" % [sent, args.ops.size(), "; %d feature(s) flagged" % flagged.size() if not flagged.is_empty() else ""], "results": results, "flagged": flagged}

func _forge_measure(args: Dictionary) -> Dictionary:
	var cm := _cm(args)
	if cm.is_empty(): return {"ok": false, "message": "model %d is not open" % int(args.model)}
	var p := await _permit("forge_measure")
	if not p.get("ok", false): return p
	var info: Variant = cm.get("info", {})
	return {"ok": true, "message": "last rebuild of model %d" % int(args.model), "measure": McpJson.safe(info), "flagged": McpJson.safe(cm.get("errors", {}))}

func _forge_bake(args: Dictionary) -> Dictionary:
	var cm := _cm(args)
	if cm.is_empty(): return {"ok": false, "message": "model %d is not open" % int(args.model)}
	var p := await _permit("forge_bake")
	if not p.get("ok", false): return p
	var net: Variant = script_of("res://forge/forge_net.gd")
	if net == null: return {"ok": false, "message": "the modeler is not part of this game"}
	var id: int = (net as Script).get_script_constant_map().get("BAKE_REQ", -1)
	Net.to_server(id, [int(args.model), str(args.name), true])
	return {"ok": true, "message": "bake requested; the new prop appears in the spawn menu when the server has built it"}

# --- blueprints (provider "blueprints") -----------------------------------------------------------------------------
func _blueprint_tools() -> void:
	var needs := func() -> bool: return _provider("blueprints") != null
	a.reg.add({"name": "blueprint_list", "title": "List blueprints", "area": "build", "read_only": true, "untrusted": true, "needs": needs, "fn": _bp_list,
		"description": "Blueprints the player can place: saved structures of blocks and props.", "schema": McpTools.NONE})
	a.reg.add({"name": "blueprint_place", "title": "Place a blueprint", "area": "build", "needs": needs, "fn": _bp_place,
		"description": "Place a saved blueprint at a position (the player's building rights apply, so the same reach limits).",
		"schema": {"type": "object", "properties": {"name": {"type": "string", "maxLength": 60}, "pos": V3, "yaw": {"type": "number"}}, "required": ["name", "pos"], "additionalProperties": false}})
	a.reg.add({"name": "blueprint_save", "title": "Save a blueprint", "area": "build", "needs": needs, "fn": _bp_save,
		"description": "Save the box between two corners (blocks and props) as a blueprint with a name.",
		"schema": {"type": "object", "properties": {"name": {"type": "string", "minLength": 1, "maxLength": 40}, "from": V3, "to": V3}, "required": ["name", "from", "to"], "additionalProperties": false}})

func _bp_list(_x: Dictionary) -> Dictionary:
	var p := await _permit("blueprint_list")
	if not p.get("ok", false): return p
	var r: Dictionary = await _provider("blueprints").ai_blueprint_list()
	return McpJson.wrap_names(r)

func _bp_place(x: Dictionary) -> Dictionary:
	var p := await _permit("blueprint_place")
	if not p.get("ok", false): return p
	return await _provider("blueprints").ai_blueprint_place(str(x.name), Vector3(x.pos.x, x.pos.y, x.pos.z), float(x.get("yaw", 0.0)))

func _bp_save(x: Dictionary) -> Dictionary:
	var p := await _permit("blueprint_save")
	if not p.get("ok", false): return p
	return await _provider("blueprints").ai_blueprint_save(str(x.name), Vector3(x.from.x, x.from.y, x.from.z), Vector3(x.to.x, x.to.y, x.to.z))

# --- Game Master (provider "gm") -----------------------------------------------------------------------------------------
func _gm_tools() -> void:
	a.reg.add({"name": "gm_action", "title": "Game Master action", "area": "gm", "needs": func() -> bool: return _provider("gm") != null, "fn": _gm,
		"confirm": func(x: Dictionary) -> String: return "The AI wants to run the Game Master action '%s'. Allow it?" % McpText.clean(str(x.action), 40),
		"description": "Run one of the actions on the player's Game Master hotbar (only if the player has that seat). The player confirms every time. Actions: " + ", ".join(MxGm.ACTIONS.map(func(d: Dictionary): return d.id)) + ". The announce action takes args {text}.",
		"schema": {"type": "object", "properties": {"action": {"type": "string", "maxLength": 40}, "args": {"type": "object"}}, "required": ["action"], "additionalProperties": false}})

func _gm(x: Dictionary) -> Dictionary:
	return await a.act("provider", {"provider": "gm", "tool": "gm_action", "args": {"action": x.action, "args": x.get("args", {})}})

# --- cartridges (provider "carts") -------------------------------------------------------------------------------------------
func _cart_tools() -> void:
	var needs := func() -> bool: return _provider("carts") != null
	a.reg.add({"name": "cartridge_list", "title": "List cartridges", "area": "build", "read_only": true, "untrusted": true, "needs": needs, "fn": _cart_list,
		"description": "The game modes in files (cartridges) on this server, with where they play and whether they are approved.", "schema": McpTools.NONE})
	a.reg.add({"name": "cartridge_play", "title": "Start a cartridge", "area": "build", "needs": needs, "fn": _cart_play,
		"confirm": func(x: Dictionary) -> String: return "The AI wants to restart the server and play the cartridge '%s'. Allow it?" % McpText.clean(str(x.name), 40),
		"description": "Restart the world as an approved cartridge. Only works for the host or an admin, and the player confirms every time.",
		"schema": {"type": "object", "properties": {"name": {"type": "string", "maxLength": 40}}, "required": ["name"], "additionalProperties": false}})

func _cart_list(_x: Dictionary) -> Dictionary:
	return McpJson.wrap_names(await a.act("provider", {"provider": "carts", "tool": "cartridge_list", "args": {}}))

func _cart_play(x: Dictionary) -> Dictionary:
	return await a.act("provider", {"provider": "carts", "tool": "cartridge_play", "args": {"name": x.name}})

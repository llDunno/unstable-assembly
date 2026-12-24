class_name McpResources
extends RefCounted
## Resources: documents, catalogues and what the player sees. All read-only. World data is only served while the server
## allows AI access for this player; documents are always served.

func _world_ok(a: AiAccess) -> bool: return a.policy.allowed and a.in_game()

func list(a: AiAccess) -> Array:
	var out: Array = [
		_r("docs://blocklua", "BlockLua language and chip API", "text/markdown"), _r("docs://gadgets", "Gadget kinds, ports and settings", "text/markdown"),
		_r("docs://tools", "Tools and limits", "text/markdown"), _r("catalog://blocks", "Block keys", "application/json"),
		_r("catalog://gadgets", "Gadget props", "application/json"), _r("catalog://props", "Prop categories (use catalog_search or catalog://props/<category>)", "application/json")]
	if McpExtraTools.forge() != null: out.append(_r("docs://forge-features", "Modeler features", "text/markdown"))
	if _world_ok(a):
		out.append_array([_r("world://selection", "What the player points at and holds", "application/json"), _r("world://nearby", "Objects near the player", "application/json"),
			_r("view://screenshot", "The player's current view", "image/png")])
	return out

func _r(uri: String, name: String, mime: String) -> Dictionary: return {"uri": uri, "name": name, "mimeType": mime}

func templates(_a: AiAccess) -> Array:
	var out: Array = [{"uriTemplate": "catalog://props/{category}", "name": "Props of one category", "mimeType": "application/json"}]
	if McpExtraTools.forge() != null: out.append({"uriTemplate": "forge://model/{id}", "name": "Recipe of an open model", "mimeType": "application/json"})
	return out

func categories() -> Dictionary:
	var cats := {}
	for id: String in Registry.prop_ids:
		var d: Dictionary = Registry.props[id]
		if d.has("gadget") or d.get("vehicle", false): continue
		cats[d.get("cat", "Other")] = int(cats.get(d.get("cat", "Other"), 0)) + 1
	return cats

func selection_data(a: AiAccess) -> Dictionary:
	var w := Game.world
	var out := {"aim": {"kind": "nothing"}, "holding": Game.item(), "selected_object": 0, "holding_object": 0}
	if w == null or w.players == null or w.players.local == null: return out
	var hit: Dictionary = w.players.local_aim().get("hit", {})
	if not hit.is_empty():
		var aim := {"kind": hit.kind, "distance": McpJson.r(hit.dist), "pos": McpJson.vec(hit.pos)}
		match str(hit.kind):
			"block":
				aim["cell"] = {"x": hit.cell.x, "y": hit.cell.y, "z": hit.cell.z}
				aim["block"] = Registry.block(w.voxels.get_block(hit.cell)).key
				aim["place_cell"] = {"x": hit.place.x, "y": hit.place.y, "z": hit.place.z}
			"prop":
				var p := w.props.get_prop(int(hit.ref))
				if p != null: aim["id"] = p.pid; aim["def"] = p.def_id; aim["mine"] = p.owner_peer == Net.my_id(); aim["by_ai"] = a.ai_objects.has(p.pid)
			"player": aim["who"] = McpText.player(Game.players.get(int(hit.ref)), a.share_names())
		out.aim = aim
	out.selected_object = w.tools._sel_prop
	out.holding_object = w.tools.local_hold
	return out

## Contents for resources/read, or null when the uri does not exist.
func read(a: AiAccess, uri: String) -> Variant:
	match uri:
		"docs://blocklua": return _text(uri, "text/markdown", McpDocs.BLOCKLUA)
		"docs://gadgets": return _text(uri, "text/markdown", McpDocs.gadgets())
		"docs://tools": return _text(uri, "text/markdown", McpDocs.tools(a))
		"docs://forge-features": return _text(uri, "text/markdown", McpExtraTools.forge_docs()) if McpExtraTools.forge() != null else null
		"catalog://blocks": return _json(uri, Registry.blocks.filter(func(b: Dictionary) -> bool: return b.key != "air" and not b.get("hidden", false)).map(func(b: Dictionary) -> Dictionary: return {"id": b.key, "name": b.name, "light": b.get("light", false)}))
		"catalog://gadgets": return _json(uri, Registry.prop_ids.filter(func(i: String) -> bool: return Registry.props[i].has("gadget")).map(func(i: String) -> Dictionary: return {"id": i, "kind": Registry.props[i].gadget, "name": Registry.props[i].name}))
		"catalog://props": return _json(uri, {"categories": categories(), "how": "catalog_search kind=prop, or read catalog://props/<category>"})
		"world://selection":
			if not _world_ok(a): return null
			return _json(uri, selection_data(a))
		"world://nearby":
			if not _world_ok(a): return null
			var r: Dictionary = await a.call_tool("world_look", {})
			return _text(uri, "application/json", str(r.content[0].text))
		"view://screenshot":
			if not _world_ok(a): return null
			var r2: Dictionary = await a.call_tool("screenshot", {})
			for c in r2.content: if c.type == "image": return [{"uri": uri, "mimeType": c.mimeType, "blob": c.data}]
			return null
	if uri.begins_with("catalog://props/"):
		var cat := uri.get_slice("/", 3)
		var items: Array = []
		for id: String in Registry.prop_ids:
			var d: Dictionary = Registry.props[id]
			if str(d.get("cat", "Other")).to_lower() == cat.to_lower() and not d.has("gadget") and not d.get("vehicle", false):
				items.append({"id": id, "name": d.get("name", id), "size": McpJson.vec(Registry.prop_size(id)), "mass": d.get("mass", 0)})
		return _json(uri, items) if not items.is_empty() else null
	if uri.begins_with("forge://model/") and McpExtraTools.forge() != null and _world_ok(a):
		var r3: Dictionary = await a.call_tool("forge_get", {"model": int(uri.get_slice("/", 3))})
		return _text(uri, "application/json", str(r3.content[0].text)) if r3.structuredContent.get("ok", false) else null
	return null

func _text(uri: String, mime: String, text: String) -> Array: return [{"uri": uri, "mimeType": mime, "text": text}]
func _json(uri: String, v: Variant) -> Array: return _text(uri, "application/json", JSON.stringify(McpJson.safe(v)))

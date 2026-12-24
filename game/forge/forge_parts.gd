class_name ForgeParts
extends RefCounted
## Team V1, idea 146 "Parts That Do Things". A face of a Forge model can carry a tag (the `tag` feature): `axle` makes the baked prop a wheel that rolls about the face's
## normal through its centre, `lever` makes it a lever that swings about it (parts/machine_parts.gd does the rest, exactly as for the stock wheel and lever).
## Bake writes `def.parts` = [{kind, pos, dir}] in the prop's own space; `clean` derives `gadget`, `mount` and `limit` from it and is the only thing that may set them,
## so a definition that arrives in a save, from a file or from a server cannot claim to be a chip.
const KINDS := {"axle": "wheel", "lever": "lever"}
const MAX_PARTS := 4

## Bake: the tags of the result, resolved on the centred shape. {ok, err, list}. `centre` is what was subtracted from the model to centre it.
static func resolve(res: ForgeResult, shifted: ForgeSolid, patches: Dictionary, centre: Vector3) -> Dictionary:
	var list: Array = []
	var kinds := {}
	for t: Dictionary in res.tags:
		var ref: Dictionary = (t.ref as Dictionary).duplicate(true)
		if ref.has("c"): ref.c = [ref.c[0] - centre.x, ref.c[1] - centre.y, ref.c[2] - centre.z]
		var i := ForgeEval.resolve_patch(patches, ref, shifted)
		if i < 0: return {"ok": false, "err": "a face tagged '%s' is gone: tag it again" % t.kind, "list": []}
		var n: Vector3 = patches.normals[i]
		var c: Vector3 = patches.centers[i]
		kinds[t.kind] = true
		if list.size() < MAX_PARTS: list.append({"kind": t.kind, "pos": [snappedf(c.x, 0.0001), snappedf(c.y, 0.0001), snappedf(c.z, 0.0001)], "dir": [snappedf(n.x, 0.0001), snappedf(n.y, 0.0001), snappedf(n.z, 0.0001)]})
	if kinds.size() > 1: return {"ok": false, "err": "a part is either a wheel (axle) or a lever, not both", "list": []}
	return {"ok": true, "err": "", "list": list}

## Derives gadget, mount and limit of a definition from its `parts`. Anything else claiming those keys is removed.
static func clean(def: Dictionary) -> void:
	for k in ["gadget", "mount", "limit"]:
		if def.get("forge", "") == "object": def.erase(k)
	if def.get("forge", "") != "object": return
	var parts: Variant = def.get("parts")
	if not (parts is Array):
		def.erase("parts"); return
	var good: Array = []
	for p: Variant in (parts as Array).slice(0, MAX_PARTS):
		if not (p is Dictionary) or not KINDS.has(p.get("kind")): continue
		var pos: Variant = p.get("pos"); var dir: Variant = p.get("dir")
		if not _vec_ok(pos) or not _vec_ok(dir) or Vector3(float(dir[0]), float(dir[1]), float(dir[2])).length() < 0.5: continue
		good.append({"kind": p.kind, "pos": [float(pos[0]), float(pos[1]), float(pos[2])], "dir": [float(dir[0]), float(dir[1]), float(dir[2])]})
	if good.is_empty(): def.erase("parts"); return
	def["parts"] = good
	var first: Dictionary = good[0]
	def["gadget"] = KINDS[first.kind]
	def["mount"] = {"pos": first.pos, "dir": first.dir}
	if first.kind == "lever": def["limit"] = PartKinds.LEVER_LIMIT

static func _vec_ok(v: Variant) -> bool:
	if not (v is Array) or (v as Array).size() != 3: return false
	for x: Variant in v:
		if not (x is float or x is int) or not is_finite(float(x)) or absf(float(x)) > 1000.0: return false
	return true

## What the kind of a baked part is called for the player.
static func label(kind: String) -> String:
	return {"axle": "Axle: this part is a wheel", "lever": "Lever: this part swings on a hinge"}.get(kind, kind)

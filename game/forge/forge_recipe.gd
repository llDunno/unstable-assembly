class_name ForgeRecipe
extends RefCounted
## Edits on a recipe. Every edit is an "op" dictionary that is validated against ForgeSchema; apply() returns the inverse op
## so undo is just applying it. Ops are what travels over the network (never meshes).
##   add     {o, f: feature, at}          set     {o, id, p: {key: value}}      sketch  {o, id, sk}
##   del     {o, id}                      move    {o, id, at}                   sup     {o, id, v}
##   name    {o, id, v}                   var     {o, k, v}                     unvar   {o, k}
##   mat     {o, v}                       base    {o, v}                        coll    {o, v}
##   replace {o, r}  (whole recipe, used by undo of bulk edits and by blueprint paste)
static func new_recipe() -> Dictionary:
	return {"v": ForgeSchema.VERSION, "vars": {}, "mat": 2, "base": 0, "coll": "auto", "nid": 1, "features": []}

static func index_of(r: Dictionary, id: int) -> int:
	var fs: Array = r.features
	for i in fs.size(): if fs[i].id == id: return i
	return -1

static func get_feature(r: Dictionary, id: int) -> Dictionary:
	var i := index_of(r, id)
	return r.features[i] if i >= 0 else {}

static func size_bytes(r: Dictionary) -> int: return JSON.stringify(r).length()

## Applies one op to `r` in place. Returns {ok, err, inv, id}.
static func apply(r: Dictionary, op: Variant, max_features := ForgeSchema.MAX_FEATURES) -> Dictionary:
	if not (op is Dictionary) or not (op.get("o") is String): return _bad("bad op")
	var fs: Array = r.features
	match op.o:
		"add":
			if fs.size() >= max_features: return _bad("too many features (limit %d)" % max_features)
			var f := ForgeSchema.sanitize_feature(op.get("f"))
			if f.is_empty(): return _bad("bad feature")
			var at: int = clampi(int(op.get("at", -1)) if (op.get("at") is int or op.get("at") is float) else -1, -1, fs.size())
			if op.get("keep_id", false) and (op.f is Dictionary) and (op.f.get("id") is int or op.f.get("id") is float) and index_of(r, int(op.f.id)) < 0:
				f.id = clampi(int(op.f.id), 1, 1 << 30); r.nid = maxi(int(r.get("nid", 1)), f.id + 1)
			else:
				f.id = int(r.get("nid", 1)); r.nid = f.id + 1
			if at < 0: at = fs.size()
			fs.insert(at, f)
			if size_bytes(r) > ForgeSchema.MAX_RECIPE_BYTES: fs.remove_at(at); return _bad("recipe too large")
			return {"ok": true, "err": "", "inv": {"o": "del", "id": f.id}, "id": f.id}
		"del":
			var i := index_of(r, int(op.get("id", 0)))
			if i < 0: return _bad("no such feature")
			var f2: Dictionary = fs[i]; fs.remove_at(i)
			return {"ok": true, "err": "", "inv": {"o": "add", "f": f2, "at": i, "keep_id": true}, "id": f2.id}
		"set":
			var i2 := index_of(r, int(op.get("id", 0)))
			if i2 < 0: return _bad("no such feature")
			var f3: Dictionary = fs[i2]
			if f3.type == "sketch": return _bad("use the sketch op")
			var spec: Dictionary = ForgeSchema.SPECS[f3.type]
			var pv: Variant = op.get("p")
			if not (pv is Dictionary): return _bad("bad params")
			var old := {}
			for k: Variant in (pv as Dictionary).keys():
				if not (k is String) or not spec.has(k): return _bad("unknown parameter")
				old[k] = f3.p[k]
				f3.p[k] = ForgeSchema.clean_param(spec[k], pv[k], f3.p[k])
			return {"ok": true, "err": "", "inv": {"o": "set", "id": f3.id, "p": old}, "id": f3.id}
		"sketch":
			var i3 := index_of(r, int(op.get("id", 0)))
			if i3 < 0 or fs[i3].type != "sketch": return _bad("no such sketch")
			var sv: Variant = op.get("sk")
			if not (sv is Dictionary): return _bad("bad sketch")
			var old_sk: Dictionary = fs[i3].p
			fs[i3].p = ForgeSchema.sanitize_sketch(sv)
			if size_bytes(r) > ForgeSchema.MAX_RECIPE_BYTES: fs[i3].p = old_sk; return _bad("recipe too large")
			return {"ok": true, "err": "", "inv": {"o": "sketch", "id": fs[i3].id, "sk": old_sk}, "id": fs[i3].id}
		"move":
			var i4 := index_of(r, int(op.get("id", 0)))
			if i4 < 0 or not (op.get("at") is int or op.get("at") is float): return _bad("bad move")
			var to := clampi(int(op.at), 0, fs.size() - 1)
			var f4: Dictionary = fs[i4]; fs.remove_at(i4); fs.insert(to, f4)
			return {"ok": true, "err": "", "inv": {"o": "move", "id": f4.id, "at": i4}, "id": f4.id}
		"sup":
			var i5 := index_of(r, int(op.get("id", 0)))
			if i5 < 0: return _bad("no such feature")
			var was: bool = fs[i5].sup
			fs[i5].sup = ForgeSchema.truthy(op.get("v"))
			return {"ok": true, "err": "", "inv": {"o": "sup", "id": fs[i5].id, "v": was}, "id": fs[i5].id}
		"name":
			var i6 := index_of(r, int(op.get("id", 0)))
			if i6 < 0 or not (op.get("v") is String): return _bad("bad rename")
			var oldn: String = fs[i6].name
			var nn: String = (op.v as String).substr(0, ForgeSchema.MAX_NAME).strip_edges()
			if nn.is_empty(): return _bad("empty name")
			fs[i6].name = nn
			return {"ok": true, "err": "", "inv": {"o": "name", "id": fs[i6].id, "v": oldn}, "id": fs[i6].id}
		"var":
			var k2: Variant = op.get("k"); var v2: Variant = op.get("v")
			if not (k2 is String) or not ForgeExpr.valid_name(k2) or not (v2 is String or v2 is float or v2 is int): return _bad("bad variable")
			if not r.vars.has(k2) and r.vars.size() >= ForgeExpr.MAX_VARS: return _bad("too many variables")
			var txt := str(v2)
			if txt.length() > ForgeExpr.MAX_LEN or (v2 is float and not is_finite(v2)): return _bad("bad variable")
			var prev: Variant = r.vars.get(k2)
			r.vars[k2] = txt
			return {"ok": true, "err": "", "inv": ({"o": "var", "k": k2, "v": prev} if prev != null else {"o": "unvar", "k": k2}), "id": 0}
		"unvar":
			var k3: Variant = op.get("k")
			if not (k3 is String) or not r.vars.has(k3): return _bad("no such variable")
			var prev3: String = r.vars[k3]; r.vars.erase(k3)
			return {"ok": true, "err": "", "inv": {"o": "var", "k": k3, "v": prev3}, "id": 0}
		"mat":
			if not (op.get("v") is int or op.get("v") is float): return _bad("bad material")
			var pm: int = r.mat; r.mat = clampi(int(op.v), 0, ForgeSchema.MATERIALS.size() - 1)
			return {"ok": true, "err": "", "inv": {"o": "mat", "v": pm}, "id": 0}
		"base":
			if not (op.get("v") is int or op.get("v") is float): return _bad("bad colour")
			var pb: int = r.base; r.base = clampi(int(op.v), 0, 16)
			return {"ok": true, "err": "", "inv": {"o": "base", "v": pb}, "id": 0}
		"coll":
			if not (op.get("v") is String and op.v in ["auto", "box", "sphere", "cylinder"]): return _bad("bad collision mode")
			var pc: String = r.coll; r.coll = op.v
			return {"ok": true, "err": "", "inv": {"o": "coll", "v": pc}, "id": 0}
		"replace":
			var nr := ForgeSchema.sanitize_recipe(op.get("r"))
			if nr.is_empty(): return _bad("bad recipe")
			if nr.features.size() > max_features: return _bad("too many features")
			var before := r.duplicate(true)
			nr["nid"] = 1
			for f5 in nr.features: nr.nid = maxi(nr.nid, int(f5.id) + 1)
			r.clear(); r.merge(nr)
			return {"ok": true, "err": "", "inv": {"o": "replace", "r": before}, "id": 0}
	return _bad("unknown op")

static func _bad(msg: String) -> Dictionary: return {"ok": false, "err": msg, "inv": {}, "id": 0}

## Convenience for tests and tools: add a feature of `type` with parameter overrides. Returns the new feature id.
static func add_feature(r: Dictionary, type: String, params := {}, at := -1) -> int:
	var f := ForgeSchema.default_feature(type)
	for k: String in params: f.p[k] = params[k]
	var res := apply(r, {"o": "add", "f": f, "at": at})
	return res.id if res.ok else 0

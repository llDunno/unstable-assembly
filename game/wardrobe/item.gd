class_name WardrobeItem
extends RefCounted
## A player-made wearable: {v, name, point, recipe, roles, wobble, based_on}. Items are immutable; the id is the SHA-256 of the
## canonical text of everything above. This file holds the strict sanitiser, the canonical form and the bytes used for transfer
## between a client and the server. (File and text-code packaging with signatures belongs to the sharing code, `share/`.)
const VERSION := 1
const MAX_NAME := 24
const MAX_FEATURES := 64
const MAX_DEPTH := 6
const FORGE_DEPTH := 9           ## recipes made in the Forge nest deeper (a sketch constraint lists points inside a list inside a feature)
const KEYS := ["v", "name", "point", "recipe", "roles", "wobble", "based_on", "noremix", "credit"]
const OPTIONAL_KEYS := ["noremix", "credit"]   ## `noremix`: the maker does not allow remixes; `credit`: the maker of the item this one was remixed from
## Feature types of the Forge (MODELER.md section 3) minus mesh_import. Anything else is refused.
const FEATURE_TYPES := ["box", "cylinder", "sphere", "cone", "torus", "wedge", "sketch", "extrude", "revolve", "sweep", "loft", "hole",
	"union", "subtract", "intersect", "round", "bevel", "shell", "offset", "mirror", "linear_pattern", "circular_pattern", "move",
	"push_pull", "move_face", "sub_cage", "thicken", "patch", "sub_to_solid", "material", "paint"]
## The Forge's own feature types (ForgeSchema.SPECS): every solid and surface feature. Booleans are the `op` of a solid.
const FORGE_TYPES := ["box", "cylinder", "cone", "sphere", "torus", "wedge", "sketch", "extrude", "revolve", "sweep", "loft", "hole", "mirror",
	"pattern", "round", "bevel", "shell", "offset", "move", "push_pull", "paint", "cage", "thicken", "patch"]
const FEATURE_KEYS := ["id", "type", "p", "params", "refs", "sup", "suppressed"]
const MAX_NODES := 1500          ## values in one recipe, counting every number, string, array and dictionary
const MAX_ARRAY := 256
const MAX_TOKEN := 32            ## longest string value: ids and names of options, never prose
const MAX_EXPR := 160            ## longest expression in a Forge recipe: "width * 2 + 0.01", the Forge's own limit
const FORGE_NODES := 6000

## Returns a clean copy or an empty dictionary; `why` (optional, an Array) receives the reason when the item is refused.
static func sanitize(raw: Variant, why: Array = []) -> Dictionary:
	if not raw is Dictionary: why.append("not an item"); return {}
	var d: Dictionary = {}
	for k0 in (raw as Dictionary).keys(): d[str(k0) if (k0 is String or k0 is StringName) else k0] = raw[k0]
	for k in d.keys():
		if not (k is String or k is StringName) or str(k) not in KEYS: why.append("unknown field '%s'" % str(k).left(20)); return {}
	var forge: bool = d.get("recipe") is Dictionary and ForgeWear.is_forge(d.recipe)
	if not _depth_ok(d, 0, FORGE_DEPTH if forge else MAX_DEPTH): why.append("nested too deeply"); return {}
	var point := str(d.get("point", ""))
	if not Wardrobe.wearable_point(point): why.append("'%s' is not a point an item can be worn on" % point.left(20)); return {}
	var recipe: Variant = d.get("recipe")
	if not recipe is Dictionary: why.append("the recipe is missing"); return {}
	var rr := _clean_forge(recipe, why) if forge else _clean_recipe(recipe, why)
	if rr.is_empty(): return {}
	recipe = rr
	if JSON.stringify(recipe).length() > Wardrobe.MAX_ITEM_BYTES: why.append("the recipe is too large"); return {}
	if not _numbers_ok(recipe): why.append("a number in the recipe is not valid"); return {}
	var roles: Array = []
	var rin: Variant = d.get("roles", [])
	if rin is Array:
		for r in rin:
			if roles.size() < Wardrobe.ITEM_REGIONS and r is String and r in Wardrobe.ROLES: roles.append(r)
	if roles.is_empty(): roles = ["main"]
	var name := clean_name(str(d.get("name", "")))
	if name == "": name = "Item"
	var wob := clampf(float(d.get("wobble", 0.0)) if (d.get("wobble", 0.0) is float or d.get("wobble", 0.0) is int) else 0.0, 0.0, 1.0)
	var based := str(d.get("based_on", ""))
	if based != "" and not (based.length() == 64 and based.is_valid_hex_number(false)): based = ""
	var out := {"v": VERSION, "name": name, "point": point, "recipe": recipe, "roles": roles, "wobble": wob, "based_on": based}
	if d.get("noremix") is bool and d.noremix: out["noremix"] = true
	if d.get("credit") is String and based != "":
		var credit := clean_name(d.credit)
		if credit != "": out["credit"] = credit
	return out

## Like sanitize(), for an item that may carry its maker's name, key and signature (those pass through unchanged).
static func sanitize_keeping_maker(raw: Variant, why: Array = []) -> Dictionary:
	if not raw is Dictionary: why.append("not an item"); return {}
	var core: Dictionary = (raw as Dictionary).duplicate()
	for k in ItemCodec.MAKER_FIELDS: core.erase(k)
	var clean := sanitize(core, why)
	if clean.is_empty(): return {}
	for k in ItemCodec.MAKER_FIELDS: if raw.has(k): clean[k] = raw[k]
	return clean

## Rebuilds a recipe from the whitelist: only `features`, only known feature types and keys, values that are numbers, booleans,
## short identifier strings, and arrays or dictionaries of those. Returns an empty dictionary (and a reason) when it does not fit.
static func _clean_recipe(recipe: Dictionary, why: Array) -> Dictionary:
	var feats: Variant = recipe.get("features")
	if not feats is Array or (feats as Array).is_empty(): why.append("the recipe has no features"); return {}
	if (feats as Array).size() > MAX_FEATURES: why.append("more than %d features" % MAX_FEATURES); return {}
	var budget := [MAX_NODES]
	var out: Array = []
	for f in feats:
		if not f is Dictionary or not (f as Dictionary).get("type") is String: why.append("a feature has no type"); return {}
		var type: String = f.type
		if type == "mesh_import": why.append("imported meshes cannot be worn"); return {}
		if type not in FEATURE_TYPES: why.append("'%s' is not a feature type an item may use" % type.left(16)); return {}
		var nf := {}
		for k0 in (f as Dictionary).keys():
			if not (k0 is String or k0 is StringName): why.append("a feature has an unknown field"); return {}
			var k := str(k0)
			if k == "name": continue          ## feature labels are dropped: no free text travels in a recipe
			if k not in FEATURE_KEYS: why.append("a feature has an unknown field '%s'" % k.left(16)); return {}
			var v: Variant = f[k0]
			match k:
				"type": nf[k] = type
				"sup", "suppressed":
					if not v is bool: why.append("'%s' must be true or false" % k); return {}
					nf[k] = v
				"id":
					if _whole(v): nf[k] = int(v)
					elif v is String and _token_ok(v): nf[k] = v
					else: why.append("a feature id is not valid"); return {}
				_:
					var c: Variant = _clean_value(v, budget, 0)
					if c is _Bad: why.append("a value in the '%s' of a %s feature is not allowed" % [k, type]); return {}
					if (k == "p" or k == "params") and not c is Dictionary: why.append("'%s' must be a dictionary" % k); return {}
					if (k == "p" or k == "params") and (c as Dictionary).has("c") and not (_whole(c.c) and int(c.c) >= 1 and int(c.c) <= Wardrobe.ITEM_REGIONS):
						why.append("a colour region is a whole number from 1 to %d" % Wardrobe.ITEM_REGIONS); return {}
					if k == "refs" and not c is Array: why.append("'refs' must be a list"); return {}
					nf[k] = c
		out.append(nf)
	var res := {"features": out}
	for k in ["v", "mat", "nid"]:
		if _whole(recipe.get(k)): res[k] = int(recipe[k])
	if recipe.get("vars") is Dictionary:
		var vars: Variant = _clean_value(recipe.vars, budget, 1)
		if vars is Dictionary: res["vars"] = vars
	return res

## A recipe made in the Forge (marked `fg`): rebuilt by the Forge's own schema, which keeps only what it knows, fills in defaults and
## clamps every number; then feature labels and the physics-only fields are dropped and numbers rounded to the 4 decimals of the
## canonical form, so what is stored, hashed and baked is one and the same thing on every machine. Sketches, booleans (the `op` of a
## solid), rounds, lofts, subdivision cages, patterns and variables all pass; imported meshes never exist in this schema.
static func _clean_forge(recipe: Dictionary, why: Array) -> Dictionary:
	var feats: Variant = recipe.get("features")
	if not feats is Array or (feats as Array).is_empty(): why.append("the recipe has no features"); return {}
	if (feats as Array).size() > MAX_FEATURES: why.append("more than %d features" % MAX_FEATURES); return {}
	for f in feats:
		if not f is Dictionary or not (f as Dictionary).get("type") is String: why.append("a feature has no type"); return {}
		var type: String = f.type
		if type == "mesh_import": why.append("imported meshes cannot be worn"); return {}
		if type not in FORGE_TYPES: why.append("'%s' is not a feature type an item may use" % type.left(16)); return {}
		for k0 in (f as Dictionary).keys():
			if not (k0 is String or k0 is StringName) or (str(k0) not in FEATURE_KEYS and str(k0) != "name"): why.append("a feature has an unknown field"); return {}
	var rv: Variant = recipe.get("vars", {})
	if not rv is Dictionary: why.append("the variables must be a dictionary"); return {}
	var sane := ForgeSchema.sanitize_recipe({"vars": rv, "mat": recipe.get("mat", 2), "base": recipe.get("base", 0), "features": feats})
	if sane.is_empty(): why.append("the recipe is not a valid Forge recipe"); return {}
	var out := {"fg": 1, "v": 1, "vars": sane.vars, "mat": sane.mat, "base": sane.base, "features": []}
	for f: Dictionary in sane.features:
		out.features.append({"id": f.id, "type": f.type, "p": f.p, "sup": f.sup})
	var nodes := [FORGE_NODES]
	if not _forge_clean(out, nodes, 0): why.append("the recipe holds text or values an item may not carry"); return {}
	return _round(out)

static func _forge_clean(v: Variant, nodes: Array, depth: int) -> bool:
	nodes[0] -= 1
	if nodes[0] < 0 or depth > FORGE_DEPTH: return false
	match typeof(v):
		TYPE_INT, TYPE_BOOL: return true
		TYPE_FLOAT: return is_finite(v) and absf(v) < 1.0e6
		TYPE_STRING: return _expr_ok(v)
		TYPE_ARRAY:
			for e in v: if not _forge_clean(e, nodes, depth + 1): return false
			return true
		TYPE_DICTIONARY:
			for k in v:
				if not k is String or k.is_empty() or k.length() > 32 or not _expr_ok(k, false): return false
				if not _forge_clean(v[k], nodes, depth + 1): return false
			return true
	return false

## Expressions are numbers, names of variables and functions, and + - * / % ^ ( ) , . and spaces: printable ASCII, nothing else.
static func _expr_ok(s: String, allow_ops := true) -> bool:
	if s.length() > MAX_EXPR: return false
	for c in s:
		var u := c.unicode_at(0)
		if (u >= 48 and u <= 57) or (u >= 65 and u <= 90) or (u >= 97 and u <= 122) or c in "_.": continue
		if allow_ops and c in " +-*/%^(),": continue
		return false
	return true

static func _round(v: Variant) -> Variant:
	if v is float: return snappedf(v, 0.0001)
	if v is Array: return (v as Array).map(func(e): return _round(e))
	if v is Dictionary:
		var d := {}
		for k in v: d[k] = _round(v[k])
		return d
	return v

class _Bad extends RefCounted:
	pass

## True for an integer, also one that arrived as a float from JSON.
static func _whole(v: Variant) -> bool:
	return v is int or (v is float and is_finite(v) and absf(v) < 1.0e9 and is_equal_approx(v, roundf(v)))

static func _token_ok(s: String) -> bool:
	if s.is_empty() or s.length() > MAX_TOKEN: return false
	for c in s:
		var u := c.unicode_at(0)
		if not ((u >= 48 and u <= 57) or (u >= 65 and u <= 90) or (u >= 97 and u <= 122) or c in "_-.:"): return false
	return true

static func _clean_value(v: Variant, budget: Array, depth: int) -> Variant:
	budget[0] -= 1
	if budget[0] < 0 or depth > MAX_DEPTH: return _Bad.new()
	match typeof(v):
		TYPE_INT, TYPE_FLOAT, TYPE_BOOL: return v
		TYPE_STRING: return v if _token_ok(v) else _Bad.new()
		TYPE_ARRAY:
			if (v as Array).size() > MAX_ARRAY: return _Bad.new()
			var a: Array = []
			for e in v:
				var c: Variant = _clean_value(e, budget, depth + 1)
				if c is _Bad: return c
				a.append(c)
			return a
		TYPE_DICTIONARY:
			var d := {}
			for k in (v as Dictionary):
				if not (k is String or k is StringName) or not _token_ok(str(k)) or str(k).length() > 16: return _Bad.new()
				var c: Variant = _clean_value(v[k], budget, depth + 1)
				if c is _Bad: return c
				d[str(k)] = c
			return d
	return _Bad.new()

static func clean_name(s: String) -> String:
	var out := ""
	for c in s:
		var u := c.unicode_at(0)
		if (u >= 48 and u <= 57) or (u >= 65 and u <= 90) or (u >= 97 and u <= 122) or u == 32: out += c
	return out.strip_edges().left(MAX_NAME).strip_edges()

static func _depth_ok(v: Variant, depth: int, limit := MAX_DEPTH) -> bool:
	if depth > limit: return false
	if v is Dictionary:
		for k in (v as Dictionary): if not _depth_ok(v[k], depth + 1, limit): return false
	elif v is Array:
		for e in (v as Array): if not _depth_ok(e, depth + 1, limit): return false
	return true

static func _numbers_ok(v: Variant) -> bool:
	if v is float: return is_finite(v) and absf(v) < 1.0e6
	if v is int: return absi(v) < 1000000000
	if v is Dictionary:
		for k in (v as Dictionary):
			if not (k is String or k is StringName) or not _numbers_ok(v[k]): return false
	elif v is Array:
		for e in (v as Array): if not _numbers_ok(e): return false
	elif not (v is String or v is bool or v == null): return false
	return true

## Canonical text of the item (ItemCodec's form, shared with files, codes and ids).
static func canon(v: Variant) -> String: return ItemCodec.canonical(v)

## The id of an item: SHA-256 of its canonical text without the maker's name, key and signature.
static func id_of(item: Dictionary) -> PackedByteArray: return ItemCodec.id_bytes_of(item)

## Bytes of an item for a file or a message: the .wear form (ItemCodec).
static func to_bytes(item: Dictionary) -> PackedByteArray: return ItemCodec.encode(item)

## Decodes .wear bytes: {ok, reason, item}. The item has passed the same checks as everything else.
static func from_bytes(b: PackedByteArray) -> Dictionary:
	var r := ItemCodec.decode(b)
	return {"ok": r.ok, "reason": r.reason, "item": r.item if r.ok else {}}

## JSON text to a value without logging an error for bad input; null when it is not valid JSON.
static func parse(text: String) -> Variant:
	if text.is_empty(): return null
	var j := JSON.new()
	if j.parse(text) != OK: return null
	return j.data

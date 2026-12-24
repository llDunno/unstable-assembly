class_name McpJson
extends RefCounted
## Turns engine values into plain JSON data (vectors become {x, y, z}) and numbers into short forms.

## JSON text to a value, or null. Unlike JSON.parse_string it writes nothing to the log for hostile input.
static func parse(text: String) -> Variant:
	var j := JSON.new()
	return j.data if j.parse(text) == OK else null

static func r(f: float) -> float: return snappedf(f, 0.01)

static func vec(v: Vector3) -> Dictionary: return {"x": r(v.x), "y": r(v.y), "z": r(v.z)}

static func safe(v: Variant, depth := 0) -> Variant:
	if depth > 8: return null
	match typeof(v):
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_STRING: return v
		TYPE_FLOAT: return v if is_finite(v) else 0.0
		TYPE_VECTOR3: return vec(v)
		TYPE_VECTOR3I: return {"x": v.x, "y": v.y, "z": v.z}
		TYPE_COLOR: return "#" + (v as Color).to_html(false)
		TYPE_ARRAY, TYPE_PACKED_STRING_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_FLOAT32_ARRAY:
			var out: Array = []
			for x in v: out.append(safe(x, depth + 1))
			return out
		TYPE_DICTIONARY:
			var d := {}
			for k in v: d[str(k)] = safe(v[k], depth + 1)
			return d
	return str(v)

## Strings under these keys were typed by players: wrap them.
static func wrap_names(v: Variant, keys := ["name", "label", "text", "title", "note", "comment"]) -> Variant:
	if v is Dictionary:
		var d := {}
		for k in v:
			if k in keys and v[k] is String: d[k] = McpText.untrusted(v[k], 80)
			else: d[k] = wrap_names(v[k], keys)
		return d
	if v is Array:
		return v.map(func(x: Variant) -> Variant: return wrap_names(x, keys))
	return v

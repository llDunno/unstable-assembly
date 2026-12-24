class_name McpSchema
extends RefCounted
## The small JSON Schema subset the AI tools use: type, enum, required, properties, additionalProperties, items,
## minItems/maxItems, minLength/maxLength, minimum/maximum. validate() returns "" or a sentence for the model.

static func validate(schema: Dictionary, v: Variant, path := "arguments") -> String:
	if schema.has("enum") and not (v in schema.enum): return "%s must be one of %s" % [path, str(schema.enum)]
	match str(schema.get("type", "")):
		"object":
			if not v is Dictionary: return "%s must be an object" % path
			var props: Dictionary = schema.get("properties", {})
			for r in schema.get("required", []): if not v.has(r): return "%s.%s is required" % [path, r]
			for k in v:
				if props.has(k):
					var e := validate(props[k], v[k], path + "." + str(k))
					if e != "": return e
				elif schema.get("additionalProperties", true) == false: return "%s.%s is not an argument of this tool" % [path, k]
		"array":
			if not v is Array: return "%s must be an array" % path
			if v.size() > int(schema.get("maxItems", 100000)): return "%s has %d items, at most %d are allowed" % [path, v.size(), int(schema.maxItems)]
			if v.size() < int(schema.get("minItems", 0)): return "%s needs at least %d items" % [path, int(schema.minItems)]
			if schema.has("items"):
				for i in v.size():
					var e := validate(schema.items, v[i], "%s[%d]" % [path, i])
					if e != "": return e
		"string":
			if not v is String: return "%s must be a string" % path
			if (v as String).length() > int(schema.get("maxLength", 100000)): return "%s is longer than %d characters" % [path, int(schema.maxLength)]
			if (v as String).length() < int(schema.get("minLength", 0)): return "%s is too short" % path
		"integer", "number":
			if not (v is float or v is int) or (v is float and not is_finite(v)): return "%s must be a number" % path
			if schema.type == "integer" and absf(float(v) - roundf(float(v))) > 0.0001: return "%s must be a whole number" % path
			if schema.has("minimum") and float(v) < float(schema.minimum): return "%s must be at least %s" % [path, str(schema.minimum)]
			if schema.has("maximum") and float(v) > float(schema.maximum): return "%s must be at most %s" % [path, str(schema.maximum)]
		"boolean":
			if not v is bool: return "%s must be true or false" % path
	return ""

## True when a schema only uses the subset above and is an object schema at the top (what tools/list promises).
static func well_formed(schema: Dictionary, top := true) -> bool:
	var t := str(schema.get("type", ""))
	if top and t != "object": return false
	if t not in ["object", "array", "string", "integer", "number", "boolean"]: return false
	for k in schema:
		if k not in ["type", "description", "enum", "required", "properties", "additionalProperties", "items", "minItems", "maxItems",
				"minLength", "maxLength", "minimum", "maximum", "default", "title"]: return false
	if t == "object":
		for k in schema.get("properties", {}):
			if not well_formed(schema.properties[k], false): return false
		for r in schema.get("required", []): if not schema.get("properties", {}).has(r): return false
	if t == "array" and schema.has("items") and not well_formed(schema.items, false): return false
	return true

class_name WorldHome
extends RefCounted
## "Take the world home": a world copy that a guest received is stored like a save (<name>.blocks and .props in the saves
## folder) plus <name>.meta. It carries no signature, so the game treats it as made elsewhere: its chips wait for approval and
## never get script powers. The host dialog lists the copies so the guest can host one.
const MAX_BYTES := 80000000

static func _meta_path(slug: String) -> String: return Game.services.save_dir().path_join(slug + ".meta")

## Unpacks the package from the server and saves it. Returns {ok, slug, error}.
static func store(bytes: PackedByteArray, server_hint: String) -> Dictionary:
	if bytes.size() > MAX_BYTES: return {"ok": false, "error": "That world is too big."}
	var raw := Blueprint.unpack_raw(bytes, MAX_BYTES * 2)
	var v: Variant = bytes_to_var(raw) if not raw.is_empty() else null
	if not (v is Dictionary) or not (v.get("meta") is Dictionary) or not (v.get("blocks") is PackedByteArray) or not (v.get("props") is PackedByteArray):
		return {"ok": false, "error": "The world file is damaged."}
	var props_v: Variant = bytes_to_var(v.props)
	if not (props_v is Array): return {"ok": false, "error": "The world file is damaged."}
	var m: Dictionary = v.meta
	var map := str(m.get("map", "flatgrass"))
	var mode := str(m.get("mode", "sandbox"))
	var server := str(m.get("server", server_hint)).substr(0, 24)
	var base := Game.services._slug("home_" + server)
	if base == "": base = "home_world"
	var slug := base
	var n := 2
	while FileAccess.file_exists(Game.services.save_dir().path_join(slug + ".props")):
		slug = "%s_%d" % [base, n]; n += 1
	var dir: String = Game.services.save_dir()
	for ext in [".blocks", ".props"]:
		var f := FileAccess.open(dir.path_join(slug + ext), FileAccess.WRITE)
		if f == null: return {"ok": false, "error": "Could not write the world file."}
		f.store_buffer(v.blocks if ext == ".blocks" else v.props)
	var meta := {"name": server + "'s world", "map": map if Registry.MAPS.has(map) else "flatgrass", "mode": mode if Registry.MODES.has(mode) else "sandbox",
		"server": server, "time": int(m.get("time", 0)), "props": (props_v as Array).size()}
	var mf := FileAccess.open(_meta_path(slug), FileAccess.WRITE)
	if mf: mf.store_string(JSON.stringify(meta))
	return {"ok": true, "slug": slug, "meta": meta}

## [{slug, name, map, mode, server, props}] for the host dialog and the panel.
static func copies() -> Array:
	var out := []
	if Game.services == null: return out
	for f in DirAccess.get_files_at(Game.services.save_dir()):
		if not f.ends_with(".meta"): continue
		var slug := f.get_basename()
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(_meta_path(slug)))
		if not (v is Dictionary) or not FileAccess.file_exists(Game.services.save_dir().path_join(slug + ".props")): continue
		out.append({"slug": slug, "name": str(v.get("name", slug)), "map": str(v.get("map", "flatgrass")), "mode": str(v.get("mode", "sandbox")),
			"server": str(v.get("server", "")), "props": int(v.get("props", 0)), "time": int(v.get("time", 0))})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.time) > int(b.time))
	return out

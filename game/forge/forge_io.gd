class_name ForgeIO
extends RefCounted
## Files: STL and GLB export (always allowed, written to the player's own folder only) and guarded import.
## Import takes plain triangles only: no textures, materials, scripts or file paths are read. Limits: 5 MB, 50,000 triangles.
## Import is off unless the host sets allow_model_import = true in server.cfg.
const MAX_FILE := 5 * 1024 * 1024
const MAX_TRIS := 50000
const MAX_COORD := 1000.0
const EXPORT_DIR := "user://forge_exports"

# ---- export ---------------------------------------------------------------------------------------------------------------------------
static func safe_name(n: String) -> String:
	var out := ""
	for c in n.strip_edges().substr(0, 40):
		out += c if (c.unicode_at(0) < 128 and (c.is_valid_identifier() or c in "-. ")) else "_"
	out = out.strip_edges().replace(" ", "_")
	return out if out != "" and not out.begins_with(".") else "model"

static func export_path(model_name: String, ext: String) -> String:
	DirAccess.make_dir_recursive_absolute(EXPORT_DIR)
	return "%s/%s.%s" % [EXPORT_DIR, safe_name(model_name), ext]

static func export_stl(solid: ForgeSolid, model_name: String) -> String:
	if solid == null or not solid.is_valid() or solid.is_empty(): return ""
	var bytes := solid.to_stl()
	var path := export_path(model_name, "stl")
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null: return ""
	f.store_buffer(bytes); f.close()
	return path

## GLB with the colours of the model (one vertex colour per face patch).
static func export_glb(solid: ForgeSolid, model_name: String, colors := PackedColorArray(), mat := 2) -> String:
	if solid == null or not solid.is_valid() or solid.is_empty(): return ""
	var arr := solid.mesh_arrays(ForgeEval.PATCH_DEG, colors)
	var am := ArrayMesh.new()
	var a := []; a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = arr.vertices; a[Mesh.ARRAY_NORMAL] = arr.normals; a[Mesh.ARRAY_COLOR] = arr.colors; a[Mesh.ARRAY_INDEX] = arr.indices
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var md: Dictionary = ForgeSchema.MATERIALS[clampi(mat, 0, ForgeSchema.MATERIALS.size() - 1)]
	var sm := StandardMaterial3D.new(); sm.vertex_color_use_as_albedo = true; sm.roughness = md.rough; sm.metallic = md.metal
	am.surface_set_material(0, sm)
	var root := Node3D.new(); root.name = safe_name(model_name)
	var mi := MeshInstance3D.new(); mi.mesh = am; mi.name = "Mesh"; root.add_child(mi)
	var doc := GLTFDocument.new(); var st := GLTFState.new()
	var path := export_path(model_name, "glb")
	var err := doc.append_from_scene(root, st)
	if err == OK: err = doc.write_to_filesystem(st, path)
	root.free()
	return path if err == OK else ""

# ---- import ---------------------------------------------------------------------------------------------------------------------------
## Returns {ok, err, vertices, indices}. Never trusts the file: every count and number is checked before use.
static func parse(bytes: PackedByteArray, ext: String) -> Dictionary:
	if bytes.size() == 0: return _bad("the file is empty")
	if bytes.size() > MAX_FILE: return _bad("the file is larger than %d MB" % (MAX_FILE / 1048576))
	match ext.to_lower():
		"stl": return parse_stl(bytes)
		"glb", "gltf": return parse_glb(bytes)
	return _bad("only STL and GLB files can be imported")

static func _bad(msg: String) -> Dictionary: return {"ok": false, "err": msg, "vertices": PackedVector3Array(), "indices": PackedInt32Array()}

static func parse_stl(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < 84: return _bad("not an STL file (too short)")
	var head := bytes.slice(0, 5).get_string_from_ascii()
	var binary_tris := bytes.decode_u32(80)
	var is_binary := bytes.size() == 84 + 50 * int(binary_tris)
	if not is_binary and head.to_lower() == "solid": return _parse_ascii_stl(bytes.get_string_from_ascii())
	if not is_binary: return _bad("the STL file is damaged (size does not match its triangle count)")
	if binary_tris == 0 or binary_tris > 4 * MAX_TRIS: return _bad("the model has %d triangles; the limit is %d" % [binary_tris, MAX_TRIS])
	var verts := PackedVector3Array(); var idx := PackedInt32Array()
	var lookup := {}
	for t in binary_tris:
		var o := 84 + t * 50 + 12
		for k in 3:
			var p := Vector3(bytes.decode_float(o + k * 12), bytes.decode_float(o + k * 12 + 4), bytes.decode_float(o + k * 12 + 8))
			if not p.is_finite() or _oob(p): return _bad("the file contains invalid numbers")
			idx.append(_weld(p, verts, lookup))
	return _finish(verts, idx)

static func _oob(p: Vector3) -> bool: return absf(p.x) > MAX_COORD or absf(p.y) > MAX_COORD or absf(p.z) > MAX_COORD

static func _weld(p: Vector3, verts: PackedVector3Array, lookup: Dictionary) -> int:
	var key := Vector3i(roundi(p.x * 10000.0), roundi(p.y * 10000.0), roundi(p.z * 10000.0))
	if lookup.has(key): return lookup[key]
	lookup[key] = verts.size(); verts.append(p)
	return verts.size() - 1

static func _parse_ascii_stl(text: String) -> Dictionary:
	var verts := PackedVector3Array(); var idx := PackedInt32Array(); var lookup := {}
	var count := 0
	for line in text.split("\n", false):
		var l := line.strip_edges()
		if not l.begins_with("vertex"): continue
		var parts := l.split(" ", false)
		if parts.size() != 4 or not (parts[1].is_valid_float() and parts[2].is_valid_float() and parts[3].is_valid_float()): return _bad("an ASCII STL vertex line is damaged")
		var p := Vector3(parts[1].to_float(), parts[2].to_float(), parts[3].to_float())
		if not p.is_finite() or _oob(p): return _bad("the file contains invalid numbers")
		idx.append(_weld(p, verts, lookup)); count += 1
		if count > 3 * 4 * MAX_TRIS: return _bad("the model has too many triangles")
	if count == 0 or count % 3 != 0: return _bad("the ASCII STL has no complete triangles")
	return _finish(verts, idx)

static func parse_glb(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < 20 or bytes.slice(0, 4).get_string_from_ascii() != "glTF": return _bad("not a GLB file")
	if bytes.decode_u32(8) != bytes.size(): return _bad("the GLB file is damaged (length mismatch)")
	var doc := GLTFDocument.new(); var st := GLTFState.new()
	st.set_handle_binary_image(GLTFState.HANDLE_BINARY_DISCARD_TEXTURES)
	var err := doc.append_from_buffer(bytes, "", st)
	if err != OK: return _bad("the GLB file could not be read")
	var scene := doc.generate_scene(st)
	if scene == null: return _bad("the GLB file has no scene")
	var verts := PackedVector3Array(); var idx := PackedInt32Array(); var lookup := {}
	var total := 0
	var stack: Array[Node] = [scene]
	var bad := ""
	while not stack.is_empty() and bad == "":
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if not (n is MeshInstance3D) or (n as MeshInstance3D).mesh == null: continue
		var mi := n as MeshInstance3D
		var xf := Transform3D.IDENTITY
		var cur: Node = mi
		while cur != null and cur is Node3D: xf = (cur as Node3D).transform * xf; cur = cur.get_parent()
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var ix: Variant = arr[Mesh.ARRAY_INDEX]
			if vs.is_empty(): continue
			var tri_idx: PackedInt32Array = ix if ix is PackedInt32Array and not (ix as PackedInt32Array).is_empty() else PackedInt32Array(range(vs.size()))
			total += tri_idx.size() / 3
			if total > 4 * MAX_TRIS: bad = "the model has too many triangles"; break
			# Godot meshes are clockwise in front: flip every triangle to the counter-clockwise order the kernel wants
			for t in range(0, tri_idx.size() - 2, 3):
				var tri := [tri_idx[t], tri_idx[t + 2], tri_idx[t + 1]]
				for i: int in tri:
					if i < 0 or i >= vs.size(): bad = "the GLB file is damaged (bad index)"; break
					var p := xf * vs[i]
					if not p.is_finite() or _oob(p): bad = "the file contains invalid numbers"; break
					idx.append(_weld(p, verts, lookup))
				if bad != "": break
			if bad != "": break
	scene.free()
	if bad != "": return _bad(bad)
	return _finish(verts, idx)

static func _finish(verts: PackedVector3Array, idx: PackedInt32Array) -> Dictionary:
	# drop degenerate triangles
	var clean := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		if idx[t] != idx[t + 1] and idx[t + 1] != idx[t + 2] and idx[t] != idx[t + 2]: clean.append_array([idx[t], idx[t + 1], idx[t + 2]])
	if clean.size() < 12: return _bad("the model has no usable triangles")
	if clean.size() / 3 > MAX_TRIS * 4: return _bad("the model has too many triangles")
	return {"ok": true, "err": "", "vertices": verts, "indices": clean}

## Turns parsed triangles into one closed solid within the triangle limit, or says why not.
static func to_solid(parsed: Dictionary, max_tris := MAX_TRIS) -> Dictionary:
	if not parsed.ok: return {"ok": false, "err": parsed.err, "solid": null}
	var s := ForgeSolid.from_mesh(parsed.vertices, parsed.indices)
	if not s.is_valid() or s.is_empty(): return {"ok": false, "err": "the model is not a closed solid (holes, flipped or overlapping faces): " + s.get_error(), "solid": null}
	if s.tri_count() > max_tris:
		s = s.decimated(max_tris)
		if not s.is_valid() or s.tri_count() > max_tris: return {"ok": false, "err": "the model is too detailed (%d triangles after simplifying, limit %d)" % [s.tri_count(), max_tris], "solid": null}
	var bb := s.bounds()
	if s.volume() < 1e-7: return {"ok": false, "err": "the model has no volume", "solid": null}
	# bring it to a sensible place: centred on x/z, standing on y = 0
	var c := bb.get_center()
	var moved := s.transformed(Transform3D(Basis.IDENTITY, Vector3(-c.x, -bb.position.y, -c.z)))
	return {"ok": true, "err": "", "solid": moved}

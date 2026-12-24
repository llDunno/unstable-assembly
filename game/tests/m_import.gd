extends SceneTree
## M6: export and guarded import. `./gd run -s res://tests/m_import.gd`
var fails := 0

func check(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print("[m] ", "ok   " if ok else "FAIL ", what)

func stl_of(solid: ForgeSolid) -> PackedByteArray: return solid.to_stl()

func _init() -> void:
	var box := ForgeSolid.box(Vector3(0.4, 0.3, 0.2), true)
	# export and re-import of STL
	var path := ForgeIO.export_stl(box, "My Test: box!")
	check(path != "" and FileAccess.file_exists(path) and "My_Test__box_" in path, "STL written to the user folder (%s)" % path.get_file())
	var back := ForgeIO.to_solid(ForgeIO.parse(FileAccess.get_file_as_bytes(path), "stl"))
	check(back.ok and absf(back.solid.volume() - box.volume()) < 1e-4, "STL round trip keeps the volume (%f)" % (back.solid.volume() if back.ok else 0.0))
	check(back.ok and absf(back.solid.bounds().position.y) < 1e-4, "an imported model is put on y = 0")
	var glb := ForgeIO.export_glb(box, "box", PackedColorArray([Color.RED, Color.GREEN, Color.BLUE, Color.WHITE, Color.WHITE, Color.WHITE]), 2)
	check(glb != "" and FileAccess.file_exists(glb), "GLB written (%d bytes)" % FileAccess.get_file_as_bytes(glb).size())
	var gb := ForgeIO.to_solid(ForgeIO.parse(FileAccess.get_file_as_bytes(glb), "glb"))
	check(gb.ok and absf(gb.solid.volume() - box.volume()) < 1e-3, "GLB round trip keeps the volume (%f, %s)" % [gb.solid.volume() if gb.ok else 0.0, gb.err])
	# hostile and broken files
	check(not ForgeIO.parse(PackedByteArray(), "stl").ok, "empty file refused")
	var big := PackedByteArray(); big.resize(ForgeIO.MAX_FILE + 1)
	check(not ForgeIO.parse(big, "stl").ok and "larger" in ForgeIO.parse(big, "stl").err, "oversized file refused")
	check(not ForgeIO.parse(PackedByteArray([1, 2, 3]), "obj").ok, "unknown type refused")
	var trunc := stl_of(box).slice(0, 300)
	check(not ForgeIO.parse(trunc, "stl").ok, "truncated STL refused: %s" % ForgeIO.parse(trunc, "stl").err)
	var nan_stl := stl_of(box); nan_stl.encode_float(84 + 12, NAN)
	check(not ForgeIO.parse(nan_stl, "stl").ok, "STL with NaN refused")
	var huge := stl_of(box); huge.encode_float(84 + 12, 1e9)
	check(not ForgeIO.parse(huge, "stl").ok, "STL with huge coordinates refused")
	var lie := stl_of(box); lie.encode_u32(80, 5000000)
	check(not ForgeIO.parse(lie, "stl").ok, "STL claiming millions of triangles refused: %s" % ForgeIO.parse(lie, "stl").err)
	# an open mesh (a face is missing) is not a solid
	var open := stl_of(box)
	var open2 := open.slice(0, 84 + 50 * 11); open2.encode_u32(80, 11)
	var po := ForgeIO.to_solid(ForgeIO.parse(open2, "stl"))
	check(not po.ok and "closed solid" in po.err, "an open mesh is refused: %s" % po.err)
	# garbage GLB
	check(not ForgeIO.parse(PackedByteArray([0x67, 0x6C, 0x54, 0x46, 2, 0, 0, 0, 20, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]), "glb").ok, "a broken GLB is refused")
	check(not ForgeIO.parse("glTF garbage that is long enough to pass the length check".to_ascii_buffer(), "glb").ok, "a GLB with a wrong length is refused")
	# ASCII STL
	var asc := "solid x\n"
	var raw := box.raw_mesh(); var idx: PackedInt32Array = raw.indices; var vs: PackedVector3Array = raw.vertices
	for t in idx.size() / 3:
		asc += "facet normal 0 0 0\nouter loop\n"
		for k in 3: var v := vs[idx[t * 3 + k]]; asc += "vertex %f %f %f\n" % [v.x, v.y, v.z]
		asc += "endloop\nendfacet\n"
	asc += "endsolid x\n"
	var pa := ForgeIO.to_solid(ForgeIO.parse(asc.to_ascii_buffer(), "stl"))
	check(pa.ok and absf(pa.solid.volume() - box.volume()) < 1e-4, "ASCII STL accepted")
	# too many triangles
	var dense := ForgeSolid.sphere(0.5, 256)
	var pd := ForgeIO.to_solid(ForgeIO.parse(dense.to_stl(), "stl"), 20000)
	check(pd.ok or "too detailed" in pd.err, "a very dense model is simplified or refused cleanly (%s)" % ("ok, %d tris" % pd.solid.tri_count() if pd.ok else pd.err))
	print("[m] ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	quit(0 if fails == 0 else 1)

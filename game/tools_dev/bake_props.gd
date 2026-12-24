extends SceneTree
## Dev tool: bakes data/props.json (collision hulls, mass, size) and data/thumbs/*.png.
## Run through .tools/run_hidden.ps1:  --path game -s tools_dev/bake_props.gd -- [pack...]
const SCALE := {"city": 5.0, "space": 4.0, "dungeon": 0.75, "furniture": 0.75, "halloween": 0.75, "proto": 0.75, "kitchen": 0.6}
const TITLE := {"city": "City", "space": "Space", "dungeon": "Dungeon", "furniture": "Furniture", "halloween": "Spooky", "proto": "Building", "kitchen": "Kitchen"}
const HOLLOW := ["door", "wall", "arch", "window", "stairs", "table", "chair", "bench", "fence", "crypt", "slope", "structure", "shelf", "hole", "tunnel", "landingpad", "trailer", "couch", "bed", "corner", "gate"]
const LIGHT := ["food", "pillow", "coin", "can_", "plate", "bowl", "mug", "candle", "book", "papertowel", "jar", "key", "bottle", "banner", "menu"]
const HEAVY := ["building", "basemodule", "crypt", "terrain", "watertower", "tunnel", "structure", "landingpad", "drill"]

func _init() -> void:
	_run.call_deferred()

func _meshes(n: Node, xf: Transform3D, out: Array) -> void:
	if n is Node3D: xf = xf * n.transform
	if n is MeshInstance3D and n.mesh: out.append([n.mesh, xf])
	for c in n.get_children(): _meshes(c, xf, out)

func _has(id: String, words: Array) -> bool:
	for w in words:
		if w in id: return true
	return false

func _run() -> void:
	DirAccess.make_dir_recursive_absolute("res://data/thumbs")
	var vp := SubViewport.new(); vp.size = Vector2i(128, 128); vp.transparent_bg = true; vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X; vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var cam := Camera3D.new(); cam.projection = Camera3D.PROJECTION_ORTHOGONAL; vp.add_child(cam)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-50, 25, 0); sun.light_energy = 1.3; vp.add_child(sun)
	var we := WorldEnvironment.new(); we.environment = Environment.new()
	we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color.WHITE; we.environment.ambient_light_energy = 0.55; vp.add_child(we)
	var props := {}
	var only := OS.get_cmdline_user_args()
	for pack: String in SCALE:
		if not only.is_empty() and pack not in only: continue
		for f in DirAccess.get_files_at("res://assets/models/" + pack):
			if not (f.ends_with(".gltf") or f.ends_with(".glb")): continue
			var base := f.replace(".gltf", "").replace(".glb", "")
			if base.begins_with("car_") or base.begins_with("spacetruck") or "_withoutBase" in base: continue
			var path := "res://assets/models/%s/%s" % [pack, f]
			var id := pack + "_" + base.to_lower()
			var ps = load(path)
			if ps == null: printerr("SKIP ", path); continue
			var inst: Node3D = ps.instantiate()
			var ms := []; _meshes(inst, Transform3D.IDENTITY, ms)
			var s: float = SCALE[pack]
			var box := AABB(); var first := true
			for m in ms:
				for v in (m[0] as Mesh).get_faces():
					var p: Vector3 = m[1] * v * s
					if first: box = AABB(p, Vector3.ZERO); first = false
					else: box = box.expand(p)
			if first: continue
			var c := box.get_center()
			var hulls := []
			var vol := 0.0
			for m in ms:
				var shapes := []
				if _has(id, HOLLOW):
					var cfg := MeshConvexDecompositionSettings.new()
					cfg.max_convex_hulls = 10; cfg.max_num_vertices_per_convex_hull = 16; cfg.resolution = 20000; cfg.max_concavity = 0.02
					var tmp := MeshInstance3D.new(); tmp.mesh = m[0]; root.add_child(tmp)
					tmp.create_multiple_convex_collisions(cfg)
					for sb in tmp.get_children():
						for cs in sb.get_children(): if cs is CollisionShape3D: shapes.append(cs.shape)
					tmp.queue_free()
				if shapes.is_empty(): shapes = [(m[0] as Mesh).create_convex_shape(true, true)]
				for sh in shapes:
					if sh == null: continue
					var flat := []; var hb := AABB(); var hf := true
					for v in sh.points:
						var p: Vector3 = m[1] * v * s - c
						flat.append_array([snappedf(p.x, 0.001), snappedf(p.y, 0.001), snappedf(p.z, 0.001)])
						if hf: hb = AABB(p, Vector3.ZERO); hf = false
						else: hb = hb.expand(p)
					vol += maxf(hb.size.x, 0.03) * maxf(hb.size.y, 0.03) * maxf(hb.size.z, 0.03) * 0.6
					# Paper-thin or tiny hulls are unstable, the game falls back to a box when "hulls" is empty.
					if flat.size() >= 12 and minf(hb.size.x, minf(hb.size.y, hb.size.z)) > 0.04: hulls.append(flat)
			var dens := 60.0 if _has(id, LIGHT) else (260.0 if _has(id, HEAVY) else 130.0)
			props[id] = {"name": base.replace("_", " ").capitalize(), "cat": TITLE[pack], "path": path, "scale": s,
				"center": [snappedf(c.x, .001), snappedf(c.y, .001), snappedf(c.z, .001)],
				"size": [snappedf(box.size.x, .001), snappedf(box.size.y, .001), snappedf(box.size.z, .001)],
				"mass": snappedf(clampf(vol * dens, 1.0, 2500.0), 0.1), "hulls": hulls}
			inst.scale = Vector3.ONE * s; inst.position = -c; vp.add_child(inst)
			var r := box.size.length() * 0.5
			cam.size = r * 2.0; cam.position = Vector3(0.75, 0.6, 1).normalized() * (r * 3.0 + 1.0)
			cam.look_at(Vector3.ZERO); cam.far = r * 8.0 + 10.0
			await process_frame; await process_frame
			vp.get_texture().get_image().save_webp("res://data/thumbs/%s.webp" % id, true, 0.85)
			inst.queue_free(); await process_frame
	var fa := FileAccess.open("res://data/props%s.json" % ("" if only.is_empty() else "_" + "_".join(only)), FileAccess.WRITE)
	fa.store_string(JSON.stringify(props)); fa.close()
	print("BAKED ", props.size())
	quit()

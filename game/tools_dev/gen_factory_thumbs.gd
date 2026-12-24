extends Node
## Dev tool: renders the spawn-menu thumbnails of the factory props (data/thumbs/<id>.webp, 128 px) and the belt tool icon
## (assets/icons/tool_belt.png). Run after gen_factory.gd:  ./gd shot 120 -- --no-ui --no-save --test=res://tools_dev/gen_factory_thumbs.gd
const SIZE := 128
var vp: SubViewport
var cam: Camera3D
var holder: Node3D

func _ready() -> void:
	vp = SubViewport.new(); vp.size = Vector2i(SIZE, SIZE); vp.transparent_bg = true; vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS; vp.msaa_3d = Viewport.MSAA_4X
	add_child(vp)
	cam = Camera3D.new(); cam.fov = 30; vp.add_child(cam)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-48, 35, 0); sun.light_energy = 1.25; vp.add_child(sun)
	var we := WorldEnvironment.new(); var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR; e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.85, 0.88, 0.95); e.ambient_light_energy = 0.9; we.environment = e; vp.add_child(we)
	holder = Node3D.new(); vp.add_child(holder)
	await get_tree().create_timer(0.4).timeout
	var n := 0
	for id: String in Registry.props:
		var d: Dictionary = Registry.props[id]
		if not (d.get("factory", false) or d.has("crate")): continue
		await _shot(Registry.prop_visual(id), Vector3(0.6, 0.45, 0.8), 1.6, "res://data/thumbs/%s.webp" % id)
		n += 1
	var tile := Node3D.new()
	for k in [[Vector3(0, 0, 0), "flat"], [Vector3(0, 0, -1), "flat"], [Vector3(0, 0, 1), "flat"]]:
		var mi := MeshInstance3D.new(); mi.mesh = FactoryModels.belt_tile(k[1]); mi.position = k[0]; tile.add_child(mi)
	await _shot(tile, Vector3(0.9, 0.7, 0.75), 3.0, "res://assets/icons/tool_belt.png")
	FarmManager.ensure()
	var bag := Node3D.new()   # the Seed Bag: a sack with a tied neck and three crops growing out of it
	var sack := MeshInstance3D.new(); sack.mesh = FactoryModels._lump(0.55, 7.0, 1.0, Color(0.82, 0.66, 0.38)); sack.material_override = FarmView.material(); sack.position = Vector3(0, 0.3, 0)
	bag.add_child(sack)
	var neck := MeshInstance3D.new(); neck.mesh = FactoryModels._lump(0.22, 3.0, 0.7, Color(0.55, 0.42, 0.25)); neck.material_override = FarmView.material(); neck.position = Vector3(0, 0.78, 0)
	bag.add_child(neck)
	var si := 0
	for k in FarmManager.kinds:
		var c := MeshInstance3D.new(); c.mesh = FarmView.mesh(k, 3); c.material_override = FarmView.material()
		c.position = Vector3(-0.45 + 0.45 * si, 0.86, 0.1 * (si % 2)); c.scale = Vector3.ONE * 0.9; bag.add_child(c); si += 1
	bag.scale = Vector3.ONE * 0.62; bag.position = Vector3(0, -0.2, 0)
	await _shot(bag, Vector3(0.5, 0.45, 0.8), 2.0, "res://assets/icons/tool_seeds.png")
	print("[thumbs] done ", n + 1)
	get_tree().quit()

func _shot(node: Node3D, dir: Vector3, size: float, path: String) -> void:
	for c in holder.get_children(): c.queue_free()
	await get_tree().process_frame
	holder.add_child(node)
	var center := Vector3(0, 0.1 if size < 2.0 else 0.2, 0)
	var dist := size / (2.0 * tan(deg_to_rad(cam.fov * 0.5)))
	cam.position = center + dir.normalized() * dist
	cam.look_at(center)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	if path.ends_with(".webp"): img.save_webp(path, true, 0.9)
	else: img.save_png(path)

extends Node
## Developer tool: renders data/thumbs/gadget_*.webp (128x128, transparent) from the gadget models.
## Run: ./gd shot 60 -- --no-ui --test=res://tests/f_thumbs.gd
func _ready() -> void:
	_render.call_deferred()

func _aabb(n: Node, acc: Array) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		var a: AABB = mi.global_transform * mi.get_aabb()
		acc[0] = a if acc[0] == null else (acc[0] as AABB).merge(a)
	for c in n.get_children(): _aabb(c, acc)

func _render() -> void:
	var done := 0
	for kind in GadgetDefs.KINDS:
		var vp := SubViewport.new()
		vp.size = Vector2i(128, 128); vp.transparent_bg = true; vp.own_world_3d = true
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		vp.msaa_3d = Viewport.MSAA_4X
		add_child(vp)
		var holder := Node3D.new(); vp.add_child(holder)
		var model: Node3D = (load("res://assets/models/gadgets/%s.tscn" % kind) as PackedScene).instantiate()
		holder.add_child(model)
		var acc: Array = [null]
		_aabb(model, acc)
		var box: AABB = acc[0]
		var center := box.get_center()
		var radius := box.size.length() * 0.5
		var env := WorldEnvironment.new(); var e := Environment.new()
		e.background_mode = Environment.BG_CLEAR_COLOR
		e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(1, 1, 1); e.ambient_light_energy = 0.55
		e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		env.environment = e; vp.add_child(env)
		var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-45, -35, 0); sun.light_energy = 1.1; vp.add_child(sun)
		var cam := Camera3D.new(); cam.fov = 28.0; vp.add_child(cam)
		var dir := Vector3(-0.62, 0.55, -0.9).normalized()
		cam.position = center + dir * (radius / sin(deg_to_rad(cam.fov * 0.5)) * 1.02)
		cam.look_at_from_position(cam.position, center)
		cam.current = true
		for i in 4: await get_tree().process_frame
		var img := vp.get_texture().get_image()
		img.save_webp("res://data/thumbs/gadget_%s.webp" % kind, false, 1.0)
		vp.queue_free()
		done += 1
	print("[f_thumbs] rendered ", done)
	get_tree().quit(0)

extends Node
## Dev tool: renders data/thumbs/<vehicle id>.webp (128x128, transparent, isometric).
## Run: ./gd shot 120 -- --no-ui --test=res://vehicles/gen_thumbs.gd
const SIZE := 128

func _ready() -> void: _run()

func _run() -> void:
	var ids: Array = []
	for id: String in Registry.props: if Registry.props[id].get("vehicle", false): ids.append(id)
	ids.sort()
	var vp := SubViewport.new(); vp.size = Vector2i(SIZE, SIZE); vp.transparent_bg = true; vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS; vp.msaa_3d = Viewport.MSAA_4X
	add_child(vp)
	var env := Environment.new(); env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.78, 0.85); env.ambient_light_energy = 0.9
	var we := WorldEnvironment.new(); we.environment = env; vp.add_child(we)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-50, 40, 0); sun.light_energy = 1.2; vp.add_child(sun)
	var cam := Camera3D.new(); cam.projection = Camera3D.PROJECTION_ORTHOGONAL; vp.add_child(cam)
	for id: String in ids:
		var holder := Registry.prop_visual(id); vp.add_child(holder)
		var size := Registry.prop_size(id)
		cam.size = size.length() * 0.95
		var dir := Vector3(1.0, 0.75, 1.0).normalized()
		cam.position = dir * 30.0; cam.look_at_from_position(dir * 30.0, Vector3.ZERO, Vector3.UP)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		img.save_webp("res://data/thumbs/%s.webp" % id, false, 0.9)
		print("[thumb] ", id)
		holder.queue_free()
	get_tree().quit()

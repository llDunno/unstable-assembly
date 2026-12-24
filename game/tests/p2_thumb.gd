extends Node
## Team P2: renders data/thumbs/vehicle_cart.webp like vehicles/gen_thumbs.gd does for the other vehicles.
## ./gd shot 40 -- --no-ui --test=res://tests/p2_thumb.gd
func _ready() -> void:
	var id := "vehicle_cart"
	var vp := SubViewport.new(); vp.size = Vector2i(128, 128); vp.transparent_bg = true; vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS; vp.msaa_3d = Viewport.MSAA_4X
	add_child(vp)
	var env := Environment.new(); env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.78, 0.85); env.ambient_light_energy = 0.9
	var we := WorldEnvironment.new(); we.environment = env; vp.add_child(we)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-50, 40, 0); sun.light_energy = 1.2; vp.add_child(sun)
	var cam := Camera3D.new(); cam.projection = Camera3D.PROJECTION_ORTHOGONAL; vp.add_child(cam)
	var holder := Registry.prop_visual(id); vp.add_child(holder)
	var rig := WheelRig.new(holder, Registry.prop(id))
	rig.update(0.0, 0.0, 0.016)
	var size := Registry.prop_size(id)
	cam.size = size.length() * 1.15
	var dir := Vector3(1.0, 0.75, 1.0).normalized()
	cam.look_at_from_position(dir * 30.0, Vector3.ZERO, Vector3.UP)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_webp("res://data/thumbs/%s.webp" % id, false, 0.9)
	print("[thumb] ", id)
	get_tree().quit()

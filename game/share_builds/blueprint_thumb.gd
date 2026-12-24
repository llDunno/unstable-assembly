class_name BlueprintThumb
extends RefCounted
## A small picture of a blueprint: its props and blocks drawn in a hidden viewport with their own light. Needs a renderer
## (returns null on a headless run).
const SIZE := Vector2i(192, 144)

## Draws `bp` and returns the image. `host` is any node in the scene tree.
static func render(host: Node, bp: Dictionary) -> Image:
	if DisplayServer.get_name() == "headless": return null
	var vp := SubViewport.new()
	vp.size = SIZE; vp.own_world_3d = true; vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	vp.msaa_3d = Viewport.MSAA_4X
	host.add_child(vp)
	var root := Node3D.new(); vp.add_child(root)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color(0.75, 0.8, 0.9); env.ambient_light_energy = 0.9
	var we := WorldEnvironment.new(); we.environment = env; root.add_child(we)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-50, 35, 0); sun.light_energy = 1.2; root.add_child(sun)
	var lo := Vector3(INF, INF, INF); var hi := Vector3(-INF, -INF, -INF)
	for e: Dictionary in bp.props:
		var vis := Registry.prop_visual(str(e.d))
		var xf := Blueprint.prop_transform(e, Vector3.ZERO, 0.0, true)
		if not bool(bp.get("abs", false)): xf.origin += Vector3(0.5, 0, 0.5)
		root.add_child(vis); vis.transform = xf
		var half := Registry.prop_size(str(e.d)) * 0.5
		lo = lo.min(xf.origin - half); hi = hi.max(xf.origin + half)
	if bp.has("box"):
		var cells := _cells(bp)
		if not cells.is_empty():
			var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true
			var bm := BoxMesh.new(); bm.size = Vector3.ONE * 0.98
			var mat := StandardMaterial3D.new(); mat.vertex_color_use_as_albedo = true; mat.roughness = 0.9
			bm.material = mat
			mm.mesh = bm; mm.instance_count = cells.size()
			for i in cells.size():
				var c: Vector3i = cells[i][0]
				mm.set_instance_transform(i, Transform3D(Basis(), Vector3(c) + Vector3.ONE * 0.5))
				mm.set_instance_color(i, cells[i][1])
				lo = lo.min(Vector3(c)); hi = hi.max(Vector3(c) + Vector3.ONE)
			var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; root.add_child(mi)
	if lo.x == INF: vp.queue_free(); return null
	var centre := (lo + hi) * 0.5
	var radius := maxf((hi - lo).length() * 0.5, 0.6)
	var cam := Camera3D.new(); cam.projection = Camera3D.PROJECTION_ORTHOGONAL; cam.size = radius * 1.9
	root.add_child(cam)
	cam.global_transform = Transform3D(Basis.from_euler(Vector3(deg_to_rad(-28), deg_to_rad(38), 0)), centre).translated_local(Vector3(0, 0, radius * 3.0))
	cam.current = true
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	vp.queue_free()
	return img

static func _cells(bp: Dictionary) -> Array:
	var out := []
	for c: Array in Blueprint.block_cells(bp, Vector3(0.5, 0, 0.5), 0.0):
		var col := Color(str(Registry.block(Registry.block_id(str(c[1]))).get("color", "#888888")))
		out.append([c[0], col])
	return out

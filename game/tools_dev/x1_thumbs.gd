extends Node
## Dev tool (x1): renders a 128 px thumbnail of every starter item into wardrobe/items/thumbs/<id>.png.
## Run: ./gd shot 120 -- --no-ui --no-save --test=res://tools_dev/x1_thumbs.gd
const SIZE := 128
var vp: SubViewport
var cam: Camera3D
var holder: Node3D

func _ready() -> void:
	vp = SubViewport.new(); vp.size = Vector2i(SIZE, SIZE); vp.transparent_bg = true; vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS; vp.msaa_3d = Viewport.MSAA_4X
	add_child(vp)
	cam = Camera3D.new(); cam.fov = 28; vp.add_child(cam)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-40, 35, 0); sun.light_energy = 1.1; vp.add_child(sun)
	var we := WorldEnvironment.new(); var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR; e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.85, 0.88, 0.95); e.ambient_light_energy = 0.8; we.environment = e; vp.add_child(we)
	holder = Node3D.new(); vp.add_child(holder)
	await get_tree().create_timer(0.3).timeout
	for id in WardrobeCatalog.all_ids(): await _one(id)
	print("[thumbs] done ", WardrobeCatalog.all_ids().size())
	get_tree().quit()

func _frame(c: Vector3, size: float, yaw: float = 25.0) -> void:
	var d := size / (2.0 * tan(deg_to_rad(cam.fov * 0.5)))
	var dir := Vector3(sin(deg_to_rad(yaw)), 0.12, cos(deg_to_rad(yaw))).normalized()
	cam.position = c + dir * d
	cam.look_at(c)

func _one(id: String) -> void:
	for ch in holder.get_children(): ch.queue_free()
	await get_tree().process_frame
	var it := WardrobeCatalog.item(id)
	var colors := [3, 14, 48, 24, 63, 56]
	if WardrobeCatalog.is_shell(id) or it["slot"] in ["hair", "face"]:
		var parts := {"face": "face_neutral", "hair": "hair_crop"}
		parts[it["slot"]] = id
		var node := CharBuilder.build({"body": 0, "colors": colors, "parts": parts}, 0, false)
		node.rotation_degrees.y = 180.0
		holder.add_child(node)
		match String(it["slot"]):
			"hair", "face": _frame(Vector3(0, 1.66, 0), 0.48, 205.0)
			"top", "outerwear": _frame(Vector3(0, 1.3, 0), 1.0, 205.0)
			"bottom": _frame(Vector3(0, 0.62, 0), 1.0, 205.0)
			"shoes": _frame(Vector3(0, 0.25, 0), 0.62, 205.0)
			"gloves": _frame(Vector3(0.85, 1.4, 0), 0.42, 205.0)
	else:
		var g := WardrobeCatalog.rigid_geo(id, 0, "")
		g.paint(CharBuilder._map(CharBuilder.normalize({"colors": colors}), {}, id))
		var mi := MeshInstance3D.new(); mi.mesh = CharLook.to_mesh(g, false); holder.add_child(mi)
		var bb := g.aabb()
		_frame(bb.get_center(), maxf(bb.size.x, maxf(bb.size.y, bb.size.z)) * 1.25, 155.0)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png("res://wardrobe/items/thumbs/%s.png" % id)

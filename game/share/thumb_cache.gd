class_name ThumbCache
extends Node
## Small pictures of items for the store cards, drawn one at a time by one hidden viewport and kept in memory.
## Without a renderer (headless) nothing is drawn and cards show a plain tile.
signal ready_id(id: String)
const SIZE := Vector2i(176, 132)
var _tex := {}
var _queue: Array[String] = []
var _items := {}
var _vp: SubViewport
var _pivot: Node3D
var _cam: Camera3D
var _busy := false
var _closing := false

func _ready() -> void:
	if DisplayServer.get_name() == "headless": return
	_vp = SubViewport.new()
	_vp.size = SIZE; _vp.own_world_3d = true; _vp.transparent_bg = true; _vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	_pivot = Node3D.new(); _vp.add_child(_pivot)
	_cam = Camera3D.new(); _cam.fov = 30.0; _vp.add_child(_cam)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-38, 28, 0); sun.light_energy = 1.4; _vp.add_child(sun)
	var env := Environment.new(); env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color(0.8, 0.85, 1.0); env.ambient_light_energy = 0.75
	_cam.environment = env

## The picture if it is ready; otherwise null, and it is drawn soon (ready_id is emitted).
func get_texture(id: String, item: Dictionary) -> Texture2D:
	if _tex.has(id): return _tex[id]
	if _vp != null and not _items.has(id) and ItemMesh.can_preview(item):
		_items[id] = item; _queue.append(id)
	return null

func _exit_tree() -> void:
	_closing = true
	_queue.clear()

func _process(_dt: float) -> void:
	if _closing: return
	if _busy or _queue.is_empty() or _vp == null: return
	_busy = true
	var id: String = _queue.pop_front()
	var item: Dictionary = _items[id]
	for c in _pivot.get_children(): c.queue_free()
	var node := ItemMesh.build(item)
	_pivot.add_child(node)
	_pivot.rotation.y = 0.6
	var bounds := _bounds(item)
	_cam.position = Vector3(0, 0.12, maxf(maxf(bounds.x, bounds.y), 0.12) * 2.6)
	_cam.look_at(Vector3.ZERO)
	_pivot.position = -_center(item)
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	if _closing: return
	await RenderingServer.frame_post_draw
	if _closing: return
	var img := _vp.get_texture().get_image()
	if img != null and not img.is_empty(): _tex[id] = ImageTexture.create_from_image(img)
	_items.erase(id)
	_busy = false
	if _tex.has(id): ready_id.emit(id)

func _bounds(item: Dictionary) -> Vector3:
	var r := ItemCheck.check(item)
	return r.aabb.size if r.ok else Vector3(0.5, 0.5, 0.5)

func _center(item: Dictionary) -> Vector3:
	var r := ItemCheck.check(item)
	return r.aabb.get_center() if r.ok else Vector3.ZERO

func cached(id: String) -> Texture2D: return _tex.get(id)

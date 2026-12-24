class_name ItemCard
extends PanelContainer
## The one card used for every piece in the wardrobe: a small rendered picture, name, where it is worn, triangle count and a row
## of actions. Actions are plain strings the owner listens for through `acted(action)`.
signal acted(action: String)
const THUMB := 72
var item := {}
var _active := false
var _thumb_vp: SubViewport
var _buttons := {}

## `actions`: [[id, caption], ...]. `note` is a second muted line (for example "worn by Ada").
func setup(it: Dictionary, actions: Array, note := "") -> ItemCard:
	item = it
	theme_type_variation = "Card"
	custom_minimum_size = Vector2(0, 0)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var col := UIKit.vbox(8)
	add_child(col)
	var top := UIKit.hbox(12)
	col.add_child(top)
	top.add_child(_thumbnail())
	var info := UIKit.vbox(2)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var name := UIKit.label(str(it.get("name", "Item")), 21)
	name.clip_text = true; name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info.add_child(name)
	var pt := str(it.get("point", ""))
	var origin := "player-made" if it.get("id") is String else "built-in"
	info.add_child(UIKit.label("%s  -  %s" % [Wardrobe.POINT_TITLES.get(pt, pt), origin], 16, BYTheme.MUTED))
	info.add_child(UIKit.label("%d triangles" % int(it.get("tris", 0)), 16, BYTheme.MUTED))
	if note != "": info.add_child(UIKit.label(note, 16, BYTheme.AMBER))
	top.add_child(info)
	if not actions.is_empty():
		var row := UIKit.hbox(6)
		for a: Array in actions:
			var b := UIKit.button(a[1], "", func(): acted.emit(a[0]))
			b.custom_minimum_size = Vector2(0, 48)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(b); _buttons[a[0]] = b
		col.add_child(row)
	return self

func button(id: String) -> Button: return _buttons.get(id)

func set_active(on: bool) -> void:
	_active = on
	theme_type_variation = "RowMe" if on else "Card"

func is_active() -> bool: return _active

## Picture of the item on a tiny private 3D scene, rendered once.
func _thumbnail() -> Control:
	var box := TextureRect.new()
	box.custom_minimum_size = Vector2(THUMB, THUMB)
	box.stretch_mode = TextureRect.STRETCH_SCALE
	box.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var tp := "res://wardrobe/items/thumbs/%s.png" % str(item.get("key", ""))
	if item.get("key") is String and ResourceLoader.exists(tp):
		box.texture = load(tp)
		return box
	var mesh: Mesh = item.get("mesh")
	if mesh == null: return box
	_thumb_vp = SubViewport.new()
	_thumb_vp.size = Vector2i(THUMB * 2, THUMB * 2)
	_thumb_vp.own_world_3d = true; _thumb_vp.transparent_bg = true; _thumb_vp.msaa_3d = Viewport.MSAA_4X
	_thumb_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var mi := MeshInstance3D.new(); mi.mesh = mesh
	var roles: Array = item.get("roles", [])
	for s in mesh.get_surface_count():
		if mesh.surface_get_material(s) is ShaderMaterial: continue    ## built-in pieces carry their own colours
		var m := StandardMaterial3D.new(); m.roughness = 0.85
		var role := str(roles[mini(s, roles.size() - 1)]) if not roles.is_empty() else "main"
		m.albedo_color = Wardrobe.role_color(maxi(Wardrobe.ROLES.find(role), 0), _default_index(role))
		mi.set_surface_override_material(s, m)
	_thumb_vp.add_child(mi)
	var aabb: AABB = item.get("aabb", AABB(Vector3(-0.2, -0.2, -0.2), Vector3.ONE * 0.4))
	var cam := Camera3D.new()
	var radius := maxf(aabb.size.length() * 0.5, 0.05)
	cam.fov = 30.0
	var centre := aabb.get_center()
	var dir := Vector3(0.55, 0.4, 1.0).normalized()
	cam.position = centre + dir * radius / sin(deg_to_rad(15.0)) * 1.05
	_thumb_vp.add_child(cam)
	cam.look_at_from_position(cam.position, centre, Vector3.UP)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-35, 35, 0); sun.light_energy = 1.2; _thumb_vp.add_child(sun)
	var env := Environment.new(); env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color(0.85, 0.88, 1.0); env.ambient_light_energy = 0.7
	cam.environment = env
	box.add_child(_thumb_vp)
	box.texture = _thumb_vp.get_texture()
	return box

func _ready() -> void:
	if _thumb_vp: _render_later()

func _render_later() -> void:
	for _i in 2: await get_tree().process_frame
	if is_instance_valid(_thumb_vp): _thumb_vp.render_target_update_mode = SubViewport.UPDATE_ONCE

static func _default_index(role: String) -> int:
	match role:
		"hair": return 12
		"main": return 22
		"second": return 41
		"trim": return 5
		"skin": return 3
		_: return 55

class_name RecordBoard
extends Node3D
## The physical board at spawn: the server records of this map (name, value, holder), written on both faces of a
## wooden board on two posts. Client only; it has no collision, so thrown props and players pass through it.
const W := 4.2
const H := 2.6
const BOTTOM := 1.0
var _titles: Label3D
var _values: Label3D
var _holders: Label3D
var _head: Label3D
var _foot: Label3D
var _back: Array[Label3D] = []

var _centre := Vector3.ZERO
var _map: MapDef

## Where the board stands before it settles: the map's choice, else the middle of the team-0 spawns.
static func nominal_spot(map: MapDef) -> Vector3:
	var spot := map.board_spot()
	if spot == Vector3.INF:
		var s := map.spawns(0)
		var c := Vector3.ZERO
		for xf: Transform3D in s: c += xf.origin
		spot = c / maxf(1.0, float(s.size()))
		spot.y = map.surface_y(spot.x, spot.z)
	return spot

static func place(parent: Node3D, map: MapDef) -> RecordBoard:
	var spot := nominal_spot(map)
	var b := RecordBoard.new(); b.name = "RecordBoard"; b._map = map
	b.position = spot; b._centre = spot
	b.visible = false
	parent.add_child(b)
	return b

## Once the world's colliders exist, stand on the first free spot around the preferred one, facing the middle of the spawns.
func _settle() -> void:
	for _i in 4: await get_tree().physics_frame
	await get_tree().create_timer(2.0).timeout
	if not is_inside_tree(): return   # the world was left meanwhile
	var space := get_world_3d().direct_space_state
	var shape := BoxShape3D.new(); shape.size = Vector3(W + 0.6, BOTTOM + H + 0.4, 1.0)
	var q := PhysicsShapeQueryParameters3D.new(); q.shape = shape; q.collision_mask = Layers.WORLD
	var found := false
	var spawn_pts: Array[Vector3] = []
	for t in 3: for xf: Transform3D in _map.spawns(t): spawn_pts.append(xf.origin)
	for strict in [true, false]:
		for radius: float in [0.0, 3.0, 5.0, 7.0, 9.0, 12.0, 16.0]:
			for k in (1 if radius == 0.0 else 10):
				var a := TAU * k / 10.0
				var at := _centre + Vector3(cos(a), 0, sin(a)) * radius
				var dir := _centre - at; dir.y = 0.0
				var yaw := atan2(dir.x, dir.z) if dir.length() > 0.1 else 0.0
				q.transform = Transform3D(Basis(Vector3.UP, yaw), at + Vector3(0, (BOTTOM + H) * 0.5 + 0.25, 0))
				if space.intersect_shape(q, 1).is_empty() and (not strict or _clear_of_spawns(Transform3D(Basis(Vector3.UP, yaw), at), spawn_pts)):
					global_position = at; rotation.y = yaw; found = true; break
			if found: break
		if found: break
	visible = true

## No spawn may stand within 4 m of the board's face, or the board fills the view of whoever spawns there.
static func _clear_of_spawns(xf: Transform3D, pts: Array[Vector3]) -> bool:
	var inv := xf.affine_inverse()
	for p: Vector3 in pts:
		var l := inv * p
		if Vector2(maxf(absf(l.x) - W * 0.5, 0.0), l.z).length() < 4.0: return false
	return true

func _ready() -> void:
	var wood := StandardMaterial3D.new(); wood.albedo_color = Color(0.2, 0.15, 0.11); wood.roughness = 0.85
	var trim := StandardMaterial3D.new(); trim.albedo_color = Color(0.86, 0.63, 0.2); trim.roughness = 0.55
	for sx in [-W * 0.42, W * 0.42]:
		var post := MeshInstance3D.new(); var pm := BoxMesh.new(); pm.size = Vector3(0.16, BOTTOM + H, 0.16)
		post.mesh = pm; post.material_override = wood; post.position = Vector3(sx * 1.14, (BOTTOM + H) * 0.5, -0.14)
		add_child(post)
	var panel := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(W, H, 0.1)
	panel.mesh = bm; panel.material_override = wood; panel.position = Vector3(0, BOTTOM + H * 0.5, 0)
	add_child(panel)
	var frame := MeshInstance3D.new(); var fm := BoxMesh.new(); fm.size = Vector3(W + 0.16, H + 0.16, 0.06)
	frame.mesh = fm; frame.material_override = trim; frame.position = Vector3(0, BOTTOM + H * 0.5, 0)
	add_child(frame)
	var faces: Array[Dictionary] = []
	for side in [1.0, -1.0]:
		var f := Node3D.new(); f.position = Vector3(0, BOTTOM + H * 0.5, 0.056 * side); f.rotation.y = 0.0 if side > 0 else PI
		add_child(f)
		var head := _label(f, "RECORDS", 64, Vector3(0, H * 0.5 - 0.28, 0), HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.82, 0.38))
		var t := _label(f, "", 34, Vector3(-W * 0.5 + 0.18, H * 0.5 - 0.62, 0), HORIZONTAL_ALIGNMENT_LEFT, Color(0.95, 0.95, 0.9))
		var v := _label(f, "", 34, Vector3(0.35, H * 0.5 - 0.62, 0), HORIZONTAL_ALIGNMENT_RIGHT, Color(1.0, 0.82, 0.38))
		var h := _label(f, "", 34, Vector3(W * 0.5 - 0.18, H * 0.5 - 0.62, 0), HORIZONTAL_ALIGNMENT_RIGHT, Color(0.7, 0.85, 1.0))
		var foot := _label(f, "", 28, Vector3(0, -H * 0.5 + 0.22, 0), HORIZONTAL_ALIGNMENT_CENTER, Color(0.75, 0.75, 0.72))
		faces.append({"head": head, "t": t, "v": v, "h": h, "foot": foot})
	_faces = faces
	Game.services.records.changed.connect(refresh)
	refresh()
	_settle()

var _faces: Array[Dictionary] = []

func _label(parent: Node3D, text: String, size: int, pos: Vector3, align: int, color: Color) -> Label3D:
	var l := Label3D.new()
	l.text = text; l.font_size = size; l.pixel_size = 0.0052; l.modulate = color
	l.outline_size = 6; l.outline_modulate = Color(0.05, 0.03, 0.02)
	l.horizontal_alignment = align as HorizontalAlignment
	l.vertical_alignment = VERTICAL_ALIGNMENT_TOP if pos.y < H * 0.5 - 0.4 and pos.y > -H * 0.5 + 0.4 else VERTICAL_ALIGNMENT_CENTER
	l.position = pos; l.shaded = false; l.double_sided = false
	parent.add_child(l)
	return l

func refresh() -> void:
	var lines: Array = Game.services.records.lines_for(Game.map_id, "")
	var t := ""; var v := ""; var h := ""
	for l: Array in lines.slice(0, 7):
		t += str(l[0]).get_slice(" (", 0) + "\n"; v += str(l[2]) + "\n"; h += str(l[1]) + "\n"
	var empty := lines.is_empty()
	for f in _faces:
		(f.head as Label3D).text = "RECORDS - %s" % UIKit.map_title(Game.map_id).to_upper()
		(f.t as Label3D).text = "No records yet.\nBe the first." if empty else t
		(f.v as Label3D).text = "" if empty else v
		(f.h as Label3D).text = "" if empty else h
		(f.foot as Label3D).text = "Beat a number and everyone hears about it"

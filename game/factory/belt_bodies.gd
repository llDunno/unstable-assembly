class_name BeltBodies
extends Node3D
## Collision of the belts, on the server and on every client: one static body per belt cell on the world layer (players walk on them,
## crates rest on them, rays see them as kind "belt" with the cell key as ref). Ramps are wedges.
var bodies := {}      ## cell key -> StaticBody3D
static var _shapes := {}

static func _shape(kind: String) -> Shape3D:
	if _shapes.has(kind): return _shapes[kind]
	var s: Shape3D
	var h := BeltSim.SURF
	match kind:
		"up":
			var pts := PackedVector3Array([Vector3(-0.5, 0, 0.5), Vector3(0.5, 0, 0.5), Vector3(-0.5, h, 0.5), Vector3(0.5, h, 0.5),
				Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, -0.5), Vector3(-0.5, 1.0 + h, -0.5), Vector3(0.5, 1.0 + h, -0.5)])
			var c := ConvexPolygonShape3D.new(); c.points = pts; s = c
		"down":
			var pts := PackedVector3Array([Vector3(-0.5, h - 0.15, 0.5), Vector3(0.5, h - 0.15, 0.5), Vector3(-0.5, h, 0.5), Vector3(0.5, h, 0.5),
				Vector3(-0.5, h - 1.15, -0.5), Vector3(0.5, h - 1.15, -0.5), Vector3(-0.5, h - 1.0, -0.5), Vector3(0.5, h - 1.0, -0.5)])
			var c := ConvexPolygonShape3D.new(); c.points = pts; s = c
		_:
			var b := BoxShape3D.new(); b.size = Vector3(1.0, h, 1.0); s = b
	_shapes[kind] = s
	return s

func has_body(key: int) -> bool: return bodies.has(key)

## Makes the body of one cell match the belt there (or removes it when the belt is gone). `sim` is the BeltSim that knows the cells.
func sync_cell(sim: BeltSim, cell: Vector3i) -> void:
	var key := BeltSim.key_of(cell)
	var code: int = sim.belts.get(key, -1)
	var old: StaticBody3D = bodies.get(key)
	if code < 0:
		if old != null: old.queue_free(); bodies.erase(key)
		return
	var slope := BeltSim.slope_of(code)
	var kind := "flat" if slope == 0 else ("up" if slope > 0 else "down")
	var yaw := -float(BeltSim.dir_of(code)) * PI * 0.5
	if old != null and old.get_meta("kind_shape", "") == kind:
		old.rotation.y = yaw
		return
	if old != null: old.queue_free()
	var b := StaticBody3D.new()
	b.collision_layer = Layers.WORLD; b.collision_mask = 0
	b.set_meta("kind", "belt"); b.set_meta("ref", key); b.set_meta("kind_shape", kind)
	var cs := CollisionShape3D.new(); cs.shape = _shape(kind)
	if kind == "flat": cs.position = Vector3(0, BeltSim.SURF * 0.5, 0)
	b.add_child(cs)
	b.position = Vector3(cell) + Vector3(0.5, 0, 0.5); b.rotation.y = yaw
	add_child(b)
	bodies[key] = b

func sync_all(sim: BeltSim) -> void:
	for k: int in bodies.keys():
		if not sim.belts.has(k): (bodies[k] as Node).queue_free(); bodies.erase(k)
	for k: int in sim.belts: sync_cell(sim, BeltSim.cell_of(k))

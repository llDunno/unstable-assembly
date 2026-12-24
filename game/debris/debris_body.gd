class_name DebrisBody
extends RigidBody3D
## One falling piece. On the server (and a listen host) a real rigid body whose collision is the piece's cells merged into
## boxes; on remote clients a frozen kinematic mirror that follows the snapshots. The origin is the centre of the grid
## (`dims`), the render mesh comes from the chunk mesher. Colliders carry meta kind = "debris", ref = id.

const INTERP := 0.1            ## mirrors render this far behind the newest snapshot
const IMPACT_MIN := 2.5        ## speed lost in one step above which an impact is recorded
const MAX_SAMPLES := 12

static var _phys := {}         ## material id -> PhysicsMaterial

var did := 0
var dims := Vector3i.ONE
var ids := PackedInt32Array()
var mat := 0
var cells := 0
var by := 0                    ## server: the player whose cut this is (0 = the map)
var age := 0.0                 ## server
var still := 0.0               ## server: seconds without real motion
var hurt_at := {}              ## server: peer -> time of the last damage this body did to them
var shape_bytes := PackedByteArray()   ## server: DebrisShape.encode of the grid, sent to clients
var next_land := 0.0           ## server: earliest time of the next attempt to turn into blocks
var rest_sent := false         ## server: the exact pose of the sleeping body went out
var mirror := false
var held := false              ## server: frozen in place because its column is not in memory (or /freeze)
var color := Color.WHITE
var impacts: Array = []        ## server: [kind, ref, position, speed lost, velocity before] since the manager last looked
var _visual: MeshInstance3D
var _prev_v := Vector3.ZERO
var _samples: Array = []       ## mirrors: [time, pos, quat]

func setup(p_did: int, p_dims: Vector3i, p_ids: PackedInt32Array, p_mirror: bool) -> void:
	did = p_did; dims = p_dims; ids = p_ids; mirror = p_mirror
	name = "Debris%d" % did
	set_meta("kind", "debris"); set_meta("ref", did)
	collision_layer = Layers.PROPS
	collision_mask = Layers.WORLD | Layers.PROPS | Layers.PLAYERS
	var info := DebrisShape.material_of(ids)
	mat = info.mat; cells = info.cells; mass = info.mass
	for id in ids: if id != 0: color = Color(Registry.block(id).color); break
	for cs in DebrisShape.shapes(dims, ids): add_child(cs)
	physics_material_override = _material_for(mat)
	can_sleep = true
	linear_damp = 0.05; angular_damp = 0.5
	set_process(mirror)
	if mirror:
		freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		freeze = true
	else:
		contact_monitor = true; max_contacts_reported = 8
		continuous_cd = true

static func _material_for(m: int) -> PhysicsMaterial:
	if not _phys.has(m):
		var pm := PhysicsMaterial.new()
		pm.friction = clampf(Materials.friction[m], 0.2, 1.0); pm.bounce = minf(0.2, Materials.bounce[m])
		_phys[m] = pm
	return _phys[m]

## Gives the body its picture. Called by the manager within its frame budget (the mesh costs a few milliseconds).
func show_mesh() -> void:
	if _visual != null or Net.is_dedicated(): return
	_visual = MeshInstance3D.new()
	_visual.mesh = DebrisShape.mesh(dims, ids)
	_visual.position = -Vector3(dims) * 0.5
	add_child(_visual)

func has_mesh() -> bool: return _visual != null

## World cell of the grid cell `c` when the body is at its pose (any rotation: the cell holding the centre of that cell).
func cell_at(c: Vector3i) -> Vector3i:
	return Vector3i((global_transform * (Vector3(c) + Vector3.ONE * 0.5 - Vector3(dims) * 0.5)).floor())

## Every filled cell as [world cell, block id].
func world_cells() -> Array:
	var out := []
	for y in dims.y:
		for z in dims.z:
			for x in dims.x:
				var id := ids[x + dims.x * (z + dims.z * y)]
				if id != 0: out.append([cell_at(Vector3i(x, y, z)), id])
	return out

## Freezes the body where it is (its column is gone, the server is frozen) or lets it go again.
func hold(on: bool) -> void:
	if held == on: return
	held = on
	if on:
		linear_velocity = Vector3.ZERO; angular_velocity = Vector3.ZERO
		freeze_mode = RigidBody3D.FREEZE_MODE_STATIC; freeze = true
	else:
		freeze = false; sleeping = false

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if mirror: return
	var v := state.linear_velocity
	var lost := (_prev_v - v).length()
	if lost >= IMPACT_MIN and state.get_contact_count() > 0:
		for i in mini(state.get_contact_count(), 4):
			var o := state.get_contact_collider_object(i) as Node
			if o == null: continue
			impacts.append([str(o.get_meta("kind", "")), int(o.get_meta("ref", 0)), state.get_contact_collider_position(i), lost, _prev_v])
		if impacts.size() > 16: impacts = impacts.slice(impacts.size() - 16)
	_prev_v = v

# --- mirrors ---------------------------------------------------------------------------------------

func push_sample(pos: Vector3, q: Quaternion) -> void:
	_samples.append([Time.get_ticks_usec() * 0.000001, pos, q])
	if _samples.size() > MAX_SAMPLES: _samples.pop_front()

func place(xf: Transform3D) -> void:
	_samples.clear()
	global_transform = xf

func _process(_dt: float) -> void:
	if not mirror or _samples.size() < 2: return
	var t := Time.get_ticks_usec() * 0.000001 - INTERP
	var i := _samples.size() - 1
	while i > 0 and _samples[i - 1][0] > t: i -= 1
	if i == 0:
		global_transform = Transform3D(Basis(_samples[0][2]), _samples[0][1]); return
	var a: Array = _samples[i - 1]; var b: Array = _samples[i]
	var f := clampf((t - a[0]) / maxf(b[0] - a[0], 0.001), 0.0, 1.0)
	global_transform = Transform3D(Basis((a[2] as Quaternion).slerp(b[2], f)), (a[1] as Vector3).lerp(b[1], f))

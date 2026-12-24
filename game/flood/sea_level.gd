class_name SeaLevel
extends Node3D
## The sea of a flood: a level in whole cells that rises on a timer. It is not simulated: `VoxelWorld.sea` makes every open
## cell below the level count as water for `is_fluid`, so swimming, buoyancy (MatterFloat), fire, footsteps and the underwater
## view all follow it without knowing about floods. The server steps the level and tells everyone; clients draw one big water
## plane that slides with the level. Messages carry world.session.
const SEA_MESH_SIZE := 900.0
const SURFACE := 0.12            ## the plane lies this far under the level, like the top of a water block (ChunkMesher.WATER_TOP)

var world: World
var level := 0                   ## cells below this are water
var target := 0
var seconds_per_cell := 2.0
var _t := 0.0
var _plane: MeshInstance3D
var _vis := 0.0                  ## y of the drawn plane
var mark_level := 0              ## client: the level of the coming rise, drawn as a thin tide-line where it meets cliffs and props (0 hides it; FloodHud sets it)
var _mark: MeshInstance3D
signal changed(level: int)

static func of(w: World) -> SeaLevel:
	return w.get_node_or_null("Sea") as SeaLevel

static func ensure(w: World) -> SeaLevel:
	var s := of(w)
	if s != null: return s
	s = SeaLevel.new(); s.name = "Sea"; s.world = w
	w.add_child(s)
	return s

func _ready() -> void:
	Net.on_client(FloodMsg.SEA, _cl_sea)
	set_physics_process(Net.is_server())
	if not Net.is_dedicated():
		_plane = MeshInstance3D.new(); _plane.mesh = _make_mesh(); _plane.visible = false
		_plane.material_override = WaterLook.material()
		_plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_plane)
		_mark = MeshInstance3D.new(); _mark.mesh = _plane.mesh; _mark.visible = false; _mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var sm := ShaderMaterial.new(); sm.shader = load("res://flood/tide_mark.gdshader"); _mark.material_override = sm
		add_child(_mark)

static func _make_mesh() -> ArrayMesh:
	var n := 24
	var half := SEA_MESH_SIZE * 0.5
	var verts := PackedVector3Array(); var cols := PackedColorArray(); var norms := PackedVector3Array(); var idx := PackedInt32Array()
	for i in n + 1:
		for j in n + 1:
			verts.append(Vector3(64.0 - half + SEA_MESH_SIZE * i / n, 0.0, 64.0 - half + SEA_MESH_SIZE * j / n))
			cols.append(Color(1, 0, 0, 1)); norms.append(Vector3.UP)
	for i in n:
		for j in n:
			var a := i * (n + 1) + j
			idx.append_array([a, a + 1, a + n + 1, a + 1, a + n + 2, a + n + 1])
	var arr := []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts; arr[Mesh.ARRAY_COLOR] = cols; arr[Mesh.ARRAY_NORMAL] = norms; arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.custom_aabb = AABB(Vector3(64.0 - half, -2, 64.0 - half), Vector3(SEA_MESH_SIZE, 4, SEA_MESH_SIZE))
	return m

# --- server -----------------------------------------------------------------------------------------------------

## Server: jump to a level at once (round start).
func snap(l: int) -> void:
	level = l; target = l; _apply()

## Server: rise (or fall) to `l`, one cell every `secs`.
func rise_to(l: int, secs: float) -> void:
	target = l; seconds_per_cell = maxf(0.05, secs)
	Net.broadcast(FloodMsg.SEA, [world.session, level, target, seconds_per_cell])

func _physics_process(dt: float) -> void:
	if level == target: return
	_t += dt
	if _t < seconds_per_cell: return
	_t = 0.0
	level += 1 if target > level else -1
	_apply()

func _apply() -> void:
	world.voxels.sea = level
	if Net.is_server():
		Net.broadcast(FloodMsg.SEA, [world.session, level, target, seconds_per_cell])
		if world.sim != null and world.sim.fire != null:   # a flame under the sea goes out
			for c: Vector3i in world.sim.fire.cells.keys(): if c.y < level: world.sim.fire.douse(c)
	changed.emit(level)

func sync_to(peer: int) -> void:
	Net.send(peer, FloodMsg.SEA, [world.session, level, target, seconds_per_cell])

# --- client -----------------------------------------------------------------------------------------------------

func _cl_sea(d: Array) -> void:
	if Net.is_server() or int(d[0]) != world.session: return
	level = int(d[1]); target = int(d[2]); seconds_per_cell = float(d[3])
	world.voxels.sea = level
	if _plane != null and not _plane.visible: _vis = float(level) - SURFACE
	changed.emit(level)

func _process(dt: float) -> void:
	if _plane == null: return
	var want := float(level) - SURFACE
	_plane.visible = level > 0
	_vis = move_toward(_vis, want, dt * (1.0 / maxf(seconds_per_cell, 0.05)) * 1.2) if absf(_vis - want) < 3.0 else want
	_plane.position.y = _vis
	_mark.visible = mark_level > level and Quality.level() >= 1   # Low: no line (the gauge tick and the words stay)
	_mark.position.y = float(mark_level) - SURFACE

## y of the water surface (what the plane draws).
func surface_y() -> float: return float(level) - SURFACE

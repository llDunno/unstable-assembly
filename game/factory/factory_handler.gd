class_name FactoryHandler
extends ItemHandler
## The build tool of the factory, on every client: "tool:belt" lays conveyor belts (LMB lay, hold and drag to run a line round corners,
## RMB take away, R turn, Q-free: mouse wheel or the Slope button flat / up / down), and machines from the spawn menu snap to the grid
## (LMB place, R turn). Everything is a request the server checks. The panel buttons make it usable by tap.
var fm: FactoryManager
var world: World
var item := ""
var dir := 0
var slope := 0
var _manual := false
var _ghost: Node3D
var _arrow: MeshInstance3D
var _cell := Vector3i.ZERO
var _valid := false
var _lay := false
var _erase := false
var _last := Vector3i(-99999, 0, 0)
var _hud: FactoryBuildHud
var _def := ""
var _turns := 0
var _t := 0.0
var _outline: AnchorOutline
var aim_override := {}   ## {from, dir}: tests and scripted cameras

func handles(it: String) -> bool:
	if it == "tool:belt": return true
	return it.begins_with("prop:") and bool(Registry.prop(it.get_slice(":", 1)).get("factory", false))

func select(it: String) -> void:
	deselect()
	item = it
	_manual = false
	if it == "tool:belt":
		_make_belt_ghost()
		_hud = FactoryBuildHud.new(); _hud.handler = self
		world.add_child(_hud)
	else:
		_def = it.get_slice(":", 1)
		if str(Registry.prop(_def).get("machine", "")) == "anchor": _outline = FactoryClient.make_outline(world)
		_ghost = Registry.prop_visual(_def)
		_ghost.visible = false
		world.add_child(_ghost)
		for m in _meshes(_ghost): m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func deselect() -> void:
	if is_instance_valid(_ghost): _ghost.queue_free()
	if is_instance_valid(_hud): _hud.queue_free()
	if is_instance_valid(_outline): _outline.queue_free()
	_ghost = null; _hud = null; _outline = null; _lay = false; _erase = false; item = ""

func _meshes(n: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if n is MeshInstance3D: out.append(n)
	for c in n.get_children(): out.append_array(_meshes(c))
	return out

func hint(it: String) -> String:
	if it == "tool:belt": return "LMB lay belt (hold and drag to run a line)   RMB remove   R turn   Wheel flat / up / down"
	return "LMB place on the grid   R turn"

func _make_belt_ghost() -> void:
	_ghost = Node3D.new()
	_ghost.visible = false
	world.add_child(_ghost)

func _set_tile() -> void:
	if not is_instance_valid(_ghost) or item != "tool:belt": return
	for c in _ghost.get_children(): c.queue_free()
	var mi := MeshInstance3D.new()
	mi.mesh = FactoryModels.belt_tile("flat" if slope == 0 else ("up" if slope > 0 else "down"))
	var mat := StandardMaterial3D.new(); mat.albedo_color = Color(0.35, 1.0, 0.5, 0.45); mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat
	_ghost.add_child(mi)

func _aim() -> Dictionary:
	if not aim_override.is_empty(): return world.aim(aim_override.from, (aim_override.dir as Vector3).normalized(), PropNet.REACH + 2.0, Layers.WORLD)
	var cam := world.players.camera()
	if cam == null: return {}
	return world.aim(cam.global_position, -cam.global_transform.basis.z, PropNet.REACH + 2.0, Layers.WORLD)

func _facing_dir() -> int:
	var cam := world.players.camera()
	if cam == null: return dir
	var f := -cam.global_transform.basis.z
	var best := 0; var bd := -2.0
	for d in 4:
		var dot := Vector3(BeltSim.DIRS[d]).dot(Vector3(f.x, 0, f.z))
		if dot > bd: bd = dot; best = d
	return best

func tick(dt: float, _aim_hit: Dictionary) -> void:
	_t += dt
	if not is_instance_valid(_ghost): return
	var hit := _aim()
	_valid = false
	if item == "tool:belt":
		if not _manual and not _lay: dir = _facing_dir()
		_ghost.visible = false
		if not hit.is_empty():
			_cell = hit.cell if hit.kind == "belt" else hit.place
			_valid = hit.dist <= PropNet.REACH + 1.0 and not world.voxels.is_solid(_cell) or hit.kind == "belt"
			_ghost.visible = not _erase
			_ghost.global_transform = Transform3D(Basis(Vector3.UP, -float(dir) * PI * 0.5), Vector3(_cell) + Vector3(0.5, 0, 0.5))
			if _ghost.get_child_count() == 0 or int(_ghost.get_meta("slope", 9)) != slope: _ghost.set_meta("slope", slope); _set_tile()
		if _lay and _valid and not _erase: _drag()
		if _erase and not hit.is_empty() and hit.kind == "belt" and _t > 0.1:
			_t = 0.0; Net.to_server(FMsg.BELT_DEL, [hit.cell])
	elif not hit.is_empty():
		_cell = hit.place
		_valid = hit.dist <= PropNet.REACH and not world.voxels.is_solid(_cell) and fm.machine_in(_cell) == null and not fm.sim.has_belt(_cell)
		_ghost.visible = true
		_ghost.global_transform = Transform3D(Basis(Vector3.UP, -float(_turns) * PI * 0.5), Vector3(_cell) + Vector3.ONE * 0.5)
		for m in _meshes(_ghost): m.material_override = _tint(_valid)
		if is_instance_valid(_outline): _outline.show_at(_cell, 0.0, AnchorOutline.COLORS[1] if _valid else AnchorOutline.COLORS[0])
	else:
		_ghost.visible = false
		if is_instance_valid(_outline): _outline.visible = false

static var _ok_mat: StandardMaterial3D
static var _bad_mat: StandardMaterial3D

## The see-through green or red the placement ghost is drawn in.
static func _tint(ok: bool) -> StandardMaterial3D:
	if _ok_mat == null:
		for e: Array in [[Color(0.3, 1.0, 0.45, 0.45), true], [Color(1.0, 0.28, 0.22, 0.5), false]]:
			var m := StandardMaterial3D.new(); m.albedo_color = e[0]; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			if e[1]: _ok_mat = m
			else: _bad_mat = m
	return _ok_mat if ok else _bad_mat

## Holding LMB and moving over neighbouring cells lays a line: the belt behind turns towards the new one.
func _drag() -> void:
	if _cell == _last: return
	var step := _cell - _last
	if _last.x != -99999 and absi(step.x) + absi(step.z) == 1 and step.y == 0:
		dir = BeltSim.DIRS.find(Vector3i(step.x, 0, step.z))
		Net.to_server(FMsg.BELT_SET, [_last, dir, slope])
	_place_here()

func _place_here() -> void:
	Net.to_server(FMsg.BELT_SET, [_cell, dir, slope])
	_last = _cell

func primary(pressed: bool) -> void:
	if item == "tool:belt":
		_lay = pressed and not _erase
		if pressed and _valid:
			_last = Vector3i(-99999, 0, 0)
			_place_here()
		if not pressed: _last = Vector3i(-99999, 0, 0)
	elif pressed:
		if _valid: Net.to_server(FMsg.PLACE, [_def, _cell, _turns])
		else: world.ping.local_notice("Cannot place that here")

func secondary(pressed: bool) -> void:
	if item != "tool:belt": return
	_erase = pressed; _lay = false

func reload(pressed: bool) -> void:
	if not pressed: return
	rotate_tool()

func rotate_tool() -> void:
	if item == "tool:belt": dir = (dir + 1) % 4; _manual = true
	else: _turns = (_turns + 1) % 4

## Flat, up, down in turn (step -1 goes the other way).
func cycle_slope(step := 1) -> void:
	slope = posmod(slope + 1 + step, 3) - 1
	if is_instance_valid(_ghost): _ghost.set_meta("slope", 9)

func wheel(d: int) -> bool:
	if item != "tool:belt": return false
	cycle_slope(-d if d != 0 else 1)
	return true

class_name FarmHandler
extends ItemHandler
## The Seed Bag ("tool:seeds") on every client: LMB plants the chosen crop on the soil you aim at, RMB harvests a ripe crop or pulls out an unripe
## one, R or the wheel changes the crop. The panel shows the crops as buttons so everything works by tap (FarmHud). Requests go to the server.
var farm: FarmManager
var world: World
var kind_i := 0
var _ghost: MeshInstance3D
var _hud: FarmHud
var _cell := Vector3i.ZERO
var _valid := false
var _held := false
var _t := 0.0
var aim_override := {}   ## tests and scripted cameras: {from, dir}

func handles(it: String) -> bool: return it == "tool:seeds"

func hint(_it: String) -> String: return "LMB plant   RMB harvest or pull out   R or wheel: next crop"

func kind() -> String: return FarmManager.kinds[kind_i]

func select(_it: String) -> void:
	deselect()
	_ghost = MeshInstance3D.new(); _ghost.visible = false
	var m := StandardMaterial3D.new(); m.vertex_color_use_as_albedo = true; m.albedo_color = Color(1, 1, 1, 0.55)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.cull_mode = BaseMaterial3D.CULL_DISABLED; m.roughness = 0.9
	_ghost.material_override = m
	world.add_child(_ghost)
	_hud = FarmHud.new(); _hud.handler = self
	world.add_child(_hud)
	_show_kind()

func deselect() -> void:
	if is_instance_valid(_ghost): _ghost.queue_free()
	if is_instance_valid(_hud): _hud.queue_free()
	_ghost = null; _hud = null; _held = false

func _show_kind() -> void:
	if is_instance_valid(_ghost): _ghost.mesh = FarmView.mesh(kind(), 3)

func set_kind(i: int) -> void:
	kind_i = posmod(i, FarmManager.kinds.size()); _show_kind()

func _aim() -> Dictionary:
	if not aim_override.is_empty(): return world.aim(aim_override.from, (aim_override.dir as Vector3).normalized(), FarmManager.REACH + 2.0, Layers.WORLD)
	var cam := world.players.camera()
	if cam == null: return {}
	return world.aim(cam.global_position, -cam.global_transform.basis.z, FarmManager.REACH + 2.0, Layers.WORLD)

func tick(dt: float, _hit: Dictionary) -> void:
	_t += dt
	if not is_instance_valid(_ghost): return
	var hit := _aim()
	_valid = false
	_ghost.visible = false
	if hit.is_empty() or hit.kind != "block": return
	_cell = hit.place
	var below := world.voxels.get_block(_cell + Vector3i(0, -1, 0))
	_valid = hit.dist <= FarmManager.REACH and world.voxels.get_block(_cell) == 0 and str(Registry.block(below).key) in FarmManager.soil and not farm.shown.has(BeltSim.key_of(_cell))
	_ghost.visible = true
	_ghost.global_position = Vector3(_cell) + Vector3(0.5, 0.0, 0.5)
	(_ghost.material_override as StandardMaterial3D).albedo_color = Color(1, 1, 1, 0.55) if _valid else Color(1, 0.45, 0.4, 0.5)
	if _held and _valid and _t > 0.15:
		_t = 0.0; Net.to_server(FMsg.CROP_ACT, [_cell, kind()])

func primary(pressed: bool) -> void:
	_held = pressed
	if pressed and _valid: Net.to_server(FMsg.CROP_ACT, [_cell, kind()])
	elif pressed: world.ping.local_notice("Crops need free grass or dirt")

## Harvests or pulls out the crop you aim at.
func secondary(pressed: bool) -> void:
	if not pressed: return
	var hit := _aim()
	if hit.is_empty() or hit.kind != "block": return
	for c: Vector3i in [hit.place, (hit.cell as Vector3i) + Vector3i(0, 1, 0)]:
		if farm.shown.has(BeltSim.key_of(c)):
			Net.to_server(FMsg.CROP_ACT, [c, "!"]); return

func reload(pressed: bool) -> void:
	if pressed: set_kind(kind_i + 1)

func wheel(d: int) -> bool:
	set_kind(kind_i + (1 if d > 0 else -1)); return true

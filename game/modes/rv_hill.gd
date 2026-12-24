class_name RvHill
extends RvBase
## TEAM V3, King of the Hill variant "The Hill Grows" (idea 116). While one player or team holds the hill alone, every ten seconds
## a 5 x 5 pillar under the zone grows by one block and the zone rises with it (the holder is lifted along). Nobody can place blocks
## into the pillar but anybody can dig it out, and challengers can build ramps to its side. The pillar is at most 12 blocks tall and
## sinks when the hill moves; people standing on it are put down on the ground. Works alone against drones too.
const EVERY := 10.0
const MAX_LAYERS := 12
const HALF := 2                   ## the footprint is 5 x 5
var layers := 0
var base_y := 0.0                 ## feet height of the ground at the zone when it was placed
var hold := 0.0                   ## normal seconds the same holder has held it
var _holder := 0
var _centre := Vector2i.ZERO
var _cells: Array[Vector3i] = []
var _dirty := false               ## a footprint cell was removed: check the layers on the next tick

func key() -> String: return "hill"
func applies() -> bool: return true
func rules() -> Array:
	return ["Hold the hill alone and every 10 seconds a pillar under it grows by one block, with you on top.",
		"Contested or empty: the climb stops and starts again. The pillar is at most 12 blocks high.",
		"Nobody can build into the pillar, but anybody can dig it out. Build a ramp to reach the top."]
func chip() -> String: return "HILL +%d" % layers
func extra() -> Dictionary:
	return {"layers": layers, "max": MAX_LAYERS, "hold": snappedf(hold, 0.1), "every": EVERY, "held": mode.status == 1 if mode is KingHill else false}

func _zone() -> Vector3: return (mode as KingHill).zone

func begin() -> void: _reset_to_zone()

func _reset_to_zone() -> void:
	var z := _zone()
	base_y = z.y; layers = 0; hold = 0.0; _holder = 0; _dirty = false
	_centre = Vector2i(floori(z.x), floori(z.z)); _cells = []

func play_started() -> void:
	_sink()
	_reset_to_zone()
	mode.push_state()

func in_footprint(cell: Vector3i) -> bool:
	return absi(cell.x - _centre.x) <= HALF and absi(cell.z - _centre.y) <= HALF

## Block rules of the variant: breaking is free everywhere, placing is not allowed into the pillar's column.
func can_edit(_p: PlayerInfo, cell: Vector3i, id: int) -> bool:
	if mode.phase == GameMode.Phase.END: return false
	return not (id != 0 and in_footprint(cell) and float(cell.y) >= base_y - 1.0)

## A block was removed inside the pillar (digging, a blast, a prop impact): the layers are re-checked on the next tick.
func block_changed(cell: Vector3i, old: int, new_id: int) -> void:
	if layers > 0 and new_id == 0 and old != 0 and in_footprint(cell) and cell.y >= int(round(base_y)) and cell.y < int(round(base_y)) + layers:
		_dirty = true

## Highest count of layers standing from the ground up: layer k is whole when all 25 cells at y = base + k are solid.
func intact_layers() -> int:
	var b := int(round(base_y))
	for k in layers:
		for dx in range(-HALF, HALF + 1):
			for dz in range(-HALF, HALF + 1):
				if world.voxels.get_block(Vector3i(_centre.x + dx, b + k, _centre.y + dz)) == 0: return k
	return layers

## The pillar was dug or blasted: the zone comes down to the highest layer that still stands on whole layers, growth goes on from there.
func _settle() -> void:
	_dirty = false
	var n := intact_layers()
	if n >= layers: return
	var kh := mode as KingHill
	layers = n
	kh.zone.y = base_y + n
	mode._sfx("countdown", 0, kh.zone)
	Game.announce("The hill crumbles (%d left)" % layers, BYTheme.AMBER, 1.5)
	kh._send(0)
	mode.push_state()

func tick(dt: float) -> void:
	if mode.phase != GameMode.Phase.PLAY: return
	var kh := mode as KingHill
	if _dirty: _settle()
	if kh.status == 1 and kh.holder == _holder and _holder != 0:
		hold += dt / Config.rule_scale
		if hold >= EVERY:
			hold -= EVERY
			if layers < MAX_LAYERS: _grow()
	else:
		if hold > 0.0 or _holder != kh.holder: mode.push_state()
		hold = 0.0
		_holder = kh.holder if kh.status == 1 else 0

func _grow() -> void:
	_dirty = false
	var y := int(round(base_y)) + layers
	var kh := mode as KingHill
	var id := Registry.block_id("stone")
	for dx in range(-HALF, HALF + 1):
		for dz in range(-HALF, HALF + 1):
			var x := _centre.x + dx; var z := _centre.y + dz
			var top := world.voxels.height_at(x, z)
			for cy in range(mini(top, y), y + 1):
				var c := Vector3i(x, cy, z)
				if world.voxels.get_block(c) == 0:
					world.voxels.set_block(c, id, 0); _cells.append(c)
	layers += 1
	kh.zone.y += 1.0
	_lift(y)
	mode._sfx("round_start", 0, kh.zone)
	Game.announce("The hill grows (+%d)" % layers, BYTheme.AMBER, 1.5)
	kh._send(0)
	mode.push_state()

func _on_pillar(pos: Vector3) -> bool:
	return absf(pos.x - (_centre.x + 0.5)) <= HALF + 0.9 and absf(pos.z - (_centre.y + 0.5)) <= HALF + 0.9

## People and props that stood on the old top are carried up onto the new one.
func _lift(y: int) -> void:
	for p: PlayerInfo in Game.players.values():
		if p.alive and p.ready and _on_pillar(p.position) and p.position.y >= y - 0.4 and p.position.y < y + 1.0:
			world.players.teleport(p, Transform3D(Basis(Vector3.UP, p.yaw), Vector3(p.position.x, y + 1.05, p.position.z)))
	for pr: Prop in world.props.props.values():
		if is_instance_valid(pr) and _on_pillar(pr.global_position) and pr.global_position.y >= y - 0.2 and pr.global_position.y < y + 1.6:
			pr.sleeping = false; pr.global_position += Vector3.UP * 1.1

## The pillar goes (the hill moves or a new round starts): everybody on it is put on the ground below.
func _sink() -> void:
	if _cells.is_empty(): return
	for p: PlayerInfo in Game.players.values():
		if p.alive and p.ready and _on_pillar(p.position) and p.position.y > base_y + 0.5:
			world.players.teleport(p, Transform3D(Basis(Vector3.UP, p.yaw), Vector3(p.position.x, base_y + 0.1, p.position.z)))
	_dirty = false
	world.voxels.set_blocks(_cells, 0, 0)
	_cells = []

func before_move() -> void:
	_sink()

func after_move() -> void:
	_reset_to_zone()
	mode.push_state()

func finish() -> void: _cells = []; _dirty = false

class_name Dig
extends RefCounted
## Digging takes time in modes that ask for it (docs/DEPTH.md item 214): `GameMode.dig_scale()` above zero makes a block
## take hardness x 0.08 x scale seconds to break by hand (dirt 0.16 s, stone 0.4 s, metal 0.8 s, obsidian 1.6 s); the
## Sandbox stays instant. The client holds the click and shows a growing crack (`DigView`), the server remembers when each
## player began on which cell (`START`, id 535) and refuses a hand break that came sooner than 70% of the time.
## Shots, blasts, fire and the simulation are not hand breaks and never wait.
const START := 535            ## C->S [cell]: the player began to dig that block
const SECONDS_PER_HARDNESS := 0.08
const GRACE := 0.7            ## share of the time the server insists on (latency and frame jitter)

var world: World
var _since := {}              ## server: peer -> [cell, time in seconds]

func setup(w: World) -> void:
	world = w
	Net.on_server(START, _sv_start, [Proto.V3I], 12.0)

## Seconds a hand needs for block `id` in this world's mode (0 = instant).
static func seconds(world: World, id: int) -> float:
	var scale := world.mode.dig_scale() if world != null and world.mode != null else 0.0
	if scale <= 0.0 or id == 0: return 0.0
	return maxf(Materials.block_hardness(id), 1.0) * SECONDS_PER_HARDNESS * scale

func _sv_start(peer: int, d: Array) -> void:
	_since[peer] = [d[0], Time.get_ticks_msec() / 1000.0]

## Server: may `peer` break the block `id` at `cell` by hand now?
func allows(peer: int, cell: Vector3i, id: int) -> bool:
	var need := seconds(world, id)
	if need <= 0.0: return true
	var s: Array = _since.get(peer, [])
	if s.is_empty() or s[0] != cell: return false
	var took: float = Time.get_ticks_msec() / 1000.0 - s[1]
	if took < need * GRACE: return false
	_since.erase(peer)
	return true

func player_left(peer: int) -> void:
	_since.erase(peer)

## The crack on the block being dug: a dark cube a little larger than the block that fades in with the progress.
class DigView extends MeshInstance3D:
	var _mat := StandardMaterial3D.new()

	func _init() -> void:
		var bm := BoxMesh.new(); bm.size = Vector3.ONE * 1.012
		mesh = bm
		_mat.albedo_color = Color(0.0, 0.0, 0.0, 0.0)
		_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material_override = _mat
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		top_level = true; visible = false

	## Show the crack on `cell` at `frac` (0..1), or hide it with a negative fraction.
	func show_at(cell: Vector3i, frac: float) -> void:
		visible = frac >= 0.0
		if not visible: return
		global_position = Vector3(cell) + Vector3.ONE * 0.5
		_mat.albedo_color = Color(0.05, 0.03, 0.02, clampf(frac, 0.0, 1.0) * 0.62)

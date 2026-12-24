class_name BlockCursor
extends Node3D
## The aim feedback of block editing, client only. Two things, both computed from the very hit the click uses, so what is
## drawn is what happens: a ghost of the held block in the cell right click would fill (glides 70 ms, pulses, goes grey and
## hatched when placing is not possible), and a crisp outline plus faint tint on the face of the block left click would break.
## Setting "block_preview": 0 ghost + outline, 1 outline only, 2 off. Fast modes in their action phase get a quiet ghost, and the ghost
## steps aside (fades to 15 %, the outline stays) while the player sprints or was hurt in the last 2 seconds.
## An item handler that breaks blocks with left click opts in by having `breaks_blocks() -> bool` and `reach() -> float`.

const KEY := "block_preview"
const GLIDE := 0.022               ## seconds; 3x this is the 95% time (about 66 ms)
const FAR_SLACK := 3.0             ## show the "cannot" ghost this far beyond reach, not across the whole map
const REFUSED_SHOW := 2.5          ## seconds a refused cell keeps its "cannot" look
const HURT_ASIDE := 2.0            ## seconds the ghost stays out of the way after the player was hurt
const ASIDE_MIN := 0.15            ## how much of the ghost is left while it steps aside
const FAST_MODES := ["fortwars", "gungame", "koth", "deadlands", "lastzone", "laststand", "barricade", "brawl", "traitor"]
const SETTING_ON := 0
const SETTING_OUTLINE := 1

var world: World
var ghost_cell := Vector3i.ZERO    ## the cell the ghost wants (valid while ghost_wanted)
var ghost_wanted := false
var ghost_bad := false
var ghost_why := ""
var face_cell := Vector3i.ZERO     ## the block whose face is outlined (valid while face_wanted)
var face_normal := Vector3i.UP
var face_wanted := false
var _ghost: MeshInstance3D
var _ghost_mat: ShaderMaterial
var _face: MeshInstance3D
var _face_mat: ShaderMaterial
var _id := 0
var _cost_p := 0.0
var _cost_r := 0.0
var _mode := 0
var _fast := false
var _item := ""
var _handler_ok := false
var _block: BlockHandler
var _breaker: ItemHandler
var _vis := 0.0
var _bad := 0.0
var _flash := 0.0
var _pos := Vector3.ZERO
var _was_wanted := false
var _calm := false
var _aside := 1.0                  ## 1 = ghost fully there, ASIDE_MIN = stepped aside (sprinting, hurt)
var _hurt_at := -99.0
var _refused := {}                 ## Vector3i -> msec of the server's refusal
var _pending := {}                 ## Vector3i -> msec of our request awaiting an answer

func _enter_tree() -> void:
	world = get_parent().get_parent() as World   # a child of the BlockHandler, which is a child of the World
	top_level = true
	_ghost_mat = BlockFx.ghost_material()
	_ghost = MeshInstance3D.new(); _ghost.material_override = _ghost_mat; _ghost.visible = false
	_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ghost)
	_face_mat = BlockFx.face_material()
	_face = MeshInstance3D.new(); _face.mesh = BlockFx.face_mesh(); _face.material_override = _face_mat; _face.visible = false
	_face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_face)
	world.voxels.block_changed.connect(_on_block_changed)
	_mode = setting(); _fast = world.mode != null and world.mode.id in FAST_MODES
	Config.setting_changed.connect(_on_setting)
	Game.hotbar_changed.connect(_on_hotbar)
	if world.combat != null: world.combat.local_hurt.connect(_on_hurt)
	Fx.warm.call_deferred(world)   # one tiny draw of every effect while the world is still loading, so the first real one does not hitch

func _on_hurt(_amount: int, _dir: Vector3) -> void: _hurt_at = Time.get_ticks_msec() * 0.001

func _exit_tree() -> void:
	Config.setting_changed.disconnect(_on_setting)
	Game.hotbar_changed.disconnect(_on_hotbar)

func _on_setting(k: String) -> void:
	if k == KEY: _mode = setting()

func _on_hotbar() -> void: _handler_ok = false

## 0 ghost + outline, 1 outline only, 2 off.
static func setting() -> int: return clampi(int(Config.setting(KEY, SETTING_ON)), 0, 2)

## Client side reaction to our own request: the host knows at once, a remote client waits for the server's revert.
func requested(cell: Vector3i, expect: int) -> void:
	var now := Time.get_ticks_msec()
	if Net.is_server():
		if world.voxels.get_block(cell) != expect: refused(cell)
		return
	if world.voxels.get_block(cell) != expect: return   # the request was not even sent (rate limit)
	_pending[cell] = now
	for c: Vector3i in _pending.keys():
		if now - int(_pending[c]) > 3000: _pending.erase(c)

func refused(cell: Vector3i) -> void:
	_refused[cell] = Time.get_ticks_msec()
	_flash = 1.0
	_pending.erase(cell)

func _on_block_changed(c: Vector3i, _old: int, _new: int, by: int) -> void:
	if by == 0 and _pending.has(c): refused(c)   # the server reverted our prediction

## Re-reads the selected item and its handler; only when the item string changed.
func _refresh_item() -> void:
	var item := Game.item()
	if item == _item and _handler_ok: return
	_item = item; _handler_ok = true
	_block = null; _breaker = null
	var h := world.handler_for(item) if item != "" else null
	if h is BlockHandler: _block = h
	elif h != null and h.has_method("breaks_blocks"): _breaker = h

func _physics_process(_dt: float) -> void:
	ghost_wanted = false; face_wanted = false
	var local := world.players.local if world.players != null else null
	if local == null or _mode == 2 or not local.alive or local.seat != null or local.frozen: return
	_refresh_item()
	if _block == null and (_breaker == null or not _breaker.call("breaks_blocks")): return
	var hit: Dictionary = local.aim().hit
	var t0 := Time.get_ticks_usec()   # the aim ray belongs to the controller, not to this node
	var reach := BlockHandler.REACH if _block != null else (float(_breaker.call("reach")) if _breaker.has_method("reach") else BlockHandler.REACH)
	if BlockHandler.can_break(world, hit, reach):
		face_wanted = true; face_cell = hit.cell; face_normal = Vector3i(hit.normal.round())
	if _block != null and _mode == SETTING_ON and _block.block_id() != 0 and not hit.is_empty() and hit.get("kind", "") == "block" and float(hit.dist) <= reach + FAR_SLACK:
		ghost_cell = hit.place; ghost_why = _block.place_problem(hit, true)
		ghost_wanted = ghost_why != "stale" and world.voxels.in_bounds(ghost_cell)
		if not _refused.is_empty() and _refused.has(ghost_cell) and Time.get_ticks_msec() - int(_refused[ghost_cell]) < REFUSED_SHOW * 1000.0:
			ghost_why = "refused"
		ghost_bad = ghost_why != ""
		if ghost_wanted and _block.block_id() != _id: _set_block(_block.block_id())
	_calm = _fast and world.mode.phase == GameMode.Phase.PLAY
	_cost_p = lerpf(_cost_p, float(Time.get_ticks_usec() - t0), 0.05)

func _set_block(id: int) -> void:
	_id = id
	_ghost.mesh = BlockFx.cube_mesh(id)

func _process(dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	_flash = move_toward(_flash, 0.0, dt / 0.28)
	var lc := world.players.local if world.players != null else null
	var away := (lc != null and lc.sprinting) or Time.get_ticks_msec() * 0.001 - _hurt_at < HURT_ASIDE
	_aside = move_toward(_aside, ASIDE_MIN if away else 1.0, dt / (0.15 if away else 0.4))
	var target := Vector3(ghost_cell) + Vector3(0.5, 0.5, 0.5)
	if ghost_wanted:
		if not _was_wanted: _pos = target; _bad = 1.0 if ghost_bad else 0.0
		else: _pos = _pos.lerp(target, 1.0 - exp(-dt / GLIDE))
	_was_wanted = ghost_wanted
	_vis = move_toward(_vis, 1.0 if ghost_wanted else 0.0, dt / 0.09)
	_bad = move_toward(_bad, 1.0 if ghost_bad else 0.0, dt / 0.12)
	_ghost.visible = _vis > 0.01 and _id != 0
	if _ghost.visible:
		var now := Time.get_ticks_msec() * 0.001
		var base := 0.22 if _calm else 0.45
		var pulse := 1.0 if _calm else 1.0 + 0.13 * sin(now * 3.2)
		var cam := world.players.camera()
		var near := clampf((cam.global_position.distance_to(_pos) - 0.8) / 1.0, 0.15, 1.0) if cam != null else 1.0   # no big sheet in the face
		if _bad > 0.5: near = maxf(near, 0.7)   # the "cannot" look stays readable close to the face
		_ghost_mat.set_shader_parameter("alpha", base * pulse * _vis * near * _aside)
		_ghost_mat.set_shader_parameter("bad", _bad)
		_ghost_mat.set_shader_parameter("flash", _flash * Comfort.flash() * (1.0 if _bad > 0.5 else 0.0))
		_ghost.global_position = _pos
		var shrink := 0.985 - 0.05 * _bad + _flash * 0.03 * sin(now * 60.0)
		_ghost.scale = Vector3.ONE * shrink
	_face.visible = face_wanted
	if face_wanted:
		var n := Vector3(face_normal)
		var up := Vector3.UP if absf(n.y) < 0.5 else Vector3.FORWARD
		var b := Basis.looking_at(-n, up)   # looking_at points -Z at the target; a quad faces +Z, so look along -n
		_face.global_transform = Transform3D(b, Vector3(face_cell) + Vector3(0.5, 0.5, 0.5) + n * 0.504)
	_cost_r = lerpf(_cost_r, float(Time.get_ticks_usec() - t0), 0.05)

## 1 while the ghost is fully shown, ASIDE_MIN while it steps aside for sprinting or a hit (tests read it).
func aside() -> float: return _aside

## True while a fast mode is in its action phase: quiet ghost, no shells.
func calm() -> bool: return _calm

## Smoothed microseconds spent per rendered frame (the aim query's share per physics tick is added; tests read it).
func cost_us() -> float: return _cost_p + _cost_r

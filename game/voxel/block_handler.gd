class_name BlockHandler
extends ItemHandler
## Client side of "block:<key>" hotbar items: LMB breaks the aimed block, RMB places the item's block
## against the aimed face, holding either repeats evenly. The aim feedback (ghost, outline) is BlockCursor, the held
## cube is BlockView, the effects are BlockFx; the checks they share with the clicks live here so they cannot disagree.

const REACH := 6.0
const REPEAT := 0.2
const ERROR_GAP := 0.6             ## seconds between two "cannot" sounds while a button is held
const PLAYER_HALF := 0.35
const PLAYER_HEIGHT := 1.8

var world: World
var cursor: BlockCursor
var view: BlockView
var _id := 0
var _held_break := false
var _cool := 0.0
var _error_cool := 0.0
var _aim := {}
var _dig_cell := Vector3i(-1, -1, -1)   ## the block being dug (modes with dig_scale), -1 when none
var _dig_t := 0.0
var _dig_need := 0.0
var _dig_sound := 0.0
var _dig_view: Dig.DigView
var _line_on := false              ## the place button is down: a row is being dragged
var _line_from := Vector3i.ZERO
var _row: Array[Vector3i] = []     ## the cells the row would fill now
var _queue: Array[Vector3i] = []   ## cells of a finished row still to send, one per tick
var _drip := 0.0
var _said := false                 ## the row being drained already told why a cell was refused
var _line: BlockLine
const DRIP := 0.1                  ## seconds between two placements of a row (inside the request rate of VoxelWorld)

func _enter_tree() -> void:
	world = get_parent() as World
	cursor = BlockCursor.new(); add_child(cursor)
	_line = BlockLine.new(); add_child(_line)

func handles(item: String) -> bool: return item.begins_with("block:")

func block_id() -> int: return _id

func select(item: String) -> void:
	_id = Registry.block_id(item.get_slice(":", 1))
	var cam := world.players.camera()
	if view == null and cam != null:
		view = BlockView.new(); view.local = world.players.local; cam.add_child(view)
	if view != null: view.set_block(_id)

func deselect() -> void:
	_held_break = false; _cancel_row(); _queue.clear()
	_dig_stop()
	if view != null: view.set_block(0)

func primary(pressed: bool) -> void:
	_held_break = pressed
	if not pressed: _dig_stop()
	elif Dig.seconds(world, 1) <= 0.0: _break(); _cool = REPEAT

func secondary(pressed: bool) -> void:
	if pressed: _begin_row()
	elif _line_on: _finish_row()

func hint(_item: String) -> String: return "LMB break (hold to repeat)   RMB place (hold and drag for a row)"

func ready_in(_b: int) -> float: return world.voxels.request_wait()   # only the client's edit throttle can drop a click
func tick(dt: float, aim: Dictionary) -> void:
	_aim = aim
	_error_cool -= dt
	_drain(dt)
	if _line_on: _update_row()
	if not _held_break: return
	if Dig.seconds(world, 1) > 0.0:   # digging takes time in this mode: the crack grows instead of the beat of repeated breaks
		if _held_break: _dig(dt)
		return
	_cool -= dt
	if _cool <= 0.0:
		_break()
		_cool += REPEAT                     # carry the remainder so the beat stays even across frame jitter
		if _cool < 0.0: _cool = REPEAT

## Holding left click in a mode where digging takes time: the crack grows on the aimed block and the block goes when it is full.
func _dig(dt: float) -> void:
	var hit := _hit()
	if hit.is_empty() or not can_break(world, hit, REACH): _dig_stop(); return
	var cell: Vector3i = hit.cell
	if cell != _dig_cell:
		_dig_cell = cell; _dig_t = 0.0
		_dig_need = Dig.seconds(world, world.voxels.get_block(cell))
		Net.to_server(Dig.START, [cell])
	_dig_t += dt; _dig_sound -= dt
	if _dig_view == null:
		_dig_view = Dig.DigView.new(); world.add_child(_dig_view)
	_dig_view.show_at(cell, _dig_t / maxf(_dig_need, 0.01))
	if _dig_sound <= 0.0:
		_dig_sound = 0.22
		if view != null: view.swing(0.5)
		BlockFx.sound("place", world.voxels.get_block(cell), Vector3(cell) + Vector3.ONE * 0.5)
	if _dig_t >= _dig_need:
		_break()
		_dig_stop()

func _dig_stop() -> void:
	_dig_cell = Vector3i(-1, -1, -1); _dig_t = 0.0
	if _dig_view != null: _dig_view.show_at(Vector3i.ZERO, -1.0)

## The aimed block hit within reach, or {}.
func _hit() -> Dictionary:
	var hit := _aim
	if hit.is_empty() or hit.get("kind", "") != "block" or float(hit.get("dist", 99.0)) > REACH: return {}
	return hit

## Would left click break the block `hit` describes (a World.aim() result), for a handler with this reach?
static func can_break(world: World, hit: Dictionary, reach: float) -> bool:
	if hit.is_empty() or hit.get("kind", "") != "block" or float(hit.get("dist", 99.0)) > reach: return false
	var old := world.voxels.get_block(hit.cell)
	return old != 0 and BlockTable.hidden[old] == 0 and BlockTable.protected_[old] == 0

## Why right click could not place against `hit`, or "" when it can. With `preview` the "too far" case is reported too (the
## click itself ignores a hit beyond reach). Only facts a client knows: the server may still refuse (modes, protected areas).
func place_problem(hit: Dictionary, preview := false) -> String:
	if _id == 0 or hit.is_empty() or hit.get("kind", "") != "block": return "none"
	if float(hit.get("dist", 99.0)) > REACH: return "far" if preview else "none"
	if world.voxels.get_block(hit.cell) == 0: return "stale"   # the collider of a block just removed lives a few frames longer
	var cell: Vector3i = hit.place
	if not world.voxels.in_bounds(cell): return "bounds"
	var cur := world.voxels.get_block(cell)
	if cur != 0 and not _replaceable(cur): return "occupied"
	if BlockTable.hidden[_id] == 1: return "hidden"
	if _solid(_id) and _blocks_me(cell): return "player"
	if preview and _solid(_id) and _blocks_other(cell): return "player"
	return ""

## Blocks that do not stop bodies (water, ladders, ...) may be built into and never block a player standing there.
## Read from the block data so it keeps working when those blocks arrive.
func _solid(id: int) -> bool: return bool(Registry.block(id).get("solid", true))
func _replaceable(id: int) -> bool: return bool(Registry.block(id).get("fluid", false))

func _break() -> void:
	var hit := _hit()
	if hit.is_empty(): _far_notice(); return
	if world.voxels.get_block(hit.cell) == 0: return   # a stale collider, nothing is there any more
	if not can_break(world, hit, REACH):
		_say("%s cannot be broken" % Registry.block(world.voxels.get_block(hit.cell)).name, Vector3(hit.cell) + Vector3(0.5, 0.5, 0.5))
		return
	var cell: Vector3i = hit.cell
	var old := world.voxels.get_block(cell)
	world.voxels.request_block(cell, 0)
	if _throttled(cell, 0): return
	cursor.requested(cell, 0)
	if view != null: view.swing()
	BlockFx.broken(world, cell, old, cursor.calm())

const NOTICES := {"bounds": "That is the edge of the world", "occupied": "Something is already there", "player": "Someone is standing there", "hidden": "That block cannot be placed by hand", "far": "Too far away"}

## The place button went down: remember the cell it started in, or say why nothing can be placed there.
func _begin_row() -> void:
	var hit := _hit()
	if _id == 0: return
	if hit.is_empty(): _far_notice(); return
	var why := place_problem(hit)
	if why == "stale": return
	if why != "":
		cursor.refused(hit.place)   # the ghost's cannot look flashes too (it also shows the server's answers)
		if NOTICES.has(why): _say(NOTICES[why], Vector3(hit.place) + Vector3(0.5, 0.5, 0.5))
		else: _error()
		return
	_line_on = true; _line_from = hit.place; _row = [_line_from]

## While the button is down: the row from the start cell to the aimed cell, cut at the first cell that cannot take the block.
func _update_row() -> void:
	var hit := _hit()
	var to: Vector3i = hit.place if not hit.is_empty() else (_row.back() if not _row.is_empty() else _line_from)
	var want := BlockLine.cells(_line_from, to)
	var ok: Array[Vector3i] = []
	for c in want:
		if not _cell_ok(c): break
		ok.append(c)
	var cut := ok.size() < want.size()
	if ok.is_empty(): ok.append(_line_from)   # not `else [x]`: that is an untyped array and the assignment fails at run time
	_row = ok
	_line.show_row(_row, _id, cut)

## The button came up: the row is placed (a click is a row of one), one cell per tick so the server and the request limit keep up.
func _finish_row() -> void:
	_line_on = false
	_line.hide_row()
	if _id == 0: _row.clear(); return
	_queue.append_array(_row)
	_said = false
	_row.clear()
	_drip = 0.0
	if view != null: view.swing()

func _cancel_row() -> void:
	_line_on = false; _row.clear()
	if _line != null: _line.hide_row()

func _drain(dt: float) -> void:
	if _queue.is_empty(): return
	_drip -= dt
	if _drip > 0.0: return
	_drip = DRIP
	var cell: Vector3i = _queue.pop_front()
	var why := _cell_problem(cell)
	if why != "":   # the row was legal when it was drawn: something moved into it, or the player walked off (never silent, said once per row)
		if not _said: _say(NOTICES.get(why, "Something is in the way"), Vector3(cell) + Vector3(0.5, 0.5, 0.5))
		_said = true; return
	world.voxels.request_block(cell, _id)
	if _throttled(cell, _id): return
	cursor.requested(cell, _id)
	BlockFx.placed(world, cell, _id, cursor.calm())

## Can a row use this cell: inside the world, empty (or water), within reach, not under a player.
func _cell_ok(cell: Vector3i) -> bool: return _cell_problem(cell) == ""

## Why a row cannot use this cell ("bounds", "occupied", "far", "player"), or "".
func _cell_problem(cell: Vector3i) -> String:
	if not world.voxels.in_bounds(cell): return "bounds"
	var cur := world.voxels.get_block(cell)
	if cur != 0 and not _replaceable(cur): return "occupied"
	var l := world.players.local
	if l != null:   # the server refuses cells beyond its reach, so the row stops there
		var eye := l.eye_pos()
		if eye.distance_to(eye.clamp(Vector3(cell), Vector3(cell) + Vector3.ONE)) > VoxelWorld.REACH - 0.3: return "far"
	return "player" if _solid(_id) and (_blocks_me(cell) or _blocks_other(cell)) else ""

## A click on a block beyond reach used to do nothing at all: it says so now (once per ERROR_GAP while the button is held).
func _far_notice() -> void:
	if _error_cool > 0.0 or _aim.is_empty() or _aim.get("kind", "") != "block" or float(_aim.get("dist", 0.0)) <= REACH: return
	_say(NOTICES.far, Vector3(_aim.cell) + Vector3(0.5, 0.5, 0.5))

## The client's own edit limit dropped the request (request_block leaves the block as it was): say so instead of playing
## a break or a place that did not happen. True when it was dropped.
func _throttled(cell: Vector3i, expect: int) -> bool:
	if Net.is_server() or world.voxels.get_block(cell) == expect: return false
	_say("Slow down: too many edits at once", Vector3(cell) + Vector3(0.5, 0.5, 0.5))
	return true

## A refusal with its line: the line and its error sound come at most once per ERROR_GAP while a button is held (the hand still recoils).
func _say(text: String, pos: Vector3) -> void:
	if _error_cool > 0.0:
		if view != null: view.swing(1.0)
		return
	if view != null: view.swing(1.0)
	_error_cool = ERROR_GAP
	world.ping.local_notice(text, IMsg.NOTE_REFUSE, pos)   # the notice plays the error sound itself

## The refused-click sound and a short recoil of the hand, at most once per ERROR_GAP while a button is held.
func _error() -> void:
	if view != null: view.swing(1.0)
	if _error_cool > 0.0: return
	_error_cool = ERROR_GAP
	Sfx.play("error")

func _local_feet() -> Variant:
	var n := world.players.node_of(Net.my_id()) if world.players else null
	if n: return n.global_position
	var me := Game.me()
	return me.position if me != null else null

func _blocks_me(cell: Vector3i) -> bool:
	var feet: Variant = _local_feet()
	return feet != null and _body(feet).intersects(AABB(Vector3(cell), Vector3.ONE))

## Other living players, from their replicated position (the server decides; this only makes the ghost say so).
func _blocks_other(cell: Vector3i) -> bool:
	var box := AABB(Vector3(cell), Vector3.ONE)
	for p: PlayerInfo in Game.players.values():
		if p.id == Net.my_id() or not p.alive: continue
		var n := world.players.node_of(p.id)
		if _body(n.global_position if n != null else p.position).intersects(box): return true
	return false

static func _body(feet: Vector3) -> AABB:
	return AABB(feet - Vector3(PLAYER_HALF, 0.0, PLAYER_HALF), Vector3(PLAYER_HALF * 2.0, PLAYER_HEIGHT, PLAYER_HALF * 2.0))
